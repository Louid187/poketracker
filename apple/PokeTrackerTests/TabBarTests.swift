#if os(iOS)
import XCTest
@testable import PokeTracker

@MainActor
final class TabBarTests: XCTestCase {
    func testDefault() {
        let l = TabBarLayout()
        XCTAssertEqual(l.tabs, [.hunts, .collection, .dex, .stats])
        XCTAssertEqual(l.tabs.map(l.hex), ["#ffe100", "#6bbf54", "#e04045", "#408cf2"])
        XCTAssertEqual(l.tabs.map(l.symbol), [.sparkles, .ball, .dex, .chart])
        XCTAssertTrue(l.allColored && l.names && !l.hold)
        XCTAssertEqual([l.strip.rawValue, l.shrink.rawValue, l.badge.rawValue, l.side.rawValue, l.icons.rawValue], ["count", "never", "off", "search", "drawn"])
        XCTAssertEqual(l.raw, "")
        XCTAssertEqual(TabBarLayout(raw: ""), l)
        XCTAssertEqual(TabBarLayout.ready[0].layout, l)
    }

    func testSaving() {
        for (_, l) in TabBarLayout.ready { XCTAssertEqual(TabBarLayout(raw: l.raw), l) }
        var l = TabBarLayout()
        l.symbols["dex"] = .egg
        l.move(.stats, to: 0)
        XCTAssertEqual(TabBarLayout(raw: l.raw), l)
        // From another version, or broken.
        let odd = TabBarLayout(raw: #"{"icons":"new","tabs":["hunts","dex"],"names":false}"#)
        XCTAssertEqual(odd.icons, .drawn)
        XCTAssertEqual(odd.tabs, TabBarLayout().tabs)
        XCTAssertFalse(odd.names)
        XCTAssertEqual(TabBarLayout(raw: "nonsense"), TabBarLayout())
    }

    /// The codes are the ones of the Tab bar builder page.
    func testCodes() throws {
        let sent = try XCTUnwrap(TabBarLayout(code: "Badge: Off\nCode: TB1-2011111020049ac0123\n"))
        XCTAssertEqual(sent.coloring, .one)
        XCTAssertEqual(sent.color, TabBarLayout.plain)
        XCTAssertEqual([sent.strip.rawValue, sent.shrink.rawValue, sent.side.rawValue], ["count", "down", "plus"])
        XCTAssertEqual(sent.tabs.map(sent.symbol), [.target, .ball, .dex, .badge])
        let each = try XCTUnwrap(TabBarLayout(code: "TB1-9111011001049ac0123-ff375f6bbf54ffd60a408cf29e66e6"))
        XCTAssertEqual(each.tabs.map(each.hex), ["#ff375f", "#6bbf54", "#ffd60a", "#408cf2"])
        for (name, l) in TabBarLayout.ready {
            let back = try XCTUnwrap(TabBarLayout(code: l.code), name)
            XCTAssertEqual(back.code, l.code, name)
            XCTAssertEqual(back.tabs.map(back.hex), l.tabs.map(l.hex), name)
        }
        for bad in ["", "TB1-", "TB1-9110110001049ac0123", "TB1-0110110001049ac0122", "TB1-0110110001049ac012", "TB1-0110110011049ac01234", "TB1-0190110001049ac0123"] {
            XCTAssertNil(TabBarLayout(code: bad), bad)
        }
    }

    func testExtraButton() throws {
        var l = TabBarLayout()
        for (s, side) in [(Shortcut.search, TabBarLayout.Side.search), (.count, .plus), (.newHunt, .hunt), (.tool(.safari), .own)] {
            l.set(button: s)
            XCTAssertEqual(l.side, side)
            XCTAssertEqual(l.button, s)
        }
        XCTAssertEqual(TabBarLayout(raw: l.raw), l)
        // An own shortcut stays on this device.
        XCTAssertEqual(try XCTUnwrap(TabBarLayout(code: l.code)).side, .search)
        XCTAssertNil(TabBarLayout(code: "TB1-9111000040049ac0123-ff375f6bbf54ffd60a408cf29e66e6"))
    }

    /// The question about pulling down comes only when Search is new on the button.
    func testAddsSearch() {
        let search = TabBarLayout()
        var other = search
        other.set(button: .count)
        XCTAssertTrue(search.addsSearch(to: other))
        XCTAssertFalse(search.addsSearch(to: search))
        XCTAssertFalse(other.addsSearch(to: search))
        other.set(teams: true)
        XCTAssertTrue(search.addsSearch(to: other))
    }

    /// Apple's bar has five places.
    func testFivePlaces() {
        var l = TabBarLayout()
        l.set(teams: true)
        XCTAssertEqual(l.tabs.count, 5)
        XCTAssertEqual(l.side, .off)
        l.set(side: .plus)
        XCTAssertEqual(l.tabs.count, 4)
        for (_, l) in TabBarLayout.ready { XCTAssertLessThanOrEqual(l.tabs.count + (l.side == .off ? 0 : 1), 5) }
    }

    func testStripHunt() {
        func hunt(_ counted: TimeInterval) -> Hunt {
            let h = Hunt(pokemonID: 1, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
            h.lastEncounterAt = Date(timeIntervalSinceReferenceDate: counted)
            return h
        }
        let a = hunt(100), b = hunt(200)
        XCTAssertNil(StripChoice(raw: "").hunt(in: []))
        XCTAssertEqual(StripChoice(raw: "").hunt(in: [a, b])?.id, b.id)
        let choice = StripChoice(raw: StripChoice(id: a.id, at: Date(timeIntervalSinceReferenceDate: 300)).raw)
        XCTAssertEqual(choice.hunt(in: [a, b])?.id, a.id)
        // Counting another one brings that one back.
        b.lastEncounterAt = Date(timeIntervalSinceReferenceDate: 400)
        XCTAssertEqual(choice.hunt(in: [a, b])?.id, b.id)
        a.setOnHold(true)
        b.complete(at: Date())
        XCTAssertNil(choice.hunt(in: [a, b]))
    }
}
#endif
