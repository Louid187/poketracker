import XCTest
@testable import PokeTracker

final class Release092Tests: XCTestCase {
    private func file(_ game: Game) throws -> EncounterFile {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "shared/data/encounters/\(game.rawValue).json")
        return try JSONDecoder().decode(EncounterFile.self, from: Data(contentsOf: url))
    }

    func testScarletRates() throws {
        let f = try file(.scarlet)
        let area = try XCTUnwrap(f.locations.first { $0.name == "South Province (Area One)" }?.areas.first { $0.name.isEmpty })
        let table = try XCTUnwrap(area.tables.first { $0.method == "overworld" })
        let habitat = try XCTUnwrap(f.choices(for: table).first { $0.group == EncounterFile.habitat })
        XCTAssertGreaterThan(habitat.options.count, 5)
        // The games' weights: 80, 60, 60, 60, 50, 5 and 1.
        let rows = f.rows(for: table, chosen: [EncounterFile.habitat: "habitat-prairie", "Time": "time-day"])
        XCTAssertEqual(rows.first?.pokemonID, 915)
        XCTAssertEqual(rows.first?.rate ?? 0, 25.3, accuracy: 0.1)
        XCTAssertEqual(rows.first { $0.pokemonID == 440 }?.rate ?? 0, 0.3, accuracy: 0.1)
        XCTAssertEqual(rows.compactMap(\.rate).reduce(0, +), 100, accuracy: 0.001)
        // A Pokémon shows its best habitat, with the rate it has there.
        let need = f.need(of: 915, in: table)
        XCTAssertEqual(need.conditions.filter { $0.group == EncounterFile.habitat }.count, 1)
        let best = habitat.options.compactMap { h in
            f.rows(for: table, chosen: [EncounterFile.habitat: h, "Time": "time-day"]).first { $0.pokemonID == 915 }?.rate
        }.max()
        XCTAssertEqual(need.rate ?? 0, best ?? -1, accuracy: 0.001)
    }

    func testEveryHabitatHasRates() throws {
        for game in [Game.scarlet, .violet] {
            let f = try file(game)
            for l in f.locations { for a in l.areas { for t in a.tables {
                guard let habitat = f.choices(for: t).first(where: { $0.group == EncounterFile.habitat }) else { continue }
                XCTAssertNotNil(habitat.initial)
                for h in habitat.options { for time in ["time-dawn", "time-day", "time-dusk", "time-night"] {
                    let rows = f.rows(for: t, chosen: [EncounterFile.habitat: h, "Time": time])
                    XCTAssertFalse(rows.isEmpty, "\(l.name) \(h ?? "")")
                    XCTAssertTrue(rows.allSatisfy { ($0.rate ?? 0) > 0 }, "\(l.name) \(h ?? "")")
                } }
            } } }
        }
    }

    func testRadarNeedsGrass() throws {
        let diamond = try file(.diamond), x = try file(.x)
        XCTAssertEqual(diamond.supports(.pokeRadar, pokemonID: 95), false)   // Onix: caves
        XCTAssertEqual(diamond.supports(.pokeRadar, pokemonID: 201), false)  // Unown
        XCTAssertEqual(diamond.supports(.pokeRadar, pokemonID: 396), true)   // Starly
        XCTAssertEqual(diamond.supports(.pokeRadar, pokemonID: 459), true)   // Snover: in the grass by Lake Acuity
        XCTAssertEqual(x.supports(.pokeRadar, pokemonID: 703), false)        // Carbink
        XCTAssertEqual(x.supports(.pokeRadar, pokemonID: 659), true)         // Bunnelby
        XCTAssertEqual(diamond.supports(.randomEncounter, pokemonID: 95), true)
    }

    @MainActor func testShareCardWithoutHuntStats() throws {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: .randomEncounter, encounters: 1234, oddsLabel: "1/4096", elapsedSeconds: 3600, huntID: UUID())
        let with = try Data(contentsOf: XCTUnwrap(ShareCard.render(r, sprite: nil, pixel: false)))
        let without = try Data(contentsOf: XCTUnwrap(ShareCard.render(r, sprite: nil, pixel: false, huntStats: false)))
        XCTAssertNotEqual(with, without)
    }

    func testChosenHabitatIsNotRepeated() throws {
        let places = VersionPlaces(versions: [(game: .scarlet, file: try file(.scarlet)), (game: .violet, file: try file(.violet))])
        let table = try XCTUnwrap(places.tables(at: "Asado Desert", area: "").first { $0.choices.contains { $0.group == EncounterFile.habitat } })
        let all = table.all(chosen: table.defaultChoice)
        XCTAssertFalse(all.now.isEmpty)
        XCTAssertTrue(all.now.flatMap(\.needs).flatMap(\.needs).allSatisfy { $0.group != EncounterFile.habitat })
        XCTAssertTrue(all.other.flatMap(\.needs).flatMap(\.needs).contains { $0.group == EncounterFile.habitat })
    }

    @MainActor private func search(_ text: String, records: [CaughtRecord] = [], profiles: [GameProfile] = []) -> GlobalSearch.Results {
        GlobalSearch.find(text, in: GlobalSearch.own(hunts: [], records: records, profiles: profiles, wishes: [], plans: []) + Self.facts)
    }
    private static let facts = GlobalSearch.facts(places: [:])

    @MainActor func testSearchFindsFacts() {
        XCTAssertEqual(search("pikachu").best?.target, .id(25))
        XCTAssertEqual(search("char").best?.kind, .pokemon)
        XCTAssertEqual(search("25").best?.target, .id(25))
        XCTAssertEqual(search("thunderbolt").best?.kind, .moves)
        XCTAssertEqual(search("master ball").best?.kind, .items)
        XCTAssertEqual(search("intimidate").best?.kind, .abilities)
        // One letter isn't enough, nothing found is nothing.
        XCTAssertEqual(search("p"), GlobalSearch.Results())
        XCTAssertNil(search("xqzzzv").best)
    }

    @MainActor func testSearchInOtherLanguages() {
        let hit = search("Glumanda").best
        XCTAssertEqual(hit?.target, .id(4))
        XCTAssertEqual(hit?.found, "Glumanda")
        XCTAssertNotNil(hit?.language)
        XCTAssertEqual(search("Gluman").best?.target, .id(4))
    }

    @MainActor func testSearchFindsOwnTexts() {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: .randomEncounter, encounters: 1, oddsLabel: "", elapsedSeconds: 0, huntID: nil)
        r.nickname = "Sparky Boy"
        r.notes = "Found while waiting for the train"
        r.tags = ["Favorite Ones"]
        r.collector.trainer = "Zorblax"
        for text in ["sparky", "waiting for the train", "favorite ones", "zorblax"] {
            XCTAssertEqual(search(text, records: [r]).best?.target, .own(r.id), text)
        }
        XCTAssertEqual(search("waiting for the train", records: [r]).best?.found, r.notes)
        // A catch without own texts isn't listed: its Pokémon is.
        let plain = CaughtRecord(pokemonID: 25, game: .scarlet, method: .randomEncounter, encounters: 1, oddsLabel: "", elapsedSeconds: 0, huntID: nil)
        XCTAssertFalse(search("pikachu", records: [plain]).groups.contains { $0.kind == .catches })
        let p = GameProfile(game: .violet, name: "Second Run")
        XCTAssertEqual(search("second run", profiles: [p]).best?.target, .own(p.id))
    }
}
