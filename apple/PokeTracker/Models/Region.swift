import Foundation

/// The regions of the games, newest first. Versions of one region belong together (user, 2026-12-23).
enum Region: String, CaseIterable, Identifiable, Hashable {
    case paldea, hisui, galar, alola, kalos, unova, sinnoh, orre, hoenn, johto, kanto
    var id: String { rawValue }
    var name: String { Terms.current?.regions[rawValue] ?? rawValue.capitalized }

    /// Its games, newest first; versions with the same places are one set.
    var sets: [[Game]] {
        switch self {
        case .paldea: [[.scarlet, .violet]]
        case .hisui: [[.legendsArceus]]
        case .galar: [[.sword, .shield]]
        case .alola: [[.ultraSun, .ultraMoon], [.sun, .moon]]
        case .kalos: [[.legendsZA], [.x, .y]]
        case .unova: [[.black2, .white2], [.black, .white]]
        case .sinnoh: [[.brilliantDiamond, .shiningPearl], [.diamond, .pearl, .platinum]]
        case .orre: [[.colosseum, .xd]]
        case .hoenn: [[.omegaRuby, .alphaSapphire], [.ruby, .sapphire, .emerald]]
        case .johto: [[.heartGold, .soulSilver], [.gold, .silver, .crystal]]
        case .kanto: [[.letsGoPikachu, .letsGoEevee], [.fireRed, .leafGreen]]
        }
    }
    var games: [Game] { sets.flatMap { $0 } }

    /// Stands for the region on a save file; Orre has none.
    var mythical: Int? {
        switch self {
        case .kanto: 151
        case .johto: 251
        case .hoenn: 385
        case .sinnoh, .hisui: 493
        case .unova: 494
        case .kalos: 719
        case .alola: 802
        case .galar: 893
        case .paldea: 1025
        case .orre: nil
        }
    }
}

/// The places of versions that belong together, each once.
struct VersionPlaces {
    typealias Version = (game: Game, file: EncounterFile)
    let versions: [Version]

    struct Place: Hashable, Identifiable {
        let name: String
        let games: [Game]
        var id: String { name }
    }
    var places: [Place] {
        Self.together(versions.map { $0.file.locations.map(\.name) }).map { name in
            Place(name: name, games: versions.filter { $0.file.locations.contains { $0.name == name } }.map(\.game))
        }
    }

    /// Lists in one, each entry once; what only a later list has goes behind the entry it follows there.
    static func together<T: Hashable>(_ lists: [[T]]) -> [T] {
        var out: [T] = [], seen: Set<T> = []
        for list in lists {
            var last: T?
            for x in list {
                if seen.insert(x).inserted {
                    let at = last.flatMap { out.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
                    out.insert(x, at: at)
                }
                last = x
            }
        }
        return out
    }

    private func here(_ place: String) -> [(version: Version, location: EncounterFile.Location)] {
        versions.compactMap { v in v.file.locations.first { $0.name == place }.map { (v, $0) } }
    }
    func areas(of place: String) -> [String] { Self.together(here(place).map { $0.location.areas.map(\.name) }) }
    func weather(of place: String) -> [String] { Self.together(here(place).compactMap(\.location.weather)) }

    /// One way to find Pokémon at a place, in all versions that have it.
    struct Table: Identifiable {
        struct Part { let game: Game, file: EncounterFile, table: EncounterFile.Table }
        let id: String
        let parts: [Part]

        var name: String { parts[0].file.methodName(parts[0].table.method) }
        /// For the button.
        var shortName: String { parts[0].file.shortMethodName(parts[0].table.method) }
        var isRandom: Bool { parts.contains { $0.file.methods[$0.table.method]?.random ?? false } }
        var choices: [EncounterChoice] {
            let all = parts.map { $0.file.choices(for: $0.table) }
            return VersionPlaces.together(all.map { $0.map(\.group) }).sorted().map { group in
                let same = all.compactMap { $0.first { $0.group == group } }
                return EncounterChoice(group: group, options: VersionPlaces.together(same.map(\.options)), initial: same[0].initial)
            }
        }
        var defaultChoice: [String: String?] { Dictionary(uniqueKeysWithValues: choices.map { ($0.group, $0.initial) }) }
        func conditionName(_ id: String) -> String? { parts.lazy.compactMap { $0.file.conditions[id]?.name }.first }

        /// Every Pokémon of the table with what it needs: those there now, and those under other conditions with their rate then.
        func all(chosen: [String: String?]) -> (now: [Row], other: [Row]) {
            var needs: [Int: [(game: Game, need: EncounterFile.Need, row: EncounterRow)]] = [:]
            for p in parts {
                for (id, hits) in Dictionary(grouping: p.table.entries, by: \.p) {
                    let need = p.file.need(of: id, in: p.table)
                    needs[id, default: []].append((p.game, need, EncounterRow(
                        pokemonID: id, rate: need.rate, minLevel: hits.map(\.min).min() ?? 0, maxLevel: hits.map(\.max).max() ?? 0)))
                }
            }
            func complete(_ row: Row) -> Row {
                var row = row
                for n in needs[row.pokemonID] ?? [] where row.games.contains(n.game) {
                    if let i = row.needs.firstIndex(where: { $0.needs == n.need.conditions }) { row.needs[i].games.append(n.game) }
                    else { row.needs.append((n.need.conditions, [n.game])) }
                    // Not when the chosen conditions are already that good.
                    guard let best = n.need.best, best.rate > (row.versions.first { $0.game == n.game }?.row.rate ?? 0) + 0.5 else { continue }
                    if let i = row.best.firstIndex(where: { $0.best == best }) { row.best[i].games.append(n.game) }
                    else { row.best.append((best, [n.game])) }
                }
                return row
            }
            let now = rows(chosen: chosen), there = Dictionary(uniqueKeysWithValues: now.map { ($0.pokemonID, Set($0.games)) })
            // By version: what is there now in one can need something in another.
            let other = needs.compactMap { id, all -> Row? in
                let rest = all.filter { !(there[id]?.contains($0.game) ?? false) }
                return rest.isEmpty ? nil : Row(pokemonID: id, versions: rest.map { .init(game: $0.game, row: $0.row) })
            }
            // The chosen habitat stands above the list already.
            func withoutHabitat(_ row: Row) -> Row {
                var out = row
                out.needs = []
                for n in row.needs {
                    let left = n.needs.filter { $0.group != EncounterFile.habitat }
                    if let i = out.needs.firstIndex(where: { $0.needs == left }) { out.needs[i].games += n.games } else { out.needs.append((left, n.games)) }
                }
                return out
            }
            return (now.map { withoutHabitat(complete($0)) }, other.sorted { ($0.topRate, -$0.pokemonID) > ($1.topRate, -$1.pokemonID) }.map(complete))
        }

        /// The versions in which this Pokémon can't be shiny when met this way.
        func locked(_ row: Row) -> [Game] {
            parts.filter { row.games.contains($0.game) && ShinyLocks.shared.isLocked(row.pokemonID, in: $0.game, encounterMethod: $0.table.method) }.map(\.game)
        }

        func rows(chosen: [String: String?]) -> [Row] {
            let each = parts.map { p in (game: p.game, rows: p.file.rows(for: p.table, chosen: chosen)) }
            let rows = VersionPlaces.together(each.map { $0.rows.map(\.pokemonID) }).map { id in
                Row(pokemonID: id, versions: each.compactMap { e in e.rows.first { $0.pokemonID == id }.map { .init(game: e.game, row: $0) } })
            }
            // Best rate first; the rest stays in the games' order.
            return rows.enumerated().sorted { ($0.element.topRate, -$0.offset) > ($1.element.topRate, -$1.offset) }.map(\.element)
        }
    }

    struct Row: Identifiable {
        struct Version { let game: Game, row: EncounterRow }
        let pokemonID: Int
        let versions: [Version]
        /// What has to hold, with the versions it's for.
        var needs: [(needs: [EncounterFile.Requirement], games: [Game])] = []
        /// A higher rate, and what it needs.
        var best: [(best: EncounterPlace.Best, games: [Game])] = []
        var id: Int { pokemonID }
        var games: [Game] { versions.map(\.game) }
        /// The best of all versions; 0 when not known.
        var topRate: Double { versions.compactMap(\.row.rate).max() ?? 0 }

        /// The levels of all versions.
        var levels: String {
            let known = versions.map(\.row).filter { $0.maxLevel > 0 }
            guard let low = known.map(\.minLevel).min(), let high = known.map(\.maxLevel).max() else { return "" }
            return EncounterRow(pokemonID: pokemonID, rate: nil, minLevel: low, maxLevel: high).levels
        }
        /// Rates as they are shown, with the versions that share them.
        var rates: [(text: String, value: Double, games: [Game])] {
            var out: [(text: String, value: Double, games: [Game])] = []
            for v in versions {
                guard let rate = v.row.rate else { continue }
                let text = PokemonPageView.rateText(rate)
                if let i = out.firstIndex(where: { $0.text == text }) { out[i].games.append(v.game) } else { out.append((text, rate, [v.game])) }
            }
            return out
        }
    }

    func tables(at place: String, area: String) -> [Table] {
        var parts: [String: [Table.Part]] = [:]
        let ids = here(place).map { v, loc in
            var count: [String: Int] = [:]
            return (loc.areas.first { $0.name == area }?.tables ?? []).map { t in
                count[t.method, default: 0] += 1
                let id = "\(t.method)-\(count[t.method]!)"
                parts[id, default: []].append(.init(game: v.game, file: v.file, table: t))
                return id
            }
        }
        return Self.together(ids).map { Table(id: $0, parts: parts[$0]!) }
    }
}
