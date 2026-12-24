import SwiftData
import XCTest
@testable import PokeTracker

final class FilterChipTests: XCTestCase {
    /// Every part of a filter shows as a chip, and taking out all chips leaves only the status buttons.
    func testChipsCoverEveryPart() {
        var f = CollectionFilter()
        f.status = .needsEvolution
        f.generations = [2]; f.includeForms = false; f.types = ["fire", "water"]; f.eggGroups = [Facts.shared.eggGroups[0].id]
        f.caughtIn = ["scarlet"]; f.currentlyIn = [Location.homeRaw]; f.foundBy = .hunt; f.methods = [CollectionFilter.noMethod]
        f.flags = Set(CollectionFilter.Flag.allCases); f.dateFrom = Date(); f.minEncounters = 500; f.balls = ["none"]; f.genders = ["none"]; f.tags = ["none"]
        f.profiles = ["none"]; f.natures = ["jolly"]; f.abilities = ["1"]; f.heldItems = ["1"]; f.moves = ["1"]
        f.minLevel = 10; f.maxLevel = 50; f.perfectIVs = 5; f.maxMinutes = 90; f.hasNotes = true; f.isEvent = true
        f.marks = ["none"]; f.ribbons = ["none"]; f.teraTypes = ["fire"]; f.sizes = ["XXL"]; f.isAlpha = true
        let chips = f.chips()
        XCTAssertEqual(Set(chips.map(\.id)).count, chips.count)
        // Types and flags have several chips, the rest one each.
        XCTAssertEqual(chips.count, f.activeCount + 1 + CollectionFilter.Flag.allCases.count - 1)
        let names = Set(chips.map(\.name))
        XCTAssertTrue(names.isSuperset(of: ["Generation 2", "Fire", "Scarlet", "500+ Encounters", "Lv. 10–50", "≤ 90 min", "No Ball", "No Method", "Fire Tera", "Jolly"]), "\(names)")
        for c in chips { c.remove(&f) }
        XCTAssertTrue(f.isEmpty)
    }

    func testManyOfAKindAreOneChip() {
        var f = CollectionFilter()
        f.types = ["fire", "water", "grass", "ice"]
        XCTAssertEqual(f.chips().map(\.name), ["4 Types"])
        f.chips()[0].remove(&f)
        XCTAssertTrue(f.isEmpty)
    }

    func testQuickGamesStartWithTheChosenOnes() {
        XCTAssertEqual(FilterSheet.quick(chosen: [.sword], last: [.black, .sword, .black]), [.sword, .black, .scarlet])
    }

    func testLastPicked() {
        XCTAssertEqual(LastPicked.adding(4, to: "1,2,3,5"), "4,1,2,3")
        XCTAssertEqual(LastPicked.adding(2, to: "1,2"), "2,1")
        XCTAssertEqual(LastPicked.ids(""), [])
    }
}

final class MassChangeTests: XCTestCase {
    private func context() throws -> ModelContext {
        ModelContext(try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
    }

    func testSeveralChangesAtOnce() throws {
        let context = try context()
        let charmander = CaughtRecord(pokemonID: 4, isShiny: false, game: .scarlet, method: nil)
        let magnemite = CaughtRecord(pokemonID: 81, isShiny: false, game: .scarlet, method: nil)
        charmander.profileID = UUID(); charmander.tags = ["Old", "Living Dex"]
        [charmander, magnemite].forEach(context.insert)
        var c = MassChange()
        c.game = .sword; c.ball = .set("luxury"); c.gender = .set("female"); c.date = .set(nil)
        c.location = .set(Location.homeRaw); c.needsEvolution = true; c.addedTags = ["New"]; c.removedTags = ["old"]
        c.apply(to: [charmander, magnemite], pokemonIDs: [4, 81], isShiny: false, lastGame: .violet, in: context)
        XCTAssertEqual(charmander.game, .sword)
        XCTAssertNil(charmander.profileID)
        XCTAssertEqual(charmander.ballRaw, "luxury")
        XCTAssertEqual(charmander.genderRaw, "female")
        XCTAssertNil(magnemite.genderRaw)
        XCTAssertTrue(charmander.dateUnknown)
        XCTAssertEqual(charmander.currentlyInRaw, Location.homeRaw)
        XCTAssertTrue(charmander.needsEvolution)
        XCTAssertEqual(charmander.tags, ["Living Dex", "New"])
    }

    func testCaughtAlsoChangesTheNewOnes() throws {
        let context = try context()
        let bulbasaur = CaughtRecord(pokemonID: 1, isShiny: true, game: .scarlet, method: nil)
        context.insert(bulbasaur)
        let id = UUID()
        var c = MassChange()
        c.caught = true; c.game = .sword; c.ball = .set("great"); c.profileID = .set(id)
        let all = c.apply(to: [bulbasaur], pokemonIDs: [1, 4], isShiny: true, lastGame: .violet, profileGame: .sword, in: context)
        XCTAssertEqual(all.count, 2)
        XCTAssertTrue(all.allSatisfy { $0.game == .sword && $0.ballRaw == "great" && $0.profileID == id && $0.isShiny })
    }

    func testKeepLeavesEverythingAlone() throws {
        let context = try context()
        let r = CaughtRecord(pokemonID: 1, isShiny: false, game: .scarlet, method: nil)
        r.ballRaw = "poke"; r.genderRaw = "male"
        context.insert(r)
        var c = MassChange()
        XCTAssertTrue(c.isEmpty)
        c.profileID = .set(UUID())
        // Its save file is of another game.
        c.apply(to: [r], pokemonIDs: [1], isShiny: false, lastGame: .violet, profileGame: .sword, in: context)
        XCTAssertNil(r.profileID)
        XCTAssertEqual(r.ballRaw, "poke")
        XCTAssertEqual(r.genderRaw, "male")
        XCTAssertEqual(r.game, .scarlet)
    }
}
