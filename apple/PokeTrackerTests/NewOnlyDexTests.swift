import SwiftData
import XCTest
@testable import PokeTracker

final class NewOnlyDexTests: XCTestCase {
    func testSoulSilverShowsOnlyGen2InOrder() throws {
        let full = try XCTUnwrap(RegionalDexes.shared.dex(for: .soulSilver))
        let new = full.only(generation: Game.soulSilver.dexGeneration)
        XCTAssertEqual(new.species.count, 100)
        XCTAssertTrue(new.species.allSatisfy { (152...251).contains($0) })
        XCTAssertEqual(new.species, full.species.filter { (152...251).contains($0) })
        // Regional numbers stay those of the game, in the grid and in the boxes.
        let hoothoot = try XCTUnwrap(new.sections.first)
        XCTAssertEqual(hoothoot.number(of: 163), full.sections[0].number(of: 163))
        XCTAssertGreaterThan(hoothoot.number(of: 163), 1)
        let boxes = ProfileBox.boxes(new)
        XCTAssertEqual(boxes.map(\.species.count), [30, 30, 30, 10])
        XCTAssertEqual(boxes[1].first, full.sections[0].number(of: boxes[1].species[0]))
        XCTAssertEqual(ProfileProgress(dex: new, records: [], manual: [16, 163]).done, 1)
    }

    func testWhereTheSwitchShows() {
        XCTAssertFalse(Game.black.hasNewOnlyDex)
        for g in [Game.soulSilver, .fireRed, .letsGoEevee, .omegaRuby, .shiningPearl, .legendsZA, .scarlet] {
            XCTAssertEqual(g.hasNewOnlyDex, g != .fireRed, g.rawValue)
        }
    }

    @MainActor func testChoiceIsSavedAndSurvivesOlderApps() throws {
        let p = GameProfile(game: .soulSilver, name: "")
        XCTAssertNil(Backup.ProfileDTO(p).newOnly)
        p.newOnly = false
        XCTAssertNil(p.newOnlyRaw)   // Nothing changed, nothing to sync.
        p.newOnly = true
        XCTAssertEqual(p.dex?.species.count, 100)
        var dto = try Backup.decoder.decode(Backup.ProfileDTO.self, from: Backup.encoder.encode(Backup.ProfileDTO(p)))
        let other = GameProfile(game: .soulSilver, name: "")
        dto.apply(to: other)
        XCTAssertTrue(other.newOnly)
        dto.newOnly = nil
        dto.apply(to: other)
        XCTAssertTrue(other.newOnly)
        dto.newOnly = false
        dto.apply(to: other)
        XCTAssertFalse(other.newOnly)
    }
}
