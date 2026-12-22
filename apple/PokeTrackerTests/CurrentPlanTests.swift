import SwiftData
import XCTest
@testable import PokeTracker

/// Which plan stands beside the Mac's Collection.
final class CurrentPlanTests: XCTestCase {
    @MainActor
    func testPlanBesideTheCollection() throws {
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let johto = GameProfile(game: .soulSilver, name: ""), second = GameProfile(game: .soulSilver, name: "Two")
        let paldea = GameProfile(game: .scarlet, name: "")
        func plan(_ game: String, _ pokemon: Int) -> RoutePlan {
            RoutePlan(file: PlanFile(title: game, game: game, steps: [PlanStep(title: "S", stops: [PlanStop(title: "T", items: [PlanItem(pokemon: pokemon)])])]))
        }
        let a = plan("soulSilver", 16), b = plan("soulSilver", 19), other = plan("violet", 25)
        [johto, second, paldea].forEach { c.mainContext.insert($0) }
        [a, b, other].forEach { c.mainContext.insert($0) }
        let profiles = [johto, second, paldea]
        b.link(johto.id, for: .soulSilver, in: profiles)
        func fitting(_ p: GameProfile?) -> [UUID] { CurrentPlan.fitting([a, b, other], profile: p, profiles: profiles).map(\.id) }

        XCTAssertEqual(fitting(nil), [a.id, b.id, other.id])
        XCTAssertEqual(fitting(johto), [b.id, a.id])        // the linked one first
        XCTAssertEqual(fitting(second), [a.id])             // b belongs to the other save file
        XCTAssertEqual(fitting(paldea), [])

        let all = [a, b, other]
        XCTAssertEqual(CurrentPlan.pick(all, chosen: "", caught: [])?.id, a.id)
        XCTAssertEqual(CurrentPlan.pick(all, chosen: "", caught: [16])?.id, b.id)                 // a is finished
        XCTAssertEqual(CurrentPlan.pick(all, chosen: a.id.uuidString, caught: [16])?.id, a.id)    // chosen stays, even finished
        XCTAssertNil(CurrentPlan.pick(all, chosen: "", caught: [16, 19, 25]))
    }
}
