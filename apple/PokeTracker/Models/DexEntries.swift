import Foundation
import Observation

/// The Pokédex texts of one species in every game and language. They are the games' own writing, so they never go into the repo:
/// each app downloads them from PokeAPI when a page is opened, and keeps them.
struct DexEntries: Codable, Equatable {
    struct Entry: Codable, Hashable {
        /// PokeAPI's name of the game ("heartgold").
        let version: String
        let language: String
        let text: String
    }
    /// The same text in one or more games.
    struct Row: Hashable, Identifiable {
        let text: String
        var versions: [String]
        var id: String { versions.joined(separator: " ") }
    }

    let entries: [Entry]

    // MARK: Languages

    static let languages: [(code: String, name: String)] = [
        ("en", "English"), ("de", "Deutsch"), ("fr", "Français"), ("es", "Español"), ("es-419", "Español (Latinoamérica)"), ("it", "Italiano"),
        ("ja", "日本語"), ("ja-hrkt", "日本語 (かな)"), ("ko", "한국어"), ("zh-hans", "简体中文"), ("zh-hant", "繁體中文"),
    ]

    /// The languages there are texts in.
    var languages: [(code: String, name: String)] {
        let has = Set(entries.map(\.language))
        return Self.languages.filter { has.contains($0.code) }
    }

    /// The wanted language, or the closest one there is.
    func language(_ wanted: String) -> String? {
        let has = languages.map(\.code), wanted = wanted.lowercased()
        let close = ["ja": "ja-hrkt", "ja-hrkt": "ja", "es-419": "es", "es": "es-419"][wanted]
        return [wanted, close, "en"].compactMap { $0 }.first(where: has.contains) ?? has.first
    }

    // MARK: Games

    /// Oldest first; Generation 1 isn't in the app but has texts.
    static let versions = ["red", "blue", "yellow"] + Game.allCases.map(version)

    /// The Pokémon on the boxes of Generation 1, which has no games in the app.
    static let boxPokemon = ["red": 6, "blue": 9, "yellow": 25]

    static func version(_ game: Game) -> String {
        switch game {
        case .letsGoPikachu: "lets-go-pikachu"
        case .letsGoEevee: "lets-go-eevee"
        case .legendsArceus: "legends-arceus"
        case .legendsZA: "legends-za"
        case .omegaRuby: "omega-ruby"
        case .alphaSapphire: "alpha-sapphire"
        case .ultraSun: "ultra-sun"
        case .ultraMoon: "ultra-moon"
        case .brilliantDiamond: "brilliant-diamond"
        case .shiningPearl: "shining-pearl"
        case .black2: "black-2"
        case .white2: "white-2"
        default: game.rawValue.lowercased()
        }
    }
    static func game(_ version: String) -> Game? { Game.allCases.first { Self.version($0) == version } }

    /// Newest game first; games with the same text share a row.
    func rows(_ language: String) -> [Row] {
        var rows: [Row] = []
        let own = entries.filter { $0.language == language }
        for version in Self.versions.reversed() {
            guard let text = own.first(where: { $0.version == version })?.text else { continue }
            // Some languages only differ in the spaces.
            if let i = rows.firstIndex(where: { $0.text.filter { !$0.isWhitespace } == text.filter { !$0.isWhitespace } }) { rows[i].versions.insert(version, at: 0) } else {
                rows.append(Row(text: text, versions: [version]))
            }
        }
        return rows
    }

    /// The text of a game, else the newest one.
    func row(_ language: String, game: Game?) -> Row? {
        let rows = rows(language)
        return game.flatMap { g in rows.first { $0.versions.contains(Self.version(g)) } } ?? rows.first
    }

    // MARK: Reading PokeAPI

    init(entries: [Entry]) { self.entries = entries }

    /// The answer of pokeapi.co/api/v2/pokemon-species/<dex number>.
    init(pokeAPI data: Data) throws {
        struct Species: Decodable {
            struct Name: Decodable { let name: String }
            struct Text: Decodable { let flavor_text: String, language: Name, version: Name }
            let flavor_text_entries: [Text]
        }
        entries = try JSONDecoder().decode(Species.self, from: data).flavor_text_entries.map {
            Entry(version: $0.version.name, language: $0.language.name, text: Self.clean($0.flavor_text, language: $0.language.name))
        }
    }

    /// Takes out the line breaks of the games' small text boxes.
    static func clean(_ text: String, language: String) -> String {
        let gap = language.hasPrefix("zh") ? "" : language.hasPrefix("ja") ? "\u{3000}" : " "
        var t = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\u{0C}", with: "\n")
        // A soft hyphen at the end of a line splits a word; a real one belongs to it.
        t = t.replacingOccurrences(of: "\u{AD}\n", with: "").replacingOccurrences(of: "\u{AD}", with: "")
        if gap == " " { t = t.replacingOccurrences(of: "(?<=\\w)-\\n(?=\\w)", with: "-", options: .regularExpression) }
        t = t.replacingOccurrences(of: "\n", with: gap)
        t = t.replacingOccurrences(of: gap == " " ? "[ \u{A0}]{2,}" : "\u{3000}{2,}", with: gap == " " ? " " : "\u{3000}", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Downloads the Dex entries of a species on demand and keeps them.
@MainActor @Observable
final class DexEntryStore {
    static let shared = DexEntryStore()
    static let baseURL = URL(string: "https://pokeapi.co/api/v2/pokemon-species/")!

    private var loaded: [Int: DexEntries] = [:]
    private(set) var failed: Set<Int> = []
    @ObservationIgnored private var loading: Set<Int> = []
    private let folder: URL
    private let fetch: (URL) async throws -> Data

    init(folder: URL? = nil, fetch: @escaping (URL) async throws -> Data = DataUpdater.fresh) {
        self.folder = folder ?? Platform.supportFolder.appendingPathComponent("DexEntries", isDirectory: true)
        self.fetch = fetch
    }

    private func file(_ dex: Int) -> URL { folder.appendingPathComponent("\(dex).json") }
    var hasFiles: Bool { !((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).isEmpty }

    func entries(_ dex: Int) -> DexEntries? { loaded[dex] }

    func load(_ dex: Int) async {
        guard loaded[dex] == nil, loading.insert(dex).inserted else { return }
        defer { loading.remove(dex) }
        if let data = try? Data(contentsOf: file(dex)), let e = try? JSONDecoder().decode(DexEntries.self, from: data) {
            loaded[dex] = e
            return
        }
        failed.remove(dex)
        do {
            let e = try DexEntries(pokeAPI: await fetch(Self.baseURL.appendingPathComponent("\(dex)")))
            loaded[dex] = e
            // Without any text yet, ask again next time.
            guard !e.entries.isEmpty else { return }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? JSONEncoder().encode(e).write(to: file(dex), options: .atomic)
        } catch {
            // Leaving the page stops the download; that's no failure.
            if !Task.isCancelled { failed.insert(dex) }
        }
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: folder)
        loaded = [:]
        failed = []
    }
}
