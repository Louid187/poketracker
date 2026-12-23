import Foundation

/// Which hunt the iPhone's widgets show (0.8.8).
enum WidgetChoice {
    /// The id of the hunt chosen for the Home Screen; each device has its own.
    static let key = "widgetHunt"

    /// The hunt going on now; with several, the one with the most encounters.
    static func current(_ hunts: [Hunt]) -> Hunt? {
        hunts.filter { $0.isActive && !$0.isOnHold }.max { ($0.encounters, $0.startedAt) < ($1.encounters, $1.startedAt) }
    }

    /// The chosen hunt, also once it's completed; without one, or when it's gone, the current one.
    static func home(_ hunts: [Hunt], chosen: String?) -> Hunt? {
        hunts.first { $0.id.uuidString == chosen } ?? current(hunts)
    }
}
