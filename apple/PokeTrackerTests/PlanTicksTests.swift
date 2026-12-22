import SwiftData
import XCTest
@testable import PokeTracker

/// Ticked rows of a plan: grey for 10 seconds, then in Completed.
final class PlanTicksTests: XCTestCase {
    private let file = PlanFile(title: "P", game: "soulSilver", steps: [
        PlanStep(title: "A", stops: [
            PlanStop(title: "Note", note: "Only a note"),
            PlanStop(title: "Route 29", items: [PlanItem(pokemon: 16), PlanItem(pokemon: 132, role: "helper")], tasks: ["Buy balls"]),
        ]),
        PlanStep(title: "B", stops: [PlanStop(title: "Route 30", items: [PlanItem(pokemon: 16), PlanItem(pokemon: 19)])]),
    ])
    private func rows(_ checked: Set<String>, _ caught: Set<Int>, _ ticks: PlanTicks) -> PlanRows {
        let p = PlanProgress(file: file, checked: checked, caught: caught)
        return PlanRows(progress: p, done: p.doneKeys, ticks: ticks)
    }

    func testTenSeconds() {
        let t = Date(timeIntervalSince1970: 0)
        var ticks = PlanTicks()
        ticks.update(done: ["a"], now: t)
        XCTAssertTrue(ticks.isSettled("a"))       // done before the plan was opened
        XCTAssertNil(ticks.next)

        ticks.update(done: ["a", "b"], now: t)
        ticks.update(done: ["a", "b", "c"], now: t + 4)
        XCTAssertFalse(ticks.isSettled("b"))
        ticks.settle(now: t + 9.9)
        XCTAssertFalse(ticks.isSettled("b"))
        ticks.settle(now: t + 10)
        XCTAssertTrue(ticks.isSettled("b"))
        XCTAssertFalse(ticks.isSettled("c"))      // its own 10 seconds
        XCTAssertEqual(ticks.next, t + 14)

        // Unticked in time, then ticked again: a new 10 seconds.
        ticks.update(done: ["a", "b"], now: t + 12)
        XCTAssertNil(ticks.next)
        ticks.update(done: ["a", "b", "c"], now: t + 13)
        ticks.settle(now: t + 14)
        XCTAssertFalse(ticks.isSettled("c"))
        XCTAssertEqual(ticks.next, t + 23)

        // Unticked in Completed and ticked again: grey first, not straight back.
        ticks.update(done: ["b", "c"], now: t + 15)
        ticks.update(done: ["a", "b", "c"], now: t + 16)
        XCTAssertFalse(ticks.isSettled("a"))
    }

    func testRowsMove() {
        var ticks = PlanTicks()
        ticks.update(done: [])
        XCTAssertEqual(rows([], [], ticks).steps, [0, 1])

        // Pidgey is in both steps; a fresh tick moves nothing.
        XCTAssertEqual(rows([], [16], ticks).completed, [])
        ticks = PlanTicks()                       // opened again
        let some = rows([], [16], ticks)
        XCTAssertEqual(some.completed, ["0.1.i0", "1.0.i0"])
        XCTAssertEqual(some.steps, [0, 1])
        XCTAssertEqual(some.completedStops.count, 2)

        // Everything in the first step: its note goes too.
        let first = rows(["0.1.h1", "0.1.t0"], [16], ticks)
        XCTAssertEqual(first.steps, [1])
        XCTAssertEqual(first.stops(step: 1), [0])
        XCTAssertEqual(rows(["0.1.h1", "0.1.t0"], [16, 19], ticks).steps, [])
    }

    /// Tapping a grey Pokémon takes back exactly its catch, also after a newer message.
    @MainActor
    func testUndoOne() throws {
        let container = try ModelContainer(for: CaughtRecord.self, Hunt.self, RoutePlan.self, GameProfile.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let a = CaughtRecord(pokemonID: 16, isShiny: false, game: .soulSilver, method: nil)
        let b = CaughtRecord(pokemonID: 19, isShiny: false, game: .soulSilver, method: nil)
        CatchActions.add([a], in: context)
        let first = try XCTUnwrap(TrashUndo.shared.added)
        CatchActions.add([b], in: context)
        TrashUndo.shared.perform(first)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CaughtRecord>()).map(\.pokemonID), [19])
        XCTAssertTrue(TrashUndo.shared.isShowing)
        TrashUndo.shared.perform(try XCTUnwrap(TrashUndo.shared.added))
        XCTAssertFalse(TrashUndo.shared.isShowing)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
    }
}
