import CryptoKit
import Network
import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class SyncSessionTests: XCTestCase {
    private func identity() -> SyncIdentity { .init(id: UUID(), key: .init()) }

    func testSignedRosterAndRevocation() throws {
        let a = identity(), b = identity(), c = identity()
        var group = SyncGroup()
        try group.add(a.id, name: "A", platform: "ios", key: a.publicKey, by: a)
        try group.add(b.id, name: "B", platform: "ios", key: b.publicKey, by: a)
        try group.checkInvitation(to: b, from: a.id, key: a.publicKey)
        XCTAssertThrowsError(try group.checkInvitation(to: b, from: a.id, key: c.publicKey))
        var copy = group
        try group.add(c.id, name: "C", platform: "ios", key: c.publicKey, by: b)
        copy.merge(group.members)
        XCTAssertEqual(copy.active(c.id)?.identityKey, c.publicKey)
        let old = group
        try group.remove(c.id, by: a)
        copy.merge(group.members)
        copy.merge(old.members)
        XCTAssertNil(copy.active(c.id))
        XCTAssertThrowsError(try copy.add(c.id, name: "C", platform: "ios", key: c.publicKey, by: a))
        let replacement = identity()
        try group.add(c.id, name: "C", platform: "ios", key: replacement.publicKey, by: b)
        copy.merge(group.members)
        XCTAssertEqual(copy.active(c.id)?.identityKey, replacement.publicKey)
        var stranger = SyncGroup()
        try stranger.add(c.id, name: "Stranger", platform: "ios", key: c.publicKey, by: c)
        copy.merge(stranger.members)
        XCTAssertEqual(copy.active(c.id)?.identityKey, replacement.publicKey)
    }

    func testUpgradeExistingStore() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let config = ModelConfiguration(url: url)
        let id = UUID()
        do {
            let old = try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, configurations: config)
            let context = ModelContext(old)
            let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
            hunt.id = id
            hunt.encounters = 93
            context.insert(hunt)
            context.insert(CaughtRecord(pokemonID: 25, game: .scarlet, method: nil, huntID: id))
            context.insert(RoutePlan(file: PlanFile(title: "Plan", game: "scarlet", steps: [])))
            try context.save()
        }
        let upgraded = try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self, SyncMeta.self,
                                          configurations: config)
        let context = ModelContext(upgraded)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Hunt>()).first?.encounters, 93)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CaughtRecord>()).first?.huntID, id)
        XCTAssertEqual(try SyncStore(context: context, device: UUID()).refresh().count, 3)
    }

    private func device() throws -> SyncService {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let service = SyncService(defaults: defaults)
        let me = identity()
        let container = try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self, SyncMeta.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        service.configure(context)
        service.identity = me
        service.finding = true
        service.store = SyncStore(context: context, device: me.id)
        return service
    }

    private func peer(_ service: SyncService, _ phase: SyncPeer.Phase) -> SyncPeer {
        let peer = SyncPeer(NWConnection(host: "127.0.0.1", port: 47652, using: .tcp), phase: phase)
        service.peers[peer.id] = peer
        return peer
    }

    func testPairAuthenticateAndSyncBothWays() throws {
        let a = try device(), b = try device()
        let me = try XCTUnwrap(a.identity)
        var ab: [Data] = [], ba: [Data] = []
        var left = peer(a, .key), right = peer(b, .incoming)
        func wire() {
            left.transmit = { ab.append($0) }
            right.transmit = { ba.append($0) }
        }
        func deliver(_ frame: Data, _ target: SyncService, _ peer: SyncPeer) throws {
            XCTAssertEqual(try SyncFrame.length(frame.prefix(4)), frame.count - 4)
            let body = Data(frame.dropFirst(4))
            try target.receive(try peer.channel?.open(body) ?? body, from: peer)
        }
        func drain() throws {
            for _ in 0..<32 {
                if ab.isEmpty && ba.isEmpty { return }
                if !ab.isEmpty { try deliver(ab.removeFirst(), b, right) }
                if !ba.isEmpty { try deliver(ba.removeFirst(), a, left) }
            }
            XCTFail("Unexpected message loop")
        }
        wire()
        a.pairing = left
        try left.send(SyncMessage(type: "pair-hello", protocol: 4, dataVersion: 4, deviceId: me.id,
                                  name: "A", platform: "ios", appVersion: "0.4.0", identityKey: me.publicKey,
                                  commit: left.handshake.commitment))
        try drain()
        XCTAssertNotNil(a.prompt)
        XCTAssertEqual(a.prompt?.code, b.prompt?.code)
        XCTAssertNil(b.group)
        b.answer(true)
        try drain()
        XCTAssertEqual(a.group?.tag, b.group?.tag)
        XCTAssertEqual(a.group?.members.count, 2)
        a.pairing = nil
        b.pairing = nil
        a.finding = false
        b.finding = false
        left = peer(a, .hello)
        right = peer(b, .incoming)
        wire()
        let record = CaughtRecord(pokemonID: 1, game: .scarlet, method: nil)
        a.context?.insert(record)
        try left.hello(me, group: XCTUnwrap(a.group))
        try drain()
        XCTAssertEqual(a.online.count, 1)
        XCTAssertEqual(b.online.count, 1)
        let other = try XCTUnwrap(b.context?.fetch(FetchDescriptor<CaughtRecord>()).first)
        XCTAssertEqual(record.id, other.id)
        other.notes = "From B"
        b.tick()
        try drain()
        XCTAssertEqual(record.notes, "From B")
        a.context?.delete(record)
        a.tick()
        try drain()
        XCTAssertEqual(try b.context?.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
    }
}
