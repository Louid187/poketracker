import Foundation
import SwiftData

extension SyncService {
    func refresh() throws {
        guard let store else { throw LinkError.invalid }
        if dirty || context?.hasChanges == true {
            snapshot = try store.refresh()
            dirty = false
        }
    }

    private func summarize(_ peer: SyncPeer, _ group: SyncGroup, finish: Bool = false) throws {
        try refresh()
        let inventory = SyncInventory(snapshot)
        try peer.send(SyncSummary(members: group.members, items: inventory.items,
                                  tombstones: inventory.tombstones, kinds: SyncItem.Kind.announced), finish: finish)
    }

    private func publish(to peer: SyncPeer) throws {
        let batch = SyncBatch(snapshot, missingFrom: peer.inventory)
        let changes = try batch.changes
        guard !changes.isEmpty else { return }
        try sendChanges(changes[...], to: peer)
        for item in changes { peer.inventory.note(item) }
    }

    private func sendChanges(_ changes: ArraySlice<SyncItem>, to peer: SyncPeer) throws {
        let batch = SyncBatch(Dictionary(uniqueKeysWithValues: changes.map { ($0.key, $0) }), missingFrom: .everything)
        let data = try Backup.encoder.encode(batch)
        if data.count <= SyncFrame.maximum - 16 {
            try peer.sendBytes(data)
        } else {
            guard changes.count > 1 else { throw ChannelError.invalidLength }
            let middle = changes.startIndex + changes.count / 2
            try sendChanges(changes[..<middle], to: peer)
            try sendChanges(changes[middle...], to: peer)
        }
    }

    func tick() {
        let now = Date()
        if online.count < others.count { discover() }
        if group != nil {
            do {
                if store?.preferencesChanged == true { dirty = true }
                try refresh()
            } catch { problem = error.localizedDescription; return }
        }
        for peer in Array(peers.values) {
            let limit: TimeInterval = peer.phase == .live || peer.phase == .confirm ? 90 : 15
            if now.timeIntervalSince(peer.lastReceived) > limit { peer.end(LinkError.timeout); continue }
            guard peer.phase == .live, peer.waiting == 0, let id = peer.remoteID,
                  group?.active(id) != nil else { continue }
            do {
                try publish(to: peer)
                if now.timeIntervalSince(peer.lastSent) >= 30 { try peer.send(SyncMessage(type: "ping")) }
            } catch { peer.end(error); problem = error.localizedDescription }
        }
    }

    func receive(_ data: Data, from peer: SyncPeer) throws {
        guard let me = identity else { throw LinkError.invalid }
        let m = try Backup.decoder.decode(SyncMessage.self, from: data)
        if pairing === peer || (peer.phase == .incoming && m.type == "pair-hello") {
            try pair(m, peer: peer, me: me)
            return
        }
        guard var roster = group, let store else { throw LinkError.invalid }
        switch peer.phase {
        case .incoming, .hello:
            try peer.authenticate(m, bytes: data, identity: me, group: roster)
        case .auth:
            let verified = try peer.verify(m, group: roster)
            guard let id = peer.remoteID else { throw LinkError.invalid }
            if peer.outgoing { knownEndpoints[peer.connection.endpoint] = id }
            // Discovery is anonymous. Resolve simultaneous connections after authentication.
            if let other = peers.values.first(where: {
                $0 !== peer && $0.remoteID == id && ($0.phase == .summary || $0.phase == .live)
            }) {
                guard peer.outgoing == (me.id.uuidString < id.uuidString), peer.outgoing != other.outgoing
                else { peer.end(); return }
                other.end()
            }
            if verified != roster { try persist(verified) }
            peer.phase = .summary
            dirty = true
            try summarize(peer, verified)
        case .summary, .live:
            guard let id = peer.remoteID, roster.active(id) != nil else { throw LinkError.invalid }
            if m.type == "summary" {
                let summary = try Backup.decoder.decode(SyncSummary.self, from: data)
                roster.merge(summary.members)
                if roster != group {
                    if roster.active(me.id) == nil {
                        try resetIdentity()
                        problem = "T\(Platform.thisDevice.dropFirst()) was removed from the sync group."
                        return
                    }
                    try persist(roster)
                    broadcast(roster, except: peer)
                }
                guard roster.active(id) != nil else { peer.end(); return }
                peer.inventory = SyncInventory(items: summary.items, tombstones: summary.tombstones, kinds: Set(summary.kinds ?? []))
                peer.phase = .live
                online.insert(id)
                try refresh()
                try publish(to: peer)
            } else if peer.phase == .live && m.type == "items" {
                let items = try Backup.decoder.decode(SyncBatch.self, from: data).changes
                try store.receive(items)
                for item in items { peer.inventory.note(item) }
                dirty = true
            } else if peer.phase != .live || m.type != "ping" { throw LinkError.invalid }
        default: throw LinkError.invalid
        }
    }

    private func broadcast(_ roster: SyncGroup, except source: SyncPeer? = nil) {
        for peer in Array(peers.values) where peer !== source && peer.phase == .live {
            guard let id = peer.remoteID else { continue }
            do { try summarize(peer, roster, finish: roster.active(id) == nil) }
            catch { peer.end(error) }
        }
    }

    func remove(_ id: UUID) {
        do {
            guard var roster = group, let me = identity else { return }
            try roster.remove(id, by: me)
            if id == me.id {
                // Let the final signed summary leave each TCP stream before cancelling it.
                for peer in Array(peers.values) where peer.phase == .live {
                    do {
                        try summarize(peer, roster, finish: true)
                        peers[peer.id] = nil
                        peer.finishAfterSend()
                    } catch { peer.end(error) }
                }
                online = []
                try resetIdentity()
            } else {
                try persist(roster)
                var addresses = defaults.dictionary(forKey: "sync.addresses") as? [String: String] ?? [:]
                addresses[id.uuidString] = nil
                defaults.set(addresses, forKey: "sync.addresses")
                broadcast(roster)
            }
        } catch { problem = error.localizedDescription }
    }

    private func resetIdentity() throws {
        identity = try SyncIdentity.load(defaults, rotate: true)
        try persist(nil)
        restart()
    }
}

extension SyncInventory {
    /// Has nothing and knows every kind.
    static var everything: SyncInventory { SyncInventory(items: [:], tombstones: [:], kinds: Set(SyncItem.Kind.announced)) }

    init(items: [String: VersionVector], tombstones: [String: VersionVector], kinds: Set<String> = []) {
        self.items = items
        self.tombstones = tombstones
        self.kinds = kinds
    }

    mutating func note(_ item: SyncItem) {
        // A concurrent reply must not erase the revision already sent on this connection.
        let previous = items[item.key] ?? tombstones[item.key] ?? [:]
        let seen = previous.merging(item.version, uniquingKeysWith: max)
        items[item.key] = item.payload == nil ? nil : seen
        tombstones[item.key] = item.payload == nil ? seen : nil
    }
}
