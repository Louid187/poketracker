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

enum SyncError: Error {
    case invalidVersion, invalidItem, staleConflict, duplicateID
}

struct SyncItem: Codable {
    enum Kind: String, Codable { case hunt, record, plan }
    var kind: Kind
    var id: UUID
    var version: VersionVector
    // Canonical backup JSON, embedded as an object on the wire.
    var payload: Data?
    var key: String { kind.rawValue + ":" + id.uuidString }

    init(kind: Kind, id: UUID, version: VersionVector = [:], payload: Data?) {
        self.kind = kind
        self.id = id
        self.version = version
        self.payload = payload
    }

    private enum CodingKeys: CodingKey { case kind, id, version, payload }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        id = try c.decode(UUID.self, forKey: .id)
        version = try c.decode(VersionVector.self, forKey: .version)
        if c.contains(.payload) {
            switch kind {
            case .hunt: payload = try Backup.encoder.encode(c.decode(Backup.HuntDTO.self, forKey: .payload))
            case .record: payload = try Backup.encoder.encode(c.decode(Backup.ShinyDTO.self, forKey: .payload))
            case .plan: payload = try Backup.encoder.encode(c.decode(Backup.PlanDTO.self, forKey: .payload))
            }
        }
        try validate()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encode(id, forKey: .id)
        try c.encode(version, forKey: .version)
        guard let payload else { return }
        switch kind {
        case .hunt: try c.encode(Backup.decoder.decode(Backup.HuntDTO.self, from: payload), forKey: .payload)
        case .record: try c.encode(Backup.decoder.decode(Backup.ShinyDTO.self, from: payload), forKey: .payload)
        case .plan: try c.encode(Backup.decoder.decode(Backup.PlanDTO.self, from: payload), forKey: .payload)
        }
    }

    func validate() throws {
        guard !version.isEmpty, version.allSatisfy({
            UUID(uuidString: $0.key) != nil && $0.value > 0 && $0.value < Int.max
        }) else { throw SyncError.invalidVersion }
        guard let payload else { return }
        let embedded: UUID
        switch kind {
        case .hunt: embedded = try Backup.decoder.decode(Backup.HuntDTO.self, from: payload).id
        case .record: embedded = try Backup.decoder.decode(Backup.ShinyDTO.self, from: payload).id
        case .plan: embedded = try Backup.decoder.decode(Backup.PlanDTO.self, from: payload).id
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
        case .plan: throw SyncError.invalidItem
        }
        return SyncItem(kind: kind, id: newID, version: [device.uuidString: 1], payload: data)
    }

    /// A deterministic join needs no local increment. Both peers can compute it independently.
    func joining(_ other: SyncItem) throws -> SyncItem? {
        var result = self
        result.version.merge(other.version, uniquingKeysWith: max)
        if payload == other.payload { return result }
        guard kind == .hunt, let payload, let remote = other.payload else { return nil }
        var a = try Backup.decoder.decode(Backup.HuntDTO.self, from: payload)
        var b = try Backup.decoder.decode(Backup.HuntDTO.self, from: remote)
        guard a.slots?.count == b.slots?.count else { return nil }
        a.encounters = max(a.encounters, b.encounters)
        a.chain = max(a.chain, b.chain)
        a.elapsedSeconds = max(a.elapsedSeconds, b.elapsedSeconds)
        a.lastEncounterAt = [a.lastEncounterAt, b.lastEncounterAt].compactMap { $0 }.max()
        a.lastShinyElapsed = [a.lastShinyElapsed, b.lastShinyElapsed].compactMap { $0 }.max()
        b.encounters = a.encounters
        b.chain = a.chain
        b.elapsedSeconds = a.elapsedSeconds
        b.lastEncounterAt = a.lastEncounterAt
        b.lastShinyElapsed = a.lastShinyElapsed
        for i in (a.slots ?? []).indices {
            let count = max(a.slots![i].count, b.slots![i].count)
            a.slots?[i].count = count
            b.slots?[i].count = count
        }
        result.payload = try Backup.encoder.encode(a)
        return try result.payload == Backup.encoder.encode(b) ? result : nil
    }
}

/// The item portion of a session summary. Membership is handled by the session.
struct SyncInventory: Codable {
    var items: [String: VersionVector] = [:]
    var tombstones: [String: VersionVector] = [:]

    init(_ snapshot: [String: SyncItem] = [:]) {
        for (key, item) in snapshot {
            if item.payload == nil { tombstones[key] = item.version }
            else { items[key] = item.version }
        }
    }

    func needs(_ item: SyncItem) -> Bool {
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
