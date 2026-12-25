import Foundation
import Observation

/// What each Pokémon learns in a group of games (shared/data/learnsets/<group>.json).
struct Learnset: Decodable {
    struct Moves: Decodable {
        /// [level, move]
        let l: [[Int]]?
        let e: [Int]?, t: [Int]?, m: [Int]?, r: [Int]?, f: [Int]?, s: [Int]?
    }
    enum Way: String, CaseIterable {
        case level, reminder, machine, egg, tutor, form, shadow
        var name: String {
            switch self {
            case .level: "Level Up"
            case .reminder: "Move Reminder"
            case .machine: "TM"
            case .egg: "Egg Moves"
            case .tutor: "Tutor"
            case .form: "Form Change"
            case .shadow: "Shadow"
            }
        }
    }
    struct Row: Identifiable, Hashable {
        let move: Int
        /// "12", "Evo.", "TM24" or empty.
        let label: String
        var id: String { "\(move)-\(label)" }
    }

    let machines: [String: Int]
    let pokemon: [String: Moves]

    func machine(of move: Int) -> String? { machines.first { $0.value == move }?.key }

    /// The moves of a Pokémon by way of learning. Egg moves come from the first stage of its line.
    func rows(_ entry: PokemonEntry) -> [(way: Way, rows: [Row])] {
        let own = pokemon[String(Facts.shared.learnsetID(entry))]
        var root = entry.dex
        while let p = Pokedex.shared.parent(of: root) { root = p }
        let eggs = own?.e ?? Pokedex.shared.base(of: root).flatMap { pokemon[String($0.id)]?.e }
        let names = Dictionary(machines.map { ($0.value, $0.key) }, uniquingKeysWith: { a, b in min(a, b) })
        func plain(_ ids: [Int]?) -> [Row] {
            (ids ?? []).map { Row(move: $0, label: "") }
                .sorted { (Facts.shared.move($0.move)?.name ?? "") < (Facts.shared.move($1.move)?.name ?? "") }
        }
        let all: [(Way, [Row])] = [
            (.level, (own?.l ?? []).map { Row(move: $0[1], label: $0[0] == 0 ? "Evo." : "\($0[0])") }),
            (.reminder, plain(own?.r)),
            (.machine, (own?.m ?? []).map { Row(move: $0, label: names[$0] ?? "") }.sorted { MachineName($0.label) < MachineName($1.label) }),
            (.egg, plain(eggs)), (.tutor, plain(own?.t)), (.form, plain(own?.f)), (.shadow, plain(own?.s)),
        ]
        return all.filter { !$0.1.isEmpty }.map { (way: $0.0, rows: $0.1) }
    }

    /// Pokémon that learn a move, by way, in dex order.
    func learners(of move: Int) -> [(way: Way, pokemon: [(entry: PokemonEntry, label: String)])] {
        var found: [Way: [(PokemonEntry, String)]] = [:]
        for e in Pokedex.shared.entries {
            guard let m = pokemon[String(e.id)] else { continue }
            if let l = m.l?.first(where: { $0[1] == move }) { found[.level, default: []].append((e, l[0] == 0 ? "Evo." : "Lv. \(l[0])")) }
            for (way, list) in [(Way.reminder, m.r), (.machine, m.m), (.egg, m.e), (.tutor, m.t), (.form, m.f), (.shadow, m.s)]
            where list?.contains(move) == true { found[way, default: []].append((e, "")) }
        }
        return Way.allCases.compactMap { w in found[w].map { (way: w, pokemon: $0.map { (entry: $0.0, label: $0.1) }) } }
    }
}

/// TM names in list order: TMs, then TRs, then HMs, by number.
struct MachineName: Comparable {
    let kind: Int, number: Int
    init(_ name: String) {
        kind = ["TM": 0, "TR": 1, "HM": 2][String(name.prefix(2))] ?? 3
        number = Int(name.dropFirst(2)) ?? 0
    }
    static func < (a: MachineName, b: MachineName) -> Bool { (a.kind, a.number) < (b.kind, b.number) }
}

/// Where to get items and TMs in one game (shared/data/items/<game>.json).
struct ItemPlaces: Decodable {
    struct Places: Decodable {
        let l: [String]?
        let s: [String]?
        var found: [String] { l ?? [] }
        var shops: [String] { s ?? [] }
    }
    struct Machine: Decodable {
        let m: Int
        let l: [String]?
        let s: [String]?
        /// Places, then shops.
        var places: [String] { (l ?? []) + (s ?? []) }
    }
    let items: [String: Places]
    let machines: [String: Machine]
    /// TM names in order.
    var machineNames: [String] { machines.keys.sorted { MachineName($0) < MachineName($1) } }
}

/// What items and TMs cost (shared/data/prices.json, built by tools/build_prices.py).
final class Prices {
    static let shared = Prices()

    /// Money, or a text with its currency ("48 BP").
    private enum Price: Decodable {
        case money(Int), other(String)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let n = try? c.decode(Int.self) { self = .money(n) } else { self = .other(try c.decode(String.self)) }
        }
        var label: String {
            switch self {
            case .money(let n): n.formatted(.number.locale(Locale(identifier: "en_US"))) + " ₽"
            case .other(let s): s
            }
        }
    }

    private let groups: [String: [String: [Price]]]
    var isEmpty: Bool { groups.isEmpty }

    init(data: Data? = DataFiles.url("prices").flatMap { try? Data(contentsOf: $0) }) {
        groups = data.flatMap { try? JSONDecoder().decode([String: [String: [Price]]].self, from: $0) } ?? [:]
    }

    /// "3,000 ₽ · 3 BP"; nil where it isn't sold or the price isn't known. `machine` is a name like "TM15".
    func label(machine: String, in game: Game) -> String? { label(machine, game) }
    func label(item: Int, in game: Game) -> String? { label(String(item), game) }

    /// The prices in several versions, equal ones together.
    func together(item: Int, _ games: [Game]) -> [(price: String, games: [Game])] {
        var out: [(price: String, games: [Game])] = []
        for g in games {
            guard let price = label(item: item, in: g) else { continue }
            if let i = out.firstIndex(where: { $0.price == price }) { out[i].games.append(g) } else { out.append((price, [g])) }
        }
        return out
    }

    private func label(_ key: String, _ game: Game) -> String? {
        guard let id = Facts.shared.group(game)?.id, let found = groups[id]?[key], !found.isEmpty else { return nil }
        return found.map(\.label).joined(separator: " · ")
    }
}

/// Every item with what it does (shared/data/items.json, built by tools/build_items.py).
final class Items {
    static let shared = Items()

    enum Kind: String, Decodable, CaseIterable {
        case balls, evolution, held, berries, medicine, training, battle, mega, z, other
        var name: String {
            switch self {
            case .balls: "Balls"
            case .evolution: "Evolution"
            case .held: "Held Items"
            case .berries: "Berries"
            case .medicine: "Medicine"
            case .training: "Training"
            case .battle: "Battle Items"
            case .mega: "Mega Stones"
            case .z: "Z-Crystals"
            case .other: "Other"
            }
        }
    }
    struct Item: Identifiable, Hashable {
        let id: Int
        let english: String
        var name: String { Terms.current?.items[String(id)] ?? english }
        let kind: Kind
        let text: String
        /// Games with a known place, oldest first.
        let games: [Game]
    }
    private struct File: Decodable {
        struct Raw: Decodable { let id: Int, n: String, k: Kind, d: String, g: [Int] }
        let games: [String]
        let items: [Raw]
    }

    let all: [Item]
    private let byID: [Int: Item]

    init(data: Data? = DataFiles.url("items").flatMap { try? Data(contentsOf: $0) }) {
        let f = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        let games = (f?.games ?? []).map(Game.init(rawValue:))
        all = (f?.items ?? []).map { r in
            Item(id: r.id, english: r.n, kind: r.k, text: r.d, games: r.g.compactMap { games.indices.contains($0) ? games[$0] : nil })
        }
        byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func item(_ id: Int) -> Item? { byID[id] }
}

/// Moves and item places of the games: downloaded on demand like the encounter data, and kept.
@MainActor @Observable
final class GameDataStore {
    static let shared = GameDataStore()
    static let baseURL = URL(string: "https://raw.githubusercontent.com/Louid187/poketracker/main/shared/data/")!

    private var learnsets: [String: Learnset] = [:]
    private var places: [Game: ItemPlaces] = [:]
    private(set) var loading: Set<String> = []
    private(set) var failed: Set<String> = []
    private(set) var downloadingAll = false

    private let folder: URL
    private let fetch: (URL) async throws -> Data
    init(folder: URL? = nil, fetch: @escaping (URL) async throws -> Data = DataUpdater.fresh) {
        self.fetch = fetch
        self.folder = folder ?? Platform.supportFolder
            .appendingPathComponent("GameData", isDirectory: true)
    }

    nonisolated static func learnsetPath(_ group: Facts.Group) -> String { "learnsets/\(group.id).json" }
    nonisolated static func itemsPath(_ game: Game) -> String { "items/\(game.rawValue).json" }
    nonisolated static var allPaths: [String] { Facts.shared.groups.map(learnsetPath) + Facts.shared.groups.flatMap(\.list).map(itemsPath) }

    func isDownloaded(_ path: String) -> Bool { FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path) }
    var downloadedCount: Int { Self.allPaths.filter(isDownloaded).count }

    func learnset(_ group: Facts.Group) -> Learnset? {
        if let l = learnsets[group.id] { return l }
        let l: Learnset? = read(Self.learnsetPath(group))
        if let l { learnsets[group.id] = l }
        return l
    }

    func items(_ game: Game) -> ItemPlaces? {
        if let p = places[game] { return p }
        let p: ItemPlaces? = read(Self.itemsPath(game))
        if let p { places[game] = p }
        return p
    }

    private func read<T: Decodable>(_ path: String) -> T? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(path)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    // Keeping the downloaded content in the store is what makes waiting screens show it.
    func load(_ group: Facts.Group) async {
        if learnset(group) == nil, let l = await download(Self.learnsetPath(group), as: Learnset.self) { learnsets[group.id] = l }
    }
    func load(_ game: Game) async {
        if items(game) == nil, let p = await download(Self.itemsPath(game), as: ItemPlaces.self) { places[game] = p }
    }

    private func download<T: Decodable>(_ path: String, as type: T.Type) async -> T? {
        guard loading.insert(path).inserted else { return nil }
        failed.remove(path)
        defer { loading.remove(path) }
        do {
            let data = try await fetch(Self.baseURL.appendingPathComponent(path))
            let content = try JSONDecoder().decode(T.self, from: data)
            let file = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            return content
        } catch {
            failed.insert(path)
            return nil
        }
    }

    /// Downloads the files on the device that have a newer version. Says whether any changed.
    func refresh(_ latest: [String: String]) async throws -> Bool {
        var changed = false
        func newer(_ path: String) async throws -> Data? {
            guard let hash = latest[path], let old = try? Data(contentsOf: folder.appendingPathComponent(path)),
                  DataFiles.hash(old) != hash else { return nil }
            let data = try await fetch(Self.baseURL.appendingPathComponent(path))
            guard DataFiles.hash(data) == hash else { throw URLError(.cannotParseResponse) }
            return data
        }
        for g in Facts.shared.groups {
            if let data = try await newer(Self.learnsetPath(g)) {
                let l = try JSONDecoder().decode(Learnset.self, from: data)
                try data.write(to: folder.appendingPathComponent(Self.learnsetPath(g)), options: .atomic)
                learnsets[g.id] = l
                changed = true
            }
            for game in g.list {
                guard let data = try await newer(Self.itemsPath(game)) else { continue }
                let p = try JSONDecoder().decode(ItemPlaces.self, from: data)
                try data.write(to: folder.appendingPathComponent(Self.itemsPath(game)), options: .atomic)
                places[game] = p
                changed = true
            }
        }
        return changed
    }

    func downloadAll() async {
        guard !downloadingAll else { return }
        downloadingAll = true
        defer { downloadingAll = false }
        for g in Facts.shared.groups {
            await load(g)
            for game in g.list { await load(game) }
        }
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: folder)
        learnsets = [:]
        places = [:]
    }
}
