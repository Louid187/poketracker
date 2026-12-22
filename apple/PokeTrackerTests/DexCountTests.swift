import XCTest
@testable import PokeTracker

/// What a save file counts to, for every game: the whole Dex, and only the generation's new Pokémon.
final class DexCountTests: XCTestCase {
    private let expected: [(games: [Game], all: Int, new: Int)] = [
        ([.gold, .silver, .crystal], 251, 100), ([.heartGold, .soulSilver], 256, 100),
        ([.ruby, .sapphire, .emerald], 202, 135), ([.omegaRuby, .alphaSapphire], 211, 135),
        ([.fireRed, .leafGreen], 151, 151), ([.letsGoPikachu, .letsGoEevee], 153, 151),
        ([.diamond, .pearl, .brilliantDiamond, .shiningPearl], 151, 81), ([.platinum], 210, 100),
        ([.black, .white], 156, 156), ([.black2, .white2], 301, 156),
        ([.x, .y], 457, 72), ([.legendsZA], 364, 72),
        ([.sun, .moon], 302, 81), ([.ultraSun, .ultraMoon], 403, 86),
        ([.sword, .shield], 584, 89), ([.legendsArceus], 242, 7), ([.scarlet, .violet], 664, 120),
    ]

    func testEveryGameCountsItsWholeDex() throws {
        XCTAssertEqual(Set(expected.flatMap(\.games)), Set(RegionalDexes.shared.games))
        for row in expected {
            for game in row.games {
                let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: game))
                let new = dex.only(generation: game.dexGeneration)
                XCTAssertEqual(ProfileProgress(dex: dex, records: [], manual: []).total, row.all, game.rawValue)
                XCTAssertEqual(ProfileProgress(dex: new, records: [], manual: []).total, row.new, game.rawValue)
            }
        }
        // Celebi is the hundredth of Johto.
        let johto = try XCTUnwrap(RegionalDexes.shared.dex(for: .soulSilver)).only(generation: 2)
        XCTAssertEqual(ProfileProgress(dex: johto, records: [], manual: Array(152...251)).done, 100)
    }
}
