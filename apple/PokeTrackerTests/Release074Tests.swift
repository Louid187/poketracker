import XCTest
@testable import PokeTracker

/// Goals per save file, what's missing by place, evolving to fill gaps and the Dex filters.
final class Release074Tests: XCTestCase {
    private func count(_ g: Game, _ goal: DexGoal) -> Int? { DexGoals.shared.dex(for: g, goal: goal)?.species.count }

    func testShinyCharmCounts() {
        let expected: [(Game, Int?)] = [
            (.black, nil), (.soulSilver, nil), (.legendsZA, nil),
            (.black2, 636), (.x, 705), (.alphaSapphire, 705), (.sun, 300), (.ultraMoon, 400), (.letsGoEevee, 150),
            (.sword, 400), (.shiningPearl, 484), (.legendsArceus, 237), (.violet, 400),
        ]
        for (g, n) in expected { XCTAssertEqual(count(g, .charm), n, g.rawValue) }
        // Every game with a Shiny Charm for its Dex offers it.
        for g in RegionalDexes.shared.games {
            XCTAssertEqual(DexGoal.choices(for: g).contains(.charm), g != .legendsZA && OddsTable.game(g).charmRolls > 0, g.rawValue)
        }
    }

    func testNationalDex() throws {
        for (g, n) in [(Game.soulSilver, 493), (.sword, 898), (.scarlet, 1025), (.shiningPearl, 493), (.legendsArceus, 905)] {
            XCTAssertEqual(count(g, .national), n, g.rawValue)
        }
        XCTAssertFalse(DexGoal.choices(for: .gold).contains(.national))   // Johto's Dex is the whole one.
        let scarlet = try XCTUnwrap(DexGoals.shared.dex(for: .scarlet, goal: .national))
        XCTAssertEqual(scarlet.sections[0].number(of: 1025), 1025)
        XCTAssertEqual(ProfileBox.boxes(scarlet).count, 35)
        XCTAssertEqual(scarlet.pokemonID(194), RegionalDexes.shared.dex(for: .scarlet)?.pokemonID(194))
        // Marked: not in the game at all. Not marked: in it, or in the other version.
        let p = GameProfile(game: .scarlet, name: "")
        XCTAssertTrue(p.isOutside(10))
        XCTAssertFalse(p.isOutside(25))
        XCTAssertFalse(p.isOutside(1008))
    }

    func testParts() {
        XCTAssertEqual(DexGoal.choices(for: .sword).map { $0.name(in: .sword) },
                       ["Regional Dex", "Shiny Charm", "Isle of Armor", "Crown Tundra", "Only Generation 8", "National Dex"])
        XCTAssertEqual(DexGoal.choices(for: .gold), [.regional, .newOnly])
        for g in RegionalDexes.shared.games {
            for goal in DexGoal.choices(for: g) {
                XCTAssertGreaterThan(count(g, goal) ?? 0, 0, "\(g.rawValue) \(goal.raw)")
                XCTAssertEqual(DexGoal(raw: goal.raw), goal)
            }
        }
    }

    func testGoalIsSavedNextToOlderApps() throws {
        let p = GameProfile(game: .soulSilver, name: "")
        XCTAssertEqual(p.goal, .regional)
        XCTAssertNil(Backup.ProfileDTO(p).goal)
        p.goal = .national
        XCTAssertNil(p.newOnlyRaw)
        let dto = try Backup.decoder.decode(Backup.ProfileDTO.self, from: Backup.encoder.encode(Backup.ProfileDTO(p)))
        let other = GameProfile(game: .soulSilver, name: "")
        dto.apply(to: other)
        XCTAssertEqual(other.goal, .national)
        // An older app switches Only Generation on and off again.
        other.newOnlyRaw = true
        XCTAssertEqual(other.goal, .newOnly)
        other.newOnlyRaw = false
        XCTAssertEqual(other.goal, .national)
        other.goal = .newOnly
        XCTAssertEqual(other.newOnlyRaw, true)
        other.newOnlyRaw = false
        XCTAssertEqual(other.goal, .regional)
        // A goal this game doesn't have falls back.
        other.goalRaw = "part:kitakami"
        XCTAssertEqual(other.goal, .regional)
    }

    private func catches(_ ids: Int..., game: Game, shiny: Bool = false) -> [CaughtRecord] {
        ids.map { CaughtRecord(pokemonID: $0, isShiny: shiny, game: game, method: nil) }
    }

    func testEvolvingFillsGaps() {
        let e = Evolutions.shared
        func gap(_ target: Int, _ r: [CaughtRecord], _ g: Game) -> Evolutions.Gap? {
            e.gaps(missing: [target], records: r, game: g).first
        }
        let scizor = gap(212, catches(123, 123, game: .soulSilver), .soulSilver)
        XCTAssertEqual(scizor?.count, 2)
        XCTAssertEqual(scizor?.how, "Trade holding Metal Coat")
        XCTAssertEqual(gap(212, catches(123, game: .legendsArceus), .legendsArceus)?.how, "Use Metal Coat")
        // Two stages.
        XCTAssertEqual(gap(6, catches(4, game: .fireRed), .fireRed)?.how, "Level 16, then Level 36")
        // Regional forms: only the Galarian Meowth becomes Perrserker, and never Persian.
        XCTAssertNil(gap(863, catches(52, game: .sword), .sword))
        XCTAssertNotNil(gap(863, catches(10161, game: .sword), .sword))
        XCTAssertNil(gap(53, catches(10161, game: .sword), .sword))
        XCTAssertNotNil(gap(862, catches(10174, game: .sword), .sword))
        XCTAssertNil(gap(862, catches(263, game: .sword), .sword))
        // Shinies aren't offered, and neither is what already left the save.
        XCTAssertNil(gap(212, catches(123, game: .soulSilver, shiny: true), .soulSilver))
        let moved = catches(123, game: .soulSilver)[0]
        moved.currentlyIn = .home
        XCTAssertNil(gap(212, [moved], .soulSilver))
        // Gender.
        let kirlia = catches(281, game: .diamond)[0]
        kirlia.genderRaw = Gender.female.rawValue
        XCTAssertNil(gap(475, [kirlia], .platinum))
        kirlia.genderRaw = Gender.male.rawValue
        XCTAssertEqual(gap(475, [kirlia], .platinum)?.how, "Use Dawn Stone (male)")
    }

    func testEveryEvolutionOfTheGameHasAWay() {
        // Not possible there: no magnetic field, Moss Rock or Ice Rock; or only by transfer.
        let known: [Game: Set<Int>] = [
            .heartGold: [462, 470, 471, 476], .soulSilver: [462, 470, 471, 476],
            .letsGoPikachu: [462, 470, 471], .letsGoEevee: [462, 470, 471],
            .sword: [900, 902, 903, 904], .shield: [900, 902, 903, 904],
        ]
        for g in RegionalDexes.shared.games {
            let has = { (s: Int) in Availability.shared.hasSpecies(s, in: g) || DexGoals.shared.isRegional(s, in: g) }
            let without = Set(Pokedex.shared.entries.filter { e in
                e.from.map(has) == true && has(e.dex) && Evolutions.shared.ways(to: e.dex, in: g).isEmpty
            }.map(\.dex))
            XCTAssertTrue(without.isSubset(of: known[g] ?? []), "\(g.rawValue): \(without)")
        }
    }

    @MainActor func testMissingByPlace() {
        let places: [(name: String, species: Set<Int>)] = [("Route 1", [16]), ("Route 2", [16, 19, 10]), ("Cave", [41])]
        let most = MissingView.rows(places, missing: [10, 16, 19], mostFirst: true)
        XCTAssertEqual(most.map(\.name), ["Route 2", "Route 1"])
        XCTAssertEqual(most[0].species, [10, 16, 19])
        XCTAssertEqual(MissingView.rows(places, missing: [16, 41], mostFirst: false).map(\.name), ["Route 1", "Route 2", "Cave"])
    }

    func testDexFilter() throws {
        let all = Pokedex.shared.entries
        var f = DexFilter()
        XCTAssertEqual(f.entries(all, caught: [], shiny: []).count, all.count)
        f.status = .missing
        XCTAssertFalse(f.entries(all, caught: [25], shiny: []).contains { $0.id == 25 })
        f.status = .noShiny
        XCTAssertTrue(f.entries(all, caught: [25], shiny: []).contains { $0.id == 25 })
        XCTAssertFalse(f.entries(all, caught: [25], shiny: [25]).contains { $0.id == 25 })
        f = DexFilter()
        f.games = [Game.soulSilver.rawValue]
        f.types = ["ghost"]
        let ghosts = f.entries(all, caught: [], shiny: []).map(\.id)
        XCTAssertTrue(ghosts.contains(92))
        XCTAssertFalse(ghosts.contains(607))   // Litwick is from Unova.
        XCTAssertEqual(FilterStore.decode(FilterStore.encode(f), as: DexFilter.self), f)
        XCTAssertEqual(f.activeCount, 2)
    }
}
