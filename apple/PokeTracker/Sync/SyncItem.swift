import Foundation

typealias VersionVector = [String: Int]

extension Dictionary where Key == String, Value == Int {
    func covers(_ other: VersionVector) -> Bool {
        other.allSatisfy { self[$0.key, default: 0] >= $0.value }
    }

    mutating func advance(_ device: UUID) throws {
        let key = device.uuidString
        guard self[key, default: 0] < Int.max else { throw SyncError.invalidVersion }
        self[key, default: 0] += 1
    }
}

/// The sync protocol and backup data version this app speaks (shared/formats/sync.md).
enum SyncVersion {
    static let `protocol` = 4
    static let data = 4
    static func matches(_ m: SyncMessage) -> Bool { m.protocol == `protocol` && m.dataVersion == data }
}

enum SyncError: Error {
    case invalidVersion, invalidItem, staleConflict, duplicateID
}

struct SyncItem: Codable {
    enum Kind: String, Codable { case hunt, record, plan, filter, preference, profile, wish, bingo, team
        /// Newer than protocol 4: only sent to devices that say they know it.
        var isAnnounced: Bool { self == .team }
        static let announced = ["team"]
    }
    var kind: Kind
    var id: UUID
    var version: VersionVector
    var fields: [String: VersionVector] = [:]
    var decreases: [String: VersionVector] = [:]
    // Canonical backup JSON, embedded as an object on the wire.
    var payload: Data?
    var key: String { kind.rawValue + ":" + id.uuidString }

    init(kind: Kind, id: UUID, version: VersionVector = [:], payload: Data?) {
        self.kind = kind
        self.id = id
        self.version = version
        self.payload = payload
    }

    private enum CodingKeys: CodingKey { case kind, id, version, payload, fields, decreases }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        id = try c.decode(UUID.self, forKey: .id)
        version = try c.decode(VersionVector.self, forKey: .version)
        fields = try c.decodeIfPresent([String: VersionVector].self, forKey: .fields) ?? [:]
        decreases = try c.decodeIfPresent([String: VersionVector].self, forKey: .decreases) ?? [:]
        if c.contains(.payload) {
            switch kind {
            case .filter: payload = try Backup.encoder.encode(c.decode(SavedFilter.self, forKey: .payload))
            case .preference: payload = try Backup.encoder.encode(c.decode(SyncPreference.self, forKey: .payload))
            case .hunt: payload = try Backup.encoder.encode(c.decode(Backup.HuntDTO.self, forKey: .payload))
            case .record: payload = try Backup.encoder.encode(c.decode(Backup.ShinyDTO.self, forKey: .payload))
            case .plan: payload = try Backup.encoder.encode(c.decode(Backup.PlanDTO.self, forKey: .payload))
            case .profile: payload = try Backup.encoder.encode(c.decode(Backup.ProfileDTO.self, forKey: .payload))
            case .wish: payload = try Backup.encoder.encode(c.decode(Backup.WishDTO.self, forKey: .payload))
            case .bingo: payload = try Backup.encoder.encode(c.decode(Backup.BingoDTO.self, forKey: .payload))
            case .team: payload = try Backup.encoder.encode(c.decode(Backup.TeamDTO.self, forKey: .payload))
            }
        }
        try validate()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encode(id, forKey: .id)
        try c.encode(version, forKey: .version)
        try c.encode(fields, forKey: .fields)
        try c.encode(decreases, forKey: .decreases)
        guard let payload else { return }
        switch kind {
        case .filter: try c.encode(Backup.decoder.decode(SavedFilter.self, from: payload), forKey: .payload)
        case .preference: try c.encode(Backup.decoder.decode(SyncPreference.self, from: payload), forKey: .payload)
        case .hunt: try c.encode(Backup.decoder.decode(Backup.HuntDTO.self, from: payload), forKey: .payload)
        case .record: try c.encode(Backup.decoder.decode(Backup.ShinyDTO.self, from: payload), forKey: .payload)
        case .plan: try c.encode(Backup.decoder.decode(Backup.PlanDTO.self, from: payload), forKey: .payload)
        case .profile: try c.encode(Backup.decoder.decode(Backup.ProfileDTO.self, from: payload), forKey: .payload)
        case .wish: try c.encode(Backup.decoder.decode(Backup.WishDTO.self, from: payload), forKey: .payload)
        case .bingo: try c.encode(Backup.decoder.decode(Backup.BingoDTO.self, from: payload), forKey: .payload)
        case .team: try c.encode(Backup.decoder.decode(Backup.TeamDTO.self, from: payload), forKey: .payload)
        }
    }

    func validate() throws {
        guard !version.isEmpty, version.allSatisfy({
            UUID(uuidString: $0.key) != nil && $0.value > 0 && $0.value < Int.max
        }) else { throw SyncError.invalidVersion }
        for stamp in Array(fields.values) + Array(decreases.values) {
            guard stamp.values.allSatisfy({ $0 > 0 }), version.covers(stamp) else {
                throw SyncError.invalidVersion
            }
        }
        guard let payload else { return }
        let embedded: UUID
        switch kind {
        case .filter: embedded = try Backup.decoder.decode(SavedFilter.self, from: payload).id
        case .preference:
            let pref = try Backup.decoder.decode(SyncPreference.self, from: payload)
            try pref.validate()
            embedded = pref.id
        case .hunt:
            let h = try Backup.decoder.decode(Backup.HuntDTO.self, from: payload)
            guard h.timerStartedAtMS == nil || (h.completedAt == nil && h.onHoldSince == nil) else {
                throw SyncError.invalidItem
            }
            embedded = h.id
        case .record: embedded = try Backup.decoder.decode(Backup.ShinyDTO.self, from: payload).id
        case .plan: embedded = try Backup.decoder.decode(Backup.PlanDTO.self, from: payload).id
        case .profile: embedded = try Backup.decoder.decode(Backup.ProfileDTO.self, from: payload).id
        case .wish:
            let w = try Backup.decoder.decode(Backup.WishDTO.self, from: payload)
            guard Wish.Priority(rawValue: w.priority) != nil else { throw SyncError.invalidItem }
            embedded = w.id
        case .bingo:
            let card = try Backup.decoder.decode(Backup.BingoDTO.self, from: payload)
            guard card.isValid else { throw SyncError.invalidItem }
            embedded = card.id
        case .team: embedded = try Backup.decoder.decode(Backup.TeamDTO.self, from: payload).id
        }
        guard embedded == id else { throw SyncError.invalidItem }
    }

    func copyAsNew(on device: UUID) throws -> SyncItem {
        guard let payload else { throw SyncError.invalidItem }
        let newID = UUID()
        let data: Data
        switch kind {
        case .hunt:
            var hunt = try Backup.decoder.decode(Backup.HuntDTO.self, from: payload)
            hunt.id = newID
            data = try Backup.encoder.encode(hunt)
        case .record:
            var record = try Backup.decoder.decode(Backup.ShinyDTO.self, from: payload)
            record.id = newID
            data = try Backup.encoder.encode(record)
        case .plan, .filter, .preference, .profile, .wish, .bingo, .team: throw SyncError.invalidItem
        }
        return SyncItem(kind: kind, id: newID, version: [device.uuidString: 1], payload: data)
    }

}

/// The item portion of a session summary. Membership is handled by the session.
struct SyncInventory: Codable {
    var items: [String: VersionVector] = [:]
    var tombstones: [String: VersionVector] = [:]
    /// The announced kinds the other device knows.
    var kinds: Set<String> = []

    init(_ snapshot: [String: SyncItem] = [:]) {
        for (key, item) in snapshot {
            if item.payload == nil { tombstones[key] = item.version }
            else { items[key] = item.version }
        }
    }

    func needs(_ item: SyncItem) -> Bool {
        guard !item.kind.isAnnounced || kinds.contains(item.kind.rawValue) else { return false }
        let known = items[item.key] ?? tombstones[item.key] ?? [:]
        return !known.covers(item.version)
    }
}

struct SyncBatch: Codable {
    private var type = "items"
    private var items: [SyncItem] = []
    private var tombstones: [SyncItem] = []

    init(_ snapshot: [String: SyncItem], missingFrom peer: SyncInventory) {
        for item in snapshot.values where peer.needs(item) {
            if item.payload == nil { tombstones.append(item) }
            else { items.append(item) }
        }
    }

    var changes: [SyncItem] {
        get throws {
            guard type == "items", items.allSatisfy({ $0.payload != nil }),
                  tombstones.allSatisfy({ $0.payload == nil }) else { throw SyncError.invalidItem }
            let result = items + tombstones
            guard Set(result.map(\.key)).count == result.count else { throw SyncError.duplicateID }
            return result
        }
    }
}
