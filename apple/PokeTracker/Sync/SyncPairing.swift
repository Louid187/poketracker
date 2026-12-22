import Foundation
import Network

extension SyncService {
    private func introduction(_ type: String, _ me: SyncIdentity) -> SyncMessage {
        SyncMessage(type: type, deviceId: me.id, name: name, platform: Platform.sync,
                    appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                    identityKey: me.publicKey)
    }

    func link(_ endpoint: NWEndpoint) {
        guard finding, pairing == nil, let identity else { return }
        problem = nil
        let peer = SyncPeer(NWConnection(to: endpoint, using: .tcp), phase: .key)
        pairing = peer
        attach(peer)
        var message = introduction("pair-hello", identity)
        message.protocol = SyncVersion.protocol
        message.dataVersion = SyncVersion.data
        message.commit = peer.handshake.commitment
        do { try peer.send(message) } catch { peer.end(error) }
    }

    func answer(_ accept: Bool) {
        guard let peer = pairing else { return }
        prompt = nil
        do {
            if peer.phase != .confirm { peer.end(); return }
            if !accept {
                try peer.send(SyncMessage(type: "pair-confirm", accept: false), finish: true)
                return
            }
            peer.approved = true
            try peer.send(SyncMessage(type: "pair-confirm", accept: true))
            try finishConfirmation(peer)
        } catch { peer.end(error) }
    }

    private func finishConfirmation(_ peer: SyncPeer) throws {
        guard peer.approved && peer.confirmed else { return }
        prompt = nil
        if !peer.outgoing { peer.phase = .group; return }
        guard let me = identity, let remote = peer.remote, let id = remote.deviceId,
              let name = remote.name, let platform = remote.platform, let key = remote.identityKey
        else { throw LinkError.invalid }
        var roster = group ?? SyncGroup()
        if roster.members.isEmpty {
            try roster.add(me.id, name: self.name, platform: Platform.sync, key: me.publicKey, by: me)
        }
        try roster.add(id, name: name, platform: platform, key: key, by: me)
        peer.proposed = roster
        peer.phase = .done
        try peer.send(SyncMessage(type: "group", groupId: roster.groupId, members: roster.members))
    }

    private func showCode(_ peer: SyncPeer, key: Data, commit: Data, me: SyncIdentity) throws {
        guard let remote = peer.remote, let other = remote.identityKey,
              let id = remote.deviceId, id != me.id, let name = remote.name, remote.platform != nil
        else { throw LinkError.invalid }
        let result = try peer.handshake.pair(role: peer.outgoing ? .initiator : .responder,
                                             peer: key, commit: commit,
                                             initiatorIdentity: peer.outgoing ? me.publicKey : other,
                                             responderIdentity: peer.outgoing ? other : me.publicKey)
        peer.channel = result.channel
        peer.phase = .confirm
        prompt = Prompt(code: result.code, name: name, incoming: !peer.outgoing)
        if peer.outgoing {
            peer.approved = true
            try peer.send(SyncMessage(type: "pair-confirm", accept: true))
        }
    }

    func pair(_ m: SyncMessage, peer: SyncPeer, me: SyncIdentity) throws {
        guard finding, pairing == nil || pairing === peer else { throw LinkError.invalid }
        switch peer.phase {
        case .incoming:
            guard m.type == "pair-hello", m.commit?.count == 32 else { throw LinkError.invalid }
            if !SyncVersion.matches(m) || group != nil {
                let reason = !SyncVersion.matches(m) ? "version" : "already-linked"
                try peer.send(SyncMessage(type: "pair-error", reason: reason), finish: true)
                return
            }
            pairing = peer
            peer.remote = m
            peer.phase = .reveal
            var response = introduction("pair-key", me)
            response.publicKey = peer.handshake.publicKey
            try peer.send(response)
        case .key:
            if m.type == "pair-error" {
                throw m.reason == "version" ? LinkError.version("the other device") : LinkError.linked
            }
            guard m.type == "pair-key", let key = m.publicKey else { throw LinkError.invalid }
            peer.remote = m
            try peer.send(SyncMessage(type: "pair-reveal", publicKey: peer.handshake.publicKey))
            try showCode(peer, key: key, commit: peer.handshake.commitment, me: me)
        case .reveal:
            guard m.type == "pair-reveal", let key = m.publicKey, let commit = peer.remote?.commit else {
                throw LinkError.invalid
            }
            try showCode(peer, key: key, commit: commit, me: me)
        case .confirm:
            guard m.type == "pair-confirm", !peer.confirmed else { throw LinkError.invalid }
            guard m.accept == true else { throw LinkError.declined }
            peer.confirmed = true
            try finishConfirmation(peer)
        case .group:
            guard group == nil, m.type == "group", let id = m.groupId, let members = m.members,
                  let inviter = peer.remoteID, let key = peer.remote?.identityKey else { throw LinkError.invalid }
            let roster = SyncGroup(groupId: id, members: members)
            try roster.checkInvitation(to: me, from: inviter, key: key)
            try persist(roster)
            let previous = peer.onEnd
            peer.onEnd = { [weak self] error in
                previous?(error)
                self?.restart()
            }
            try peer.send(SyncMessage(type: "pair-done"), finish: true)
        case .done:
            guard m.type == "pair-done", let roster = peer.proposed else { throw LinkError.invalid }
            var updated = group ?? roster
            guard updated.groupId == roster.groupId else { throw LinkError.invalid }
            updated.merge(roster.members)
            try persist(updated)
            if let id = peer.remoteID, case .hostPort(let host, _) = peer.connection.endpoint {
                var addresses = defaults.dictionary(forKey: "sync.addresses") as? [String: String] ?? [:]
                addresses[id.uuidString] = String(describing: host)
                defaults.set(addresses, forKey: "sync.addresses")
            }
            peer.end()
            restart()
        default: throw LinkError.invalid
        }
    }
}
