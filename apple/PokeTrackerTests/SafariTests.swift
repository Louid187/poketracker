import XCTest
@testable import PokeTracker

final class SafariTests: XCTestCase {
    private var book: SafariBook { SafariBook.shared! }
    private func advice(_ id: Int, _ game: Game, balls: Int = 30) async -> (SafariSolver.Advice, SafariOdds) {
        let odds = book.odds(id, in: game)!
        return (await SafariSolver(odds).advice(balls: balls, state: odds.start), odds)
    }

    func testEveryGameAndPokemon() {
        XCTAssertEqual(book.playable.count, 10)
        for g in book.playable {
            for id in book.pokemon(in: g) {
                XCTAssertNotNil(Pokedex.shared.entry(id))
                let odds = book.odds(id, in: g)!
                XCTAssertTrue((0...1).contains(odds.catchChance(odds.start)) && (0...1).contains(odds.fleeChance(odds.start)))
            }
        }
        XCTAssertNil(book.odds(128, in: .emerald))
    }

    /// The numbers of a second calculation in Python.
    func testChances() async {
        let (tauros, odds) = await advice(128, .fireRed)
        XCTAssertEqual(odds.catchChance(odds.start), 0.0809, accuracy: 0.0005)
        XCTAssertEqual(odds.fleeChance(odds.start), 0.45, accuracy: 0.0001)
        XCTAssertEqual(odds.onlyBalls(odds.start, balls: 30), 0.164, accuracy: 0.001)
        XCTAssertEqual(tauros.chances[.ball]!, 0.178, accuracy: 0.002)
        XCTAssertEqual(tauros.chances[.bait]!, 0.191, accuracy: 0.002)
        XCTAssertEqual(tauros.chances[.rock]!, 0.101, accuracy: 0.002)
        XCTAssertEqual(tauros.best, .bait)
        XCTAssertEqual(tauros.plan.first, .init(thrown: .bait, times: 2))
        // One bait later the advice is still the same plan.
        let next = await SafariSolver(odds).advice(balls: 30, state: odds.state(after: .bait, mood: .eating, from: odds.start))
        XCTAssertEqual(next.plan.first, .init(thrown: .bait, times: 1))
        let magikarp = await advice(129, .leafGreen).0
        XCTAssertEqual(magikarp.plan, [.init(thrown: .ball, times: 8)])
        XCTAssertEqual(magikarp.chance, 0.91, accuracy: 0.002)
    }

    func testHoennPokeblock() async {
        let (heracross, odds) = await advice(214, .emerald)
        XCTAssertEqual(heracross.best, .block)
        XCTAssertEqual(heracross.chances[.block]!, 0.712, accuracy: 0.003)
        XCTAssertEqual(heracross.chances[.ball]!, 0.635, accuracy: 0.003)
        // A first one it doesn't mind takes off exactly 3 of 3: it can't flee any more. One it likes leaves 1.
        XCTAssertEqual(odds.fleeChance(odds.state(after: .block, mood: .curious, from: odds.start)), 0)
        XCTAssertEqual(odds.fleeChance(odds.state(after: .block, mood: .enthralled, from: odds.start)), 0.05)
        XCTAssertEqual(odds.fleeChance(odds.state(after: .block, mood: .ignored, from: odds.start)), 0.15, accuracy: 0.0001)
        XCTAssertEqual(odds.fleeChance(odds.state(after: .near, mood: nil, from: odds.start)), 0.35, accuracy: 0.0001)
    }

    func testBaitAndMudAreSwapped() {
        let marsh = book.odds(455, in: .platinum)!, johto = book.odds(455, in: .heartGold)!
        XCTAssertGreaterThan(marsh.catchChance(marsh.outcomes(marsh.start, .bait)[0].state), marsh.catchChance(marsh.start))
        XCTAssertLessThan(johto.catchChance(johto.outcomes(johto.start, .bait)[0].state), johto.catchChance(johto.start))
        XCTAssertGreaterThan(johto.catchChance(johto.outcomes(johto.start, .mud)[0].state), johto.catchChance(johto.start))
    }

    func testVisit() {
        let odds = book.odds(128, in: .fireRed)!
        var v = SafariVisit()
        v.add(.bait, against: 128, odds)
        XCTAssertEqual([v.balls, v.turns.count], [30, 1])
        XCTAssertEqual(v.turns[0].mood, .eating)
        XCTAssertEqual(odds.fleeChance(v.state(128, odds)), 0.1, accuracy: 0.0001)
        v.add(.ball, against: 128, odds)
        XCTAssertEqual(v.balls, 29)
        v.turns[1].mood = .watching
        XCTAssertEqual(odds.fleeChance(v.state(128, odds)), 0.45, accuracy: 0.0001)
        v.undo()
        XCTAssertEqual([v.balls, v.turns.count], [30, 1])
        // Caught without a ball counted: it takes one.
        v.end(128, caught: true)
        XCTAssertEqual([v.balls, v.caught, v.turns.count], [29, 1, 0])
        v.add(.ball, against: 113, book.odds(113, in: .fireRed)!)
        v.end(113, caught: true)
        XCTAssertEqual([v.balls, v.caught], [28, 2])
        v.blocks = ["peak": 14]
        let saved = SafariVisit.saving(v, of: .fireRed, in: "")
        XCTAssertEqual(SafariVisit.of(.fireRed, in: saved), v)
        XCTAssertEqual(SafariVisit.of(.emerald, in: saved), SafariVisit())
        v.restart(balls: 30)
        XCTAssertEqual([v.balls, v.caught, v.blocks?["peak"]], [30, 0, 14])
    }

    func testBlocks() throws {
        XCTAssertEqual([book.times(.peak, days: 0), book.times(.peak, days: 70), book.times(.water, days: 250)], [1, 3, 7])
        let json = """
        {"game":"heartGold","methods":{},"conditions":{},"locations":[{"name":"Johto Safari Zone","areas":[{"name":"A","tables":[{"method":"walk","entries":[
        {"p":447,"min":1,"max":1,"c":["johto-safari-blocks-forest-min-28","johto-safari-blocks-peak-min-42"]},
        {"p":246,"min":1,"max":1,"c":["johto-safari-blocks-peak-min-5"]},{"p":246,"min":1,"max":1,"c":["johto-safari-blocks-inactive"]}]}]}]}]}
        """
        let file = try JSONDecoder().decode(EncounterFile.self, from: Data(json.utf8))
        XCTAssertEqual(SafariBlock.needs(of: 447, in: file), [.forest: 28, .peak: 42])
        XCTAssertEqual(SafariBlock.needs(of: 246, in: file), [:])
    }
}
