import SwiftData
import XCTest
@testable import PokeTracker

/// Collector details, balls on wishes and the share card, battle details in live sync (0.8.5).
@MainActor
final class Release085Tests: XCTestCase {
    private func record(_ a: LiveSyncTests.Device) throws -> CaughtRecord {
        try XCTUnwrap(a.context.fetch(FetchDescriptor<CaughtRecord>()).first)
    }

    func testData() {
        let r = Ribbons.shared
        XCTAssertEqual(r.marks.count, 53)
        XCTAssertEqual(r.ribbons.count, 109)
        let games = Set(Game.allCases.map(\.rawValue))
        for m in r.marks { XCTAssertTrue(games.isSuperset(of: m.games), m.id) }
        XCTAssertEqual(r.markName("rare"), "Rare Mark")
    }

    func testOnlyWhatTheGameHas() {
        func fields(_ g: Game, _ l: Location? = nil) -> Set<CollectorDetails.Field> {
            let s = CollectorScope(game: g, location: l ?? .game(g))
            return Set(CollectorDetails.Field.allCases.filter(s.has))
        }
        let always: Set<CollectorDetails.Field> = [.place, .trainer, .trainerID, .language]
        XCTAssertEqual(fields(.crystal), always)
        XCTAssertEqual(fields(.soulSilver), always.union([.ribbons]))
        XCTAssertEqual(fields(.letsGoEevee), always.union([.size]))
        XCTAssertEqual(fields(.sword), always.union([.ribbons, .marks]))
        XCTAssertEqual(fields(.legendsArceus), always.union([.ribbons, .alpha]))
        XCTAssertEqual(fields(.scarlet), always.union([.ribbons, .marks, .teraType, .size]))
        XCTAssertEqual(fields(.legendsZA), always.union([.ribbons, .size, .alpha]))
        XCTAssertTrue(fields(.legendsArceus, .game(.violet)).isSuperset(of: [.marks, .teraType, .size, .alpha]))
        XCTAssertEqual(CollectorScope(game: .legendsZA, location: .game(.legendsZA)).sizes(), ["XS", "S", "M", "L", "XL"])
        XCTAssertFalse(CollectorScope(game: .sword, location: .game(.sword)).marks().contains { $0.id == "titan" })
        XCTAssertEqual(CollectorScope(game: .ruby, location: .home).ribbons().count, 109)
        XCTAssertTrue(CollectorScope(game: .ruby, location: .game(.ruby)).ribbons().allSatisfy { $0.generation == 3 })
    }

    func testFormKeepsAndClears() throws {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        CatchDraft(r).apply(to: r)
        XCTAssertNil(r.savedCollector)
        var d = CatchDraft(r)
        d.collector.markSet = ["rare", "dusk"]
        d.collector.teraType = "fire"
        d.collector.trainerID = TrainerInfo.cleanID("ID 012345678")
        XCTAssertEqual(d.collector.trainerID, "012345")
        XCTAssertEqual(d.collector.summary, "Dusk Mark · Rare Mark")
        XCTAssertEqual(d.record()?.collector, d.collector)
        XCTAssertTrue(d.isFilled(.collector))
        d.apply(to: r)
        XCTAssertEqual(r.collector, d.collector)
        d.collector = CollectorDetails()
        d.apply(to: r)
        XCTAssertEqual(r.savedCollector, CollectorDetails())
    }

    func testBackup() throws {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        let plain = String(decoding: try Backup.encoder.encode(Backup(hunts: [], shinies: [r]).shinies[0]), as: UTF8.self)
        XCTAssertFalse(plain.contains("collector") || plain.contains("cleared"))
        r.collector = CollectorDetails(marks: ["rare"], alpha: true, place: "Area Zero", language: "ja")
        let wish = Wish(pokemonID: 25)
        wish.ball = "dive-ball"
        let p = GameProfile(game: .scarlet, name: "")
        p.trainer = TrainerInfo(name: "Red", id: "000123", language: "en")
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        try Backup.load(Backup(hunts: [], shinies: [r], profiles: [p], wishes: [wish]).data()).restore(into: c.mainContext)
        XCTAssertEqual(try c.mainContext.fetch(FetchDescriptor<CaughtRecord>()).first?.collector, r.collector)
        XCTAssertEqual(try c.mainContext.fetch(FetchDescriptor<Wish>()).first?.ball, "dive-ball")
        XCTAssertEqual(try c.mainContext.fetch(FetchDescriptor<GameProfile>()).first?.trainer, p.trainer)
    }

    /// Battle details never arrived on the other device before 0.8.5, and the two kept answering each other.
    func testDetailsArriveInLiveSync() throws {
        let a = try LiveSyncTests.Device(), b = try LiveSyncTests.Device()
        let mine = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        mine.details = CatchDetails(level: 50, nature: "jolly", ability: 9, heldItem: 213, moves: [85], ivs: [31, -1, 31, 31, 31, 0])
        mine.collector = CollectorDetails(marks: ["rare"], teraType: "fire")
        a.context.insert(mine)
        try a.context.save()
        try a.send(b)
        let other = try record(b)
        XCTAssertEqual(other.details, mine.details)
        XCTAssertEqual(other.collector, mine.collector)
        let settled = try b.store.refresh().values.first?.version
        XCTAssertEqual(settled, try a.store.refresh().values.first?.version, "nothing to answer")

        // Taken out on one device, gone on the other, and back again.
        other.details.heldItem = nil
        other.details.moves = []
        other.collector = CollectorDetails()
        try b.context.save()
        try b.send(a)
        XCTAssertNil(mine.heldItemID)
        XCTAssertEqual(mine.moveIDs, [])
        XCTAssertEqual(mine.level, 50)
        XCTAssertTrue(mine.collector.isEmpty)
        XCTAssertEqual(try a.store.refresh().values.first?.version, try b.store.refresh().values.first?.version)
        mine.details.heldItem = 213
        try a.context.save()
        try a.send(b)
        XCTAssertEqual(other.heldItemID, 213)
        XCTAssertEqual(other.clearedDetails, ["moves"])
    }

    func testOlderAppLeavesThemOut() throws {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        r.level = 50
        r.collector = CollectorDetails(size: "XXXL")
        var dto = Backup(hunts: [], shinies: [r]).shinies[0]
        (dto.level, dto.collector) = (nil, nil)
        dto.apply(to: r)
        XCTAssertEqual(r.level, 50)
        XCTAssertEqual(r.collector.size, "XXXL")
    }

    func testWishAndProfileSync() throws {
        let a = try LiveSyncTests.Device(), b = try LiveSyncTests.Device()
        let wish = Wish(pokemonID: 133), p = GameProfile(game: .scarlet, name: "")
        wish.ball = "dive-ball"
        p.trainer.name = "Red"
        a.context.insert(wish)
        a.context.insert(p)
        try a.context.save()
        try a.send(b)
        let w = try XCTUnwrap(b.context.fetch(FetchDescriptor<Wish>()).first)
        let q = try XCTUnwrap(b.context.fetch(FetchDescriptor<GameProfile>()).first)
        XCTAssertEqual(w.ball, "dive-ball")
        XCTAssertEqual(q.trainer.name, "Red")
        w.ball = nil
        q.trainer = TrainerInfo()
        try b.context.save()
        try b.send(a)
        XCTAssertNil(wish.ball)
        XCTAssertTrue(p.trainer.isEmpty)
    }

    func testWishBall() {
        let wish = Wish(pokemonID: 25, game: .violet)
        wish.createdAt = Date(timeIntervalSinceNow: -100)
        wish.ball = "dive-ball"
        let r = CaughtRecord(pokemonID: 25, game: .violet, method: nil)
        r.ballRaw = "poke-ball"
        XCTAssertNil(wish.fulfilment(in: [r]))
        XCTAssertEqual(Wish.ball(for: 25, in: .violet, wishes: [wish], records: [r]), "dive-ball")
        XCTAssertNil(Wish.ball(for: 25, in: .sword, wishes: [wish], records: [r]))
        XCTAssertNil(Wish.ball(for: 26, in: .violet, wishes: [wish], records: [r]))
        r.ballRaw = "dive-ball"
        XCTAssertEqual(wish.fulfilment(in: [r])?.id, r.id)
        XCTAssertNil(Wish.ball(for: 25, in: .violet, wishes: [wish], records: [r]))
    }

    func testFilters() throws {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil), plain = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        r.collector = CollectorDetails(marks: ["rare"], ribbons: ["effort"], size: "XXXL", teraType: "fire", alpha: true)
        for set in [{ $0.marks = ["rare"] }, { $0.ribbons = ["effort", "world"] }, { $0.sizes = ["XXXL"] }, { $0.teraTypes = ["fire"] },
                    { $0.isAlpha = true }] as [(inout CollectionFilter) -> Void] {
            var f = CollectionFilter()
            set(&f)
            XCTAssertEqual(f.activeCount, 1)
            XCTAssertTrue(f.hasRecordFilters && f.matches(r) && !f.matches(plain))
            XCTAssertEqual(try JSONDecoder().decode(CollectionFilter.self, from: JSONEncoder().encode(f)), f)
        }
        var none = CollectionFilter()
        none.marks = [CollectionFilter.notSet]
        XCTAssertTrue(!none.matches(r) && none.matches(plain))
    }

    func testShareCardWithBall() throws {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        let without = try Data(contentsOf: XCTUnwrap(ShareCard.render(r, sprite: nil, pixel: false)))
        let ball = try XCTUnwrap(UIImage(data: without))
        let with = try Data(contentsOf: XCTUnwrap(ShareCard.render(r, sprite: nil, pixel: false, ball: ball)))
        XCTAssertNotEqual(with, without)
    }
}
