import SwiftData
import XCTest
@testable import PokeTracker

/// Which stops of a plan are finished, next or folded.
final class PlanRowsTests: XCTestCase {
    private let file = PlanFile(title: "P", game: "soulSilver", steps: [
        PlanStep(title: "A", stops: [
            PlanStop(title: "Note", note: "Only a note"),
            PlanStop(title: "Route 29", items: [PlanItem(pokemon: 16), PlanItem(pokemon: 132, role: "helper")], tasks: ["Buy balls"]),
        ]),
        PlanStep(title: "B", stops: [PlanStop(title: "Route 30", items: [PlanItem(pokemon: 16), PlanItem(pokemon: 19)])]),
    ])
    private func rows(_ checked: Set<String>, _ caught: Set<Int>) -> PlanRows {
        let p = PlanProgress(file: file, checked: checked, caught: caught)
        return PlanRows(progress: p, done: p.doneKeys)
    }

    func testNextStop() {
        XCTAssertEqual(rows([], []).next(), .init(step: 0, stop: 1))   // a note is never next

        // Pidgey is in both steps, and a tick counts right away.
        XCTAssertEqual(rows([], [16]).done, ["0.1.i0", "1.0.i0"])
        XCTAssertTrue(rows([], [16, 19]).isFinished(.init(step: 1, stop: 0)))

        // Everything in the first step: its note goes too.
        let first = rows(["0.1.h1", "0.1.t0"], [16])
        XCTAssertTrue(first.isFinished(step: 0))
        XCTAssertTrue(first.isFinished(.init(step: 0, stop: 0)))
        XCTAssertEqual(first.folded(step: 0), [0, 1])
        XCTAssertNil(first.next(in: 0))
        XCTAssertEqual(first.next(), .init(step: 1, stop: 0))
        XCTAssertFalse(first.isComplete)
        XCTAssertTrue(rows(["0.1.h1", "0.1.t0"], [16, 19]).isComplete)
    }

    /// The last two finished stops stay on the line, earlier ones share a row; later ones never do.
    func testFolded() {
        let long = PlanFile(title: "P", game: "soulSilver", steps: [
            PlanStep(title: "Step 1: Loop", stops: (1...8).map { PlanStop(title: "Route \($0)", items: [PlanItem(pokemon: $0)]) }),
        ])
        func folded(_ caught: Set<Int>) -> [Int] {
            let p = PlanProgress(file: long, checked: [], caught: caught)
            return PlanRows(progress: p, done: p.doneKeys).folded(step: 0)
        }
        XCTAssertEqual(folded([1, 2, 3]), [])
        XCTAssertEqual(folded([1, 2, 3, 4, 7]), [0, 1])
        XCTAssertEqual(long.steps[0].name, "Loop")
    }

    /// Tapping a Pokémon just ticked takes back exactly its catch, also after a newer message.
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
