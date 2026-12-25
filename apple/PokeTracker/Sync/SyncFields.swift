import Foundation

extension SyncItem {
    typealias Object = [String: Any]

    private static func object(_ data: Data?) throws -> Object {
        guard let data else { return [:] }
        guard let result = try JSONSerialization.jsonObject(with: data) as? Object else {
            throw SyncError.invalidItem
        }
        return result
    }

    private static func equal(_ a: Object, _ b: Object, _ key: String) -> Bool {
        let keys = key == "elapsedSeconds" ? [key, "timerStartedAtMS"] : [key]
        return keys.allSatisfy { ((a[$0] ?? NSNull()) as AnyObject).isEqual(b[$0] ?? NSNull()) }
    }

    private static func slotCounts(_ object: Object) -> [Int: Int] {
        var result: [Int: Int] = [:]
        for slot in object["slots"] as? [Object] ?? [] {
            if let id = slot["pokemonID"] as? Int { result[id] = slot["count"] as? Int ?? 0 }
        }
        return result
    }

    mutating func stamp(previous: Data?, all: Bool = false) throws {
        let a = try Self.object(previous), b = try Self.object(payload)
        let keys = Set(a.keys).union(b.keys).union(fields.keys).subtracting(["timerStartedAtMS"])
        for key in keys where all || !Self.equal(a, b, key) {
            fields[key] = version
            if key == "encounters" || key == "chain" {
                if (b[key] as? Int ?? 0) < (a[key] as? Int ?? 0) { decreases[key] = version }
            } else if key == "slots" {
                let counts = Self.slotCounts(b)
                if Self.slotCounts(a).contains(where: { counts[$0.key, default: 0] < $0.value }) {
                    decreases[key] = version
                }
            }
        }
    }

    private func canonical(_ object: Object) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: object)
        func encode<T: Codable>(_ type: T.Type) throws -> Data {
            try Backup.encoder.encode(Backup.decoder.decode(type, from: data))
        }
        switch kind {
        case .hunt: return try encode(Backup.HuntDTO.self)
        case .record: return try encode(Backup.ShinyDTO.self)
        case .plan: return try encode(Backup.PlanDTO.self)
        case .profile: return try encode(Backup.ProfileDTO.self)
        case .wish: return try encode(Backup.WishDTO.self)
        case .bingo: return try encode(Backup.BingoDTO.self)
        case .team: return try encode(Backup.TeamDTO.self)
        case .filter: return try encode(SavedFilter.self)
        case .preference: return try encode(SyncPreference.self)
        }
    }

    func joining(_ other: SyncItem) throws -> SyncItem? {
        var result = self
        result.version.merge(other.version, uniquingKeysWith: max)
        result.fields.merge(other.fields) { $0.merging($1, uniquingKeysWith: max) }
        result.decreases.merge(other.decreases) { $0.merging($1, uniquingKeysWith: max) }
        if payload == other.payload { return result }
        guard payload != nil, other.payload != nil else { return nil }
        let a = try Self.object(payload), b = try Self.object(other.payload)
        var merged = a
        for key in Set(a.keys).union(b.keys) where key != "timerStartedAtMS" && !Self.equal(a, b, key) {
            let left = fields[key] ?? (fields.isEmpty ? version : [:])
            let right = other.fields[key] ?? (other.fields.isEmpty ? other.version : [:])
            if left != right && left.covers(right) { continue }
            if left != right && right.covers(left) {
                merged[key] = b[key]
                if key == "elapsedSeconds" { merged["timerStartedAtMS"] = b["timerStartedAtMS"] }
                continue
            }
            // Left out by an older app rather than changed there.
            if (kind == .record && ["oddsSoFar", "level", "nature", "ability", "heldItem", "moves", "ivs", "evs", "evolvesTo", "cleared", "collector", "event", "form", "spots"].contains(key)) || (kind == .profile && ["newOnly", "goal", "machines", "trainer", "asRegion", "cover", "run"].contains(key))
                || (kind == .plan && key == "profileIDs") || (kind == .wish && ["ball", "lists"].contains(key)),
               a[key] == nil || b[key] == nil {
                merged[key] = a[key] ?? b[key]
                continue
            }
            // Two teams became current at the same time: the later one wins.
            if kind == .team, key == "currentSince", let x = a[key] as? String, let y = b[key] as? String {
                merged[key] = max(x, y)
                continue
            }
            guard kind == .hunt, version.covers(other.decreases[key] ?? [:]),
                  other.version.covers(decreases[key] ?? [:]) else { return nil }
            switch key {
            case "encounters", "chain":
                guard let x = a[key] as? Int, let y = b[key] as? Int else { return nil }
                merged[key] = max(x, y)
            case "oddsSoFar":
                // Goes with the higher count, like the encounters themselves.
                merged[key] = (a["encounters"] as? Int ?? 0) >= (b["encounters"] as? Int ?? 0) ? a[key] : b[key]
            case "lastEncounterAt":
                guard let x = a[key] as? String, let y = b[key] as? String else { return nil }
                merged[key] = max(x, y)
            case "slots":
                guard var x = a[key] as? [Object], var y = b[key] as? [Object], x.count == y.count else { return nil }
                for i in x.indices {
                    let count = max(x[i]["count"] as? Int ?? 0, y[i]["count"] as? Int ?? 0)
                    x[i]["count"] = count
                    y[i]["count"] = count
                    guard NSDictionary(dictionary: x[i]).isEqual(to: y[i]) else { return nil }
                }
                merged[key] = x
            default: return nil
            }
        }
        if merged["timerStartedAtMS"] != nil && (merged["completedAt"] != nil || merged["onHoldSince"] != nil) {
            return nil
        }
        result.payload = try canonical(merged)
        return result
    }
}
