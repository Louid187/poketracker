import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class Release065Tests: XCTestCase {
    private func container() throws -> ModelContainer {
        try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self,
                           HuntDay.self, TrashItem.self, SyncMeta.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
    private let all = Pokedex.shared.entries
    private func isForm(_ e: PokemonEntry) -> Bool { Pokedex.shared.base(of: e.dex)?.id != e.id }

    // MARK: Box order

    func testBothOptionsOffKeepPlainDexOrder() {
        let boxes = DexBox.boxes(all) { _ in false }
        XCTAssertEqual(boxes.flatMap(\.entries).map(\.id), all.map(\.id))
        XCTAssertTrue(boxes.allSatisfy { $0.part.isEmpty })
    }

    func testEveryOptionKeepsEveryPokemonOnce() {
        for gen in [false, true] {
            for forms in [false, true] {
                let boxes = DexBox.boxes(all, byGeneration: gen, formsApart: forms) { _ in false }
                XCTAssertEqual(boxes.flatMap(\.entries).map(\.id).sorted(), all.map(\.id).sorted(), "\(gen) \(forms)")
                XCTAssertEqual(boxes.map(\.number), Array(1...boxes.count))
                XCTAssertTrue(boxes.allSatisfy { !$0.entries.isEmpty && $0.entries.count <= 30 })
            }
        }
    }

    func testFormsApartComeLastAndFirstBoxIsTheNationalDex() {
        let boxes = DexBox.boxes(all, formsApart: true) { _ in false }
        XCTAssertEqual(boxes[0].entries.map(\.dex), Array(1...30))
        let firstForms = boxes.firstIndex { $0.part == "Forms" }!
        XCTAssertTrue(boxes[..<firstForms].allSatisfy { !$0.entries.contains(where: isForm) })
        XCTAssertTrue(boxes[firstForms...].allSatisfy { $0.part == "Forms" && $0.entries.allSatisfy(isForm) })
    }

    func testGenerationsStartNewBoxes() {
        let boxes = DexBox.boxes(all, byGeneration: true, formsApart: true) { _ in false }
        XCTAssertEqual(boxes.first { $0.part == "Gen 2" }?.entries.first?.dex, 152)
        XCTAssertEqual(boxes.first { $0.part == "Gen 3" }?.entries.first?.dex, 252)
        // With forms inline, Alolan Rattata stays next to Rattata.
        let inline = DexBox.boxes(all, byGeneration: true) { _ in false }
        XCTAssertEqual(inline.flatMap(\.entries).map(\.id), all.map(\.id))
        XCTAssertEqual(inline.first { $0.entries.contains { $0.id == 10091 } }?.part, "Gen 1")
    }

    // MARK: Filling

    func testMarkBoxTogglesOnlyItsPlaces() {
        var fill = BoxFill(active: true, marked: [99])
        fill.toggle(1)
        fill.toggleAll([1, 2, 3])
        XCTAssertEqual(fill.marked, [1, 2, 3, 99])
        fill.toggleAll([1, 2, 3])
        XCTAssertEqual(fill.marked, [99])
    }

    func testSavingSkipsCaughtOnesAndCanLeaveTheDateOut() throws {
        let c = try container()
        let added = BoxFill.add([1, 4, 7], isShiny: false, game: .soulSilver, date: nil, existing: [4], in: c.mainContext)
        XCTAssertEqual(added, 2)
        let records = try c.mainContext.fetch(FetchDescriptor<CaughtRecord>())
        XCTAssertEqual(Set(records.map(\.pokemonID)), [1, 7])
        XCTAssertTrue(records.allSatisfy { $0.dateUnknown && $0.game == .soulSilver && !$0.isShiny && $0.profileID == nil })
    }

    func testSavingInAProfileLinksCatchesAndClearsRegistered() throws {
        let c = try container()
        let profile = GameProfile(game: .soulSilver, name: "")
        profile.registered = [152, 155]
        c.mainContext.insert(profile)
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        BoxFill.add([152, 153], isShiny: true, game: .soulSilver, date: day, profile: profile, existing: [], in: c.mainContext)
        let records = try c.mainContext.fetch(FetchDescriptor<CaughtRecord>())
        XCTAssertEqual(records.count, 2)
        XCTAssertTrue(records.allSatisfy { $0.profileID == profile.id && $0.isChance && $0.date == day && !$0.dateUnknown })
        XCTAssertEqual(profile.registered, [155])
        let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: .soulSilver))
        XCTAssertEqual(ProfileProgress(dex: dex, records: records, manual: profile.registered).owned, [152, 153])
    }

    func testAProfilesBoxesCanShowOnlyShinyOrNormal() throws {
        let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: .soulSilver))
        let records = [CaughtRecord(pokemonID: 152, isShiny: true, game: .soulSilver, method: nil),
                       CaughtRecord(pokemonID: 155, isShiny: false, game: .soulSilver, method: nil)]
        func progress(_ mode: CollectionMode?) -> ProfileProgress {
            ProfileProgress(dex: dex, records: records, manual: [158], only: mode)
        }
        XCTAssertEqual(progress(nil).owned, [152, 155])
        XCTAssertEqual(progress(.shiny).owned, [152])
        XCTAssertEqual(progress(.normal).owned, [155])
        XCTAssertEqual(progress(nil).state(158), .registered)
        XCTAssertEqual(progress(.normal).state(158), .registered)
        XCTAssertEqual(progress(.shiny).state(158), .missing)
    }
}
