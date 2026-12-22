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

    func methodName(_ id: String) -> String { methods[id]?.name ?? id }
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
        let choiceGroups = Set(choices(for: table).map(\.group))
        let applying = table.entries.filter { e in
            (e.c ?? []).allSatisfy { c in
                guard let group = conditions[c]?.group, choiceGroups.contains(group) else { return true }
                return chosen[group] == .some(c)
            }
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
                    let row = rows(for: table, chosen: defaultChoice(for: table)).first { $0.pokemonID == pokemonID }
                    let conds = Set(hits.flatMap { $0.c ?? [] }).compactMap { conditions[$0]?.name }.sorted()
                    out.append(EncounterPlace(location: loc.name, area: area.name, method: methodName(table.method),
                                              rate: row?.rate, minLevel: hits.map(\.min).min() ?? 0,
                                              maxLevel: hits.map(\.max).max() ?? 0,
                                              conditions: row == nil ? conds : []))
                }
            }
        }
        return out
    }
}

extension EncounterFile {
    /// Whether the data shows the Pokémon where this hunting method works; nil = the data can't tell
    /// (breeding, Masuda, Ultra Wormholes…).
    func supports(_ method: HuntMethod, pokemonID: Int) -> Bool? {
        let test: (String, Entry) -> Bool
        switch method {
        case .randomEncounter, .numberBattled, .catchCombo, .dexNav:
            test = { m, _ in
                (methods[m]?.random ?? false) && m != "tera-raid" && m != "grand-underground" && !m.hasPrefix("hyperspace")
                    || m == "wild-tera"
            }
        case .pokeRadar: test = { m, _ in m == "walk" }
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
    /// Conditions needed when it doesn't appear by default (e.g. "During a swarm").
    let conditions: [String]
    var id: String { "\(location)|\(area)|\(method)" }
    var title: String { area.isEmpty ? location : "\(location) · \(area)" }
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
    /// Outdated files already tried again since the app started.
    @ObservationIgnored private var refreshed: Set<Game> = []

    /// The newest revision of files that changed since they first came out (REVISIONS in the build tool).
    static let revisions: [Game: Int] = [.scarlet: 2, .violet: 2]

    /// A downloaded file from before its last change.
    func isOutdated(_ game: Game) -> Bool {
        guard let needed = Self.revisions[game], let f = file(game) else { return false }
        return (f.revision ?? 1) < needed
    }

    /// Downloads newer versions of the files already on the device.
    func refreshOutdated() async {
        for g in Self.revisions.keys where isDownloaded(g) && isOutdated(g) { await load(g) }
    }

    private let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Encounters", isDirectory: true)
    }()

    static func hasData(_ game: Game) -> Bool { games.contains(game) }

    private func path(_ game: Game) -> URL { folder.appendingPathComponent("\(game.rawValue).json") }

    func isDownloaded(_ game: Game) -> Bool { FileManager.default.fileExists(atPath: path(game).path) }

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
        let old = file(game)
        guard Self.hasData(game), old == nil || isOutdated(game), !loading.contains(game) else { return }
        if old != nil, !refreshed.insert(game).inserted { return }
        loading.insert(game)
        failed.remove(game)
        defer { loading.remove(game) }
        do {
            let url = Self.baseURL.appendingPathComponent("\(game.rawValue).json")
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let f = try JSONDecoder().decode(EncounterFile.self, from: data)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: path(game), options: .atomic)
            files[game] = f
        } catch {
            if old == nil { failed.insert(game) }
        }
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
        let url = Bundle.main.url(forResource: "shiny-locks", withExtension: "json")
        self.init(data: url.flatMap { try? Data(contentsOf: $0) } ?? Data())
    }

    /// Can never be shiny, in any game.
    func neverShiny(_ pokemonID: Int) -> Bool { always.contains(pokemonID) }

    /// Shiny-locked encounters of this Pokémon in this game ("Gift, Postwick").
    func locks(_ pokemonID: Int, in game: Game) -> [String] {
        (games[game.rawValue] ?? []).filter { $0.id == pokemonID }.map(\.where)
    }

    /// The locks are gifts, starters and set encounters. Eggs, raids, outbreaks and the like are never one of them.
    static func applies(to method: HuntMethod) -> Bool {
        [.randomEncounter, .softReset, .runAway, .hyperspace].contains(method)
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
