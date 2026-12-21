import SwiftUI
import XCTest
@testable import PokeTracker

final class BoxTests: XCTestCase {
    func testBoxesHoldThirtyInDexOrder() {
        let boxes = DexBox.boxes(CollectionFilter().pool) { _ in false }
        XCTAssertEqual(boxes.flatMap(\.entries).map(\.id), Pokedex.shared.entries.map(\.id))
        XCTAssertTrue(boxes.dropLast().allSatisfy { $0.entries.count == 30 })
        XCTAssertEqual(boxes.map(\.number), Array(1...boxes.count))
        XCTAssertEqual(boxes.map(\.have).reduce(0, +), 0)
    }

    func testWithoutFormsTheFirstBoxesMatchTheNationalDex() {
        var f = CollectionFilter()
        f.includeForms = false
        let boxes = DexBox.boxes(f.pool) { $0.dex <= 31 }
        XCTAssertEqual(boxes[0].entries.map(\.dex), Array(1...30))
        XCTAssertEqual(boxes[0].range, "#0001 – #0030")
        XCTAssertEqual(boxes[0].have, 30)
        XCTAssertEqual(boxes[1].have, 1)
    }

    /// Catching or filtering by catches never moves a place; the total equals the progress bar.
    func testPlacesDependOnlyOnThePokemonSections() {
        let record = CaughtRecord(pokemonID: 25, isShiny: false, game: .scarlet, method: nil)
        let by = [25: [record]]
        var f = CollectionFilter()
        let all = f.pool.map(\.id)
        f.status = .missing
        f.caughtIn = [Game.sword.rawValue]
        XCTAssertEqual(f.pool.map(\.id), all)
        XCTAssertFalse(f.isFilled(Pokedex.shared.entry(25)!, byPokemon: by))
        f.caughtIn = [Game.scarlet.rawValue]
        XCTAssertTrue(f.isFilled(Pokedex.shared.entry(25)!, byPokemon: by))
        let boxes = DexBox.boxes(f.pool) { f.isFilled($0, byPokemon: by) }
        XCTAssertEqual(boxes.map(\.have).reduce(0, +), f.progress(byPokemon: by).have)
    }

    func testEmptyPoolHasNoBoxes() {
        XCTAssertTrue(DexBox.boxes([]) { _ in true }.isEmpty)
    }
}

final class AppThemeTests: XCTestCase {
    private func hunt(_ id: Int, last: TimeInterval) -> Hunt {
        let h = Hunt(pokemonID: id, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        h.lastEncounterAt = Date(timeIntervalSince1970: last)
        return h
    }

    func testCurrentHuntSkipsHoldAndCompletedAndPrefersARunningTimer() {
        let old = hunt(4, last: 100), new = hunt(7, last: 200), held = hunt(1, last: 300), done = hunt(25, last: 400)
        held.onHoldSince = Date()
        done.completedAt = Date()
        XCTAssertEqual(AppTheme.currentHunt(in: [old, new, held, done])?.pokemonID, 7)
        old.timerStartedAt = Date()
        XCTAssertEqual(AppTheme.currentHunt(in: [old, new, held, done])?.pokemonID, 4)
        XCTAssertNil(AppTheme.currentHunt(in: [held, done]))
        XCTAssertNil(AppTheme.currentHunt.color(hunts: [held, done]))
    }

    func testHuntScreenFollowsTheAppUnlessItHasItsOwnTheme() {
        let fire = hunt(4, last: 1)
        XCTAssertNil(HuntTheme.standard.screenColor(for: fire, app: .standard, appColor: nil))
        XCTAssertEqual(HuntTheme.standard.screenColor(for: fire, app: .blue, appColor: .blue), .blue)
        XCTAssertEqual(HuntTheme.standard.screenColor(for: fire, app: .currentHunt, appColor: .blue), PokemonType.color("fire"))
        XCTAssertEqual(HuntTheme.green.screenColor(for: fire, app: .blue, appColor: .blue), .green)
    }

    func testEveryColourThemeHasAColour() {
        for t in AppTheme.allCases where t != .standard && t != .currentHunt {
            XCTAssertNotNil(t.color(hunts: []), t.rawValue)
        }
        XCTAssertNil(AppTheme.standard.color(hunts: []))
    }
}
