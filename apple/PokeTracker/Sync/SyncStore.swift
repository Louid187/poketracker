import CryptoKit
import Foundation
import SwiftData

@Model
final class SyncMeta {
    @Attribute(.unique) var key: String
    var itemID: UUID
    var kindRaw: String
    var vectorData: Data
    var digest: Data?
    var pending: Data?

    init(_ item: SyncItem) {
        key = item.key
        itemID = item.id
        kindRaw = item.kind.rawValue
        vectorData = Data()
    }

    var conflicts: [SyncItem] {
        get throws {
            guard let pending else { return [] }
            return try Backup.decoder.decode([SyncItem].self, from: pending)
        }
    }

    func setConflicts(_ items: [SyncItem]) throws {
        pending = items.isEmpty ? nil : try Backup.encoder.encode(items)
    }

    func update(_ item: SyncItem) throws {
        vectorData = try Backup.encoder.encode(item.version)
        digest = item.payload.map { Data(SHA256.hash(data: $0)) }
        if pending != nil {
            try setConflicts(conflicts.filter { !item.version.covers($0.version) })
        }
    }
}

@MainActor
final class SyncStore {
    enum Choice { case local, other, both }
    private let context: ModelContext
    private let device: UUID

    init(context: ModelContext, device: UUID) {
        self.context = context
        self.device = device
    }

    private struct Snapshot {
        var items: [String: SyncItem] = [:]
        var metadata: [String: SyncMeta] = [:]
        var hunts: [UUID: Hunt] = [:]
        var records: [UUID: CaughtRecord] = [:]
        var plans: [UUID: RoutePlan] = [:]
    }

    private func scan() throws -> Snapshot {
        var state = Snapshot()
        for meta in try context.fetch(FetchDescriptor<SyncMeta>()) {
            state.metadata[meta.key] = meta
        }
        let hunts = try context.fetch(FetchDescriptor<Hunt>())
        let records = try context.fetch(FetchDescriptor<CaughtRecord>())
        let plans = try context.fetch(FetchDescriptor<RoutePlan>())
        for h in hunts { state.hunts[h.id] = h }
        for r in records { state.records[r.id] = r }
        for p in plans { state.plans[p.id] = p }
        let backup = Backup(hunts: hunts, shinies: records, plans: plans)
        func add(_ kind: SyncItem.Kind, _ id: UUID, _ dto: some Encodable) throws {
            let item = SyncItem(kind: kind, id: id, payload: try Backup.encoder.encode(dto))
            guard state.items[item.key] == nil else { throw SyncError.duplicateID }
            state.items[item.key] = item
        }
        for h in backup.hunts { try add(.hunt, h.id, h) }
        for r in backup.shinies { try add(.record, r.id, r) }
        for p in backup.plans ?? [] { try add(.plan, p.id, p) }
        for meta in state.metadata.values where state.items[meta.key] == nil {
            guard let kind = SyncItem.Kind(rawValue: meta.kindRaw) else { throw SyncError.invalidItem }
            state.items[meta.key] = SyncItem(kind: kind, id: meta.itemID, payload: nil)
        }
        for (key, var item) in state.items {
            let meta = state.metadata[key] ?? SyncMeta(item)
            if state.metadata[key] == nil {
                context.insert(meta)
                state.metadata[key] = meta
            } else {
                item.version = try Backup.decoder.decode(VersionVector.self, from: meta.vectorData)
            }
            if meta.digest != item.payload.map({ Data(SHA256.hash(data: $0)) }) {
                try item.version.advance(device)
                try meta.update(item)
            }
            state.items[key] = item
        }
        return state
    }

    // Save outstanding UI edits before starting a rollback boundary for a received batch.
    private func transaction<T>(_ body: (inout Snapshot) throws -> T) throws -> T {
        if context.hasChanges { try context.save() }
        do {
            var state = try scan()
            let value = try body(&state)
            if context.hasChanges { try context.save() }
            return value
        } catch {
            context.rollback()
            throw error
        }
    }

    func refresh() throws -> [String: SyncItem] {
        try transaction { $0.items }
    }

    func receive(_ incoming: [SyncItem]) throws {
        try transaction { state in
            for remote in incoming {
                try remote.validate()
                guard let local = state.items[remote.key] else {
                    try apply(remote, to: &state)
                    continue
                }
                if local.version.covers(remote.version) { continue }
                if remote.version.covers(local.version) {
                    try apply(remote, to: &state)
                } else if let joined = try local.joining(remote) {
                    try apply(joined, to: &state)
                } else if let meta = state.metadata[remote.key] {
                    var conflicts = try meta.conflicts
                    if conflicts.contains(where: { $0.version.covers(remote.version) }) { continue }
                    conflicts.removeAll { remote.version.covers($0.version) }
                    conflicts.append(remote)
                    try meta.setConflicts(conflicts)
                }
            }
        }
    }

    func resolve(_ remote: SyncItem, choice: Choice) throws {
        try transaction { state in
            guard var local = state.items[remote.key],
                  let stored = try state.metadata[remote.key]?.conflicts.first(where: { $0.version == remote.version })
            else { throw SyncError.staleConflict }
            if choice == .both {
                guard local.payload != nil else { throw SyncError.invalidItem }
                try apply(stored.copyAsNew(on: device), to: &state)
            }
            if choice == .other { local.payload = stored.payload }
            local.version.merge(stored.version, uniquingKeysWith: max)
            try local.version.advance(device)
            try apply(local, to: &state)
        }
    }

    private func apply(_ item: SyncItem, to state: inout Snapshot) throws {
        let id = item.id
        if let payload = item.payload {
            switch item.kind {
            case .hunt:
                let dto = try Backup.decoder.decode(Backup.HuntDTO.self, from: payload)
                let h = state.hunts[id] ?? Hunt(pokemonID: dto.pokemonID, game: .scarlet,
                                                method: .randomEncounter, settings: dto.settings)
                dto.apply(to: h)
                if state.hunts[id] == nil { context.insert(h) }
                state.hunts[id] = h
            case .record:
                let dto = try Backup.decoder.decode(Backup.ShinyDTO.self, from: payload)
                let r = state.records[id] ?? CaughtRecord(pokemonID: dto.pokemonID, game: .scarlet, method: nil)
                dto.apply(to: r)
                if state.records[id] == nil { context.insert(r) }
                state.records[id] = r
            case .plan:
                let dto = try Backup.decoder.decode(Backup.PlanDTO.self, from: payload)
                let p = state.plans[id] ?? RoutePlan(file: dto.file)
                p.id = id
                p.file = dto.file
                p.importedAt = dto.importedAt
                p.checked = Set(dto.checked)
                if state.plans[id] == nil { context.insert(p) }
                state.plans[id] = p
            }
        } else {
            switch item.kind {
            case .hunt: if let h = state.hunts.removeValue(forKey: id) { context.delete(h) }
            case .record: if let r = state.records.removeValue(forKey: id) { context.delete(r) }
            case .plan: if let p = state.plans.removeValue(forKey: id) { context.delete(p) }
            }
        }
        let meta = state.metadata[item.key] ?? SyncMeta(item)
        if state.metadata[item.key] == nil { context.insert(meta) }
        try meta.update(item)
        state.metadata[item.key] = meta
        state.items[item.key] = item
    }
}
