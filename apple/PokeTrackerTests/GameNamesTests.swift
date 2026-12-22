import XCTest
@testable import PokeTracker

final class GameNamesTests: XCTestCase {
    typealias Row = PokemonPageView.OddsRow

    func testEveryGameHasAReadableColor() throws {
        for g in Game.allCases {
            let hex = try XCTUnwrap(OddsTable.game(g).color.flatMap { UInt32($0.dropFirst(), radix: 16) }, g.rawValue)
            for (dark, background) in [(true, UInt32(0x2C2C2E)), (false, 0xF2F2F7)] {
                let ratio = ReadableColor.ratio(ReadableColor.luminance(ReadableColor.mixed(hex, dark: dark)),
                                                ReadableColor.luminance(ReadableColor.components(background)))
                XCTAssertGreaterThanOrEqual(ratio, ReadableColor.contrast, g.rawValue)
            }
        }
    }

    private func row(_ g: Game, _ m: HuntMethod = .randomEncounter) -> Row {
        Row(games: [g], method: m, odds: OddsCalculator.bestOdds(game: g, method: m))
    }

    func testVersionsShareARow() {
        let rows = Row.merged([row(.y), row(.x), row(.y, .masuda), row(.emerald), row(.ruby), row(.fireRed)]) { _ in false }
        XCTAssertEqual(rows.map(\.games), [[.x, .y], [.y], [.ruby, .emerald], [.fireRed]])
    }

    func testDifferentLockOrOddsStaySeparate() {
        XCTAssertEqual(Row.merged([row(.sword), row(.shield)]) { $0.game == .sword }.count, 2)
        let other = Row(games: [.shield], method: .randomEncounter, odds: Odds(probability: 0.5, isApproximate: false))
        XCTAssertEqual(Row.merged([row(.sword), other]) { _ in false }.count, 2)
    }

    func testPlaceCountMatchesPlaces() throws {
        for g in [Game.scarlet, .platinum] {
            let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("shared/data/encounters/\(g.rawValue).json")
            let file = try JSONDecoder().decode(EncounterFile.self, from: Data(contentsOf: url))
            for id in [25, 129, 403, 999999] { XCTAssertEqual(file.placeCount(of: id), file.places(of: id).count) }
        }
    }
}
