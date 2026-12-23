import XCTest
@testable import PokeTracker

/// Goals and What's Missing for shinies (0.8.9).
final class GoalTests: XCTestCase {
    private func shiny(_ id: Int, form: String? = nil) -> CaughtRecord {
        let r = CaughtRecord(pokemonID: id, isShiny: true, game: .scarlet, method: nil)
        r.form = form
        return r
    }

    private func done(_ id: String, _ records: [CaughtRecord]) -> [String]? {
        CompletionGoal.find(id)?.items(records).filter(\.done).map(\.id)
    }

    func testGoalsAndTheirSizes() {
        let goals = CompletionGoal.all(shiny: false)
        XCTAssertEqual(goals.count, 15)
        XCTAssertEqual(Set(goals.map(\.id)).count, 15)
        let sizes = Dictionary(uniqueKeysWithValues: goals.map { ($0.id, $0.items([]).count) })
        XCTAssertEqual(sizes["normal.starters"], 27)
        XCTAssertEqual(sizes["normal.eevee"], 9)
        XCTAssertEqual(sizes["normal.types"], 18)
        XCTAssertEqual(sizes["normal.unown"], 28)
        XCTAssertEqual(sizes["normal.gen1"], 151)
        XCTAssertEqual(sizes["normal.gen2"], 100)
        XCTAssertEqual((1...9).reduce(0) { $0 + (sizes["normal.gen\($1)"] ?? 0) }, sizes["normal.dex"])
        // Victini can never be shiny.
        XCTAssertFalse(CompletionGoal.find("shiny.gen5")!.items([]).contains { $0.id == "494" })
    }

    func testProgress() {
        let records = [shiny(136), shiny(4), shiny(201, form: "b"), shiny(201)]
        XCTAssertEqual(done("shiny.eevee", records), ["136"])
        XCTAssertEqual(done("shiny.starters", records), ["4"])
        XCTAssertEqual(done("shiny.types", records), ["fire", "psychic"])
        XCTAssertEqual(done("shiny.unown", records), ["b"])
        XCTAssertEqual(done("normal.eevee", records), [])
        // Where it is now counts, not what it was.
        let r = shiny(133)
        r.evolvedToPokemonID = 134
        XCTAssertEqual(done("shiny.eevee", [r]), ["134"])
    }

    func testPins() {
        var raw = CompletionGoal.toggling("shiny.eevee", in: "")
        raw = CompletionGoal.toggling("normal.gen2", in: raw)
        XCTAssertEqual(CompletionGoal.pins(raw), ["shiny.eevee", "normal.gen2"])
        XCTAssertEqual(CompletionGoal.toggling("shiny.eevee", in: raw), "normal.gen2")
    }

    @MainActor func testLockedOnlyWhereNothingElseWorks() {
        let locks = ShinyLocks.shared
        // Koraidon: one, locked, no eggs. Sprigatito: a locked gift, but eggs work.
        XCTAssertTrue(locks.onlyLocked(1007, in: .scarlet, sources: nil))
        XCTAssertFalse(locks.onlyLocked(906, in: .scarlet, sources: nil))
        XCTAssertFalse(locks.onlyLocked(25, in: .scarlet, sources: nil))
        XCTAssertNil(BestOdds.best(Pokedex.shared.entry(1007)!, in: .scarlet))
        XCTAssertEqual(BestOdds.best(Pokedex.shared.entry(906)!, in: .scarlet)?.method, .masuda)
    }

    @MainActor func testBestWithoutDynamaxAdventures() async throws {
        // Suicune only has adventures in Sword, Raichu can be bred too.
        let store = EncounterStore.shared
        guard store.file(.sword) != nil else { throw XCTSkip("needs the downloaded Sword data") }
        let suicune = Pokedex.shared.entry(245)!, raichu = Pokedex.shared.entry(26)!
        XCTAssertEqual(BestOdds.best(suicune, in: .sword)?.method, .dynamaxAdventure)
        XCTAssertNil(BestOdds.best(suicune, in: .sword, adventures: false))
        XCTAssertEqual(BestOdds.best(raichu, in: .sword)?.method, .dynamaxAdventure)
        XCTAssertNotEqual(try XCTUnwrap(BestOdds.best(raichu, in: .sword, adventures: false)).method, .dynamaxAdventure)
    }
}
