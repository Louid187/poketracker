import CryptoKit
import Foundation

struct SyncPreference: Codable {
    let id: UUID
    let key: String
    let value: String

    init(_ key: String, _ value: String) {
        self.key = key
        self.value = value
        id = UUID(uuid: SHA256.hash(data: Data(key.utf8)).withUnsafeBytes { $0.loadUnaligned(as: uuid_t.self) })
    }

    func validate() throws {
        guard id == Self(key, value).id else { throw SyncError.invalidItem }
        if key == "lastGame", Game(rawValue: value) != nil { return }
        let parts = key.components(separatedBy: "/")
        guard parts.count == 2, SyncPreferences.setKeys.contains(parts[0]),
              Game(rawValue: parts[1]) != nil, ["0", "1"].contains(value) else { throw SyncError.invalidItem }
    }
}

/// Stage defaults alongside a SwiftData transaction. Write only after the batch saves.
struct SyncPreferences {
    static let setKeys = ["charmGames", RandomShinyGames.storageKey]
    static func read(_ defaults: UserDefaults?) -> [String: String] {
        var result: [String: String] = [:]
        for key in setKeys + ["lastGame", FilterStore.savedKey] {
            result[key] = defaults?.string(forKey: key)
        }
        return result
    }

    var raw: [String: String]
    var filters: [SavedFilter]

    init(_ defaults: UserDefaults?) throws {
        raw = Self.read(defaults)
        let saved = raw[FilterStore.savedKey] ?? ""
        filters = saved.isEmpty ? [] : try JSONDecoder().decode([SavedFilter].self, from: Data(saved.utf8))
    }

    func preferences(known: Set<UUID>) -> [SyncPreference] {
        var result: [SyncPreference] = []
        if let game = raw["lastGame"], Game(rawValue: game) != nil {
            result.append(SyncPreference("lastGame", game))
        }
        for key in Self.setKeys {
            let enabled = Set((raw[key] ?? "").components(separatedBy: ","))
            for game in Game.allCases {
                let on = enabled.contains(game.rawValue)
                let pref = SyncPreference(key + "/" + game.rawValue, on ? "1" : "0")
                if on || known.contains(pref.id) { result.append(pref) }
            }
        }
        return result
    }

    mutating func apply(_ pref: SyncPreference) {
        if pref.key == "lastGame" { raw[pref.key] = pref.value; return }
        let parts = pref.key.components(separatedBy: "/")
        var games = Set((raw[parts[0]] ?? "").split(separator: ",").map(String.init))
        if pref.value == "1" { games.insert(parts[1]) } else { games.remove(parts[1]) }
        raw[parts[0]] = games.sorted().joined(separator: ",")
    }

    mutating func filter(_ id: UUID, _ value: SavedFilter?) {
        filters.removeAll { $0.id == id }
        if let value { filters.append(value) }
        raw[FilterStore.savedKey] = FilterStore.encode(filters)
    }
}
