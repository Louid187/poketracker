import XCTest
@testable import PokeTracker

final class CustomizingTests: XCTestCase {
    func testShortcutsKeepTheirRawForm() {
        let id = UUID()
        let all = Shortcut.groups.flatMap(\.items) + [.save(id), .plan(id)]
        XCTAssertEqual(Set(all).count, all.count)
        for s in all {
            XCTAssertFalse(s.raw.isEmpty)
            XCTAssertEqual(Shortcut(raw: s.raw), s)
        }
        for bad in ["", "tool", "tool.new", "save.1", "plan.", "other"] { XCTAssertNil(Shortcut(raw: bad), bad) }
    }

    func testShortcutSettings() {
        var s = ShortcutSettings()
        XCTAssertEqual(s.raw, "")
        XCTAssertEqual(s[hold: .stats], [.goals, .calendar, .year])
        XCTAssertNil(s[again: .dex])
        s[hold: .hunts] = [.addShiny, .tool(.eggs)]
        s[hold: .stats] = []
        s[again: .dex] = .search
        s.atHome = [.count]
        let back = ShortcutSettings(raw: s.raw)
        XCTAssertEqual(back, s)
        XCTAssertEqual(back[hold: .hunts], [.addShiny, .tool(.eggs)])
        XCTAssertEqual(back[hold: .stats], [])
        XCTAssertEqual(back[again: .dex], .search)
        XCTAssertEqual(back.atHome, [.count])
        s[hold: .hunts] = ShortcutSettings.usual(.hunts)
        s[hold: .stats] = ShortcutSettings.usual(.stats)
        s[again: .dex] = nil
        s.atHome = ShortcutSettings.usualHome
        XCTAssertEqual(s.raw, "")
        XCTAssertEqual(ShortcutSettings(raw: "broken"), ShortcutSettings())
    }

    func testParts() {
        var list = PartList<HuntBox>()
        XCTAssertEqual(list.raw, "")
        XCTAssertEqual(list.shown, [.odds, .now, .hour, .half, .most])
        list.hidden = [.odds]
        list.order.swapAt(0, 1)
        XCTAssertEqual(PartList<HuntBox>(raw: list.raw), list)
        // Unknown and doubled ones go, missing ones come after the one they follow.
        let odd = PartList<HuntsPart>(raw: "plans,new,-active,plans,-onHold")
        XCTAssertEqual(odd.order, [.plans, .completed, .active, .tiles, .onHold])
        XCTAssertEqual(odd.hidden, [.onHold])
        // Of the usually hidden ones too.
        XCTAssertFalse(PartList<HuntBox>(raw: "odds").shown.contains(.today))
    }

    func testPageColors() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CustomizingTests"))
        defer { defaults.removePersistentDomain(forName: "CustomizingTests") }
        XCTAssertEqual(PageColors(defaults: defaults).types(.dex, ["fire"]), ["fire"])
        defaults.set(##"{"dex":"#0a84ff"}"##, forKey: PageColors.key)
        XCTAssertEqual(PageColors(defaults: defaults).types(.dex, ["fire"]), ["#0a84ff"])
        XCTAssertEqual(PokemonType.hex("#0a84ff"), 0x0A84FF)
        XCTAssertEqual(PokemonType.hex("#nothing"), 0x888888)
    }

    func testSteps() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CustomizingTests"))
        defer { defaults.removePersistentDomain(forName: "CustomizingTests") }
        XCTAssertEqual(CountStep.start(5, defaults: defaults), 5)
        defaults.set(3, forKey: CountStep.key)
        XCTAssertEqual(CountStep.start(5, defaults: defaults), 3)
        defaults.set(0, forKey: CountStep.key)
        XCTAssertEqual(CountStep.start(1, defaults: defaults), 1)
        XCTAssertEqual(StartPage.tab("side"), .hunts)
        XCTAssertEqual(StartPage.tab("dex"), .dex)
    }
}
