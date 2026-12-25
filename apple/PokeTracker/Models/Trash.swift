import Foundation
import Observation
import SwiftData

/// A deleted item, kept on this device for 30 days (0.6.2). Not synced and not in backups.
@Model
final class TrashItem {
    var id: UUID = UUID()
    /// "Hunt", "Catch", "Plan", "Profile", "Wish", "Bingo Card" or "Team".
    var kind: String = ""
    var title: String = ""
    /// The picture; 0 = none.
    var pokemonID: Int = 0
    var isShiny: Bool = false
    var deletedAt: Date = Date()
    /// A `Backup` holding only this item.
    var payload: Data = Data()
    /// Profile: the catches and hunts that were linked to it.
    var linkedIDs: [UUID] = []

    init(kind: String, title: String, pokemonID: Int, isShiny: Bool, payload: Data) {
        self.id = UUID()
        self.kind = kind
        self.title = title
        self.pokemonID = pokemonID
        self.isShiny = isShiny
        self.payload = payload
        self.deletedAt = Date()
    }

    func daysLeft(now: Date = Date()) -> Int {
        max(0, Int((deletedAt.addingTimeInterval(Trash.keepSeconds).timeIntervalSince(now) / 86400).rounded(.up)))
    }
}

@MainActor
enum Trash {
    nonisolated static let days = 30
    nonisolated static let keepSeconds = Double(days) * 86400

    /// Moves items to the trash and deletes them. `offerUndo` shows the Undo bar.
    static func delete(_ models: [any PersistentModel], in context: ModelContext, offerUndo: Bool = true) {
        let items = models.compactMap { keep($0, in: context) }
        models.forEach { context.delete($0) }
        try? context.save()
        if offerUndo { TrashUndo.shared.offer(items) }
    }

    /// Puts a copy into the trash without deleting the item.
    @discardableResult
    static func keep(_ model: any PersistentModel, in context: ModelContext, linkedIDs: [UUID] = []) -> TrashItem? {
        guard context.container.schema.entitiesByName["TrashItem"] != nil else { return nil }
        let made: (String, String, Int, Bool, Backup)
        switch model {
        case let h as Hunt: made = ("Hunt", h.title, h.pokemonID, true, Backup(hunts: [h], shinies: []))
        case let r as CaughtRecord:
            made = ("Catch", r.displayName, r.currentPokemonID, r.isShiny, Backup(hunts: [], shinies: [r]))
        case let p as RoutePlan: made = ("Plan", p.file.title, 0, false, Backup(hunts: [], shinies: [], plans: [p]))
        case let p as GameProfile:
            made = ("Profile", p.displayName, p.game.mascot ?? 0, false, Backup(hunts: [], shinies: [], profiles: [p]))
        case let w as Wish:
            made = ("Wish", Pokedex.shared.name(w.pokemonID), w.pokemonID, true, Backup(hunts: [], shinies: [], wishes: [w]))
        case let c as BingoCard: made = ("Bingo Card", c.name, 0, false, Backup(hunts: [], shinies: [], bingoCards: [c]))
        case let t as Team:
            made = ("Team", t.displayName, t.members.first?.pokemon ?? 0, t.members.first?.isShiny ?? false, Backup(hunts: [], shinies: [], teams: [t]))
        default: return nil
        }
        guard let data = try? made.4.data() else { return nil }
        let item = TrashItem(kind: made.0, title: made.1, pokemonID: made.2, isShiny: made.3, payload: data)
        item.linkedIDs = linkedIDs
        context.insert(item)
        return item
    }

    /// Puts items back where they were. Sync sees them as changed, so they return on linked devices too.
    static func restore(_ items: [TrashItem], in context: ModelContext) throws {
        for item in items {
            let backup = try Backup.load(item.payload)
            try backup.restore(into: context)
            let profiles = Set(try context.fetch(FetchDescriptor<GameProfile>()).map(\.id))
            // A profile gets its catches and hunts back, unless they joined another one since.
            for profile in backup.profiles ?? [] {
                let linked = Set(item.linkedIDs)
                for r in try context.fetch(FetchDescriptor<CaughtRecord>())
                where linked.contains(r.id) && r.profileID == nil && r.gameRaw == profile.game { r.profileID = profile.id }
                for h in try context.fetch(FetchDescriptor<Hunt>())
                where linked.contains(h.id) && h.profileID == nil && h.gameRaw == profile.game { h.profileID = profile.id }
                for t in try context.fetch(FetchDescriptor<Team>())
                where linked.contains(t.id) && t.profileID == nil && t.gameRaw == profile.game { t.profileID = profile.id }
            }
            // The profile may have been deleted in the meantime.
            let ids = Set(backup.shinies.map(\.id) + backup.hunts.map(\.id))
            if !ids.isEmpty {
                for r in try context.fetch(FetchDescriptor<CaughtRecord>())
                where ids.contains(r.id) && r.profileID.map({ !profiles.contains($0) }) ?? false { r.profileID = nil }
                for h in try context.fetch(FetchDescriptor<Hunt>())
                where ids.contains(h.id) && h.profileID.map({ !profiles.contains($0) }) ?? false { h.profileID = nil }
            }
            for t in backup.teams ?? [] where t.profile.map({ !profiles.contains($0) }) ?? false {
                try context.fetch(FetchDescriptor<Team>()).first { $0.id == t.id }?.profileID = nil
            }
            context.delete(item)
        }
        try context.save()
    }

    /// Removes what has been in the trash for more than 30 days.
    static func purge(_ context: ModelContext, now: Date = Date()) {
        let limit = now.addingTimeInterval(-keepSeconds)
        let old = (try? context.fetch(FetchDescriptor<TrashItem>(predicate: #Predicate { $0.deletedAt < limit }))) ?? []
        guard !old.isEmpty else { return }
        old.forEach(context.delete)
        try? context.save()
    }
}

/// The items the Undo bar would bring back.
@MainActor @Observable
final class TrashUndo {
    static let shared = TrashUndo()
    /// Medals are on screen: the message waits behind them, and its seconds only start after.
    var isCovered = false
    /// The hunt screen has its buttons at the bottom: the message goes to the top there.
    var isOverHunt = false
    private(set) var items: [TrashItem] = []
    private(set) var count = 0

    /// Undo for something just added (0.7.0); replaces the deleted items, and they it.
    private(set) var added: Added?

    struct Added {
        let id: Int
        let title: String
        let undo: () -> Void
    }

    var isShowing: Bool { !items.isEmpty || added != nil }

    var title: String { added?.title ?? deletedTitle }
    private var deletedTitle: String { items.count == 1 ? "\(items[0].title) deleted" : "\(items.count) items deleted" }

    func offer(_ items: [TrashItem]) {
        guard !items.isEmpty else { return }
        self.items = items
        added = nil
        count += 1
    }

    /// "… added · Undo".
    func offerAdded(_ title: String, undo: @escaping () -> Void) {
        items = []
        count += 1
        added = Added(id: count, title: title, undo: undo)
    }

    /// Undoes one thing, also when the message is gone or shows something newer.
    func perform(_ one: Added) {
        if added?.id == one.id { clear() }
        one.undo()
    }

    func perform(in context: ModelContext) {
        let items = items, added = added
        clear()
        if let added { added.undo() } else { try? Trash.restore(items, in: context) }
    }

    func clear() {
        items = []
        added = nil
    }
}
