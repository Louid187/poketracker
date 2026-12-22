import SwiftData
import XCTest
@testable import PokeTracker

/// Which boxes a Pokémon of a plan opens.
final class BoxPlaceTests: XCTestCase {
    @MainActor
    func testRoute() throws {
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let soulSilver = GameProfile(game: .soulSilver, name: ""), heartGold = GameProfile(game: .heartGold, name: "")
        let plan = RoutePlan(file: PlanFile(title: "P", game: "soulSilver", allowedGames: ["HeartGold"], steps: []))
        c.mainContext.insert(soulSilver)
        c.mainContext.insert(heartGold)
        c.mainContext.insert(plan)
        let all = [soulSilver, heartGold]
        func place(_ id: Int, _ game: String? = nil) -> UUID? {
            BoxPlaceRoute(PlanItem(pokemon: id, game: game), plan: plan, profiles: all).profileID
        }
        XCTAssertNil(place(16))                                     // no save file linked
        plan.link(soulSilver.id, for: .soulSilver, in: all)
        XCTAssertEqual(place(16), soulSilver.id)
        XCTAssertNil(place(252))                                    // Treecko has no place in the Johto Dex
        XCTAssertNil(place(16, "HeartGold"))
        plan.link(heartGold.id, for: .heartGold, in: all)
        XCTAssertEqual(place(16, "HeartGold"), heartGold.id)
        XCTAssertNil(place(251, "other"))
    }

    /// The Collection's own filter decides the boxes, unless it leaves the Pokémon out.
    func testPool() {
        var f = CollectionFilter()
        f.generations = [2]
        let raw = FilterStore.encode(f)
        XCTAssertEqual(BoxPlaceView.pool(for: 163, filterRaw: raw).map(\.id), f.pool.map(\.id))
        XCTAssertEqual(BoxPlaceView.pool(for: 16, filterRaw: raw).count, Pokedex.shared.entries.count)
        XCTAssertEqual(BoxPlaceView.pool(for: 16, filterRaw: "").count, CollectionFilter().pool.count)
    }
}
