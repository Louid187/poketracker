import Foundation
import Observation

/// One game's encounter data (shared/data/encounters/<game>.json, built by tools/build_encounters.py
/// from PokeAPI and tools/build_encounters_new.py for the newer games). Downloaded on demand, never bundled. Format: shared/formats/README.md → Encounters.
struct EncounterFile: Decodable {
    struct Method: Decodable {
        let name: String
        /// A random pick from a table (grass, fishing…): rates make sense. Gifts and static encounters have none.
        let random: Bool
    }
    struct Condition: Decodable {
        let name: String
        let group: String
        let `default`: Bool
    }
    struct Entry: Decodable, Hashable {
        let p: Int
        let min: Int
        let max: Int
        /// Slot and its rarity; only in random tables.
        let s: Int?
        let r: Int?
        /// Condition identifiers that must all hold.
        let c: [String]?
    }
    struct Table: Decodable {
        let method: String
        let entries: [Entry]
    }
    struct Area: Decodable {
        let name: String
        let tables: [Table]
    }
    struct Location: Decodable {
        let name: String
        let areas: [Area]
        /// The weather this place can have (Scarlet/Violet, 0.6.2).
        let weather: [String]?
    }

    let game: String
    /// Goes up when a file changes; missing = 1.
    let revision: Int?
    let methods: [String: Method]
    let conditions: [String: Condition]
    let locations: [Location]

    func methodName(_ id: String) -> String {
        switch id {
        case "walk": "Walking"
        case "horde": "Horde Encounter"
        default: methods[id]?.name ?? id
        }
    }

    /// Short enough for a button, in the games' own words: "Dark Grass" for "Walking in dark grass".
    func shortMethodName(_ id: String) -> String { Self.shortMethods[id] ?? methodName(id) }

    static let shortMethods = [
        "old-rod": "Old Rod", "good-rod": "Good Rod", "super-rod": "Super Rod", "super-rod-spots": "Rod, Dark Spots",
        "surf-spots": "Surf, Dark Spots", "bubbling-spots": "Bubbling Spots", "feebas-tile-fishing": "Feebas Tile",
        "dark-grass": "Dark Grass", "grass-spots": "Rustling Grass", "cave-spots": "Dust Clouds", "bridge-spots": "Bridge Shadows",
        "yellow-flowers": "Yellow Flowers", "purple-flowers": "Purple Flowers", "red-flowers": "Red Flowers", "rough-terrain": "Rough Terrain",
        "seaweed": "Seaweed", "horde": "Hordes", "static": "Static", "gift": "Gift", "gift-egg": "Gift Egg", "npc-trade": "Trade",
        "max-raid": "Max Raid", "dynamax-adventure": "Dynamax Adventure", "tera-raid": "Tera Raid", "wild-tera": "Wild Tera",
        "sos": "SOS", "sos-from-bubbling-spot": "SOS, Bubbling Spots", "alpha": "Alpha", "dexnav": "DexNav",
        "headbutt": "Headbutt", "headbutt-low": "Headbutt, Low", "headbutt-normal": "Headbutt, Normal", "headbutt-high": "Headbutt, High",
        "rock-smash": "Rock Smash", "berry-trees": "Berry Trees", "honey-tree": "Honey Tree", "landmark": "Trees and Ore",
        "wanderer": "Fixed Spots", "wanderer-water": "Fixed Spots, Water", "chase-water": "Chases in Water",
        "overworld": "Overworld", "overworld-water": "Water", "overworld-flying": "Sky", "overworld-dirt": "Underground", "overworld-special": "Rare Spawns",
        "overworld-flying-special": "Rare, Sky", "overworld-water-special": "Rare, Water", "soaring": "Soaring",
        "hidden-grotto": "Hidden Grotto", "snag": "Snag", "snag-rematch": "Snag, Rematch", "pokespot": "Poké Spots",
        "roaming-grass": "Roaming, Grass", "roaming-water": "Roaming, Water", "pokeflute": "Poké Flute", "devon-scope": "Devon Scope",
        "squirt-bottle": "Squirt Bottle", "wailmer-pail": "Wailmer Pail", "daily": "Daily",
        "ceiling-ambush": "Ambush, Ceiling", "trash-can-ambush": "Ambush, Trash Can", "rustling-bush-ambush": "Ambush, Bush",
        "ground-ambush": "Ambush, Ground", "sky-ambush": "Ambush, Sky",
    ]
}

/// A row of an evaluated table.
struct EncounterRow: Identifiable, Hashable {
    let pokemonID: Int
    /// Share of encounters in percent; nil for gifts, static encounters and the like.
    let rate: Double?
    let minLevel: Int
    let maxLevel: Int
    var id: Int { pokemonID }

    /// Empty when the level isn't known (Scarlet/Violet outbreaks).
    var levels: String { maxLevel == 0 ? "" : minLevel == maxLevel ? "Lv. \(minLevel)" : "Lv. \(minLevel)–\(maxLevel)" }
}

/// A condition the player can choose for a table (time, season, swarm…).
struct EncounterChoice: Identifiable, Hashable {
    let group: String
    /// Condition identifiers; nil stands for "none of these" (only for a lone, non-default condition).
    let options: [String?]
    let initial: String?
    var id: String { group }
}

extension EncounterFile {
    /// The choices a table offers: groups with at least one non-default condition.
    func choices(for table: Table) -> [EncounterChoice] {
        var byGroup: [String: [String]] = [:]
        for e in table.entries {
            for c in e.c ?? [] {
                guard let cond = conditions[c] else { continue }
                if !(byGroup[cond.group]?.contains(c) ?? false) { byGroup[cond.group, default: []].append(c) }
            }
        }
        return byGroup.compactMap { group, values -> EncounterChoice? in
            let conds = values.compactMap { conditions[$0] }
            guard conds.contains(where: { !$0.default }) else { return nil }
            let sorted = values.sorted()
            // Starts with the habitat most Pokémon are in.
            if group == Self.habitat, sorted.count > 1 {
                let count = { (id: String) in Set(table.entries.filter { $0.c?.contains(id) ?? false }.map(\.p)).count }
                return EncounterChoice(group: group, options: sorted, initial: sorted.max { (count($0), $1) < (count($1), $0) })
            }
            if let def = sorted.first(where: { conditions[$0]?.default == true }) {
                return EncounterChoice(group: group, options: sorted, initial: def)
            }
            if sorted.count == 1 {
                return EncounterChoice(group: group, options: [nil] + sorted, initial: nil)
            }
            return EncounterChoice(group: group, options: sorted, initial: sorted[0])
        }
        .sorted { $0.group < $1.group }
    }

    /// The table's Pokémon for the chosen conditions (group → identifier or nil), most common first.
    func rows(for table: Table, chosen: [String: String?]) -> [EncounterRow] {
        rows(for: table, chosen: chosen, groups: Set(choices(for: table).map(\.group)))
    }

    private func applies(_ e: Entry, chosen: [String: String?], groups: Set<String>) -> Bool {
        (e.c ?? []).allSatisfy { c in
            guard let group = conditions[c]?.group, groups.contains(group) else { return true }
            return chosen[group] == .some(c)
        }
    }

    private func rows(for table: Table, chosen: [String: String?], groups: Set<String>) -> [EncounterRow] {
        var applying = table.entries.filter { applies($0, chosen: chosen, groups: groups) }
        // Safari Zone blocks only swap single slots; the others keep their usual Pokémon.
        if let blocks = chosen[Self.safari] ?? nil, conditions[blocks]?.default == false,
           let none = conditions.first(where: { $0.value.group == Self.safari && $0.value.default })?.key {
            let swapped = Set(applying.map { $0.s ?? 0 })
            var usual = chosen
            usual.updateValue(none, forKey: Self.safari)
            applying += table.entries.filter { !swapped.contains($0.s ?? 0) && applies($0, chosen: usual, groups: groups) }
        }
        var levels: [Int: (Int, Int)] = [:]
        for e in applying {
            let l = levels[e.p]
            levels[e.p] = (Swift.min(l?.0 ?? e.min, e.min), Swift.max(l?.1 ?? e.max, e.max))
        }
        var share: [Int: Double] = [:]
        var total = 0.0
        if methods[table.method]?.random ?? false {
            for (_, entries) in Dictionary(grouping: applying, by: { $0.s ?? 0 }) {
                let rarity = Double(entries.first?.r ?? 0)
                total += rarity
                let each = rarity / Double(entries.count)
                for e in entries { share[e.p, default: 0] += each }
            }
        }
        return levels.map { id, l in
            EncounterRow(pokemonID: id, rate: total > 0 ? (share[id] ?? 0) / total * 100 : nil,
                         minLevel: l.0, maxLevel: l.1)
        }
        .sorted { ($0.rate ?? 0, -$0.pokemonID) > ($1.rate ?? 0, -$1.pokemonID) }
    }

    /// Default choices of a table.
    func defaultChoice(for table: Table) -> [String: String?] {
        Dictionary(uniqueKeysWithValues: choices(for: table).map { ($0.group, $0.initial) })
    }

    /// Where a Pokémon appears: one line per location, area and method.
    /// How many `places(of:)` there are, without working out their rates.
    func placeCount(of pokemonID: Int) -> Int {
        locations.reduce(0) { sum, loc in
            sum + loc.areas.reduce(0) { $0 + $1.tables.count { $0.entries.contains { $0.p == pokemonID } } }
        }
    }

    func places(of pokemonID: Int, at location: String? = nil) -> [EncounterPlace] {
        var out: [EncounterPlace] = []
        for loc in locations where location == nil || loc.name == location {
            for area in loc.areas {
                for table in area.tables {
                    let hits = table.entries.filter { $0.p == pokemonID }
                    guard !hits.isEmpty else { continue }
                    let need = need(of: pokemonID, in: table, hits: hits)
                    out.append(EncounterPlace(location: loc.name, area: area.name, method: methodName(table.method),
                                              rate: need.rate, minLevel: hits.map(\.min).min() ?? 0,
                                              maxLevel: hits.map(\.max).max() ?? 0,
                                              conditions: need.conditions.map(\.text), best: need.best,
                                              certain: methods[table.method]?.random != true))
                }
            }
        }
        return out
    }

    static let safari = "Safari Zone"
    /// Scarlet/Violet: rates are per habitat (0.9.2).
    static let habitat = "Habitat"

    /// Groups where even the usual condition is worth saying ("During the day").
    private static let telling: Set<String> = [habitat, "Time", "Weather", "Stars", "Honey Tree", "Coins", "Trade", "Item", "Trash Can", "Friend Safari"]

    /// What has to hold to meet a Pokémon in a table, its rate then, and the conditions with the best rate if that's higher.
    /// Starts from the usual conditions and changes as few as possible.
    func need(of pokemonID: Int, in table: Table) -> Need {
        need(of: pokemonID, in: table, hits: table.entries.filter { $0.p == pokemonID })
    }

    /// Something that has to hold, such as "At night" of the group "Time".
    struct Requirement: Hashable { let group: String, text: String }
    typealias Need = (rate: Double?, conditions: [Requirement], best: EncounterPlace.Best?)

    private func need(of pokemonID: Int, in table: Table, hits: [Entry]) -> Need {
        let choices = choices(for: table), groups = Set(choices.map(\.group))
        let usual: [String: String?] = Dictionary(uniqueKeysWithValues: choices.map { ($0.group, $0.initial) })
        func present(_ chosen: [String: String?]) -> Bool { hits.contains { applies($0, chosen: chosen, groups: groups) } }
        func rate(_ chosen: [String: String?]) -> Double? {
            rows(for: table, chosen: chosen, groups: groups).first { $0.pokemonID == pokemonID }?.rate
        }
        func changes(_ a: [String: String?], from b: [String: String?]) -> [String] {
            choices.map(\.group).filter { a[$0] != b[$0] }
        }
        var tried: [[String: String?]] = present(usual) ? [usual] : []
        for e in hits {
            var c = usual
            for id in e.c ?? [] { if let g = conditions[id]?.group, groups.contains(g) { c.updateValue(id, forKey: g) } }
            if present(c), !tried.contains(c) { tried.append(c) }
        }
        // Any habitat is as good as another: the one with the best rate counts.
        let rated = tried.map { (chosen: $0, rate: rate($0), changes: changes($0, from: usual).count { $0 != Self.habitat }) }
        guard let start = rated.min(by: { ($0.changes, -($0.rate ?? 0)) < ($1.changes, -($1.rate ?? 0)) }) else {
            return (nil, Set(hits.flatMap { $0.c ?? [] }).compactMap { conditions[$0].map { Requirement(group: $0.group, text: $0.name) } }.sorted { $0.text < $1.text }, nil)
        }

        var needed: [Requirement] = []
        for choice in choices {
            let fine = choice.options.filter { o in
                var c = start.chosen
                c.updateValue(o, forKey: choice.group)
                return present(c)
            }
            // The usual state of things (no swarm, radio off) goes without saying.
            let usualIsFine = fine.contains { $0 == nil || conditions[$0!]?.default == true }
            if fine.count == choice.options.count ? choice.group != "Weekday" || usualIsFine
                : usualIsFine && !Self.telling.contains(choice.group) { continue }
            needed.append(.init(group: choice.group, text: [Self.safari, Self.habitat].contains(choice.group) ? either([start.chosen[choice.group] ?? nil]) : either(fine)))
        }
        // Conditions every way has, though the table offers no choice.
        for group in Self.telling.subtracting(groups).sorted() {
            let each = hits.map { ($0.c ?? []).filter { conditions[$0]?.group == group } }
            if each.allSatisfy({ !$0.isEmpty }) { needed.append(.init(group: group, text: either(Set(each.joined()).sorted()))) }
        }

        var best: EncounterPlace.Best?
        if let top = rated.max(by: { ($0.rate ?? 0) < ($1.rate ?? 0) }), let rate = top.rate, rate > (start.rate ?? 0) + 0.5 {
            let what = changes(top.chosen, from: start.chosen).compactMap { g in (top.chosen[g] ?? nil).flatMap { conditions[$0]?.name } }
            if !what.isEmpty { best = .init(rate: rate, conditions: what) }
        }
        return (start.rate, needed, best)
    }

    /// "In the morning or during the day"
    private func either(_ options: [String?]) -> String {
        let order = ["time-morning", "time-day", "time-evening", "time-night", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
        func place(_ id: String) -> Int { order.firstIndex { id.hasSuffix($0) } ?? order.count }
        return options.compactMap { $0 }.sorted { (place($0), $0) < (place($1), $1) }.compactMap { conditions[$0]?.name }.enumerated().map { i, name in
            i > 0 && ["In ", "At ", "During "].contains(where: name.hasPrefix) ? name.prefix(1).lowercased() + name.dropFirst() : name
        }.joined(separator: " or ")
    }
}

extension EncounterFile {
    /// Whether the data shows the Pokémon where this hunting method works; nil = the data can't tell
    /// (breeding, Masuda, Ultra Wormholes…).
    func supports(_ method: HuntMethod, pokemonID: Int) -> Bool? {
        if method == .pokeRadar {
            return locations.contains { l in l.areas.contains { a in
                a.tables.contains { $0.method == "walk" && $0.entries.contains { $0.p == pokemonID } } && Self.hasGrass(l, a)
            } }
        }
        let test: (String, Entry) -> Bool
        switch method {
        case .randomEncounter, .numberBattled, .catchCombo, .dexNav:
            test = { m, _ in
                (methods[m]?.random ?? false) && m != "tera-raid" && m != "grand-underground" && !m.hasPrefix("hyperspace")
                    || m == "wild-tera"
            }
        case .chainFishing: test = { m, _ in m.hasSuffix("-rod") || m == "super-rod-spots" }
        case .horde: test = { m, _ in m == "horde" }
        case .sosChain: test = { m, _ in m.hasPrefix("sos") }
        case .islandScan: test = { m, _ in m == "island-scan" }
        case .dynamaxAdventure: test = { m, _ in m == "dynamax-adventure" }
        case .maxRaid: test = { m, _ in m == "max-raid" }
        case .teraRaid: test = { m, _ in m == "tera-raid" }
        case .grandUnderground: test = { m, _ in m == "grand-underground" }
        case .hyperspace: test = { m, _ in m.hasPrefix("hyperspace") }
        // Files from before 0.6.2 have no Scarlet/Violet outbreaks: can't tell there.
        case .massOutbreak:
            guard methods["mass-outbreak"] != nil else { return nil }
            test = { m, _ in m == "mass-outbreak" }
        case .massiveMassOutbreak:
            guard methods["massive-mass-outbreak"] != nil else { return nil }
            test = { m, _ in m == "massive-mass-outbreak" }
        case .softReset:
            test = { m, _ in
                !(methods[m]?.random ?? true) && !["npc-trade", "dynamax-adventure", "max-raid", "mass-outbreak",
                                                   "massive-mass-outbreak", "wild-tera"].contains(m)
            }
        case .runAway: test = { m, _ in m.hasPrefix("roaming") || m == "static" }
        case .fossil: test = { _, e in (e.c ?? []).contains { $0.contains("fossil") } }
        case .friendSafari: test = { _, e in (e.c ?? []).contains { $0.hasPrefix("friend-safari") } }
        // PokeAPI has no Ultra Wormhole or Poké Pelago pools: never claim them.
        case .ultraWormhole, .pokePelago: return false
        default: return nil
        }
        return locations.contains { $0.areas.contains { $0.tables.contains { t in
            t.entries.contains { $0.p == pokemonID && test(t.method, $0) } } } }
    }

    /// The Poké Radar needs grass; the data calls walking in a cave or a building the same.
    private static let noGrass: Set<String> = [
        "Great Marsh", "Iron Island", "Lost Tower", "Maniac Tunnel", "Old Chateau", "Oreburgh Gate", "Oreburgh Mine", "Ravaged Path", "Ruin Maniac Cave",
        "Snowpoint Temple", "Solaceon Ruins", "Turnback Cave", "Victory Road", "Wayward Cave",
        "Connecting Cave", "Friend Safari", "Frost Cavern", "Glittering Cave", "Lost Hotel", "Reflection Cave", "Terminus Cave",
    ]
    /// Mostly caves, with grass outside: only where the data has Pokémon for the radar.
    private static let someGrass: Set<String> = ["Mt. Coronet", "Stark Mountain"]

    private static func hasGrass(_ location: Location, _ area: Area) -> Bool {
        if someGrass.contains(location.name) { return area.tables.contains { $0.entries.contains { $0.c?.contains("radar-on") ?? false } } }
        return !noGrass.contains(location.name)
    }

    func contains(_ pokemonID: Int) -> Bool {
        locations.contains { $0.areas.contains { $0.tables.contains { $0.entries.contains { $0.p == pokemonID } } } }
    }
}

/// One place where a Pokémon appears.
struct EncounterPlace: Identifiable, Hashable {
    let location: String
    let area: String
    let method: String
    let rate: Double?
    let minLevel: Int
    let maxLevel: Int
    /// What has to hold for the rate, e.g. "At night"; empty when it's always there.
    let conditions: [String]
    /// A higher rate, and what it needs.
    var best: Best?
    /// Gifts, set encounters and the like, rather than a wild one whose rate isn't known.
    var certain = false
    struct Best: Hashable {
        let rate: Double
        let conditions: [String]
    }
    var id: String { "\(location)|\(area)|\(method)" }
    var title: String { area.isEmpty ? Terms.place(location) : "\(Terms.place(location)) · \(area)" }
    /// Empty when the level isn't known (Scarlet/Violet outbreaks).
    var levels: String { maxLevel == 0 ? "" : minLevel == maxLevel ? "Lv. \(minLevel)" : "Lv. \(minLevel)–\(maxLevel)" }
}

/// Downloads and caches the encounter files (Application Support/Encounters/<game>.json).
@MainActor @Observable
final class EncounterStore {
    static let shared = EncounterStore()

    /// Games with encounter data (files in shared/data/encounters/).
    static let games: [Game] = [
        .gold, .silver, .crystal, .ruby, .sapphire, .emerald, .fireRed, .leafGreen, .colosseum, .xd,
        .diamond, .pearl, .platinum, .heartGold, .soulSilver, .black, .white, .black2, .white2, .x, .y,
        .omegaRuby, .alphaSapphire, .sun, .moon, .ultraSun, .ultraMoon, .letsGoPikachu, .letsGoEevee,
        .sword, .shield, .brilliantDiamond, .shiningPearl, .legendsArceus, .scarlet, .violet, .legendsZA,
    ]
    static let baseURL = URL(string: "https://raw.githubusercontent.com/Louid187/poketracker/main/shared/data/encounters/")!

    private(set) var files: [Game: EncounterFile] = [:]
    private(set) var loading: Set<Game> = []
    private(set) var failed: Set<Game> = []
    private(set) var downloadingAll = false

    private let folder: URL
    private let fetch: (URL) async throws -> Data

    init(folder: URL? = nil, fetch: @escaping (URL) async throws -> Data = DataUpdater.fresh) {
        self.folder = folder ?? Platform.supportFolder.appending(path: "Encounters", directoryHint: .isDirectory)
        self.fetch = fetch
    }

    /// Downloads the files on the device that have a newer version (path in shared/data → hash). Says whether any changed.
    func refresh(_ latest: [String: String]) async throws -> Bool {
        var changed = false
        for g in Self.games {
            guard let hash = latest["encounters/\(g.rawValue).json"], let old = try? Data(contentsOf: path(g)),
                  DataFiles.hash(old) != hash else { continue }
            try await download(g, hash: hash)
            changed = true
        }
        return changed
    }

    private func download(_ game: Game, hash: String? = nil) async throws {
        let data = try await fetch(Self.baseURL.appending(path: "\(game.rawValue).json"))
        if let hash, DataFiles.hash(data) != hash { throw URLError(.cannotParseResponse) }
        let f = try JSONDecoder().decode(EncounterFile.self, from: data)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: path(game), options: .atomic)
        files[game] = f
    }

    static func hasData(_ game: Game) -> Bool { games.contains(game) }

    private func path(_ game: Game) -> URL { folder.appendingPathComponent("\(game.rawValue).json") }

    func isDownloaded(_ game: Game) -> Bool { FileManager.default.fileExists(atPath: path(game).path) }

    /// The downloaded files.
    var urls: [Game: URL] { Dictionary(uniqueKeysWithValues: Self.games.filter(isDownloaded).map { ($0, path($0)) }) }

    var downloadedCount: Int { Self.games.filter(isDownloaded).count }

    /// The game's file, from memory or disk; nil until downloaded.
    func file(_ game: Game) -> EncounterFile? {
        if let f = files[game] { return f }
        guard let data = try? Data(contentsOf: path(game)),
              let f = try? JSONDecoder().decode(EncounterFile.self, from: data) else { return nil }
        files[game] = f
        return f
    }

    /// Loads the game's file, downloading it first if needed.
    func load(_ game: Game) async {
        guard Self.hasData(game), file(game) == nil, loading.insert(game).inserted else { return }
        failed.remove(game)
        defer { loading.remove(game) }
        do { try await download(game) } catch { failed.insert(game) }
    }

    func downloadAll() async {
        guard !downloadingAll else { return }
        downloadingAll = true
        defer { downloadingAll = false }
        for g in Self.games where !isDownloaded(g) { await load(g) }
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: folder)
        files = [:]
    }

    /// Games whose (downloaded) data has the Pokémon, with the number of places; newest first, `first` at the top.
    func games(with pokemonID: Int, first: Game? = nil) -> [(game: Game, places: Int)] {
        // Newest games first, but the versions of a pair in their usual order.
        var order: [Game] = []
        for g in Self.games.reversed() where !order.contains(g) {
            order += g.versionGroup.filter { Self.games.contains($0) }
        }
        let found = order.compactMap { g -> (game: Game, places: Int)? in
            let count = file(g)?.placeCount(of: pokemonID) ?? 0
            return count > 0 ? (g, count) : nil
        }
        return found.filter { $0.game == first } + found.filter { $0.game != first }
    }
}

/// Shiny-locked encounters (shared/data/shiny-locks.json, hand-kept from Serebii).
final class ShinyLocks {
    static let shared = ShinyLocks()

    struct Lock: Decodable, Hashable {
        let id: Int
        let `where`: String
    }
    private struct File: Decodable {
        let always: [Int]
        let games: [String: [Lock]]
    }

    private let always: Set<Int>
    private let games: [String: [Lock]]

    init(data: Data) {
        let f = try? JSONDecoder().decode(File.self, from: data)
        always = Set(f?.always ?? [])
        games = f?.games ?? [:]
    }

    private convenience init() {
        let url = DataFiles.url("shiny-locks")
        self.init(data: url.flatMap { try? Data(contentsOf: $0) } ?? Data())
    }

    /// Can never be shiny, in any game.
    func neverShiny(_ pokemonID: Int) -> Bool { always.contains(FormList.source(pokemonID)) }

    /// Shiny-locked encounters of this Pokémon in this game ("Gift, Postwick").
    func locks(_ pokemonID: Int, in game: Game) -> [String] {
        guard let all = games[game.rawValue] else { return [] }
        // A lock is for all forms (Keldeo, Giratina, the three Tatsugiri); regional forms have their own.
        let kin = Self.kin(pokemonID)
        return VersionPlaces.together([all.filter { $0.id == pokemonID || kin != nil && Self.kin($0.id) == kin }.map(\.where)])
    }

    private static func kin(_ id: Int) -> String? {
        guard let e = Pokedex.shared.entry(id) else { return nil }
        let own = ["Alolan", "Galarian", "Hisuian", "Paldean", "Bloodmoon"].first { e.form?.hasPrefix($0) ?? false }
        return "\(e.dex) \(own ?? "")"
    }

    /// Whether it's locked when met this way: gifts and set encounters, and the Ultra Beasts of Sun and Moon. Others of its kind in the wild aren't.
    func isLocked(_ pokemonID: Int, in game: Game, encounterMethod: String) -> Bool {
        if neverShiny(pokemonID) { return true }
        guard !locks(pokemonID, in: game).isEmpty else { return false }
        return ["static", "gift"].contains(encounterMethod) || [.sun, .moon].contains(game) && (793...806).contains(pokemonID)
    }

    /// The locks are gifts, starters and set encounters. Eggs, raids, outbreaks and the like are never one of them.
    static func applies(to method: HuntMethod) -> Bool {
        [.randomEncounter, .softReset, .runAway, .hyperspace].contains(method)
    }

    /// The warning for adding a shiny; without a method only for Pokémon that can never be shiny.
    func catchWarning(_ pokemonID: Int, in game: Game, method: HuntMethod?) -> String? {
        warning(pokemonID, in: game, method: method ?? .masuda)
    }

    /// The warning for starting a hunt, or nil if nothing is locked.
    func warning(_ pokemonID: Int, in game: Game, method: HuntMethod) -> String? {
        let name = Pokedex.shared.name(pokemonID)
        if neverShiny(pokemonID) { return "\(name) can never be shiny." }
        guard Self.applies(to: method) else { return nil }
        let where_ = locks(pokemonID, in: game)
        guard !where_.isEmpty else { return nil }
        return "\(name) is shiny locked in \(game.name): \(where_.joined(separator: "; "))."
    }
}

extension OddsCalculator {
    /// The best odds a game and method can reach: charm and every bonus on, longest chain.
    static func bestOdds(game: Game, method: HuntMethod) -> Odds {
        let best = bestSetup(game: game, method: method)
        return odds(game: game, method: method, settings: best.settings, chain: best.chain)
    }

    /// What those odds need, e.g. "Shiny Charm · Chain 40"; empty when nothing changes them.
    static func bestOddsNeed(game: Game, method: HuntMethod) -> String {
        let (settings, chain) = bestSetup(game: game, method: method)
        let best = odds(game: game, method: method, settings: settings, chain: chain)
        func matters(_ change: (inout HuntSettings) -> Void) -> Bool {
            var s = settings
            change(&s)
            return odds(game: game, method: method, settings: s, chain: chain) != best
        }
        let none = HuntSettings()
        var out: [String] = []
        if chain > 0, odds(game: game, method: method, settings: settings, chain: 0) != best {
            // The shortest chain that is enough.
            let enough = (1...chain).first { odds(game: game, method: method, settings: settings, chain: $0) == best } ?? chain
            out.append("\(method.chainLabel(in: game) ?? "Chain") \(enough)")
        }
        if game.hasShinyCharm, matters({ $0.shinyCharm = false }) { out.append("Shiny Charm") }
        if matters({ $0.lure = false }) { out.append("Lure") }
        if matters({ $0.sparklingPower = 0 }) { out.append("Sparkling Power 3") }
        if matters({ $0.researchLevel = none.researchLevel }) { out.append("Perfect Research") }
        if matters({ $0.diglettBonus = none.diglettBonus }) { out.append("Diglett Bonus") }
        return out.joined(separator: " · ")
    }

    private static func bestSetup(game: Game, method: HuntMethod) -> (settings: HuntSettings, chain: Int) {
        var s = HuntSettings()
        s.shinyCharm = true
        s.lure = true
        s.sparklingPower = 3
        s.researchLevel = .perfect
        s.diglettBonus = true
        var chain = 0
        if let rule = OddsTable.entry(game, method)?.rule {
            chain = max(rule.cap ?? 0, (rule.steps ?? []).compactMap(\.first).max() ?? 0)
            if rule.type == "radar" { chain = max(chain, OddsTable.shared.radarCurves.curve(rule.curve ?? "gen4").count - 1) }
        }
        return (s, chain)
    }
}

extension HuntMethod {
    /// The hunting method that fits a PokeAPI encounter method in this game, if any.
    static func from(encounterMethod m: String, game: Game) -> HuntMethod? {
        let candidates: [HuntMethod]
        switch m {
        case "sos", "sos-from-bubbling-spot": candidates = [.sosChain, .randomEncounter]
        case "horde": candidates = [.horde, .randomEncounter]
        case "island-scan": candidates = [.islandScan]
        case "old-rod", "good-rod", "super-rod", "super-rod-spots": candidates = [.chainFishing, .randomEncounter]
        case "max-raid": candidates = [.maxRaid]
        case "tera-raid": candidates = [.teraRaid]
        case "grand-underground": candidates = [.grandUnderground]
        case "hyperspace", "hyperspace-alpha": candidates = [.hyperspace]
        case "mass-outbreak": candidates = [.massOutbreak]
        case "massive-mass-outbreak": candidates = [.massiveMassOutbreak]
        case "dynamax-adventure": candidates = [.dynamaxAdventure]
        case "gift", "gift-egg": candidates = [.softReset]
        case "static", "roaming-grass", "roaming-water": candidates = [.softReset, .randomEncounter]
        default: candidates = [.randomEncounter]
        }
        return candidates.first { game.methods.contains($0) }
    }
}
