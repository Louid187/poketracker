import SwiftData
import XCTest
@testable import PokeTracker

/// Widgets, hunt presets and egg move parents (0.8.8).
@MainActor
final class Release088Tests: XCTestCase {
    private func hunt(_ encounters: Int, on hold: Bool = false, done: Bool = false) -> Hunt {
        let h = Hunt(pokemonID: 25, game: .soulSilver, method: .randomEncounter, settings: HuntSettings())
        h.encounters = encounters
        if hold { h.setOnHold(true) }
        if done { h.complete(at: .now) }
        return h
    }

    func testCurrentHuntIsTheActiveOneWithTheMostEncounters() {
        let few = hunt(10), many = hunt(500), held = hunt(9_000, on: true), done = hunt(20_000, done: true)
        XCTAssertEqual(WidgetChoice.current([few, held, many, done])?.id, many.id)
        XCTAssertNil(WidgetChoice.current([held, done]))
    }

    func testChosenHuntStaysWhenCompletedAndFallsBackWhenGone() {
        let few = hunt(10), many = hunt(500), done = hunt(20, done: true)
        XCTAssertEqual(WidgetChoice.home([few, many, done], chosen: done.id.uuidString)?.id, done.id)
        XCTAssertEqual(WidgetChoice.home([few, many], chosen: done.id.uuidString)?.id, many.id)
        XCTAssertEqual(WidgetChoice.home([few, many], chosen: nil)?.id, many.id)
    }

    func testThreeHuntsStartWithTheChosenOne() {
        let few = hunt(10), many = hunt(500), some = hunt(100), held = hunt(9_000, on: true), done = hunt(20, done: true)
        let all = [few, held, many, some, done]
        XCTAssertEqual(WidgetChoice.three(all, chosen: nil).map(\.id), [many.id, some.id, few.id])
        XCTAssertEqual(WidgetChoice.three(all, chosen: done.id.uuidString).map(\.id), [done.id, many.id, some.id])
        XCTAssertEqual(WidgetChoice.three(all, chosen: some.id.uuidString).map(\.id), [some.id, many.id, few.id])
        XCTAssertTrue(WidgetChoice.three([held, done], chosen: nil).isEmpty)
    }

    func testWidgetsReadAFileFromAnOlderVersion() throws {
        let old = #"{"home":{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","encounters":5,"game":"X","lightColor":0,"darkColor":0,"isCompleted":false}}"#
        let file = try JSONDecoder().decode(WidgetFile.self, from: Data(old.utf8))
        XCTAssertEqual(file.home?.encounters, 5)
        XCTAssertNil(file.hunts)
    }

    #if os(iOS)
    func testWidgetColorsFollowTheSwitch() {
        let h = hunt(100)
        let colored = WidgetUpdater.shown(h, [], true)
        XCTAssertEqual(colored.colors?.count, 1)
        XCTAssertEqual(colored.name, h.title)
        XCTAssertNotEqual(colored.colors?.first, 0)
        XCTAssertNil(WidgetUpdater.shown(h, [], false).colors)
    }
    #endif

    func testWidgetLinkFindsItsHunt() {
        let id = UUID()
        let shown = WidgetFile.Shown(id: id, encounters: 1, game: "X", lightColor: 0, darkColor: 0, isCompleted: false)
        XCTAssertEqual(WidgetFile.huntID(from: shown.url), id)
        XCTAssertNil(WidgetFile.huntID(from: URL(fileURLWithPath: "/tmp/plan.json")))
        XCTAssertNil(WidgetFile.huntID(from: URL(string: "poketracker://hunt/nothing")!))
    }

    func testGroupsComeFromTheSigningProfile() throws {
        let plist = try PropertyListSerialization.data(fromPropertyList: ["Entitlements": [
            "com.apple.security.application-groups": ["group.example.1", "group.example.*", "group.example.2"]]], format: .xml, options: 0)
        let signed = Data([0x30, 0x82, 0xFF]) + plist + Data([0, 1, 2])
        XCTAssertEqual(WidgetFile.groups(inProfile: signed), ["group.example.1", "group.example.2"])
        XCTAssertEqual(WidgetFile.groups(inProfile: Data([1, 2, 3])), [])
        XCTAssertEqual(WidgetFile.groups(inProfile: Data("</plist><?xml".utf8)), [])
    }

    func testPresetKeepsGameMethodAndBonuses() throws {
        var settings = HuntSettings()
        settings.shinyCharm = true
        settings.sparklingPower = 3
        let p = HuntPreset(name: "Outbreaks", game: .scarlet, method: .massOutbreak, settings: settings)
        let read = try XCTUnwrap(HuntPreset.list(HuntPreset.saving(p, in: "")).first)
        XCTAssertEqual(read, p)
        let start = HuntPrefill(read)
        XCTAssertEqual(start.settings, settings)
        XCTAssertEqual(start.method, .massOutbreak)
        XCTAssertNil(start.pokemonID)
        XCTAssertTrue(start.slots.isEmpty)
        XCTAssertEqual(HuntPreset.list("broken"), [])
        var other = HuntSettings()
        other.shinyCharm = true
        other.lure = true // only in Let's Go
        let radar = HuntPreset(name: "", game: .brilliantDiamond, method: .pokeRadar, settings: other)
        XCTAssertEqual(radar.bonusNames, ["Shiny Charm"])
        XCTAssertEqual([radar.odds.start.label, radar.odds.best?.label], ["1/4096", "1/99"])
    }

    func testEditedPresetKeepsItsPlace() {
        let a = HuntPreset(name: "A", game: .x, method: .masuda, settings: HuntSettings())
        let b = HuntPreset(name: "B", game: .y, method: .masuda, settings: HuntSettings())
        var raw = HuntPreset.saving(b, in: HuntPreset.saving(a, in: ""))
        var edited = a
        edited.name = "C"; edited.game = .scarlet
        raw = HuntPreset.saving(edited, in: raw)
        XCTAssertEqual(HuntPreset.list(raw), [edited, b])
        XCTAssertEqual(HuntPreset.list(HuntPreset.removing(a.id, from: raw)), [b])
    }

    // MARK: Egg moves

    private func parents(_ move: Int, _ child: Int, _ group: String) throws -> [EggParents.Parent] {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: folder.appendingPathComponent("shared/data/learnsets/\(group).json"))
        let entry = try XCTUnwrap(Pokedex.shared.entry(child))
        let generation = try XCTUnwrap(Facts.shared.groups.first { $0.id == group }).generation
        return EggParents.find(move: move, child: entry, in: try JSONDecoder().decode(Learnset.self, from: data), generation: generation)
    }

    /// Volt Tackle aside, every egg move of these has the parents its egg groups allow.
    func testParentsShareAnEggGroupAndCanBeMale() throws {
        // Dragon Dance on Charmander in HeartGold: Monster and Dragon.
        let list = try parents(349, 4, "heartGold")
        XCTAssertFalse(list.isEmpty)
        for p in list {
            let d = try XCTUnwrap(Facts.shared.details(p.entry.id))
            XCTAssertFalse(Set([1, 14]).isDisjoint(with: d.eggGroups), p.entry.displayName)
            XCTAssertNotNil(d.female)
            XCTAssertLessThan(try XCTUnwrap(d.female), 100, p.entry.displayName)
        }
        XCTAssertTrue(list.contains { $0.entry.id == 147 || $0.entry.id == 148 || $0.entry.id == 130 })
        // Those that have to be bred themselves come last.
        let firstBred = list.firstIndex { $0.label == "Egg Move" } ?? list.count
        XCTAssertFalse(list[firstBred...].contains { $0.label != "Egg Move" })
    }

    func testBabiesUseTheEggGroupsOfTheirLine() throws {
        // Pichu itself is Undiscovered; Wish comes from Field and Fairy.
        XCTAssertFalse(try parents(273, 172, "scarlet").isEmpty)
    }

    func testLinesWithoutFemalesOnlyBreedWithDitto() throws {
        // Mach Punch on Tyrogue: only its own line.
        let list = try parents(183, 236, "heartGold")
        XCTAssertTrue(list.allSatisfy { [106, 107, 236, 237].contains($0.entry.id) }, "\(list.map(\.entry.displayName))")
        // Nidoran♂ hatches from Nidoran♀'s eggs, so other lines count.
        XCTAssertTrue(try parents(48, 32, "heartGold").contains { ![29, 30, 31, 32, 33, 34].contains($0.entry.id) })
    }

    #if os(iOS)
    func testOutlineIsHollow() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let square = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: format).image { c in
            UIColor.red.setFill()
            c.fill(CGRect(x: 100, y: 100, width: 60, height: 60))
        }
        let line = try XCTUnwrap(SpriteOutline.outline(square)?.cgImage)
        XCTAssertEqual(line.width, 160)
        func alpha(_ x: Int, _ y: Int) throws -> UInt8 {
            var pixel = [UInt8](repeating: 0, count: 4)
            let c = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            c.draw(line, in: CGRect(x: -x, y: -y, width: 160, height: 160))
            return pixel[3]
        }
        XCTAssertEqual(try alpha(80, 80), 0)
        XCTAssertGreaterThan(try alpha(3, 80), 200)
        let empty = UIGraphicsImageRenderer(size: CGSize(width: 50, height: 50), format: format).image { _ in }
        XCTAssertNil(SpriteOutline.outline(empty))
    }
    #endif
}
