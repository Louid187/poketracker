import XCTest
@testable import PokeTracker

/// The iOS app must reproduce every expected result in shared/data/odds-vectors.json,
/// and odds.json must list exactly the games and methods the app knows.
final class SharedOddsTests: XCTestCase {
    private struct VectorFile: Decodable {
        struct Vector: Decodable {
            let game: String, method: String, chain: Int
            let settings: [String: Setting]
            let p: Double, approximate: Bool
        }
        enum Setting: Decodable {
            case bool(Bool), int(Int), string(String)
            init(from d: Decoder) throws {
                let c = try d.singleValueContainer()
                if let b = try? c.decode(Bool.self) { self = .bool(b) }
                else if let i = try? c.decode(Int.self) { self = .int(i) }
                else { self = .string(try c.decode(String.self)) }
            }
        }
        let vectors: [Vector]
    }

    func testEveryVectorMatches() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("shared/data/odds-vectors.json")
        let file = try JSONDecoder().decode(VectorFile.self, from: Data(contentsOf: url))
        XCTAssertGreaterThan(file.vectors.count, 2000)
        var failures = 0
        for v in file.vectors {
            let game = try XCTUnwrap(Game(rawValue: v.game)), method = try XCTUnwrap(HuntMethod(rawValue: v.method))
            var s = HuntSettings()
            for (k, val) in v.settings {
                switch (k, val) {
                case ("shinyCharm", .bool(let b)): s.shinyCharm = b
                case ("lure", .bool(let b)): s.lure = b
                case ("diglettBonus", .bool(let b)): s.diglettBonus = b
                case ("shinyParent", .bool(let b)): s.shinyParent = b
                case ("sparklingPower", .int(let i)): s.sparklingPower = i
                case ("researchLevel", .string(let r)): s.researchLevel = ResearchLevel(rawValue: r) ?? .none
                default: XCTFail("unknown setting \(k)")
                }
            }
            let o = OddsCalculator.odds(game: game, method: method, settings: s, chain: v.chain)
            if abs(o.probability - v.p) / v.p > 1e-12 || o.isApproximate != v.approximate {
                failures += 1
                if failures < 5 { XCTFail("\(v.game) \(v.method) chain \(v.chain) \(v.settings): \(o.probability) vs \(v.p)") }
            }
        }
        XCTAssertEqual(failures, 0)
    }

    func testTableMatchesEnums() {
        XCTAssertEqual(Set(OddsTable.shared.games.map(\.id)), Set(Game.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(OddsTable.shared.methods.map(\.id)), Set(HuntMethod.allCases.map(\.rawValue)))
        for g in OddsTable.shared.games {
            for m in g.methods { XCTAssertNotNil(HuntMethod(rawValue: m.method), "\(g.id): \(m.method)") }
        }
    }

    func testNamesAndCountersFromTable() {
        XCTAssertEqual(Game.xd.name, "XD: Gale of Darkness")
        XCTAssertEqual(HuntMethod.randomEncounter.name(in: .scarlet), "Overworld")
        XCTAssertEqual(HuntMethod.randomEncounter.name(in: .black), "Random Encounters")
        XCTAssertNil(HuntMethod.massOutbreak.chainLabel(in: .legendsArceus))
        XCTAssertEqual(HuntMethod.massOutbreak.chainLabel(in: .scarlet), "Cleared")
        XCTAssertFalse(HuntMethod.numberBattled.chainCanBreak)
        XCTAssertTrue(HuntMethod.sosChain.chainCanBreak)
        XCTAssertEqual(HuntMethod.horde.defaultIncrement, 5)
        XCTAssertEqual(ResearchLevel.perfect.rolls, 3)
        XCTAssertEqual(Game.legendsArceus.methods.first, .randomEncounter)
    }
}
