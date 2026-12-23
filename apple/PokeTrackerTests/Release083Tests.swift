import SwiftData
import XCTest
@testable import PokeTracker

/// The fixes of 0.8.3.
final class Release083Tests: XCTestCase {
    func testSearchStaysInsideWords() {
        XCTAssertFalse("Feather Ball".matchesSearch("herba"))
        for (text, query) in [("Sweet Herba Mystica", "herba"), ("Feather Ball", "featherball"), ("Feather Ball", "ball fea"),
                              ("Ho-Oh", "hooh"), ("Mr. Mime", "mrmime"), ("Farfetch’d", "farfetchd"), ("Farfetch'd", "farfetch’d"),
                              ("10,000,000 Volt Thunderbolt", "10000000"), ("Flabébé", "flabebe"), ("Route 29", "route29")] {
            XCTAssertTrue(text.matchesSearch(query), "\(query) in \(text)")
        }
        XCTAssertFalse("Route 29".matchesSearch("oute29"))
    }

    // MARK: Chains

    /// Every method with a chain, in every game: the forecast is the same as counting encounter by encounter.
    func testForecastFollowsEveryChain() {
        var checked = 0
        for game in Game.allCases {
            for method in game.methods where method.chainLabel(in: game) != nil {
                var settings = HuntSettings()
                settings.shinyCharm = true
                for start in [0, 5, 35] {
                    let hunt = Hunt(pokemonID: 25, game: game, method: method, settings: settings)
                    hunt.chain = start
                    var open = 1.0
                    for k in 0..<700 { open *= 1 - OddsCalculator.odds(game: game, method: method, settings: settings, chain: start + k).probability }
                    let name = "\(game.rawValue) \(method.rawValue) \(start)"
                    XCTAssertEqual(hunt.history.chance(next: 700), 1 - open, accuracy: 1e-9, name)
                    XCTAssertEqual(hunt.history.chance(after: 700), 1 - open, accuracy: 1e-9, name)
                }
                checked += 1
            }
        }
        XCTAssertGreaterThanOrEqual(checked, 21)
    }

    /// What was forecast is what "Chance by now" says once those encounters are counted.
    func testForecastMeetsChanceByNow() {
        let hunt = Hunt(pokemonID: 25, game: .diamond, method: .pokeRadar, settings: HuntSettings())
        let forecast = hunt.history.chance(after: 60)
        let half = hunt.history.encounters(forChance: 0.5)
        XCTAssertLessThan(half, hunt.odds.encounters(forChance: 0.5) / 10)
        for _ in 0..<60 { hunt.addEncounters(1) }
        XCTAssertEqual(hunt.history.chanceNow, forecast, accuracy: 1e-12)
        XCTAssertEqual(hunt.history.encounters(forChance: 0.5), half)
        // A broken chain starts over: further away than before.
        hunt.breakChain()
        XCTAssertGreaterThan(hunt.history.encounters(forChance: 0.5), half)
    }

    func testExpected() {
        let odds = Odds(probability: 1.0 / 4096, isApproximate: false)
        XCTAssertEqual(OddsHistory(stretches: [], odds: odds).expected, 4096, accuracy: 0.001)
        let settings = HuntSettings()
        let ahead = OddsCalculator.ahead(game: .diamond, method: .pokeRadar, settings: settings, chain: 0)
        var open = 1.0, sum = 0.0
        for k in 0..<20_000 { sum += open; open *= 1 - OddsCalculator.odds(game: .diamond, method: .pokeRadar, settings: settings, chain: k).probability }
        XCTAssertEqual(OddsHistory(stretches: [], odds: odds, ahead: ahead).expected, sum, accuracy: 0.01)
        // At the end of the chain, or without one, nothing changes any more.
        XCTAssertTrue(OddsCalculator.ahead(game: .diamond, method: .pokeRadar, settings: settings, chain: 40).isEmpty)
        XCTAssertTrue(OddsCalculator.ahead(game: .scarlet, method: .randomEncounter, settings: settings, chain: 0).isEmpty)
    }

    // MARK: Area hunt

    func testAreaTapsSurviveLeaving() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        var taps = AreaTaps()
        taps.add(25, count: 1, in: hunt)
        taps.add(26, count: 5, in: hunt)
        taps = FilterStore.decode(FilterStore.encode(taps), as: AreaTaps.self) ?? AreaTaps()
        XCTAssertEqual(taps.last(hunt), AreaTaps.Tap(pokemonID: 26, count: 5))
        XCTAssertEqual(taps.takeBack(in: hunt)?.pokemonID, 26)
        XCTAssertEqual(taps.last(hunt)?.pokemonID, 25)
        // Another hunt has its own, and a new phase starts empty.
        XCTAssertNil(taps.last(Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())))
        hunt.phaseStartEncounters = 6
        XCTAssertNil(taps.last(hunt))
        XCTAssertNil(taps.takeBack(in: hunt))
    }

    // MARK: Never shiny

    @MainActor func testNeverShinyIsNotMissing() throws {
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let victini = CaughtRecord(pokemonID: 494, game: .black, method: nil)
        c.mainContext.insert(victini)
        let f = CollectionFilter(), all = Pokedex.shared.entries
        let never = all.filter { ShinyLocks.shared.neverShiny($0.id) }.count
        XCTAssertEqual(never, 37)
        XCTAssertEqual(f.progress(byPokemon: [:]).total, all.count)
        XCTAssertEqual(f.progress(byPokemon: [:], shiny: true).total, all.count - never)
        XCTAssertFalse(f.entries(all, byPokemon: [:], shiny: true).contains { $0.id == 494 })
        // One that was saved anyway stays.
        XCTAssertEqual(f.progress(byPokemon: [494: [victini]], shiny: true).total, all.count - never + 1)
        XCTAssertTrue(f.entries(all, byPokemon: [494: [victini]], shiny: true).contains { $0.id == 494 })

        let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: .black))
        let shiny = dex.shinyOnly(keeping: [])
        XCTAssertEqual(shiny.species.count, dex.species.count - dex.species.filter { ShinyLocks.shared.neverShiny($0) }.count)
        XCTAssertFalse(shiny.species.contains(494))
        XCTAssertEqual(shiny.sections[0].number(of: 495), dex.sections[0].number(of: 495))
        XCTAssertTrue(dex.shinyOnly(keeping: [494]).species.contains(494))
    }

    func testAddingAShinyAsks() {
        XCTAssertNotNil(ShinyLocks.shared.catchWarning(494, in: .black, method: nil))
        XCTAssertNil(ShinyLocks.shared.catchWarning(643, in: .black, method: nil))
        XCTAssertNotNil(ShinyLocks.shared.catchWarning(643, in: .black, method: .softReset))
    }
}
