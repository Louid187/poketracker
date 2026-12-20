import CryptoKit
import Foundation

enum ChannelError: Error {
    case invalidLength, invalidCommitment, invalidHandshake, exhausted
}

enum SyncFrame {
    static let maximum = 16 * 1024 * 1024

    static func length(_ header: Data) throws -> Int {
        guard header.count == 4 else { throw ChannelError.invalidLength }
        let size = header.reduce(0) { ($0 << 8) | Int($1) }
        guard (1...maximum).contains(size) else { throw ChannelError.invalidLength }
        return size
    }

    static func wrap(_ payload: Data) throws -> Data {
        guard (1...maximum).contains(payload.count) else { throw ChannelError.invalidLength }
        return withUnsafeBytes(of: UInt32(payload.count).bigEndian) { Data($0) } + payload
    }
}

/// One instance per connection. Never reuse an ephemeral key on reconnect.
final class SyncHandshake {
    private let key = Curve25519.KeyAgreement.PrivateKey()
    private var consumed = false
    var publicKey: Data { key.publicKey.rawRepresentation }
    var commitment: Data { Data(SHA256.hash(data: publicKey)) }

    enum Role { case initiator, responder }

    func pair(role: Role, peer: Data, commit: Data, initiatorIdentity: Data,
              responderIdentity: Data) throws -> (code: String, channel: SyncChannel) {
        guard initiatorIdentity.count == 32, responderIdentity.count == 32,
              initiatorIdentity != responderIdentity else { throw ChannelError.invalidHandshake }
        let reveal = role == .initiator ? publicKey : peer
        guard Data(SHA256.hash(data: reveal)) == commit else { throw ChannelError.invalidCommitment }
        let shared = try secret(peer)
        let info = Data("poketracker pair code".utf8) + initiatorIdentity + responderIdentity
        let digits = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: commit,
                                                     sharedInfo: info, outputByteCount: 32)
        let value = digits.withUnsafeBytes { bytes in
            bytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        }
        let channel = SyncChannel(role: role, shared: shared, salt: commit,
                                  forward: "pair a2b", reverse: "pair b2a")
        return (String(format: "%06u", value % 1_000_000), channel)
    }

    func session(role: Role, peer: Data, initiatorNonce: Data, responderNonce: Data) throws -> SyncChannel {
        guard initiatorNonce.count == 16, responderNonce.count == 16 else { throw ChannelError.invalidHandshake }
        return try SyncChannel(role: role, shared: secret(peer), salt: initiatorNonce + responderNonce,
                               forward: "sync i2r", reverse: "sync r2i")
    }

    private func secret(_ peer: Data) throws -> SharedSecret {
        guard !consumed, peer != publicKey else { throw ChannelError.invalidHandshake }
        consumed = true
        let other = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peer)
        return try key.sharedSecretFromKeyAgreement(with: other)
    }
}

/// Access serially. A framing or authentication failure ends the connection.
final class SyncChannel {
    private let sendKey: SymmetricKey
    private let receiveKey: SymmetricKey
    private var sent: UInt64 = 0
    private var received: UInt64 = 0

    fileprivate init(role: SyncHandshake.Role, shared: SharedSecret, salt: Data,
                     forward: String, reverse: String) {
        func derive(_ label: String) -> SymmetricKey {
            shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt,
                                           sharedInfo: Data(label.utf8), outputByteCount: 32)
        }
        sendKey = derive(role == .initiator ? forward : reverse)
        receiveKey = derive(role == .initiator ? reverse : forward)
    }

    private func nonce(_ counter: UInt64) throws -> ChaChaPoly.Nonce {
        guard counter < UInt64.max else { throw ChannelError.exhausted }
        let tail = withUnsafeBytes(of: counter.bigEndian) { Data($0) }
        return try ChaChaPoly.Nonce(data: Data(count: 4) + tail)
    }

    func frame(_ plaintext: Data) throws -> Data {
        guard plaintext.count <= SyncFrame.maximum - 16 else { throw ChannelError.invalidLength }
        let sealed = try ChaChaPoly.seal(plaintext, using: sendKey, nonce: nonce(sent))
        sent += 1
        return try SyncFrame.wrap(sealed.ciphertext + sealed.tag)
    }

    func open(_ payload: Data) throws -> Data {
        guard (16...SyncFrame.maximum).contains(payload.count) else { throw ChannelError.invalidLength }
        let box = try ChaChaPoly.SealedBox(nonce: nonce(received), ciphertext: payload.dropLast(16),
                                           tag: payload.suffix(16))
        let data = try ChaChaPoly.open(box, using: receiveKey)
        received += 1
        return data
    }
}
