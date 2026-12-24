import XCTest
@testable import PokeTracker

final class ExclusivesTests: XCTestCase {
    private func only(_ game: Game) -> Set<Int> { Set(Availability.shared.exclusives(of: game)) }

    func testEveryPairHasBothSides() {
        XCTAssertEqual(VersionPair.all.count, 15)
        for pair in VersionPair.all {
            XCTAssertFalse(only(pair.left).isEmpty, pair.name)
            XCTAssertFalse(only(pair.right).isEmpty, pair.name)
            XCTAssertTrue(only(pair.left).isDisjoint(with: only(pair.right)), pair.name)
        }
    }

    /// Checked against Serebii's list of each pair (2026-12-24).
    func testKnownExclusives() {
        XCTAssertTrue(only(.diamond).isSuperset(of: [408, 409, 483]))
        XCTAssertTrue(only(.pearl).isSuperset(of: [410, 411, 484]))
        XCTAssertTrue(only(.x).isSuperset(of: [127, 345, 347, 716]), "without the Friend Safari")
        XCTAssertTrue(only(.y).isSuperset(of: [138, 140, 214, 246, 717]))
        XCTAssertTrue(only(.sword).isSuperset(of: [791, 841, 888]))
        XCTAssertTrue(only(.shield).isSuperset(of: [792, 842, 889]))
        XCTAssertTrue(only(.black2).contains(379))
        XCTAssertTrue(only(.white2).contains(378))
        // Both genders, and Dynamax Adventures, are in both.
        XCTAssertTrue(only(.shield).isDisjoint(with: [10025, 765, 766]))
        XCTAssertFalse(only(.violet).contains(10248))
        XCTAssertFalse(Availability.shared.pokemon(in: .letsGoPikachu).contains(212), "no Scizor in Let's Go")
    }

    func testLinesStayTogether() {
        XCTAssertEqual(VersionPair.lines([248, 246, 247, 207]), [[207], [246, 247, 248]])
        // Forms keep to their own line.
        XCTAssertEqual(VersionPair.lines([10103, 10104, 1007]), [[10103, 10104], [1007]])
        let sword = VersionPair.lines(Availability.shared.exclusives(of: .sword))
        XCTAssertTrue(sword.contains([10166, 865]), "\(sword)")
        XCTAssertTrue(sword.contains([83]))
        for game in VersionPair.all.flatMap(\.games) {
            let ids = Availability.shared.exclusives(of: game)
            XCTAssertEqual(VersionPair.lines(ids).flatMap { $0 }.sorted(), ids.sorted(), game.name)
        }
    }

    /// User, 2026-12-24: "check that Pokémon like Zangoose and its counterpart are next to each other".
    @MainActor func testCounterpartsFaceEachOther() throws {
        func facing(_ id: Int, _ left: Game) throws -> Int? {
            let pair = try XCTUnwrap(VersionPair.all.first { $0.left == left })
            let row = VersionPair.rows(VersionPair.lines(of: pair.left), VersionPair.lines(of: pair.right)).first { $0.left?.contains(id) == true }
            return row?.right?.first
        }
        for (id, game, other) in [(335, Game.ruby, 336), (335, .omegaRuby, 336), (335, .brilliantDiamond, 336), (311, .black, 312), (338, .sword, 337),
                                  (371, .sword, 443), (633, .sword, 246), (246, .diamond, 371), (246, .scarlet, 371), (408, .omegaRuby, nil),
                                  (10103, .sun, 10101), (207, .heartGold, 225), (127, .x, 214), (1007, .scarlet, 1008)] as [(Int, Game, Int?)] {
            XCTAssertEqual(try facing(id, game), other, "\(id) in \(game.name)")
        }
        for pair in VersionPair.all {
            let left = VersionPair.lines(of: pair.left), right = VersionPair.lines(of: pair.right)
            let rows = VersionPair.rows(left, right)
            XCTAssertEqual(rows.compactMap(\.left).count, left.count, pair.name)
            XCTAssertEqual(Set(rows.compactMap(\.right)), Set(right), pair.name)
            XCTAssertLessThanOrEqual(rows.filter { $0.left == nil || $0.right == nil }.count, 1, pair.name)
            let pairs = Availability.shared.counterparts.map(Set.init)
            let strangers = rows.filter { r in r.left != nil && r.right != nil && !pairs.contains([r.left![0], r.right![0]]) }
            XCTAssertTrue(strangers.isEmpty, "\(pair.name): \(strangers)")
        }
    }

    func testStartsWithTheLastGame() {
        XCTAssertEqual(VersionPair.start(.soulSilver)?.left, .heartGold)
        XCTAssertEqual(VersionPair.start(.crystal)?.third, .crystal)
        XCTAssertEqual(VersionPair.start(.legendsZA)?.left, .scarlet)
    }
}
