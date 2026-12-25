import CryptoKit
import Foundation
import Network

struct SyncMessage: Codable {
    var type: String
    var `protocol`: Int?
    var dataVersion: Int?
    var deviceId: UUID?
    var name: String?
    var platform: String?
    var appVersion: String?
    var identityKey: Data?
    var commit: Data?
    var publicKey: Data?
    var accept: Bool?
    var reason: String?
    var groupId: UUID?
    var members: [SyncMember]?
    var groupTag: String?
    var ephemeralKey: Data?
    var nonce: Data?
    var sig: Data?
    var member: SyncMember?
}

struct SyncSummary: Codable {
    var type = "summary"
    let members: [SyncMember]
    let items: [String: VersionVector]
    let tombstones: [String: VersionVector]
    /// Kinds added since protocol 4 that this device knows; missing = none.
    var kinds: [String]?
}

@MainActor
final class SyncPeer: Identifiable {
    enum Phase { case incoming, key, reveal, confirm, group, done, hello, auth, summary, live }
    let id = UUID()
    let connection: NWConnection
    let outgoing: Bool
    var phase: Phase
    let handshake = SyncHandshake()
    var channel: SyncChannel?
    var remote: SyncMessage?
    var localHello = Data()
    var localNonce = Data()
    var transcript = Data()
    var proposed: SyncGroup?
    var approved = false
    var confirmed = false
    var inventory = SyncInventory()
    var lastReceived = Date()
    var lastSent = Date()
    var closed = false
    var waiting = 0
    // Tests can supply an in-memory framed transport without opening a socket.
    var transmit: ((Data) -> Void)?
    var onMessage: ((Data) throws -> Void)?
    var onEnd: ((Error?) -> Void)?
    var remoteID: UUID? { remote?.deviceId }

    init(_ connection: NWConnection, phase: Phase) {
        self.connection = connection
        self.phase = phase
        self.outgoing = phase != .incoming
    }

    func finishAfterSend() {
        onMessage = nil
        onEnd = nil
        Task {
            try? await Task.sleep(for: .seconds(3))
            self.end()
        }
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                switch state {
                case .failed, .cancelled: self?.end(LinkError.unavailable)
                default: break
                }
            }
        }
        connection.start(queue: .main)
        read(4, header: true)
    }

    func end(_ error: Error? = nil) {
        guard !closed else { return }
        closed = true
        connection.cancel()
        onEnd?(error)
        onMessage = nil
        onEnd = nil
    }

    private func read(_ count: Int, header: Bool) {
        connection.receive(minimumIncompleteLength: count, maximumLength: count) { [weak self] data, _, _, _ in
            Task { @MainActor in
                guard let self, !self.closed else { return }
                guard let data, data.count == count else { return self.end(LinkError.unavailable) }
                do {
                    if header {
                        self.read(try SyncFrame.length(data), header: false)
                    } else {
                        let decoded = try self.channel?.open(data) ?? data
                        try self.onMessage?(decoded)
                        self.lastReceived = Date()
                        if !self.closed { self.read(4, header: true) }
                    }
                } catch { self.end(error) }
            }
        }
    }

    @discardableResult
    func send(_ message: some Encodable, finish: Bool = false) throws -> Data {
        let data = try Backup.encoder.encode(message)
        try sendBytes(data, finish: finish)
        return data
    }

    func sendBytes(_ data: Data, finish: Bool = false) throws {
        guard !closed, waiting < 64 else { throw LinkError.unavailable }
        let frame = try channel?.frame(data) ?? SyncFrame.wrap(data)
        lastSent = Date()
        if let transmit { transmit(frame); return }
        waiting += 1
        connection.send(content: frame, completion: .contentProcessed { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                self.waiting -= 1
                if error != nil { self.end(LinkError.unavailable) }
                else if finish { self.end() }
            }
        })
    }

    func hello(_ identity: SyncIdentity, group: SyncGroup) throws {
        localNonce = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        localHello = try send(SyncMessage(type: "hello", protocol: SyncVersion.protocol, dataVersion: SyncVersion.data, deviceId: identity.id,
                                          groupTag: group.tag, ephemeralKey: handshake.publicKey, nonce: localNonce))
    }

    static func checkVersion(_ message: SyncMessage, name: String) throws {
        guard SyncVersion.matches(message) else { throw LinkError.version(name) }
    }

    func authenticate(_ message: SyncMessage, bytes: Data, identity: SyncIdentity, group: SyncGroup) throws {
        guard message.type == "hello", let id = message.deviceId, id != identity.id,
              message.groupTag == group.tag, let key = message.ephemeralKey, let nonce = message.nonce
        else { throw LinkError.invalid }
        try Self.checkVersion(message, name: group.active(id)?.name ?? "the other device")
        remote = message
        if !outgoing { try hello(identity, group: group) }
        channel = try handshake.session(role: outgoing ? .initiator : .responder, peer: key,
                                        initiatorNonce: outgoing ? localNonce : nonce,
                                        responderNonce: outgoing ? nonce : localNonce)
        let hellos = outgoing ? localHello + bytes : bytes + localHello
        transcript = Data("poketracker session".utf8) + Data(SHA256.hash(data: hellos))
        phase = .auth
        try send(SyncMessage(type: "auth", deviceId: identity.id, sig: identity.key.signature(for: transcript),
                             member: group.active(identity.id)))
    }

    func verify(_ message: SyncMessage, group: SyncGroup) throws -> SyncGroup {
        guard message.type == "auth", let id = remoteID, message.deviceId == id,
              let sig = message.sig else { throw LinkError.invalid }
        var verified = group
        if let member = message.member, member.id == id, member.removed == nil { verified.merge([member]) }
        guard let member = verified.active(id), member.verifies(sig, transcript) else { throw LinkError.invalid }
        return verified
    }
}
