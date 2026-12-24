import XCTest
@testable import PokeTracker

final class StatsLayoutTests: XCTestCase {
    func testSavedAndRead() {
        XCTAssertEqual(StatsLayout(raw: ""), .usual)
        var l = StatsLayout(raw: "")
        l.move("games", to: "today")
        l.resize("calendar", .small)
        l.resize("phases", .large) // Numbers have no large tile.
        XCTAssertEqual(l.tiles.first?.kind, .games)
        XCTAssertEqual(l.tiles.first { $0.kind == .phases }?.size, .small)
        XCTAssertEqual(StatsLayout(raw: l.raw), l)
        // Everything removed stays that way; unknown and double tiles are left out.
        XCTAssertEqual(StatsLayout(raw: StatsLayout(tiles: []).raw).tiles, [])
        XCTAssertEqual(StatsLayout(raw: "1;later=h,today=w,today=s,phases=l").tiles, [.init(.today, .wide)])
        XCTAssertEqual(StatsLayout.usual.missing, [.balls, .types])
    }

    func testPinnedGoals() {
        let l = StatsLayout.usual.with(pins: ["shiny.gen1", "normal.dex", "shiny.types"])
        XCTAssertEqual(l.tiles.compactMap(\.goalID), ["normal.dex", "shiny.types"])
        XCTAssertEqual(l.with(pins: ["shiny.gen1"]).tiles, StatsLayout.usual.tiles)
        XCTAssertEqual(StatsLayout(raw: l.raw), l)
        // Without the Goals tile the first one has its own.
        let bare = StatsLayout(tiles: [.init(.today)]).with(pins: ["shiny.gen1"])
        XCTAssertEqual(bare.tiles.compactMap(\.goalID), ["shiny.gen1"])
    }

    func testResizing() {
        func to(_ s: StatsLayout.Size, _ x: CGFloat, _ y: CGFloat) -> StatsLayout.Size {
            StatsLayout.size(from: s, dragged: CGSize(width: x, height: y), width: 390, allowed: StatsLayout.Size.allCases)
        }
        XCTAssertEqual(to(.half, 0, 0), .half)
        XCTAssertEqual(to(.half, 150, 10), .wide)
        XCTAssertEqual(to(.half, 0, 150), .wide)
        XCTAssertEqual(to(.half, -50, 0), .small)
        XCTAssertEqual(to(.wide, 0, 80), .large)
        XCTAssertEqual(to(.large, 0, -80), .wide)
        XCTAssertEqual(to(.large, -400, 0), .small)
        XCTAssertEqual(StatsLayout.size(from: .wide, dragged: CGSize(width: 0, height: 300), width: 390, allowed: StatsLayout.Kind.phases.sizes), .wide)
    }

    func testRows() {
        XCTAssertEqual(StatsLayout.rows([3, 3, 6, 2, 2, 2]), [0..<2, 2..<3, 3..<6])
        XCTAssertEqual(StatsLayout.rows([2, 3, 2, 6]), [0..<2, 2..<3, 3..<4])
        XCTAssertEqual(StatsLayout.rows([]), [])
    }
}
