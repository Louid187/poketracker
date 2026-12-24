import SwiftData
import XCTest
@testable import PokeTracker

/// The catch page, the timeline and EVs (0.9.0).
final class CatchPageTests: XCTestCase {
    /// The usual worked example: a level 78 Garchomp, Adamant.
    private let garchomp = CatchDetails(level: 78, nature: "adamant", ivs: [24, 12, 30, 16, 23, 5], evs: [74, 190, 91, 48, 84, 23])

    func testOwnStats() {
        XCTAssertEqual(garchomp.stats(of: 445, in: .platinum), [289, 278, 193, 135, 171, 171])
        var d = garchomp
        d.evs = []
        XCTAssertLessThan(d.stats(of: 445, in: .platinum)![1], 278, "EVs left out count as 0")
        d.setIV(2, nil, max: 31)
        XCTAssertNil(d.stats(of: 445, in: .platinum), "one IV missing")
        d = garchomp; d.level = nil
        XCTAssertNil(d.stats(of: 445, in: .platinum))
        d = garchomp; d.nature = nil
        XCTAssertNil(d.stats(of: 445, in: .platinum))
        XCTAssertNil(garchomp.stats(of: 445, in: .legendsArceus), "stats work differently there")
    }

    func testSetEV() {
        var d = CatchDetails()
        d.setEV(1, 300, max: StatCheck.maxEV(.scarlet))
        XCTAssertEqual(d.evs, [-1, 252, -1, -1, -1, -1])
        XCTAssertEqual(d.summary, "EVs")
        d.setEV(1, nil, max: 252)
        XCTAssertTrue(d.isEmpty)
    }

    @MainActor func testEVsInBackupAndSync() throws {
        let r = CaughtRecord(pokemonID: 445, game: .platinum, method: nil)
        XCTAssertFalse(String(decoding: try Backup.encoder.encode(Backup(hunts: [], shinies: [r]).shinies[0]), as: UTF8.self).contains("\"evs\""))
        r.details = garchomp
        let backup = try Backup.load(Backup(hunts: [], shinies: [r]).data())
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        try backup.restore(into: c.mainContext)
        let copy = try XCTUnwrap(c.mainContext.fetch(FetchDescriptor<CaughtRecord>()).first)
        XCTAssertEqual(copy.details, garchomp)
        // An app from before leaves them out: they stay. Taken out on purpose, they go.
        var dto = backup.shinies[0]
        dto.evs = nil
        dto.apply(to: copy)
        XCTAssertEqual(copy.evs, garchomp.evs)
        dto.cleared = ["evs"]
        dto.apply(to: copy)
        XCTAssertTrue(copy.evs.isEmpty)
    }

    func testOnlyTheLastCatchIsOpen() {
        XCTAssertEqual((0..<3).map { CatchTimeline.isOpen($0, chosen: nil) }, [true, false, false])
        XCTAssertEqual((0..<3).map { CatchTimeline.isOpen($0, chosen: true) }, [true, true, true])
        XCTAssertEqual((0..<3).map { CatchTimeline.isOpen($0, chosen: false) }, [false, false, false])
    }

    func testStoryAndBlocks() {
        let r = CaughtRecord(pokemonID: 4, game: .scarlet, method: .randomEncounter, encounters: 1204, oddsLabel: "1/1365", elapsedSeconds: 3600, huntID: UUID())
        r.evolvedToPokemonID = 6
        r.currentlyInRaw = Location.homeRaw
        let titles = CatchStory.steps(r, huntStarted: r.date.addingTimeInterval(-86_400)).map(\.title)
        XCTAssertEqual(titles, ["Hunt Started", "Caught as \(r.pokemonName)", "Evolved to \(Pokedex.shared.name(6))", "In Pokémon HOME"])
        XCTAssertEqual(CatchPageView.blocks(r).map(\.title), ["Encounters", "Odds", "Chance", "Time"])
        let normal = CaughtRecord(pokemonID: 4, isShiny: false, game: .scarlet, method: nil)
        XCTAssertEqual(CatchStory.steps(normal, huntStarted: nil).map(\.title), ["Caught"])
        XCTAssertTrue(CatchPageView.blocks(normal).isEmpty)
    }

    /// Every field that isn't always on the form can be added.
    func testFormHasEveryField() {
        XCTAssertEqual(Set(CatchDraft.Field.more).union([.profile, .ball, .gender]), Set(CatchDraft.Field.allCases))
    }

    /// What arrived by sync while the form was open stays.
    func testApplyKeepsOtherChanges() {
        let r = CaughtRecord(pokemonID: 4, game: .scarlet, method: nil)
        let start = CatchDraft(r)
        var d = start
        d.nickname = "Ember"
        r.notes = "from another device"
        d.apply(to: r, since: start)
        XCTAssertEqual(r.nickname, "Ember")
        XCTAssertEqual(r.notes, "from another device")
    }
}
