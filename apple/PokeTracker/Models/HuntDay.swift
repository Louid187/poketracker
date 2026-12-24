import Foundation
import SwiftData

/// What was hunted on one day in one hunt, on this device (0.6.1). Not synced; in the backup as `huntDays`.
@Model
final class HuntDay {
    var id: UUID = UUID()
    /// "2026-12-21" in the device's calendar.
    var day: String = ""
    var huntID: UUID = UUID()
    var pokemonID: Int = 0
    var encounters: Int = 0
    var seconds: Double = 0

    init(day: String, huntID: UUID, pokemonID: Int) {
        self.id = UUID()
        self.day = day
        self.huntID = huntID
        self.pokemonID = pokemonID
    }

    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The day of a key.
    static func date(_ key: String, calendar: Calendar = .current) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) : nil
    }

    /// Adds encounters or time to the hunt's row for that day. Undone encounters never go below zero.
    static func log(_ hunt: Hunt, encounters: Int = 0, seconds: Double = 0, on date: Date = Date()) {
        guard encounters != 0 || seconds > 0, let context = hunt.modelContext,
              context.container.schema.entitiesByName["HuntDay"] != nil else { return }
        let day = key(date), huntID = hunt.id
        let found = try? context.fetch(FetchDescriptor<HuntDay>(predicate: #Predicate { $0.day == day && $0.huntID == huntID })).first
        if found == nil && encounters <= 0 && seconds <= 0 { return }
        let row = found ?? HuntDay(day: day, huntID: huntID, pokemonID: hunt.pokemonID)
        if found == nil { context.insert(row) }
        row.encounters = max(0, row.encounters + encounters)
        row.seconds += max(seconds, 0)
        row.pokemonID = hunt.pokemonID
    }

    /// Logs a timer run, split at midnight.
    static func logTime(_ hunt: Hunt, from start: Date, to end: Date) {
        for part in split(from: start, to: end) { log(hunt, seconds: part.seconds, on: part.day) }
    }

    static func split(from start: Date, to end: Date, calendar: Calendar = .current) -> [(day: Date, seconds: Double)] {
        var parts: [(day: Date, seconds: Double)] = []
        var t = start
        while t < end {
            let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: t)) ?? end
            let stop = min(next, end)
            parts.append((t, stop.timeIntervalSince(t)))
            t = stop
        }
        return parts
    }
}

/// Everything done on one day: hunting, shinies and other catches.
struct DaySummary {
    struct Row: Identifiable {
        let id: UUID
        let pokemonID: Int
        let title: String
        var encounters: Int
        var seconds: Double
    }

    let rows: [Row]
    let shinies: [CaughtRecord]
    let caught: [CaughtRecord]

    var encounters: Int { rows.reduce(0) { $0 + $1.encounters } }
    var seconds: Double { rows.reduce(0) { $0 + $1.seconds } }
    var isEmpty: Bool { rows.isEmpty && shinies.isEmpty && caught.isEmpty }

    /// `now`: running timers count up to here.
    init(day: Date, days: [HuntDay], hunts: [Hunt], records: [CaughtRecord], now: Date = Date(),
         calendar: Calendar = .current) {
        let key = HuntDay.key(day, calendar: calendar)
        let byID = Dictionary(hunts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var list: [UUID: Row] = [:]
        for d in days where d.day == key && (d.encounters > 0 || d.seconds > 0) {
            let hunt = byID[d.huntID]
            var row = list[d.huntID] ?? Row(id: d.huntID, pokemonID: hunt?.pokemonID ?? d.pokemonID,
                                            title: hunt?.title ?? Pokedex.shared.name(d.pokemonID),
                                            encounters: 0, seconds: 0)
            row.encounters += d.encounters
            row.seconds += d.seconds
            list[d.huntID] = row
        }
        for h in hunts {
            guard let start = h.timerStartedAt else { continue }
            for part in HuntDay.split(from: start, to: now, calendar: calendar)
            where HuntDay.key(part.day, calendar: calendar) == key {
                var row = list[h.id] ?? Row(id: h.id, pokemonID: h.pokemonID, title: h.title, encounters: 0, seconds: 0)
                row.seconds += part.seconds
                list[h.id] = row
            }
        }
        rows = list.values.sorted { ($0.encounters, $0.seconds, $1.title) > ($1.encounters, $1.seconds, $0.title) }
        let onDay = records.filter { !$0.dateUnknown && calendar.isDate($0.date, inSameDayAs: day) }
            .sorted { $0.date < $1.date }
        shinies = onDay.filter(\.isShiny)
        caught = onDay.filter { !$0.isShiny }
    }
}
