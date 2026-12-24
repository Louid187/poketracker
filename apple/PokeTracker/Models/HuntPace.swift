import Foundation

/// How fast a hunt goes, for "time left at your pace" (0.6.2).
struct HuntPace: Equatable {
    /// A pace needs at least this much time on the timer.
    static let minimumSeconds = 300.0

    let perHour: Double

    init?(encounters: Int, seconds: Double) {
        guard encounters > 0, seconds >= Self.minimumSeconds else { return nil }
        perHour = Double(encounters) / seconds * 3600
    }

    /// The pace from the hunt's day log; without enough of a log, from the hunt's totals.
    static func of(_ hunt: Hunt, days: [HuntDay], now: Date = Date()) -> HuntPace? {
        let mine = days.filter { $0.huntID == hunt.id }
        // The running timer is only logged when it stops.
        let running = hunt.timerStartedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
        return HuntPace(encounters: mine.reduce(0) { $0 + $1.encounters }, seconds: mine.reduce(running) { $0 + $1.seconds })
            ?? HuntPace(encounters: hunt.encounters, seconds: hunt.elapsed(at: now))
    }

    /// Hunting time until the chance is reached, or nil when it already is.
    func secondsLeft(to chance: Double, history: OddsHistory) -> Double? {
        let left = history.encounters(forChance: chance) - history.total
        return left > 0 ? Double(left) / perHour * 3600 : nil
    }
}

/// One shiny of a hunt on its phase timeline.
struct PhaseStep: Identifiable {
    let record: CaughtRecord
    /// Encounters of the whole hunt when it was found.
    let total: Int
    var id: UUID { record.id }

    /// Encounters per shiny up to the last one; nil without counted ones.
    static func perShiny(_ steps: [PhaseStep]) -> Int? {
        guard let last = steps.last, last.total > 0 else { return nil }
        return Int((Double(last.total) / Double(steps.count)).rounded())
    }

    static func steps(huntID: UUID, records: [CaughtRecord]) -> [PhaseStep] {
        var sum = 0
        return records.filter { $0.huntID == huntID && $0.isShiny }
            .sorted { ($0.totalHuntEncounters, $0.date) < ($1.totalHuntEncounters, $1.date) }
            .map { r in
                sum = max(sum + r.encounters, r.totalHuntEncounters)
                return PhaseStep(record: r, total: sum)
            }
    }
}

/// Encounters and shinies per day of one year, for the hunting calendar.
struct HuntingYear {
    let year: Int
    /// Day key ("2026-12-21") → encounters.
    let encounters: [String: Int]
    let shinies: [String: Int]
    private let sorted: [Int]

    init(year: Int, days: [HuntDay], records: [CaughtRecord], calendar: Calendar = .current) {
        self.year = year
        let prefix = String(format: "%04d-", year)
        encounters = days.reduce(into: [:]) { if $1.day.hasPrefix(prefix) && $1.encounters > 0 { $0[$1.day, default: 0] += $1.encounters } }
        shinies = records.reduce(into: [:]) { sum, r in
            guard r.isShiny, !r.dateUnknown else { return }
            let key = HuntDay.key(r.date, calendar: calendar)
            if key.hasPrefix(prefix) { sum[key, default: 0] += 1 }
        }
        sorted = encounters.values.sorted()
    }

    /// 0 = nothing, 1…4 = from the quietest to the busiest quarter of the days hunted.
    func level(_ key: String) -> Int {
        guard let n = encounters[key], !sorted.isEmpty else { return 0 }
        let rank = sorted.lastIndex(of: n)! + 1
        return max(1, Int((Double(rank) / Double(sorted.count) * 4).rounded(.up)))
    }

    /// What happened in one month.
    func total(month: Int) -> (encounters: Int, days: Int, shinies: Int) {
        let prefix = String(format: "%04d-%02d-", year, month)
        let hunted = encounters.filter { $0.key.hasPrefix(prefix) }
        return (hunted.values.reduce(0, +), hunted.count, shinies.filter { $0.key.hasPrefix(prefix) }.values.reduce(0, +))
    }

    /// The days with the most encounters, the busiest first.
    func busiest(_ count: Int) -> [String] {
        encounters.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.prefix(count).map(\.key)
    }

    /// The years with something to show, up to the current one.
    static func range(days: [HuntDay], records: [CaughtRecord], now: Date = Date(),
                      calendar: Calendar = .current) -> ClosedRange<Int> {
        let this = calendar.component(.year, from: now)
        let logged = days.compactMap { Int($0.day.prefix(4)) }
        let found = records.filter { $0.isShiny && !$0.dateUnknown }.map { calendar.component(.year, from: $0.date) }
        return min((logged + found).min() ?? this, this)...this
    }

    /// The days of a month with leading nils up to the first weekday.
    static func cells(year: Int, month: Int, calendar: Calendar = .current) -> [Date?] {
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let count = calendar.range(of: .day, in: .month, for: first)?.count else { return [] }
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: lead)
            + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: first) }
    }
}
