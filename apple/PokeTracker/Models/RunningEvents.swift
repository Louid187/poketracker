import Foundation
import UserNotifications

/// Events and gift codes with an end date (shared/data/running.json, 0.8.9). Updated by hand; the app downloads newer lists.
struct RunningEvents {
    static let shared = RunningEvents()

    struct Item: Decodable, Identifiable, Hashable {
        let id: String
        let title: String
        let games: [String]
        /// nil: a gift of items.
        let pokemon: Int?
        let shiny: Bool?
        /// Its entry in the event list.
        let event: String?
        /// "Mystery Gift, Get with Code"
        let how: String
        let code: String?
        let start: Date
        let end: Date

        var gameList: [Game] { games.compactMap { Game(rawValue: $0) } }
        var isShiny: Bool { shiny ?? false }
        func isRunning(_ now: Date) -> Bool { start <= now && now <= end }
        /// The day it was announced for, which is a UTC day.
        var endDay: String {
            var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
            style.timeZone = .gmt
            return end.formatted(style)
        }
    }

    private struct File: Decodable { let items: [Item] }

    /// The next one to end first.
    let all: [Item]

    init(data: Data? = DataFiles.url("running").flatMap { try? Data(contentsOf: $0) }) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        all = (data.flatMap { try? decoder.decode(File.self, from: $0) }?.items ?? []).sorted { ($0.end, $0.id) < ($1.end, $1.id) }
    }

    func running(_ now: Date = Date()) -> [Item] { all.filter { $0.isRunning(now) } }

    /// Running ones for the games you play that you haven't got or dismissed.
    func open(games: Set<Game>, got: Set<String>, dismissed: Set<String>, now: Date = Date()) -> [Item] {
        running(now).filter { !dismissed.contains($0.id) && !got.contains($0.id) && $0.gameList.contains(where: games.contains) }
    }

    /// Running ones you have a catch from. Without an entry in the event list, any catch of it in that game counts: there's one per save file.
    func got(_ records: [CaughtRecord], now: Date = Date()) -> Set<String> {
        Set(running(now).filter { item in
            guard let pokemon = item.pokemon else { return false }
            return records.contains { r in
                item.event.map { r.event == $0 } ?? (r.pokemonID == pokemon && item.gameList.contains(r.game))
            }
        }.map(\.id))
    }

    // MARK: Dismissed, kept per device

    static let dismissedKey = "dismissedEvents"
    static func ids(_ raw: String) -> Set<String> { Set(raw.split(separator: ",").map(String.init)) }
    static func adding(_ ids: [String], to raw: String) -> String { Self.ids(raw).union(ids).sorted().joined(separator: ",") }
}

/// An optional notification two days before an event ends.
enum EventReminder {
    static let key = "eventReminders"
    private static let prefix = "event."

    /// 18:00 two days before the last day.
    static func date(_ item: RunningEvents.Item, calendar: Calendar = .current) -> Date? {
        calendar.date(byAdding: .day, value: -2, to: item.end).flatMap { calendar.date(bySettingHour: 18, minute: 0, second: 0, of: $0) }
    }

    static func allow() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Plans the reminders anew: one for each event that is still open.
    static func update(_ items: [RunningEvents.Item], on: Bool, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard on else { return }
        for item in items {
            guard let date = date(item), date > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "\(item.title) ends on \(item.endDay)"
            content.body = item.gameList.map(\.name).joined(separator: " · ")
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            try? await center.add(UNNotificationRequest(identifier: prefix + item.id, content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }
}
