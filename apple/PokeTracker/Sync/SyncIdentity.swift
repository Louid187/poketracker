import CryptoKit
import Foundation
import Security

enum LinkError: LocalizedError {
    case keychain, invalid, version(String), linked, declined, timeout, unavailable
    var errorDescription: String? {
        switch self {
        case .keychain: "Couldn’t access the device key. Unlock your iPhone and try again."
        case .invalid: "Couldn’t verify this device."
        case .version(let name): "Update PokeTracker on \(name)."
        case .linked: "Unlink the other device from its group first."
        case .declined: "Link cancelled."
        case .timeout: "Connection timed out."
        case .unavailable: "Couldn’t connect. Check the address and local network access."
        }
    }
}

struct SyncIdentity {
    let id: UUID
    let key: Curve25519.Signing.PrivateKey
    var publicKey: Data { key.publicKey.rawRepresentation }

    static func load(rotate: Bool = false) throws -> Self {
        let defaults = UserDefaults.standard
        let id = defaults.string(forKey: "sync.device").flatMap(UUID.init(uuidString:)) ?? UUID()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.louid.poketracker.sync",
            kSecAttrAccount as String: id.uuidString
        ]
        var result: CFTypeRef?
        var read = query
        read[kSecReturnData as String] = true
        let status = SecItemCopyMatching(read as CFDictionary, &result)
        if !rotate, status == errSecSuccess, let bytes = result as? Data {
            return try Self(id: id, key: .init(rawRepresentation: bytes))
        }
        guard status == errSecItemNotFound || (rotate && status == errSecSuccess) else {
            throw LinkError.keychain
        }
        let key = Curve25519.Signing.PrivateKey()
        let values: [String: Any] = [
            kSecValueData as String: key.rawRepresentation,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let saved = status == errSecSuccess
            ? SecItemUpdate(query as CFDictionary, values as CFDictionary)
            : SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil)
        guard saved == errSecSuccess else { throw LinkError.keychain }
        defaults.set(id.uuidString, forKey: "sync.device")
        return Self(id: id, key: key)
    }
}

struct SyncMember: Codable, Identifiable, Equatable {
    struct Removal: Codable, Equatable {
        let at: Date
        let by: UUID
        let identityKey: Data
        let sig: Data
    }

    var id: UUID { deviceId }
    let deviceId: UUID
    let name: String
    let platform: String
    let identityKey: Data
    let addedAt: Date
    let addedBy: UUID
    let cert: Data
    var removed: Removal?
    var server: Bool?
    var address: String?

    func verifies(_ signature: Data, _ data: Data) -> Bool {
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: identityKey) else { return false }
        return key.isValidSignature(signature, for: data)
    }
}

struct SyncGroup: Codable, Equatable {
    var groupId = UUID()
    var members: [SyncMember] = []

    var tag: String {
        SHA256.hash(data: Data(("poketracker group tag" + groupId.uuidString).utf8))
            .prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    func active(_ id: UUID) -> SyncMember? {
        members.first { $0.id == id && $0.removed == nil }
    }

    private func message(_ action: String, _ id: UUID, _ key: Data) -> Data {
        Data(("poketracker " + action + groupId.uuidString + id.uuidString).utf8) + key
    }

    mutating func add(_ id: UUID, name: String, platform: String, key: Data, by signer: SyncIdentity) throws {
        guard (members.isEmpty && id == signer.id && key == signer.publicKey)
                || active(signer.id)?.identityKey == signer.publicKey,
              active(id) == nil, key.count == 32, !members.contains(where: { $0.identityKey == key })
        else { throw LinkError.invalid }
        let cert = try signer.key.signature(for: message("member", id, key))
        let previous = members.first { $0.id == id }
        let date = max(Date(), previous?.addedAt.addingTimeInterval(1) ?? .distantPast)
        members.removeAll { $0.id == id }
        members.append(SyncMember(deviceId: id, name: name, platform: platform, identityKey: key,
                                  addedAt: date, addedBy: signer.id, cert: cert))
    }

    mutating func remove(_ id: UUID, by signer: SyncIdentity) throws {
        guard active(signer.id)?.identityKey == signer.publicKey,
              let i = members.firstIndex(where: { $0.id == id && $0.removed == nil })
        else { throw LinkError.invalid }
        let key = members[i].identityKey
        let sig = try signer.key.signature(for: message("remove", id, key))
        members[i].removed = .init(at: Date(), by: signer.id, identityKey: key, sig: sig)
    }

    /// The pairing code authenticates the inviter. Verify our certificate before accepting its roster.
    func checkInvitation(to me: SyncIdentity, from id: UUID, key: Data) throws {
        guard Set(members.map(\.id)).count == members.count,
              Set(members.map(\.identityKey)).count == members.count,
              let inviter = active(id), inviter.identityKey == key, id != me.id,
              let mine = active(me.id), mine.identityKey == me.publicKey, mine.addedBy == id,
              inviter.verifies(mine.cert, message("member", me.id, mine.identityKey))
        else { throw LinkError.invalid }
    }

    mutating func merge(_ incoming: [SyncMember]) {
        // Process revocations before accepting introductions. Repeat for multi-hop introductions.
        for _ in 0...incoming.count {
            let before = members
            for entry in incoming {
                guard let removal = entry.removed, let signer = active(removal.by),
                      let i = members.firstIndex(where: { $0.id == entry.id && $0.removed == nil }),
                      members[i].identityKey == removal.identityKey,
                      signer.verifies(removal.sig, message("remove", entry.id, removal.identityKey)) else { continue }
                members[i].removed = removal
            }
            for entry in incoming where entry.removed == nil && active(entry.id) == nil {
                guard let signer = active(entry.addedBy), entry.identityKey.count == 32,
                      !members.contains(where: { $0.identityKey == entry.identityKey }),
                      signer.verifies(entry.cert, message("member", entry.id, entry.identityKey)) else { continue }
                if let old = members.first(where: { $0.id == entry.id }), entry.addedAt <= old.addedAt { continue }
                members.removeAll { $0.id == entry.id }
                members.append(entry)
            }
            if members == before { break }
        }
    }
}
