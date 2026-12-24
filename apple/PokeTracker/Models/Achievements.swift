import Foundation

/// An achievement with several tiers, worked out from the collection and hunts (0.6.1). Nothing is
/// stored except which tiers this device has already celebrated.
struct Achievement: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let goals: [Int]
    let value: Int
    /// "25 Shinies"
    let label: (String) -> String

    var tier: Int { goals.filter { value >= $0 }.count }
    var next: Int? { goals.first { value < $0 } }
    var isComplete: Bool { next == nil }
    /// Towards the next tier, from zero.
    var progress: Double { next.map { min(Double(value) / Double($0), 1) } ?? 1 }
    var status: String {
        guard let next else { return label(Format.number(value)) }
        return label("\(Format.number(value)) / \(Format.number(next))")
    }
    /// The goal of a reached tier (1-based).
    func reachedLabel(_ tier: Int) -> String { label(Format.number(goals[max(0, min(tier, goals.count) - 1)])) }
}

enum Achievements {
    /// How many shinies its encounters were good for on average, at the odds they were counted at.
    private static func expectedShinies(_ r: CaughtRecord) -> Double? {
        if let list = r.countedOdds { return list.reduce(0.0) { sum, s in sum + Double(s.encounters) * s.odds } }
        guard let odds = Odds(label: r.oddsLabel) else { return nil }
        return Double(r.encounters) * odds.probability
    }

    static func all(records: [CaughtRecord], hunts: [Hunt], profiles: [GameProfile], wishes: [Wish],
                    cards: [BingoCard], pokedex: Pokedex = .shared, calendar: Calendar = .current) -> [Achievement] {
        let shinies = records.filter(\.isShiny)
        let hunted = shinies.filter { !$0.isChance }
        let stats = ShinyStats(records: shinies, hunts: hunts)
        let species = Set(shinies.compactMap { pokedex.entry($0.currentPokemonID)?.dex })
        let normal = Set(records.filter { !$0.isShiny }.compactMap { pokedex.entry($0.currentPokemonID)?.dex })
        let luck = hunted.compactMap(Luck.value).max() ?? 0
        let overOdds = hunted.compactMap(expectedShinies).max() ?? 0
        let perDay = Dictionary(grouping: shinies.filter { !$0.dateUnknown }) { calendar.startOfDay(for: $0.date) }
            .values.map(\.count).max() ?? 0
        let lines = cards.reduce(0) { $0 + $1.progress.completedLines($1.filled(shinies)) }
        let granted = wishes.filter { $0.fulfilment(in: shinies) != nil }.count
        let byProfile = Dictionary(grouping: records.filter { $0.profileID != nil }, by: { $0.profileID! })
        let dexes = profiles.filter { p in
            guard let dex = RegionalDexes.shared.dex(for: p.game) else { return false }
            let progress = ProfileProgress(dex: dex, records: byProfile[p.id] ?? [], manual: p.registered)
            return progress.total > 0 && progress.done == progress.total
        }.count
        let families = families(pokedex).filter { $0.isSubset(of: species) }.count
        let generations = Set(shinies.compactMap { pokedex.entry($0.pokemonID)?.generation }).count
        let methods = Set(hunted.compactMap(\.methodRaw)).count

        return [
            Achievement(id: "shinies", title: "Shiny Hunter", symbol: "sparkles", goals: [1, 10, 25, 50, 100, 250, 500],
                        value: shinies.count) { unit($0, "Shiny", "Shinies") },
            Achievement(id: "encounters", title: "One More Encounter", symbol: "plus.circle.fill",
                        goals: [1_000, 10_000, 50_000, 100_000, 250_000, 1_000_000], value: stats.totalEncounters) { unit($0, "Encounter", "Encounters") },
            Achievement(id: "hours", title: "Time Well Spent", symbol: "hourglass", goals: [10, 50, 100, 250, 500, 1_000],
                        value: Int(stats.totalSeconds / 3600)) { unit($0, "Hour", "Hours") },
            Achievement(id: "species", title: "Shiny Dex", symbol: "square.grid.3x3.fill", goals: [10, 50, 100, 250, 500, 1_000],
                        value: species.count) { "\($0) Species" },
            Achievement(id: "families", title: "Family Portrait", symbol: "person.3.fill", goals: [1, 5, 10, 25, 50],
                        value: families) { unit($0, "Shiny Evolution Line", "Shiny Evolution Lines") },
            Achievement(id: "luck", title: "Lucky Find", symbol: "die.face.6.fill", goals: [90, 95, 99],
                        value: Int(luck * 100)) { "Luckier than \($0) %" },
            Achievement(id: "overodds", title: "Never Give Up", symbol: "flame.fill", goals: [2, 3, 5],
                        value: Int(overOdds)) { "\($0)× Odds" },
            Achievement(id: "phases", title: "Just a Phase", symbol: "moon.stars.fill", goals: [1, 10, 25, 50],
                        value: stats.phases) { unit($0, "Phase", "Phases") },
            Achievement(id: "day", title: "Hot Streak", symbol: "bolt.fill", goals: [2, 3, 5],
                        value: perDay) { "\($0) Shinies in a Day" },
            Achievement(id: "games", title: "World Tour", symbol: "globe.europe.africa.fill", goals: [3, 5, 10, 20, 30],
                        value: Set(shinies.map(\.gameRaw)).count) { unit($0, "Game", "Games") },
            Achievement(id: "methods", title: "All-Rounder", symbol: "scope", goals: [3, 5, 8, 12],
                        value: methods) { unit($0, "Method", "Methods") },
            Achievement(id: "generations", title: "Through the Ages", symbol: "clock.arrow.circlepath", goals: [3, 6, 9],
                        value: generations) { unit($0, "Generation", "Generations") },
            Achievement(id: "bingo", title: "Bingo!", symbol: "checkerboard.rectangle", goals: [1, 5, 12, 25],
                        value: lines) { unit($0, "Line", "Lines") },
            Achievement(id: "wishes", title: "Wish Come True", symbol: "star.fill", goals: [1, 5, 10, 25],
                        value: granted) { unit($0, "Wish", "Wishes") },
            Achievement(id: "livingdex", title: "Living Dex", symbol: "books.vertical.fill", goals: [100, 250, 500, 750, 1_000],
                        value: normal.count) { "\($0) Species" },
            Achievement(id: "regional", title: "Regional Champion", symbol: "trophy.fill", goals: [1, 3, 5, 10],
                        value: dexes) { unit($0, "Regional Dex", "Regional Dexes") },
        ]
    }

    /// "1 Shiny", "0 / 1 Shiny", "3 / 10 Shinies".
    static func unit(_ n: String, _ one: String, _ many: String) -> String {
        "\(n) \(n == "1" || n.hasSuffix("/ 1") ? one : many)"
    }

    /// Evolution lines with at least two species, as sets of dex numbers.
    static func families(_ pokedex: Pokedex) -> [Set<Int>] {
        var groups: [Int: Set<Int>] = [:]
        for species in Set(pokedex.entries.map(\.dex)) {
            var root = species, seen: Set<Int> = [species]
            while let p = pokedex.parent(of: root), seen.insert(p).inserted { root = p }
            groups[root, default: []].insert(species)
        }
        return groups.values.filter { $0.count > 1 }
    }

    /// The unfinished ones, the closest to its next tier first.
    static func nextUp(_ list: [Achievement]) -> [Achievement] {
        list.enumerated().filter { !$0.element.isComplete }
            .sorted { ($1.element.progress, $0.offset) < ($0.element.progress, $1.offset) }.map(\.element)
    }

    // MARK: Celebrated tiers

    static let storageKey = "achievementTiers"
    static let checkNotification = Notification.Name("achievementsCheck")

    /// Achievements with a tier not celebrated yet; remembers them. The first time (and for achievements
    /// new in an update) nothing is reported: what was already reached just counts.
    static func newlyReached(_ list: [Achievement], defaults: UserDefaults = .standard) -> [Achievement] {
        var stored = defaults.dictionary(forKey: storageKey) as? [String: Int] ?? [:]
        var result: [Achievement] = []
        for a in list {
            if let old = stored[a.id], a.tier > old { result.append(a) }
            stored[a.id] = max(stored[a.id] ?? 0, a.tier)
        }
        defaults.set(stored, forKey: storageKey)
        return result
    }
}
