import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class SyncTests: XCTestCase {
    private func peer() throws -> (ModelContext, SyncStore) {
        let container = try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self, SyncMeta.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        return (context, SyncStore(context: context, device: UUID()))
    }

    private func send(_ a: SyncStore, _ b: SyncStore) throws {
        let inventory = try SyncInventory(b.refresh())
        let data = try Backup.encoder.encode(SyncBatch(a.refresh(), missingFrom: inventory))
        try b.receive(Backup.decoder.decode(SyncBatch.self, from: data).changes)
    }

    func testAllKindsAndDeletion() throws {
        let (left, a) = try peer()
        let (right, b) = try peer()
        let record = CaughtRecord(pokemonID: 1, game: .scarlet, method: nil)
        left.insert(record)
        left.insert(Hunt(pokemonID: 4, game: .scarlet, method: .randomEncounter, settings: HuntSettings()))
        left.insert(RoutePlan(file: PlanFile(title: "Route", game: "scarlet", steps: [])))
        let original = try a.refresh()
        XCTAssertEqual(original.count, 3)
        try send(a, b)
        XCTAssertEqual(try b.refresh().mapValues(\.version), original.mapValues(\.version))
        left.delete(record)
        try send(a, b)
        try b.receive(Array(original.values))
        XCTAssertEqual(try right.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
        XCTAssertEqual(try b.refresh().values.filter { $0.payload == nil }.count, 1)
        XCTAssertEqual(try right.fetchCount(FetchDescriptor<RoutePlan>()), 1)
    }

    func testCounterJoinAndReplay() throws {
        let (left, a) = try peer()
        let (right, b) = try peer()
        let hunt = Hunt(pokemonID: 1, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.slots = [AreaSlot(pokemonID: 1)]
        left.insert(hunt)
        try send(a, b)
        let other = try XCTUnwrap(right.fetch(FetchDescriptor<Hunt>()).first)
        hunt.encounters = 12
        hunt.slots[0].count = 8
        other.encounters = 9
        other.chain = 7
        other.elapsedSeconds = 120
        try send(a, b)
        try send(b, a)
        XCTAssertEqual(other.encounters, 12)
        XCTAssertEqual(other.slots.first?.count, 8)
        XCTAssertEqual(hunt.chain, 7)
        XCTAssertEqual(hunt.elapsedSeconds, 120)
        XCTAssertEqual(try a.refresh().mapValues(\.version), try b.refresh().mapValues(\.version))
    }

    func testKeepBoth() throws {
        let (left, a) = try peer()
        let (right, b) = try peer()
        let r = CaughtRecord(pokemonID: 1, game: .scarlet, method: nil)
        left.insert(r)
        try send(a, b)
        r.notes = "left"
        try XCTUnwrap(right.fetch(FetchDescriptor<CaughtRecord>()).first).notes = "right"
        try send(a, b)
        try send(a, b)
        let meta = try XCTUnwrap(right.fetch(FetchDescriptor<SyncMeta>()).first)
        XCTAssertEqual(try meta.conflicts.count, 1)
        try b.resolve(XCTUnwrap(meta.conflicts.first), choice: .both)
        XCTAssertNil(meta.pending)
        try send(b, a)
        let records = try left.fetch(FetchDescriptor<CaughtRecord>())
        XCTAssertEqual(Set(records.map(\.notes)), ["left", "right"])
        XCTAssertEqual(Set(records.map(\.id)).count, 2)
    }

    func testEditVersusDeletion() throws {
        let (left, a) = try peer()
        let (right, b) = try peer()
        let r = CaughtRecord(pokemonID: 1, game: .scarlet, method: nil)
        left.insert(r)
        try send(a, b)
        left.delete(r)
        try XCTUnwrap(right.fetch(FetchDescriptor<CaughtRecord>()).first).notes = "keep?"
        try send(a, b)
        let meta = try XCTUnwrap(right.fetch(FetchDescriptor<SyncMeta>()).first)
        let deletion = try XCTUnwrap(meta.conflicts.first)
        XCTAssertEqual(try right.fetchCount(FetchDescriptor<CaughtRecord>()), 1)
        try b.resolve(deletion, choice: .other)
        XCTAssertEqual(try right.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
        XCTAssertThrowsError(try b.resolve(deletion, choice: .local))
    }

    func testIncrementalSyncAndForwarding() throws {
        let (left, a) = try peer()
        let (_, b) = try peer()
        let (right, c) = try peer()
        let r = CaughtRecord(pokemonID: 1, game: .scarlet, method: nil)
        left.insert(r)
        try send(a, b)
        try send(b, c)
        XCTAssertTrue(try SyncBatch(a.refresh(), missingFrom: SyncInventory(c.refresh())).changes.isEmpty)
        left.delete(r)
        try send(a, b)
        try send(b, c)
        XCTAssertTrue(try SyncBatch(c.refresh(), missingFrom: SyncInventory(a.refresh())).changes.isEmpty)
        XCTAssertEqual(try right.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
    }

    func testMalformedBatchRollsBack() throws {
        let (left, a) = try peer()
        let (right, b) = try peer()
        left.insert(CaughtRecord(pokemonID: 1, game: .scarlet, method: nil))
        let valid = try XCTUnwrap(a.refresh().values.first)
        var malformed = valid
        malformed.id = UUID()
        XCTAssertThrowsError(try b.receive([valid, malformed]))
        XCTAssertEqual(try right.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
        XCTAssertTrue(try b.refresh().isEmpty)
    }

    func testKeepLocalPlan() throws {
        let (left, a) = try peer()
        let (right, b) = try peer()
        let plan = RoutePlan(file: PlanFile(title: "Route", game: "scarlet", steps: []))
        left.insert(plan)
        try send(a, b)
        plan.checked = ["A"]
        try XCTUnwrap(right.fetch(FetchDescriptor<RoutePlan>()).first).checked = ["B"]
        try send(a, b)
        let meta = try XCTUnwrap(right.fetch(FetchDescriptor<SyncMeta>()).first)
        let remote = try XCTUnwrap(meta.conflicts.first)
        XCTAssertThrowsError(try b.resolve(remote, choice: .both))
        try b.resolve(remote, choice: .local)
        try send(b, a)
        XCTAssertEqual(plan.checked, ["B"])
        XCTAssertNil(meta.pending)
    }
}
