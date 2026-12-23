import XCTest
@testable import PokeTracker

final class ToolTests: XCTestCase {
    private let garchompIVs = [24, 12, 30, 16, 23, 5], garchompEVs = [74, 190, 91, 48, 84, 23]

    private func reading(_ level: Int, ivs: [Int], evs: [Int]) throws -> IVCheck.Reading {
        let c = try XCTUnwrap(StatCheck(pokemonID: 445, game: .platinum, level: level, nature: Nature.named("adamant")))
        return .init(level: level, seen: (0..<6).map { c.value($0, iv: ivs[$0], ev: evs[$0]) }, trained: evs)
    }

    func testSeveralLevelsNarrowDown() throws {
        let readings = try [20, 21, 23, 50, 51].map { try reading($0, ivs: garchompIVs, evs: garchompEVs) }
        let one = try XCTUnwrap(IVCheck(pokemonID: 445, game: .platinum, nature: Nature.named("adamant"), readings: [readings[0]]))
        let many = try XCTUnwrap(IVCheck(pokemonID: 445, game: .platinum, nature: Nature.named("adamant"), readings: readings))
        for s in 0..<6 {
            XCTAssertTrue(many.ivs[s].contains(garchompIVs[s]))
            XCTAssertLessThan(many.ivs[s].count, one.ivs[s].count)
        }
    }

    func testCharacteristic() throws {
        XCTAssertEqual(Nature.characteristics.map(\.count), Array(repeating: 5, count: 6))
        let line = IVCheck.Characteristic(stat: 5, remainder: 0)
        XCTAssertEqual(line.name, "Likes to run")
        let c = try XCTUnwrap(IVCheck(pokemonID: 445, game: .platinum, nature: nil, readings: [], characteristic: line))
        XCTAssertEqual(c.ivs[5], [0, 5, 10, 15, 20, 25, 30])
        XCTAssertEqual(c.ivs[0], Array(0...30), "no other IV is higher")
        XCTAssertEqual(c.label(5), "IV 0, 5 … 30")
        // The right one never rules out the real IVs; Defense is the highest with 30.
        let r = try reading(50, ivs: garchompIVs, evs: garchompEVs)
        let right = try XCTUnwrap(IVCheck(pokemonID: 445, game: .platinum, nature: Nature.named("adamant"), readings: [r],
                                          characteristic: .init(stat: 2, remainder: 0)))
        XCTAssertEqual(right.ivs[2], [30])
        for s in 0..<6 { XCTAssertTrue(right.ivs[s].contains(garchompIVs[s])) }
        let wrong = try XCTUnwrap(IVCheck(pokemonID: 445, game: .platinum, nature: Nature.named("adamant"), readings: [r],
                                          characteristic: .init(stat: 5, remainder: 0)))
        XCTAssertFalse(wrong.characteristicFits)
        // Not in Generation 3.
        XCTAssertEqual(IVCheck(pokemonID: 25, game: .emerald, nature: nil, readings: [], characteristic: line)?.isNarrowed(5), false)
    }

    func testRatings() throws {
        XCTAssertEqual(IVCheck.Rating.allCases.flatMap { Array($0.ivs) }.sorted(), Array(0...31))
        let c = try XCTUnwrap(IVCheck(pokemonID: 25, game: .scarlet, nature: nil, readings: [], ratings: [.best, .veryGood, nil, nil, nil, .noGood]))
        XCTAssertEqual(c.known.map(\.stat), [0, 5])
        XCTAssertEqual(c.label(1), "IV 26–29")
        XCTAssertEqual(IVCheck(pokemonID: 25, game: .platinum, nature: nil, readings: [], ratings: [.best])?.isNarrowed(0), false)
    }

    func testHiddenPower() throws {
        func type(_ game: Game, _ ivs: [Int]) throws -> String? {
            let c = try XCTUnwrap(StatCheck(pokemonID: 150, game: game, level: 100, nature: nil))
            let r = IVCheck.Reading(level: 100, seen: (0..<6).map { c.value($0, iv: ivs[$0], ev: 0) })
            return IVCheck(pokemonID: 150, game: game, nature: nil, readings: [r])?.hiddenPower(in: game)
        }
        // The well-known spreads.
        XCTAssertEqual(try type(.platinum, [31, 31, 31, 31, 31, 31]), "dark")
        XCTAssertEqual(try type(.platinum, [31, 0, 31, 30, 31, 31]), "grass")
        XCTAssertEqual(try type(.platinum, [31, 0, 30, 31, 31, 31]), "ice")
        XCTAssertEqual(try type(.platinum, [31, 0, 31, 30, 31, 30]), "fire")
        XCTAssertEqual(try type(.gold, [15, 15, 15, 15, 15, 15]), "dark")
        XCTAssertNil(try type(.scarlet, [31, 31, 31, 31, 31, 31]))
    }

    func testTraining() throws {
        let json = """
        {"game":"x","methods":{"horde":{"name":"Horde","random":true},"walk":{"name":"Walk","random":true},"gift":{"name":"Gift","random":false}},
         "conditions":{"time-day":{"name":"During the day","group":"Time","default":true},"time-night":{"name":"At night","group":"Time","default":false}},
         "locations":[
          {"name":"A","areas":[{"name":"","tables":[{"method":"horde","entries":[{"p":19,"min":5,"max":5,"s":1,"r":60},{"p":129,"min":5,"max":5,"s":2,"r":40}]}]},{"name":"2F","tables":[{"method":"walk","entries":[{"p":19,"min":5,"max":5,"s":1,"r":100}]}]}]},
          {"name":"B","areas":[{"name":"","tables":[{"method":"walk","entries":[{"p":19,"min":5,"max":5,"s":1,"r":100,"c":["time-night"]},{"p":10,"min":5,"max":5,"s":1,"r":100,"c":["time-day"]}]}]}]},
          {"name":"C","areas":[{"name":"","tables":[{"method":"gift","entries":[{"p":135,"min":5,"max":5}]}]}]}]}
        """
        let file = try JSONDecoder().decode(EncounterFile.self, from: Data(json.utf8))
        // Rattata and Magikarp give one point for Speed each, Caterpie one for HP.
        let speed = Training(stat: 5, file: file)
        XCTAssertEqual(speed.spots.map(\.location), ["A", "B"], "each place once, with its best spot")
        XCTAssertEqual(speed.spots[0].points, 5, accuracy: 0.001)
        XCTAssertEqual(speed.spots[1].points, 1, accuracy: 0.001)
        XCTAssertEqual(speed.spots[1].when, "At night")
        XCTAssertEqual(speed.pokemon.map(\.entry.id), [19, 129], "gifts can't be battled")
        XCTAssertEqual(Training(stat: 0, file: file).spots.map(\.when), ["During the day"])
        XCTAssertFalse(Training.games.contains(.gold))
        XCTAssertFalse(Training.games.contains(.legendsArceus))
    }
}
