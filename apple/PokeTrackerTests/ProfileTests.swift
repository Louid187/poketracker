import XCTest
@testable import PokeTracker

final class ProfileTests: XCTestCase {
    private let dex = Pokedex(entries: [
        PokemonEntry(id: 4, dex: 4, name: "Charmander", form: nil, generation: 1),
        PokemonEntry(id: 5, dex: 5, name: "Charmeleon", form: nil, generation: 1, from: 4),
        PokemonEntry(id: 6, dex: 6, name: "Charizard", form: nil, generation: 1, from: 5),
        PokemonEntry(id: 25, dex: 25, name: "Pikachu", form: nil, generation: 1),
        PokemonEntry(id: 10100, dex: 26, name: "Raichu", form: "Alolan Form", generation: 7, from: 25),
        PokemonEntry(id: 26, dex: 26, name: "Raichu", form: nil, generation: 1, from: 25),
        PokemonEntry(id: 151, dex: 151, name: "Mew", form: nil, generation: 1),
        PokemonEntry(id: 132, dex: 132, name: "Ditto", form: nil, generation: 1),
    ])

    private let regional = try! JSONDecoder().decode(RegionalDex.self, from: Data("""
    {"name":"Test","sections":[{"id":"a","name":"A","species":[4,5,6,25,26]},
                               {"id":"b","name":"B","species":[26,132,151]}]}
    """.utf8))

    func testEvolvedCatchOwnsCurrentAndRegistersTheLine() {
        let r = CaughtRecord(pokemonID: 4, isShiny: false, game: .scarlet, method: nil)
        r.evolvedToPokemonID = 6
        let p = ProfileProgress(dex: regional, records: [r], manual: [], pokedex: dex, mythical: [151])
        XCTAssertEqual(p.state(6), .owned)
        XCTAssertEqual(p.state(5), .registered)
        XCTAssertEqual(p.state(4), .registered)
        XCTAssertEqual(p.state(25), .missing)
        XCTAssertEqual(p.total, 6)          // Mew left out, Raichu once
        XCTAssertEqual(p.done, 3)
        XCTAssertEqual(p.ownedCount, 1)
    }

    func testMovedOutCatchIsRegisteredAndFormsCountForTheSpecies() {
        let moved = CaughtRecord(pokemonID: 132, isShiny: true, game: .scarlet, method: nil)
        moved.currentlyIn = .home
        let alolan = CaughtRecord(pokemonID: 10100, isShiny: false, game: .scarlet, method: nil)
        let p = ProfileProgress(dex: regional, records: [moved, alolan], manual: [25, 151], pokedex: dex, mythical: [151])
        XCTAssertEqual(p.state(132), .registered)
        XCTAssertEqual(p.state(26), .owned)
        XCTAssertEqual(p.state(25), .registered)
        XCTAssertEqual(p.state(151), .registered)  // shown, but not in the total
        XCTAssertEqual(p.done, 3)
        XCTAssertEqual(regional.species, [4, 5, 6, 25, 26, 132, 151])
    }

    func testBundledDexesCoverEveryGameButColosseumAndXD() {
        let missing = Game.allCases.filter { RegionalDexes.shared.dex(for: $0) == nil }
        XCTAssertEqual(Set(missing), [.colosseum, .xd])
        XCTAssertEqual(RegionalDexes.shared.dex(for: .scarlet)?.sections.map(\.name), ["Paldea", "Kitakami", "Blueberry"])
        XCTAssertTrue(RegionalDexes.shared.mythical.contains(151))
    }
}

final class BallGenderTests: XCTestCase {
    func testBallsLoadWithSprites() {
        XCTAssertEqual(Ball.all.count, 38)
        XCTAssertEqual(Ball.named("premier")?.name, "Premier Ball")
        XCTAssertEqual(Ball.named("jet")?.remoteURL.absoluteString,
                       "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/lajet-ball.png")
        XCTAssertEqual(Ball.name("mystery"), "mystery")
    }

    func testGenderFromDexWhenFixed() {
        // Bundled Pokédex: Magnemite genderless, Tauros male only, Nidoran♀ female only, Pikachu both.
        XCTAssertEqual(Pokedex.shared.entry(81)?.genders, [.genderless])
        XCTAssertEqual(Pokedex.shared.entry(128)?.genders, [.male])
        XCTAssertEqual(Pokedex.shared.entry(29)?.genders, [.female])
        XCTAssertEqual(Pokedex.shared.entry(25)?.genders, [.male, .female])
        let tauros = CaughtRecord(pokemonID: 128, game: .scarlet, method: nil)
        XCTAssertEqual(tauros.gender, .male)
        let pikachu = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        XCTAssertNil(pikachu.gender)
        pikachu.genderRaw = "female"
        XCTAssertEqual(pikachu.gender, .female)
    }

    func testFilterByBallAndGenderSurvivesCoding() throws {
        var f = CollectionFilter()
        f.balls = ["premier", CollectionFilter.notSet]
        f.genders = ["female"]
        let back = try JSONDecoder().decode(CollectionFilter.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back, f)
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        r.genderRaw = "female"
        XCTAssertTrue(f.matches(r))          // no ball set counts as "none"
        r.ballRaw = "ultra"
        XCTAssertFalse(f.matches(r))
        // Older saved filters without the keys still load.
        XCTAssertEqual(try JSONDecoder().decode(CollectionFilter.self, from: Data("{}".utf8)).balls, [])
    }
}

final class LuckTests: XCTestCase {
    func testOddsLabelParsing() {
        XCTAssertEqual(Odds(label: "1/4096")?.probability, 1.0 / 4096)
        XCTAssertEqual(Odds(label: "≈1/100")?.isApproximate, true)
        XCTAssertNil(Odds(label: ""))
        XCTAssertNil(Odds(label: "1/0"))
    }

    func testLuckFromEncountersAndOdds() throws {
        let odds = Odds(probability: 1.0 / 4096, isApproximate: false)
        // Found at the 50 % mark → average luck.
        let half = odds.encounters(forChance: 0.5)
        XCTAssertEqual(try XCTUnwrap(Luck.value(encounters: half, odds: odds)), 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(try XCTUnwrap(Luck.value(encounters: 100, odds: odds)), 0.97)
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: .masuda, encounters: 300, oddsLabel: "1/683")
        XCTAssertEqual(try XCTUnwrap(Luck.value(r)), pow(1 - 1.0 / 683, 300), accuracy: 1e-9)
        r.foundByChance = true
        XCTAssertNil(Luck.value(r))               // chance finds have no luck
        XCTAssertEqual(Luck.label(0.72), "Luckier than 72.0 %")
    }

    func testYearRecap() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        func day(_ y: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: 10))! }
        let a = CaughtRecord(pokemonID: 25, game: .scarlet, method: .masuda, encounters: 300, oddsLabel: "1/683", date: day(2026, 3))
        let b = CaughtRecord(pokemonID: 6, game: .scarlet, method: .masuda, encounters: 1200, oddsLabel: "1/683", date: day(2026, 3))
        let c = CaughtRecord(pokemonID: 1, game: .sword, method: nil, date: day(2025, 7))
        let undated = CaughtRecord(pokemonID: 4, game: .sword, method: nil)
        undated.dateUnknown = true
        let normal = CaughtRecord(pokemonID: 7, isShiny: false, game: .sword, method: nil, date: day(2026, 1))
        let all = [a, b, c, undated, normal]
        XCTAssertEqual(YearRecap.years(all, calendar: cal), [2026, 2025])
        let r = YearRecap(year: 2026, records: all, calendar: cal)
        XCTAssertEqual(r.shinies.count, 2)
        XCTAssertEqual(r.encounters, 1500)
        XCTAssertEqual(r.topGame?.0, .scarlet)
        XCTAssertEqual(r.bestMonth?.0, 3)
        XCTAssertEqual(r.luckiest?.pokemonID, 25)
        XCTAssertEqual(r.longest?.pokemonID, 6)
    }
}

final class EncounterTests: XCTestCase {
    private let json = """
    {"game":"diamond","methods":{"walk":{"name":"Walking","random":true},"gift":{"name":"Gift","random":false}},
     "conditions":{"time-day":{"name":"During the day","group":"Time","default":true},
                   "time-night":{"name":"At night","group":"Time","default":false},
                   "swarm-yes":{"name":"During a swarm","group":"Swarm","default":false},
                   "trade-ditto":{"name":"Give Ditto in a Trade","group":"Trade","default":true}},
     "locations":[{"name":"Route 201","areas":[{"name":"","tables":[
       {"method":"walk","entries":[
         {"p":396,"min":2,"max":3,"s":1,"r":50},
         {"p":399,"min":2,"max":2,"s":2,"r":30,"c":["time-day"]},
         {"p":403,"min":3,"max":3,"s":2,"r":30,"c":["time-night"]},
         {"p":200,"min":3,"max":3,"s":3,"r":20,"c":["swarm-yes"]},
         {"p":396,"min":4,"max":4,"s":3,"r":20}]},
       {"method":"gift","entries":[{"p":132,"min":5,"max":5,"c":["trade-ditto"]}]}]}]}]}
    """

    private func file() throws -> EncounterFile {
        try JSONDecoder().decode(EncounterFile.self, from: Data(json.utf8))
    }

    func testChoicesAndRates() throws {
        let f = try file()
        let walk = f.locations[0].areas[0].tables[0]
        let choices = f.choices(for: walk)
        XCTAssertEqual(choices.map(\.group), ["Swarm", "Time"])
        XCTAssertEqual(choices[0].options, [nil, "swarm-yes"])      // lone condition gets "None"
        XCTAssertEqual(choices[1].initial, "time-day")
        // Default: day, no swarm → Starly 50 + 20 (slot 3 without swarm), Bidoof 30.
        let day = f.rows(for: walk, chosen: f.defaultChoice(for: walk))
        XCTAssertEqual(day.map(\.pokemonID), [396, 399])
        XCTAssertEqual(try XCTUnwrap(day[0].rate), 70, accuracy: 0.01)
        XCTAssertEqual(day[0].levels, "Lv. 2–4")
        // Night with swarm: slot 3 has two entries, split.
        let night = f.rows(for: walk, chosen: ["Time": "time-night", "Swarm": "swarm-yes"])
        XCTAssertEqual(Set(night.map(\.pokemonID)), [396, 403, 200])
        XCTAssertEqual(try XCTUnwrap(night.first { $0.pokemonID == 200 }?.rate), 10, accuracy: 0.01)
        // Gift: no rate; a default-only condition (trade) never hides it.
        let gift = f.locations[0].areas[0].tables[1]
        XCTAssertTrue(f.choices(for: gift).isEmpty)
        XCTAssertNil(f.rows(for: gift, chosen: [:]).first?.rate)
        // Which hunting methods the data backs.
        XCTAssertEqual(f.supports(.randomEncounter, pokemonID: 396), true)
        XCTAssertEqual(f.supports(.softReset, pokemonID: 132), true)
        XCTAssertEqual(f.supports(.softReset, pokemonID: 396), false)
        XCTAssertEqual(f.supports(.maxRaid, pokemonID: 396), false)
        XCTAssertNil(f.supports(.masuda, pokemonID: 396))
        XCTAssertTrue(f.contains(200))
        // Places of a Pokémon.
        XCTAssertEqual(f.places(of: 403).first?.conditions, ["At night"])
        XCTAssertEqual(f.places(of: 396).first?.title, "Route 201")
    }

    func testShinyLocksAndBestOdds() {
        let locks = ShinyLocks(data: Data("""
        {"always":[891],"games":{"sword":[{"id":810,"where":"Starter, Postwick"}]}}
        """.utf8))
        XCTAssertTrue(locks.neverShiny(891))
        XCTAssertEqual(locks.locks(810, in: .sword), ["Starter, Postwick"])
        XCTAssertTrue(locks.locks(810, in: .shield).isEmpty)
        XCTAssertNotNil(locks.warning(810, in: .sword, method: .softReset))
        XCTAssertNil(locks.warning(25, in: .sword, method: .softReset))
        // Bundled list resolves.
        XCTAssertFalse(ShinyLocks.shared.locks(643, in: .black).isEmpty)       // Reshiram
        // Masuda + charm in Gen 6+ is 1/512.
        XCTAssertEqual(OddsCalculator.bestOdds(game: .scarlet, method: .masuda).oneIn, 512, accuracy: 1)
        XCTAssertEqual(HuntMethod.from(encounterMethod: "sos", game: .sun), .sosChain)
        XCTAssertEqual(HuntMethod.from(encounterMethod: "walk", game: .black), .randomEncounter)
    }

    func testEveryGameHasAMascot() {
        for g in Game.allCases { XCTAssertNotNil(g.mascot, g.rawValue) }
    }
}

final class BreedingDataTests: XCTestCase {
    func testUnbreedableFamilies() {
        let dex = Pokedex.shared
        XCTAssertEqual(dex.entry(249)?.eggs, false)   // Lugia
        XCTAssertEqual(dex.entry(132)?.eggs, false)   // Ditto
        XCTAssertNil(dex.entry(172)?.eggs)            // Pichu hatches from eggs
        XCTAssertNil(dex.entry(31)?.eggs)             // Nidoqueen's family breeds
    }
}
