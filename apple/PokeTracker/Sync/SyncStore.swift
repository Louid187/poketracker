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
    var previous: Data?
    var fieldData: Data?
    var decreaseData: Data?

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
        previous = item.payload
        fieldData = try Backup.encoder.encode(item.fields)
        decreaseData = try Backup.encoder.encode(item.decreases)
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

    private let defaults: UserDefaults?
    private var lastPreferences: [String: String] = [:]
    var preferencesChanged: Bool { SyncPreferences.read(defaults) != lastPreferences }

    init(context: ModelContext, device: UUID, defaults: UserDefaults? = nil) {
        self.defaults = defaults
        self.context = context
        self.device = device
    }

    private struct Snapshot {
        var preferences: SyncPreferences
        var items: [String: SyncItem] = [:]
        var metadata: [String: SyncMeta] = [:]
        var hunts: [UUID: Hunt] = [:]
        var records: [UUID: CaughtRecord] = [:]
        var plans: [UUID: RoutePlan] = [:]
        var profiles: [UUID: GameProfile] = [:]
        var wishes: [UUID: Wish] = [:]
        var cards: [UUID: BingoCard] = [:]
        var teams: [UUID: Team] = [:]
    }

    private func scan() throws -> Snapshot {
        var state = try Snapshot(preferences: SyncPreferences(defaults))
        for meta in try context.fetch(FetchDescriptor<SyncMeta>()) {
            state.metadata[meta.key] = meta
        }
        let hunts = try context.fetch(FetchDescriptor<Hunt>())
        let records = try context.fetch(FetchDescriptor<CaughtRecord>())
        let plans = try context.fetch(FetchDescriptor<RoutePlan>())
        let profiles = try context.fetch(FetchDescriptor<GameProfile>())
        for p in profiles { state.profiles[p.id] = p }
        let wishes = try context.fetch(FetchDescriptor<Wish>())
        let cards = try context.fetch(FetchDescriptor<BingoCard>())
        let teams = try context.fetch(FetchDescriptor<Team>())
        for t in teams { state.teams[t.id] = t }
        for w in wishes { state.wishes[w.id] = w }
        for c in cards { state.cards[c.id] = c }
        for h in hunts { state.hunts[h.id] = h }
        for r in records { state.records[r.id] = r }
        for p in plans { state.plans[p.id] = p }
        let backup = Backup(hunts: hunts, shinies: records, plans: plans, profiles: profiles,
                            wishes: wishes, bingoCards: cards, teams: teams)
        func add(_ kind: SyncItem.Kind, _ id: UUID, _ dto: some Encodable) throws {
            let item = SyncItem(kind: kind, id: id, payload: try Backup.encoder.encode(dto))
            guard state.items[item.key] == nil else { throw SyncError.duplicateID }
            state.items[item.key] = item
        }
        for var h in backup.hunts {
            guard let hunt = state.hunts[h.id] else { throw SyncError.invalidItem }
            h.elapsedSeconds = hunt.elapsedSeconds
            h.timerStartedAtMS = hunt.timerStartedAt.map { Int64(($0.timeIntervalSince1970 * 1000).rounded()) }
            try add(.hunt, h.id, h)
        }
        let known = Set(state.metadata.values.filter { $0.kindRaw == "preference" }.map(\.itemID))
        for pref in state.preferences.preferences(known: known) { try add(.preference, pref.id, pref) }
        for filter in state.preferences.filters { try add(.filter, filter.id, filter) }
        for r in backup.shinies { try add(.record, r.id, r) }
        for p in backup.plans ?? [] { try add(.plan, p.id, p) }
        for p in backup.profiles ?? [] { try add(.profile, p.id, p) }
        for w in backup.wishes ?? [] { try add(.wish, w.id, w) }
        for c in backup.bingoCards ?? [] { try add(.bingo, c.id, c) }
        for t in backup.teams ?? [] { try add(.team, t.id, t) }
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
            if let data = meta.fieldData {
                item.fields = try Backup.decoder.decode([String: VersionVector].self, from: data)
            }
            if let data = meta.decreaseData {
                item.decreases = try Backup.decoder.decode([String: VersionVector].self, from: data)
            }
            if meta.digest != item.payload.map({ Data(SHA256.hash(data: $0)) }) {
                try item.version.advance(device)
                try item.stamp(previous: meta.previous)
                try meta.update(item)
            } else if meta.fieldData == nil {
                try item.stamp(previous: nil, all: true)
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
            let original = state.preferences.raw
            let value = try body(&state)
            if context.hasChanges { try context.save() }
            for (key, raw) in state.preferences.raw where original[key] != raw {
                defaults?.set(raw, forKey: key)
            }
            lastPreferences = state.preferences.raw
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
                var copy = try stored.copyAsNew(on: device)
                try copy.stamp(previous: nil)
                try apply(copy, to: &state)
            }
            let before = local.payload
            if choice == .other { local.payload = stored.payload }
            local.version.merge(stored.version, uniquingKeysWith: max)
            try local.version.advance(device)
            local.fields.merge(stored.fields) { $0.merging($1, uniquingKeysWith: max) }
            local.decreases.merge(stored.decreases) { $0.merging($1, uniquingKeysWith: max) }
            try local.stamp(previous: before, all: true)
            try apply(local, to: &state)
        }
    }

    private func apply(_ item: SyncItem, to state: inout Snapshot) throws {
        let id = item.id
        if let payload = item.payload {
            switch item.kind {
            case .preference:
                state.preferences.apply(try Backup.decoder.decode(SyncPreference.self, from: payload))
            case .filter:
                state.preferences.filter(id, try Backup.decoder.decode(SavedFilter.self, from: payload))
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
                p.profileIDsRaw = dto.profileIDs ?? p.profileIDsRaw
                if state.plans[id] == nil { context.insert(p) }
                state.plans[id] = p
            case .profile:
                let dto = try Backup.decoder.decode(Backup.ProfileDTO.self, from: payload)
                let p = state.profiles[id] ?? GameProfile(game: .scarlet, name: dto.name)
                dto.apply(to: p)
                if state.profiles[id] == nil { context.insert(p) }
                state.profiles[id] = p
            case .wish:
                let dto = try Backup.decoder.decode(Backup.WishDTO.self, from: payload)
                let w = state.wishes[id] ?? Wish(pokemonID: dto.pokemonID)
                dto.apply(to: w)
                if state.wishes[id] == nil { context.insert(w) }
                state.wishes[id] = w
            case .bingo:
                let dto = try Backup.decoder.decode(Backup.BingoDTO.self, from: payload)
                let c = state.cards[id] ?? BingoCard(name: dto.name, size: dto.size, cells: dto.cells)
                dto.apply(to: c)
                if state.cards[id] == nil { context.insert(c) }
                state.cards[id] = c
            case .team:
                let dto = try Backup.decoder.decode(Backup.TeamDTO.self, from: payload)
                let t = state.teams[id] ?? Team(name: dto.name, game: .scarlet)
                dto.apply(to: t)
                if state.teams[id] == nil { context.insert(t) }
                state.teams[id] = t
            }
        } else {
            switch item.kind {
            case .preference: throw SyncError.invalidItem
            case .filter: state.preferences.filter(id, nil)
            case .hunt: if let h = state.hunts.removeValue(forKey: id) { Trash.keep(h, in: context); context.delete(h) }
            case .record: if let r = state.records.removeValue(forKey: id) { Trash.keep(r, in: context); context.delete(r) }
            case .plan: if let p = state.plans.removeValue(forKey: id) { Trash.keep(p, in: context); context.delete(p) }
            case .profile: if let p = state.profiles.removeValue(forKey: id) { Trash.keep(p, in: context); context.delete(p) }
            case .wish: if let w = state.wishes.removeValue(forKey: id) { Trash.keep(w, in: context); context.delete(w) }
            case .bingo: if let c = state.cards.removeValue(forKey: id) { Trash.keep(c, in: context); context.delete(c) }
            case .team: if let t = state.teams.removeValue(forKey: id) { Trash.keep(t, in: context); context.delete(t) }
            }
        }
        let meta = state.metadata[item.key] ?? SyncMeta(item)
        if state.metadata[item.key] == nil { context.insert(meta) }
        try meta.update(item)
        state.metadata[item.key] = meta
        state.items[item.key] = item
    }
}
