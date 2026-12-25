import Foundation

extension Odds {
    /// Reads a stored label such as "1/4096", "≈1/1366" or "1/2.5".
    init?(label: String) {
        let approx = label.hasPrefix("≈")
        let text = label.replacingOccurrences(of: "≈", with: "")
        guard text.hasPrefix("1/"), let n = Double(text.dropFirst(2)), n >= 1 else { return nil }
        self.init(probability: 1 / n, isApproximate: approx)
    }
}

/// How lucky a find was: the share of hunters at the same odds who would still be hunting
/// after this many encounters (0.5 = average, higher = luckier).
enum Luck {
    static func value(encounters: Int, odds: Odds) -> Double? {
        guard encounters > 0, odds.probability > 0, odds.probability < 1 else { return nil }
        return 1 - odds.chance(after: encounters)
    }

    /// A hunted shiny's luck, from its own encounters and odds. Chance finds and uncounted hunts have none.
    static func value(_ r: CaughtRecord) -> Double? {
        guard r.isShiny, !r.isChance, let odds = Odds(label: r.oddsLabel) else { return nil }
        if r.encounters > 0, let list = r.countedOdds { return 1 - OddsHistory(stretches: list, odds: odds).chanceNow }
        return value(encounters: r.encounters, odds: odds)
    }

    /// The shinies that have a luck, luckiest first.
    static func ranking(_ records: [CaughtRecord]) -> [(record: CaughtRecord, luck: Double)] {
        records.compactMap { r in value(r).map { (r, $0) } }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.date > $1.0.date }
    }

    /// A reset in Legends: Arceus shows several Pokémon, nobody knows how many it was: the real chance was at least this high.
    static func isAtLeast(_ r: CaughtRecord) -> Bool {
        r.game == .legendsArceus && ["massOutbreak", "massiveMassOutbreak"].contains(r.methodRaw ?? "")
    }

    /// How rare a find this lucky is, or a hunt this unlucky: "1 in 2,048".
    static func oneIn(_ r: CaughtRecord) -> String? {
        guard let v = value(r) else { return nil }
        let rare = v >= 0.5 ? 1 - v : v
        guard rare > 0 else { return nil }
        return (isAtLeast(r) && v >= 0.5 ? "≤ " : "") + "1 in \(Format.number(Int((1 / rare).rounded())))"
    }

    /// The chance to have it by then: "0.05 %", for a reset with several Pokémon "≥ 1.3 %".
    static func chance(_ r: CaughtRecord) -> String? {
        guard let v = value(r) else { return nil }
        let c = 1 - v
        let text = c < 0.01 && c > 0 ? (c * 100).formatted(.number.precision(.significantDigits(1...2)).locale(Locale(identifier: "en_US"))) + " %" : Format.percent(c)
        return (isAtLeast(r) ? "≥ " : "") + text
    }

    /// Average luck over the shinies that have one.
    static func average(_ records: [CaughtRecord]) -> Double? {
        let values = records.compactMap(value)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// "Luckier than 72 %" or "Unluckier than 64 %".
    static func label(_ v: Double) -> String {
        v >= 0.5 ? "Luckier than \(Format.percent(v))" : "Unluckier than \(Format.percent(1 - v))"
    }
}

/// A year's shiny recap.
struct YearRecap {
    let year: Int
    let shinies: [CaughtRecord]
    let phases: Int
    let encounters: Int
    let seconds: Double
    let uniquePokemon: Int
    let topMethod: (String, Int)?
    let topGame: (Game, Int)?
    let bestMonth: (Int, Int)?
    let luckiest: CaughtRecord?
    let longest: CaughtRecord?
    let luck: Double?

    /// Shinies in each of the twelve months.
    func perMonth(calendar: Calendar = .current) -> [Int] {
        shinies.reduce(into: Array(repeating: 0, count: 12)) { $0[calendar.component(.month, from: $1.date) - 1] += 1 }
    }

    /// Years that have dated shinies, newest first.
    static func years(_ records: [CaughtRecord], calendar: Calendar = .current) -> [Int] {
        Set(records.filter { $0.isShiny && !$0.dateUnknown }.map { calendar.component(.year, from: $0.date) })
            .sorted(by: >)
    }

    init(year: Int, records: [CaughtRecord], calendar: Calendar = .current) {
        self.year = year
        let list = records.filter { $0.isShiny && !$0.dateUnknown && calendar.component(.year, from: $0.date) == year }
            .sorted { $0.date < $1.date }
        shinies = list
        phases = list.filter(\.isPhase).count
        let counted = list.filter { !$0.isChance && $0.encounters > 0 }
        encounters = counted.reduce(0) { $0 + $1.encounters }
        seconds = list.compactMap(\.knownDuration).reduce(0, +)
        uniquePokemon = Set(list.map(\.currentPokemonID)).count
        func top<K: Hashable>(_ keys: [K]) -> (K, Int)? {
            Dictionary(grouping: keys, by: { $0 }).map { ($0.key, $0.value.count) }.max { $0.1 < $1.1 }
        }
        topMethod = top(list.filter { !$0.isChance }.compactMap(\.methodName))
        topGame = top(list.map(\.game))
        bestMonth = top(list.map { calendar.component(.month, from: $0.date) })
        luckiest = counted.filter { Luck.value($0) != nil }.max { Luck.value($0)! < Luck.value($1)! }
        longest = counted.max { $0.encounters < $1.encounters }
        luck = Luck.average(list)
    }
}
