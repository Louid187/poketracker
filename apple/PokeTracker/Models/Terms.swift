import Foundation

/// The games' own names in other languages (shared/data/terms.json, built by tools/build_terms.py): moves, abilities, items, balls,
/// natures, types, egg groups, games, regions, places and stats. The language is the one of the Pokémon names; what has no translated
/// name stays English. The app's own words are always English (0.9.4).
enum Terms {
    struct Language: Decodable, Sendable {
        let code: String
        /// Its own name: "Deutsch".
        let name: String
        let moves, abilities, items, balls, natures, types, eggGroups, games, regions, places: [String: String]
        /// In the order of `Facts.statNames`.
        let stats: [String]
        let characteristics: [[String]]?
    }
    private struct File: Decodable { let languages: [Language] }

    /// Only read when a language other than English is used or something is searched.
    static let languages: [Language] = DataFiles.url("terms").flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(File.self, from: $0) }?.languages ?? []

    static func language(_ code: String) -> Language? { code == PokemonNames.english ? nil : languages.first { $0.code == code } }
    /// The chosen one; nil in English.
    static var current: Language? { language(PokemonNames.shared.code) }

    static func type(_ type: String) -> String { current?.types[type] ?? type.capitalized }

    /// "Route 44 (Dept. Store)": the place in the chosen language, the rest as it is.
    static func place(_ text: String, in language: Language? = current) -> String {
        guard let language else { return text }
        if let name = language.places[text] { return name }
        guard let open = text.range(of: " ("), let name = language.places[String(text[..<open.lowerBound])] else { return text }
        return name + text[open.lowerBound...]
    }

    /// "Use Fire Stone", "Level up knowing Rollout": with the item, move or place in the chosen language.
    static func step(_ how: String, in language: Language? = current) -> String {
        guard let language else { return how }
        for (word, table) in [("Use ", things), ("use ", things), ("holding ", things), ("knowing ", things), ("Level up at ", nil)] {
            guard let start = how.range(of: word) else { continue }
            let words = how[start.upperBound...].components(separatedBy: " ")
            // The longest name first: "Dragon Scale", not "Dragon".
            for n in stride(from: words.count, to: 0, by: -1) {
                let name = words.prefix(n).joined(separator: " ")
                let found: String? = if let table {
                    table[name].flatMap { $0.move ? language.moves[$0.id] : language.items[$0.id] }
                } else { language.places[name] }
                guard let found else { continue }
                return ([String(how[..<start.upperBound]) + found] + words.dropFirst(n)).joined(separator: " ")
            }
        }
        return how
    }
    private static let things: [String: (move: Bool, id: String)] = {
        let moves = Facts.shared.englishMoves.map { ($0.name, (move: true, id: String($0.id))) }
        return Dictionary(Items.shared.all.map { ($0.english, (move: false, id: String($0.id))) } + moves, uniquingKeysWith: { a, _ in a })
    }()

    /// A name in every other language, each spelling once.
    static func foreign(_ key: String, _ table: KeyPath<Language, [String: String]>, without: [String]) -> [(language: String, name: String)] {
        var seen = Set(without)
        return languages.compactMap { l in l[keyPath: table][key].flatMap { seen.insert($0).inserted ? (l.name, $0) : nil } }
    }
}

/// Lists sorted by their name in the chosen language, each made once. Used on several threads.
final class SortedNames<Value>: @unchecked Sendable {
    private var made: [String: [Value]] = [:]
    private let lock = NSLock()
    func list(_ make: () -> [Value]) -> [Value] {
        let code = PokemonNames.shared.code
        lock.lock()
        defer { lock.unlock() }
        if let list = made[code] { return list }
        let list = make()
        made[code] = list
        return list
    }
}

/// What a move, ability or item does in the games' own words, in the chosen language. Like the Dex entries they never go into the repo:
/// the app downloads them from PokeAPI when a page is opened, and keeps them.
@MainActor @Observable
final class GameTexts {
    enum Kind: String { case move, ability, item }
    static let shared = GameTexts()

    /// "move-85" → language → text.
    private var loaded: [String: [String: String]] = [:]
    @ObservationIgnored private var loading: Set<String> = []
    private let folder: URL
    private let fetch: (URL) async throws -> Data

    init(folder: URL? = nil, fetch: @escaping (URL) async throws -> Data = DataUpdater.fresh) {
        self.folder = folder ?? Platform.supportFolder.appendingPathComponent("GameTexts", isDirectory: true)
        self.fetch = fetch
    }

    var hasFiles: Bool { !((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).isEmpty }

    /// nil in English, before the download, and where the game has no text in the language.
    func text(_ kind: Kind, _ id: Int, language: String = PokemonNames.shared.code) -> String? {
        let code = language.lowercased()
        guard code != PokemonNames.english, let texts = loaded["\(kind.rawValue)-\(id)"] else { return nil }
        return texts[code] ?? (code == "ja" ? texts["ja-hrkt"] : nil)
    }

    func load(_ kind: Kind, _ id: Int) async {
        let key = "\(kind.rawValue)-\(id)", file = folder.appendingPathComponent("\(key).json")
        guard PokemonNames.shared.code != PokemonNames.english, loaded[key] == nil, loading.insert(key).inserted else { return }
        defer { loading.remove(key) }
        if let data = try? Data(contentsOf: file), let texts = try? JSONDecoder().decode([String: String].self, from: data) {
            loaded[key] = texts
            return
        }
        let url = URL(string: "https://pokeapi.co/api/v2/\(kind.rawValue)/\(id)")!
        // Without it the English text stays, and the next visit asks again.
        guard let data = try? await fetch(url), let texts = try? Self.read(data) else { return }
        loaded[key] = texts
        guard !texts.isEmpty else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(texts).write(to: file, options: .atomic)
    }

    /// The newest text of every language; PokeAPI lists the games oldest first.
    nonisolated static func read(_ data: Data) throws -> [String: String] {
        struct Answer: Decodable {
            struct Name: Decodable { let name: String }
            /// Items say "text", moves and abilities "flavor_text".
            struct Text: Decodable { let flavor_text: String?, text: String?, language: Name }
            let flavor_text_entries: [Text]
        }
        var out: [String: String] = [:]
        for t in try JSONDecoder().decode(Answer.self, from: data).flavor_text_entries {
            let code = t.language.name.lowercased(), text = DexEntries.clean(t.flavor_text ?? t.text ?? "", language: code)
            if !text.isEmpty { out[code] = text }
        }
        return out
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: folder)
        loaded = [:]
    }
}
