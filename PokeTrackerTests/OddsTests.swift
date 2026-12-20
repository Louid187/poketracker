import XCTest
@testable import PokeTracker

/// Expected values are from Serebii's per-game shiny pages and ShinyHunt.com's odds engine.
final class OddsTests: XCTestCase {

    private func oneIn(_ game: Game, _ method: HuntMethod, chain: Int = 0,
                       _ configure: (inout HuntSettings) -> Void = { _ in }) -> Double {
        var s = HuntSettings()
        configure(&s)
        return OddsCalculator.odds(game: game, method: method, settings: s, chain: chain).oneIn
    }

    func testBaseOdds() {
        XCTAssertEqual(oneIn(.gold, .randomEncounter), 8192, accuracy: 0.5)
        XCTAssertEqual(oneIn(.platinum, .randomEncounter), 8192, accuracy: 0.5)
        XCTAssertEqual(oneIn(.x, .randomEncounter), 4096, accuracy: 0.5)
        XCTAssertEqual(oneIn(.scarlet, .randomEncounter), 4096, accuracy: 0.5)
        XCTAssertEqual(oneIn(.legendsZA, .randomEncounter), 4096, accuracy: 0.5)
    }

    func testShinyCharm() {
        XCTAssertFalse(Game.black.hasShinyCharm)
        XCTAssertEqual(oneIn(.black2, .randomEncounter) { $0.shinyCharm = true }, 2730.7, accuracy: 1)
        XCTAssertEqual(oneIn(.sword, .randomEncounter) { $0.shinyCharm = true }, 1365.7, accuracy: 1)
        // BDSP: the charm only helps eggs.
        XCTAssertEqual(oneIn(.brilliantDiamond, .randomEncounter) { $0.shinyCharm = true }, 4096, accuracy: 0.5)
        XCTAssertEqual(oneIn(.brilliantDiamond, .masuda) { $0.shinyCharm = true }, 512.4, accuracy: 1)
        // Scarlet/Violet fixed encounters and raids can't be boosted.
        XCTAssertEqual(oneIn(.scarlet, .softReset) { $0.shinyCharm = true }, 4096, accuracy: 0.5)
        XCTAssertEqual(oneIn(.violet, .teraRaid) { $0.shinyCharm = true }, 4096, accuracy: 0.5)
    }

    func testMasuda() {
        XCTAssertEqual(oneIn(.diamond, .masuda), 1638.6, accuracy: 1)
        XCTAssertEqual(oneIn(.black, .masuda), 1365.8, accuracy: 1)
        XCTAssertEqual(oneIn(.black2, .masuda) { $0.shinyCharm = true }, 1024.4, accuracy: 1)
        XCTAssertEqual(oneIn(.x, .masuda), 683.1, accuracy: 1)
        XCTAssertEqual(oneIn(.scarlet, .masuda) { $0.shinyCharm = true }, 512.4, accuracy: 1)
    }

    func testGen2ShinyParent() {
        XCTAssertEqual(oneIn(.crystal, .breeding) { $0.shinyParent = true }, 64, accuracy: 0.01)
        XCTAssertEqual(oneIn(.crystal, .breeding), 8192, accuracy: 0.5)
    }

    func testPokeRadarDPPt() {
        XCTAssertEqual(oneIn(.platinum, .pokeRadar, chain: 0), 8192, accuracy: 1)
        XCTAssertEqual(oneIn(.platinum, .pokeRadar, chain: 40), 199.8, accuracy: 0.5)
        XCTAssertEqual(oneIn(.platinum, .pokeRadar, chain: 99), 199.8, accuracy: 0.5)
    }

    func testPokeRadarBDSP() {
        // Serebii's BDSP chain table.
        let table: [Int: Double] = [0: 4096, 1: 3855, 10: 2521, 16: 2048, 29: 1456, 30: 1310,
                                    35: 1192, 36: 993, 37: 799, 38: 400, 39: 200, 40: 99, 100: 99]
        for (chain, expected) in table {
            XCTAssertEqual(oneIn(.shiningPearl, .pokeRadar, chain: chain), expected, accuracy: 1.5, "chain \(chain)")
        }
    }

    func testChainFishing() {
        XCTAssertEqual(oneIn(.x, .chainFishing, chain: 0), 4096, accuracy: 0.5)
        XCTAssertEqual(oneIn(.x, .chainFishing, chain: 20), 100.4, accuracy: 0.5)
        XCTAssertEqual(oneIn(.x, .chainFishing, chain: 50), 100.4, accuracy: 0.5)
    }

    func testSOS() {
        XCTAssertEqual(oneIn(.moon, .sosChain, chain: 10), 4096, accuracy: 0.5)
        XCTAssertEqual(oneIn(.moon, .sosChain, chain: 11), 819.4, accuracy: 1)
        XCTAssertEqual(oneIn(.moon, .sosChain, chain: 31) { $0.shinyCharm = true }, 273.6, accuracy: 1)
    }

    func testLetsGoCatchCombo() {
        // Serebii's Let's Go table (base / lure / charm / charm + lure).
        XCTAssertEqual(oneIn(.letsGoEevee, .catchCombo, chain: 0) { $0.lure = true }, 2048, accuracy: 1)
        XCTAssertEqual(oneIn(.letsGoEevee, .catchCombo, chain: 11), 1024, accuracy: 1)
        XCTAssertEqual(oneIn(.letsGoEevee, .catchCombo, chain: 21), 512, accuracy: 1)
        XCTAssertEqual(oneIn(.letsGoEevee, .catchCombo, chain: 31), 341.5, accuracy: 1)
        XCTAssertEqual(oneIn(.letsGoEevee, .catchCombo, chain: 31) { $0.shinyCharm = true; $0.lure = true }, 273.6, accuracy: 1)
    }

    func testSwordShield() {
        XCTAssertEqual(oneIn(.sword, .numberBattled, chain: 0), 4096, accuracy: 0.5)
        XCTAssertEqual(oneIn(.sword, .numberBattled, chain: 500) { $0.shinyCharm = true }, 512.4, accuracy: 1)
        XCTAssertEqual(oneIn(.sword, .dynamaxAdventure), 300, accuracy: 0.01)
        XCTAssertEqual(oneIn(.sword, .dynamaxAdventure) { $0.shinyCharm = true }, 100, accuracy: 0.01)
        XCTAssertEqual(oneIn(.shield, .maxRaid) { $0.shinyCharm = true }, 4096, accuracy: 0.5)
    }

    func testLegendsArceus() {
        // Serebii's Legends: Arceus combinations.
        XCTAssertEqual(oneIn(.legendsArceus, .randomEncounter) { $0.researchLevel = .level10 }, 2048.3, accuracy: 1)
        XCTAssertEqual(oneIn(.legendsArceus, .randomEncounter) { $0.researchLevel = .perfect; $0.shinyCharm = true }, 585.6, accuracy: 1)
        XCTAssertEqual(oneIn(.legendsArceus, .massOutbreak), 158.0, accuracy: 1)
        XCTAssertEqual(oneIn(.legendsArceus, .massOutbreak) { $0.researchLevel = .perfect; $0.shinyCharm = true }, 128.5, accuracy: 1)
        XCTAssertEqual(oneIn(.legendsArceus, .massiveMassOutbreak), 315.5, accuracy: 1)
        XCTAssertEqual(oneIn(.legendsArceus, .massiveMassOutbreak) { $0.researchLevel = .perfect; $0.shinyCharm = true }, 216.1, accuracy: 1)
    }

    func testScarletViolet() {
        XCTAssertEqual(oneIn(.scarlet, .massOutbreak, chain: 29), 4096, accuracy: 0.5)
        XCTAssertEqual(oneIn(.scarlet, .massOutbreak, chain: 30), 2048.3, accuracy: 1)
        XCTAssertEqual(oneIn(.scarlet, .massOutbreak, chain: 60), 1365.7, accuracy: 1)
        XCTAssertEqual(oneIn(.violet, .randomEncounter) { $0.sparklingPower = 3 }, 1024.4, accuracy: 1)
        // Best wild odds: outbreak 60+, Sparkling Power 3, Shiny Charm = 1/512.
        XCTAssertEqual(oneIn(.violet, .massOutbreak, chain: 60) { $0.sparklingPower = 3; $0.shinyCharm = true }, 512.4, accuracy: 1)
    }

    func testLegendsZA() {
        XCTAssertEqual(oneIn(.legendsZA, .randomEncounter) { $0.shinyCharm = true }, 1024.4, accuracy: 1)
        XCTAssertEqual(oneIn(.legendsZA, .hyperspace) { $0.sparklingPower = 2 }, 1365.7, accuracy: 1)
        XCTAssertEqual(oneIn(.legendsZA, .hyperspace) { $0.sparklingPower = 3; $0.shinyCharm = true }, 585.6, accuracy: 1)
    }

    func testApproximateMethods() {
        let s = HuntSettings()
        XCTAssertTrue(OddsCalculator.odds(game: .omegaRuby, method: .dexNav, settings: s, chain: 0).isApproximate)
        XCTAssertTrue(OddsCalculator.odds(game: .ultraSun, method: .ultraWormhole, settings: s, chain: 0).isApproximate)
        XCTAssertFalse(OddsCalculator.odds(game: .sun, method: .sosChain, settings: s, chain: 0).isApproximate)
    }

    func testEveryGameMethodHasOdds() {
        for game in Game.allCases {
            XCTAssertFalse(game.methods.isEmpty, game.name)
            for method in game.methods {
                for chain in [0, 15, 40, 600] {
                    var s = HuntSettings()
                    s.shinyCharm = true; s.lure = true; s.sparklingPower = 3; s.researchLevel = .perfect
                    let o = OddsCalculator.odds(game: game, method: method, settings: s, chain: chain)
                    XCTAssert(o.probability > 0 && o.probability <= 1, "\(game) \(method) \(chain)")
                }
            }
        }
    }

    func testCumulativeChance() {
        let o = Odds(probability: 1.0 / 4096, isApproximate: false)
        XCTAssertEqual(o.chance(after: 0), 0)
        XCTAssertEqual(o.chance(after: 4096), 0.632, accuracy: 0.001)
        XCTAssertEqual(o.encounters(forChance: 0.5), 2839)
        XCTAssertEqual(o.label, "1/4096")
        XCTAssertEqual(Odds(probability: 1.0 / 99.9, isApproximate: true).label, "≈1/100")
    }
}

final class HuntTests: XCTestCase {

    func testCounterAndChain() {
        let hunt = Hunt(pokemonID: 25, game: .moon, method: .sosChain, settings: HuntSettings())
        hunt.addEncounters(1)
        hunt.addEncounters(1)
        XCTAssertEqual(hunt.encounters, 2)
        XCTAssertEqual(hunt.chain, 2)
        hunt.breakChain()
        XCTAssertEqual(hunt.chain, 0)
        XCTAssertEqual(hunt.encounters, 2)
        hunt.addEncounters(-5)
        XCTAssertEqual(hunt.encounters, 0)
    }

    func testNoChainForPlainMethods() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.addEncounters(10)
        XCTAssertEqual(hunt.chain, 0)
        XCTAssertNil(hunt.chainLabel)
    }

    func testHordeStepsByFive() {
        let hunt = Hunt(pokemonID: 25, game: .x, method: .horde, settings: HuntSettings())
        XCTAssertEqual(hunt.increment, 5)
    }

    func testPhaseThenTarget() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.addEncounters(300)
        let phase = hunt.recordShiny(pokemonID: 26, isTarget: false, nickname: "", notes: "")
        XCTAssertTrue(phase.isPhase)
        XCTAssertEqual(phase.encounters, 300)
        XCTAssertTrue(hunt.isActive)
        hunt.addEncounters(200)
        XCTAssertEqual(hunt.phaseEncounters, 200)
        let target = hunt.recordShiny(pokemonID: 25, isTarget: true, nickname: "Sparky", notes: "")
        XCTAssertFalse(target.isPhase)
        XCTAssertEqual(target.encounters, 200)
        XCTAssertEqual(target.totalHuntEncounters, 500)
        XCTAssertFalse(hunt.isActive)
    }

    func testSettingsRoundTrip() {
        var s = HuntSettings()
        s.shinyCharm = true
        s.sparklingPower = 2
        let hunt = Hunt(pokemonID: 1, game: .violet, method: .massOutbreak, settings: s)
        XCTAssertEqual(hunt.settings, s)
    }

    func testBackupRoundTrip() throws {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .masuda, settings: HuntSettings())
        hunt.addEncounters(42)
        let record = hunt.recordShiny(pokemonID: 25, isTarget: true, nickname: "Zap", notes: "n")
        let data = try Backup(hunts: [hunt], shinies: [record]).data()
        let loaded = try Backup.load(data)
        XCTAssertEqual(loaded.hunts.first?.encounters, 42)
        XCTAssertEqual(loaded.hunts.first?.method, "masuda")
        XCTAssertEqual(loaded.shinies.first?.nickname, "Zap")
        XCTAssertEqual(loaded.shinies.first?.huntID, hunt.id)
    }

    func testPokedexSearch() {
        let dex = Pokedex(entries: [
            PokemonEntry(id: 25, dex: 25, name: "Pikachu", form: nil, generation: 1),
            PokemonEntry(id: 26, dex: 26, name: "Raichu", form: nil, generation: 1),
            PokemonEntry(id: 10100, dex: 26, name: "Raichu", form: "Alolan Form", generation: 1),
        ])
        XCTAssertEqual(dex.search("pika").map(\.id), [25])
        XCTAssertEqual(dex.search("#26").map(\.id), [26, 10100])
        XCTAssertEqual(dex.search("alolan").map(\.id), [10100])
        XCTAssertEqual(dex.name(10100), "Raichu (Alolan)")
    }
}
