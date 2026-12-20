import Foundation
import SwiftData

/// One-time data fixes when updating.
enum DataMigration {
    static let doneKey = "migration.0.2.0"

    /// Runs once (0.2.0): marks old hand-added shinies without a method as chance finds, and splits
    /// hunt shinies' time into time since the previous shiny.
    static func runIfNeeded(_ context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: doneKey) else { return }
        let hunts = (try? context.fetch(FetchDescriptor<Hunt>())) ?? []
        let records = (try? context.fetch(FetchDescriptor<CaughtRecord>())) ?? []
        for r in records where r.isShiny && r.huntID == nil && r.method == nil { r.foundByChance = true }
        splitShinyTimes(hunts: hunts, records: records)
        try? context.save()
        defaults.set(true, forKey: doneKey)
    }

    /// Up to 0.1.6 every shiny of a hunt stored the hunt's whole timer at that moment. Turn that into
    /// the time since the previous shiny of the same hunt, and remember the last value on the hunt.
    static func splitShinyTimes(hunts: [Hunt], records: [CaughtRecord]) {
        let byHunt = Dictionary(grouping: records.filter { $0.huntID != nil }, by: { $0.huntID! })
        for hunt in hunts {
            let shinies = (byHunt[hunt.id] ?? []).sorted { $0.date < $1.date }
            var previous = 0.0
            for r in shinies {
                let total = r.elapsedSeconds
                r.elapsedSeconds = max(total - previous, 0)
                previous = max(previous, total)
            }
            hunt.lastShinyElapsed = previous
        }
    }
}
