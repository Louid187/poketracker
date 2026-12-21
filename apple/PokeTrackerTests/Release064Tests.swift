import XCTest
@testable import PokeTracker

final class ProfileBoxTests: XCTestCase {
    func testSoulSilverBoxesFollowTheJohtoDex() throws {
        let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: .soulSilver))
        let boxes = ProfileBox.boxes(dex)
        XCTAssertEqual(boxes.flatMap(\.species), dex.species)
        XCTAssertEqual(boxes[0].species.prefix(3), [152, 153, 154]) // Chikorita's line comes first in Johto
        XCTAssertEqual(boxes[0].range, "001 – 030")
        XCTAssertEqual(boxes[1].range, "031 – 060")
        XCTAssertTrue(boxes.dropLast().allSatisfy { $0.species.count == 30 })
    }

    func testEveryGameKeepsEverySpeciesOnceAndPartsStartNewBoxes() throws {
        for game in RegionalDexes.shared.games {
            let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: game))
            let boxes = ProfileBox.boxes(dex)
            XCTAssertEqual(boxes.flatMap(\.species), dex.species, game.name)
            XCTAssertEqual(boxes.map(\.number), Array(1...boxes.count), game.name)
            XCTAssertTrue(boxes.allSatisfy { !$0.species.isEmpty && $0.species.count <= 30 }, game.name)
        }
        let sword = ProfileBox.boxes(try XCTUnwrap(RegionalDexes.shared.dex(for: .sword)))
        XCTAssertGreaterThan(Set(sword.map(\.part)).count, 1)
    }

    /// Only what is physically in the save fills a box; registered and Mythical ones don't.
    func testBoxCountsOwnedOnly() {
        let dex = RegionalDex(name: "Test", sections: [.init(id: "a", name: "A", species: [4, 5, 6, 151])])
        let evolved = CaughtRecord(pokemonID: 4, isShiny: false, game: .soulSilver, method: nil)
        evolved.evolvedToPokemonID = 6
        let progress = ProfileProgress(dex: dex, records: [evolved], manual: [], mythical: [151])
        let count = ProfileBox.boxes(dex)[0].count(progress)
        XCTAssertEqual(count.have, 1)
        XCTAssertEqual(count.total, 3)
        XCTAssertEqual(progress.done, 3)
    }

    func testLayoutFollowsTheCollectionUntilChosen() {
        XCTAssertEqual(ProfileLayout.resolve("", collection: "boxes"), .boxes)
        XCTAssertEqual(ProfileLayout.resolve("", collection: "list"), .grid)
        XCTAssertEqual(ProfileLayout.resolve("grid", collection: "boxes"), .grid)
        XCTAssertEqual(ProfileLayout.resolve("boxes", collection: "grid"), .boxes)
    }
}
