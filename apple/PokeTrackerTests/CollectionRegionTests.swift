import XCTest
@testable import PokeTracker

final class CollectionRegionTests: XCTestCase {
    func testRegionsHoldEveryPokemonOnce() {
        let pool = FormSlots().entries
        let regions = DexRegion.regions(pool, shown: pool) { $0.dex <= 3 }
        XCTAssertEqual(regions.map(\.id), Array(1...9))
        XCTAssertEqual(regions.map(\.name).first, "Kanto")
        XCTAssertEqual(regions.flatMap(\.entries).map(\.id).sorted(), pool.map(\.id).sorted())
        XCTAssertEqual(regions.map(\.total).reduce(0, +), pool.count)
        XCTAssertEqual(regions.first?.have, pool.filter { $0.dex <= 3 }.count)
        // A regional form stands with its species.
        XCTAssertTrue(regions[0].entries.contains { $0.dex == 19 && $0.form != nil })
    }

    func testSearchKeepsTheCountOfTheWholeRegion() {
        let pool = FormSlots().entries
        let regions = DexRegion.regions(pool, shown: pool.filter { $0.dex == 152 }) { _ in false }
        XCTAssertEqual(regions.map(\.id), [2])
        XCTAssertGreaterThanOrEqual(regions[0].total, 100)
    }

    func testExtraFormsComeLast() {
        let slots = FormSlots(forms: true, genders: true, after: true)
        let regions = DexRegion.regions(slots.entries, shown: slots.entries, extrasAfter: true) { _ in false }
        XCTAssertEqual(regions.last?.id, DexRegion.forms)
        XCTAssertEqual(regions.last?.name, "Forms")
        XCTAssertEqual(regions.map(\.total).reduce(0, +), slots.entries.count)
    }
}
