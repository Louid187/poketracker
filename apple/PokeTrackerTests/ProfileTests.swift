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
