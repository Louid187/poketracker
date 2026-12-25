import SwiftData
import XCTest
@testable import PokeTracker

/// Forms and genders with slots of their own (0.8.9).
final class FormTests: XCTestCase {
    private let list = FormList.shared
    private let all = FormSlots(forms: true, genders: true)

    private func caught(_ id: Int, form: String? = nil, gender: Gender? = nil, shiny: Bool = false) -> CaughtRecord {
        let r = CaughtRecord(pokemonID: id, isShiny: shiny, game: .scarlet, method: nil)
        r.form = form
        r.genderRaw = gender?.rawValue
        return r
    }

    func testListAndSlots() {
        XCTAssertEqual(list.forms(of: 201).count, 28)
        XCTAssertEqual(list.forms(of: 666).count, 20)
        XCTAssertTrue(list.forms(of: 327).isEmpty)
        XCTAssertTrue(list.genders.isSuperset(of: [25, 521, 592, 593, 668]))
        XCTAssertTrue(list.genders.isDisjoint(with: list.forms.keys))
        for id in list.allSlots {
            let pick = list.pick(id)
            XCTAssertEqual(list.slot(pick.pokemonID, form: pick.form, gender: pick.gender), id)
            XCTAssertEqual(Pokedex.shared.entry(id)?.id, id)
        }
        XCTAssertEqual(list.allSlots.count, Set(list.allSlots).count)
        XCTAssertEqual(Pokedex.shared.name(list.slot(201, form: "b", gender: nil)), "Unown (B)")
        XCTAssertEqual(Pokedex.shared.name(list.slot(25, form: nil, gender: .female)), "Pikachu (Female)")
        XCTAssertEqual(Pokedex.shared.entry(list.slot(493, form: "fire", gender: nil))?.types, ["fire"])
        XCTAssertEqual(Pokedex.shared.entry(592)?.genders, [.male, .female])
    }

    func testSprites() {
        let b = list.slot(201, form: "b", gender: nil)
        XCTAssertTrue(SpriteStyle.pixel.remoteURL(id: b, shiny: true).path.hasSuffix("sprites/pokemon/shiny/201-b.png"))
        XCTAssertTrue(SpriteStyle.home.remoteURL(id: list.slot(25, form: nil, gender: .female), shiny: false).path.hasSuffix("other/home/female/25.png"))
        // No picture of its own in this style.
        XCTAssertEqual(list.sprite(list.slot(854, form: "antique", gender: nil), style: .home).file, "854")
        XCTAssertEqual(list.sprite(25, style: .home).file, "25")
    }

    func testNothingChangesWhileOff() {
        let off = FormSlots()
        XCTAssertEqual(off.entries, Pokedex.shared.entries)
        let r = caught(201, form: "c")
        XCTAssertEqual(off.slot(of: r), 201)
        XCTAssertEqual(CollectionFilter().progress(byPokemon: off.group([r]), slots: off).total, Pokedex.shared.entries.count)
    }

    func testOwnSlots() {
        let c = caught(201, form: "c"), unknown = caught(201), f = caught(25, gender: .female)
        let by = all.group([c, unknown, f])
        XCTAssertEqual(by[2 * FormList.step + 201]?.count, 1)
        XCTAssertEqual(by[201]?.count, 1)
        XCTAssertNil(by[25])
        XCTAssertEqual(FormSlots(forms: true).slot(of: f), 25)
        XCTAssertEqual(all.entries.count, Pokedex.shared.entries.count + 181 + 99)
        var after = all
        after.after = true
        XCTAssertEqual(Array(after.entries.prefix(Pokedex.shared.entries.count)), Pokedex.shared.entries)
        let boxes = DexBox.boxes(after.entries, extrasAfter: true) { _ in false }
        XCTAssertEqual(boxes.flatMap(\.entries).count, after.entries.count)
        XCTAssertEqual(boxes.first { $0.part == "Forms" }?.entries.first.map { FormList.isExtra($0.id) }, true)
    }

    func testEvolvingKeepsTheForm() {
        XCTAssertEqual(list.carry("east", from: 422, to: 423), "east")
        XCTAssertEqual(list.carry("artisan", from: 1012, to: 1013), "masterpiece")
        XCTAssertNil(list.carry("sandy", from: 412, to: 413))
        var d = CatchDraft(pokemonID: list.slot(585, form: "winter", gender: nil), shiny: false, game: .white, profileID: nil)
        XCTAssertEqual(d.pokemonID, 585)
        XCTAssertEqual(d.form, "winter")
        d.change(evolvedTo: 586)
        XCTAssertEqual(d.form, "winter")
        XCTAssertEqual(d.record()?.spriteID, list.slot(586, form: "winter", gender: nil))
        d.change(pokemonID: 25)
        XCTAssertNil(d.form)
    }

    @MainActor func testSavedRecordsNeverHoldASlot() throws {
        let context = ModelContext(try ModelContainer(for: CaughtRecord.self, Hunt.self, GameProfile.self, RoutePlan.self, Wish.self, BingoCard.self, Team.self,
                                                      configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        BoxFill.add([201, 3 * FormList.step + 201, FormList.step + 521], isShiny: false, game: .white, date: nil, existing: [], in: context)
        let saved = try context.fetch(FetchDescriptor<CaughtRecord>()).sorted { $0.pokemonID < $1.pokemonID }
        XCTAssertEqual(saved.map(\.pokemonID).sorted(), [201, 201, 521])
        XCTAssertEqual(saved.last?.gender, .female)
        XCTAssertEqual(Set(saved.compactMap(\.form)), ["d"])
        // Backup and back.
        let copy = try Backup.load(Backup(hunts: [], shinies: saved).data())
        XCTAssertEqual(copy.shinies.compactMap(\.form), ["d"])
    }

    func testSaveFilePlaces() throws {
        let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: .soulSilver))
        let places = dex.adding(all, generation: 4)
        XCTAssertEqual(places.species.filter { !FormList.isExtra($0) }, dex.species)
        XCTAssertEqual(places.species.filter { $0 % FormList.step == 201 }.count, 28)
        // Generation 2 has 26 letters and no gender differences.
        let gold = try XCTUnwrap(RegionalDexes.shared.dex(for: .gold)).adding(all, generation: 2)
        XCTAssertEqual(gold.species.filter { $0 % FormList.step == 201 }.count, 26)
        XCTAssertFalse(gold.species.contains(FormList.step + 25))

        let records = [caught(201, form: "c")]
        let base = ProfileProgress(dex: dex, records: records, manual: [])
        let shown = ProfileProgress(base, dex: places, slots: all, records: records)
        XCTAssertEqual(base.state(201), .owned)
        XCTAssertEqual(shown.state(201), .registered)
        XCTAssertEqual(shown.state(2 * FormList.step + 201), .owned)
        XCTAssertEqual(shown.state(FormList.step + 201), .missing)
    }
}
