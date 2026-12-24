import XCTest
@testable import PokeTracker

/// The evolution row and the colors at the top of a Pokémon's page.
final class EntryLookTests: XCTestCase {
    private func line(_ family: [Int]) -> EvolutionLine? {
        EvolutionLine(Evolutions.shared.steps(in: family, game: nil)) { Pokedex.shared.entry($0)?.dex }
    }

    func testLevelsOnTheArrows() {
        XCTAssertEqual(line([4, 5, 6])?.stages, [.init(dex: 4, level: nil), .init(dex: 5, level: 16), .init(dex: 6, level: 36)])
        XCTAssertEqual(line([4, 5, 6])?.rest.count, 0)
    }

    func testBranchesKeepTheirList() {
        XCTAssertNil(line([133, 134, 135, 136, 196, 197, 470, 471, 700]))
    }

    /// Pichu has the higher number but comes first, and its steps need words.
    func testOrderAndWords() {
        guard let l = line([25, 26, 172]) else { return } // a list instead of the row is fine too
        XCTAssertEqual(l.stages.map(\.dex), [172, 25, 26])
        XCTAssertEqual(l.rest.count, 2)
    }

    /// White text only on the five dark types.
    func testBrightTypes() {
        XCTAssertEqual(Set(PokemonType.all.filter { !PokemonType.isBright($0) }), ["fighting", "poison", "ghost", "dragon", "dark"])
    }

    /// Brighter, but the same brown.
    /// As in the games: Attack beside Sp. Atk at the top, Speed at the bottom.
    func testHexagon() {
        XCTAssertEqual(StatHexagon.order.map { Facts.statNames[$0] }, ["HP", "Attack", "Defense", "Speed", "Sp. Def", "Sp. Atk"])
        XCTAssertEqual(StatHexagon.point(0, 10).y, -10, accuracy: 0.001)
        XCTAssertGreaterThan(StatHexagon.point(1, 10).x, 0)
        XCTAssertEqual(StatHexagon.point(3, 10).y, 10, accuracy: 0.001)
        XCTAssertEqual(StatHexagon.reach(90), 0.5)
        XCTAssertEqual(StatHexagon.reach(255), 1)
    }

    func testMoveColumns() {
        let flamethrower = Facts.shared.move(53)!, growl = Facts.shared.move(45)!
        let c = MoveColumns([flamethrower, growl], label: MoveColumns.label(.level))
        XCTAssertEqual(c.label, "Lv.")
        XCTAssertTrue(c.accuracy && c.pp)
        XCTAssertFalse(MoveColumns([]).accuracy, "No values, no column")
        XCTAssertNil(MoveColumns.label(.egg))
    }

    func testSuggestedNatures() {
        func names(_ id: Int) -> [String] { Nature.suggested(for: Facts.shared.stats(id, generation: nil)).map(\.id) }
        XCTAssertEqual(names(6), ["timid", "modest"], "Charizard: fast and special")
        XCTAssertEqual(names(445), ["jolly", "adamant"], "Garchomp: fast and physical")
        XCTAssertEqual(names(248), ["adamant", "jolly"], "Tyranitar")
        XCTAssertEqual(names(143), ["adamant", "careful"], "Snorlax: slow")
        XCTAssertEqual(names(242), ["calm", "bold"], "Blissey: a wall")
        XCTAssertEqual(names(227), ["impish", "careful"], "Skarmory: a wall")
        XCTAssertEqual(names(392), ["jolly", "timid"], "Infernape: both attacks")
        for e in Pokedex.shared.entries where !Facts.shared.stats(e.id, generation: nil).isEmpty {
            XCTAssertEqual(Set(names(e.id)).count, 2, e.displayName)
        }
        XCTAssertEqual(Nature.suggested(for: []), [])
    }

    func testItemEvolutions() {
        func steps(_ item: String) -> [String] { Evolutions.shared.steps(with: item).map { "\(Pokedex.shared.name($0.from)) \(Pokedex.shared.name($0.to))" } }
        XCTAssertTrue(Set(["Vulpix Ninetales", "Growlithe Arcanine", "Eevee Flareon", "Pansear Simisear"]).isSubset(of: steps("Fire Stone")), "\(steps("Fire Stone"))")
        XCTAssertTrue(steps("King’s Rock").contains("Slowpoke Slowking"), "\(steps("King’s Rock"))")
        XCTAssertTrue(steps("Metal Coat").contains("Onix Steelix"))
        XCTAssertEqual(steps("Leftovers"), [])
    }

    func testPrices() {
        let p = Prices.shared
        XCTAssertEqual(p.label(item: 82, in: .violet), "3,000 ₽", "Fire Stone, the second version too")
        XCTAssertEqual(p.label(item: 82, in: .fireRed), "2,100 ₽")
        XCTAssertEqual(p.label(item: 197, in: .platinum), "48 BP", "Choice Band")
        XCTAssertEqual(p.label(machine: "TM15", in: .soulSilver), "7,500 ₽")
        XCTAssertEqual(p.label(machine: "TM15", in: .crystal), "7,500 Coins")
        XCTAssertNil(p.label(item: 1, in: .scarlet), "Nobody sells a Master Ball")
        XCTAssertEqual(p.together(item: 197, [.ruby, .sapphire, .emerald]).map(\.games), [[.emerald]])
        XCTAssertEqual(p.together(item: 2, [.ruby, .sapphire, .emerald]).map(\.games.count), [3])
        XCTAssertTrue(DataFiles.isReadable("prices", Data(#"{"gold":{"4":[200,"3 BP"]}}"#.utf8)))
        XCTAssertFalse(DataFiles.isReadable("prices", Data("[]".utf8)))
    }

    func testReachOfMoves() {
        func hits(_ id: Int, _ factor: Double, _ generation: Int = 9) -> Set<String> {
            Set(Facts.shared.reach(of: Facts.shared.move(id)!, generation: generation).first { $0.factor == factor }?.types ?? [])
        }
        XCTAssertEqual(hits(53, 2), ["grass", "ice", "bug", "steel"], "Flamethrower")
        XCTAssertEqual(hits(53, 0.5), ["fire", "water", "rock", "dragon"])
        XCTAssertTrue(hits(573, 2).contains("water"), "Freeze-Dry")
        XCTAssertFalse(hits(614, 0).contains("flying"), "Thousand Arrows")
        XCTAssertEqual(hits(560, 2), ["grass", "ice", "fighting", "normal", "dark"], "Flying Press")
        XCTAssertEqual(Facts.shared.reach(of: Facts.shared.move(69)!).map(\.factor), [0], "Seismic Toss only fails on Ghost")
        XCTAssertEqual(hits(86, 0), ["ground"], "Thunder Wave")
        XCTAssertEqual(hits(329, 0, 6), [], "Sheer Cold before generation 7")
        XCTAssertEqual(hits(329, 0), ["ice"])
        XCTAssertTrue(hits(247, 0.5, 5).contains("steel"), "Shadow Ball before generation 6")
        XCTAssertFalse(hits(247, 0.5).contains("steel"))
        for id in [237, 14] { XCTAssertTrue(Facts.shared.reach(of: Facts.shared.move(id)!).isEmpty, "Hidden Power, Swords Dance") }
    }

    func testAbilities() {
        func id(_ name: String) -> Int { Facts.shared.abilityNames.first { $0.name == name }!.id }
        let kinds = AbilityKind.read(DataFiles.url("ability-kinds").flatMap { try? Data(contentsOf: $0) })
        for a in Facts.shared.abilityNames { XCTAssertNotNil(kinds[a.id], a.name) }
        XCTAssertEqual(Set(kinds.values), Set(AbilityKind.allCases))
        XCTAssertEqual(AbilityKind.of(id("Drizzle")), .weather)
        XCTAssertEqual(AbilityKind.of(id("Levitate")), .protection)
        XCTAssertEqual(AbilityKind.of(99_999), .other)
        let intimidate = Facts.shared.holders(ofAbility: id("Intimidate"))
        XCTAssertEqual(intimidate.first { $0.entry.name == "Ekans" }?.hidden, false)
        XCTAssertEqual(intimidate.first { $0.entry.name == "Qwilfish" }?.hidden, true)
        for a in Facts.shared.abilityNames {
            let faces = Facts.shared.faces(ofAbility: a.id)
            XCTAssertLessThanOrEqual(faces.count, 3)
            XCTAssertEqual(faces.isEmpty, Facts.shared.holders(ofAbility: a.id).isEmpty, a.name)
        }
    }

    func testItemPictures() {
        func file(_ name: String) -> String? { Items.shared.all.first { $0.name == name }?.imageName }
        XCTAssertEqual(file("Poké Ball"), "poke-ball")
        XCTAssertEqual(file("King’s Rock") ?? file("King's Rock"), "kings-rock")
        XCTAssertEqual(file("Leek"), "stick")
        XCTAssertEqual(file("Pikanium Z"), "pikanium-z--held")
        for i in Items.shared.all { XCTAssertNotNil(i.imageName.wholeMatch(of: /[a-z0-9]+(-{1,2}[a-z0-9]+)*/), i.name) }
        for k in Items.Kind.allCases { XCTAssertEqual(k.example?.kind, k, k.name) }
    }

    func testKeepsColor() {
        let brown = [0.162, 0.095, 0.061], c = TypeShade.shade(brown, to: 0.2...0.9, keepsColor: true)
        XCTAssertEqual(TypeShade.luminance(c), 0.2, accuracy: 0.0001)
        XCTAssertEqual(c[0] / c[2], brown[0] / brown[2], accuracy: 0.0001)
    }

    func testShades() {
        for c in [[0.93, 0.6, 0.02], [0.05, 0.03, 0.08], [0.2, 0.2, 0.2]] {
            let l = TypeShade.luminance(TypeShade.shade(c, to: 0.1...0.27))
            XCTAssertGreaterThanOrEqual(l, 0.0999)
            XCTAssertLessThanOrEqual(l, 0.2701)
        }
    }

    /// Every nature has one field of the chart.
    @MainActor func testNaturesChart() {
        let shown = (1...5).flatMap { u in (1...5).compactMap { NatureChart.nature(up: u, down: $0) } }
        XCTAssertEqual(shown.count, 25)
        XCTAssertEqual(Set(shown), Set(Nature.all))
        XCTAssertEqual(NatureChart.nature(up: 5, down: 3)?.name, "Jolly")
    }

    @MainActor func testTrainingBattles() {
        XCTAssertEqual(TrainingView.battles(from: 0, to: 252, points: 2), 126)
        XCTAssertEqual(TrainingView.battles(from: 0, to: 252, points: 2.5), 101)
        XCTAssertEqual(TrainingView.battles(from: 250, to: 252, points: 10), 1)
        XCTAssertNil(TrainingView.battles(from: 252, to: 252, points: 2))
        XCTAssertNil(TrainingView.battles(from: 0, to: 252, points: 0))
    }

    /// Nothing typed: the bright part is empty and the faint one full.
    @MainActor func testIVHexagon() throws {
        let nature = Nature.named("jolly")
        var r = IVCheck.Reading(level: 100)
        let open = try XCTUnwrap(IVCheck(pokemonID: 445, game: .scarlet, nature: nature, readings: [r]))
        XCTAssertEqual(IVHexagon.reach(open, highest: false), Array(repeating: 0, count: 6))
        XCTAssertEqual(IVHexagon.reach(open, highest: true), Array(repeating: 1, count: 6))
        let speed = try XCTUnwrap(StatCheck(pokemonID: 445, game: .scarlet, level: 100, nature: nature)).range(5, ev: 0).upperBound
        r.seen[5] = speed
        let one = try XCTUnwrap(IVCheck(pokemonID: 445, game: .scarlet, nature: nature, readings: [r]))
        // Speed stands at the bottom, the fourth corner.
        XCTAssertEqual(IVHexagon.reach(one, highest: true)[3], 1)
        XCTAssertGreaterThan(IVHexagon.reach(one, highest: false)[3], 0.9)
    }

    @MainActor func testTypedNumbers() {
        XCTAssertEqual(OpenNumber.number("150"), 150)
        XCTAssertEqual(OpenNumber.number("01"), 1)
        XCTAssertEqual(OpenNumber.number("1.2a"), 12)
        XCTAssertNil(OpenNumber.number(""))
    }

    func testCatchAndEggTools() throws {
        let c = try XCTUnwrap(CatchChance(XCTUnwrap(Pokedex.shared.entry(149)), in: .soulSilver))
        XCTAssertTrue(c.alwaysWorks("master"))
        XCTAssertFalse(c.alwaysWorks("quick"))
        XCTAssertEqual(c.chance("master", .init()), 1)
        XCTAssertEqual(["7", "250", "0", ""].map(OpenLevel.level), [7, 100, nil, nil])
        XCTAssertEqual([0, 29, 30, 72].map { EggData.filling($0).box }, [1, 1, 2, 3])
        XCTAssertEqual([0, 29, 30, 72].map { EggData.filling($0).eggs }, [0, 29, 0, 12])
        XCTAssertEqual([12, 60, 72].map(EggHelperView.boxes), ["0 + 12", "2", "2 + 12"])
    }

    @MainActor func testEggHunts() throws {
        let made = [(4, HuntMethod.masuda), (6, .breeding), (4, .randomEncounter), (7, .masuda), (5, .masuda)].map {
            Hunt(pokemonID: $0.0, game: .scarlet, method: $0.1, settings: HuntSettings())
        }
        for (i, h) in made.enumerated() { h.startedAt = Date(timeIntervalSince1970: Double(i)) }
        made[4].completedAt = Date()
        // The whole line's egg hunts, the newest first, without finished ones.
        let found = EggHelperView.hunts(made, for: try XCTUnwrap(Pokedex.shared.entry(6)))
        XCTAssertEqual(found.map(\.pokemonID), [6, 4])
    }

    func testAreaButtons() {
        let slots = [(41, 5, false, false), (43, 1, true, false), (46, 9, true, true), (13, 7, false, false), (16, 5, false, false)].map {
            var slot = AreaSlot(pokemonID: $0.0, isTarget: $0.2)
            slot.count = $0.1
            slot.found = $0.3
            return slot
        }
        XCTAssertEqual(Hunt.buttonSlots(slots), [43, 46, 13, 41], "open targets first, then the most met")
    }

    func testRiskyMoves() {
        // Teleport from the start, pushed out by the fourth move after it; Self-Destruct later on.
        let learned = [[0, 153], [1, 100], [5, 1], [8, 2], [10, 3], [12, 4], [20, 120], [30, 36]]
        XCTAssertEqual(RiskyMove.wildMoves(learned, level: 12), [1, 2, 3, 4])
        let moves = RiskyMove.all(learned, ghost: false)
        XCTAssertEqual(moves.map(\.id), [100, 120, 36])
        XCTAssertEqual(moves.map(\.label), ["Lv. 1–11", "Lv. 20+", "Lv. 30+"])
        XCTAssertEqual(moves.map { $0.known(at: 25) }, [false, true, false])
        XCTAssertNil(RiskyMove.risk(174, ghost: false))
        XCTAssertEqual(RiskyMove.risk(174, ghost: true), .hurtsItself)
        for id in 1...1000 where RiskyMove.risk(id, ghost: true) != nil { XCTAssertNotNil(Facts.shared.move(id), "\(id)") }
    }

    func testDonuts() {
        XCTAssertEqual(DonutBook.shared.berries.count, 66)
        XCTAssertTrue(DonutBook.shared.berries.allSatisfy { $0.f.count == 5 })
        func sum(_ mix: DonutMix, _ power: DonutPower) -> Double { (mix.chances[power] ?? []).reduce(0, +) * 100 }
        // Results published by Rotom Labs.
        let tanga = DonutMix(["Hyper Tanga Berry": 8])
        XCTAssertEqual(tanga.flavors, [760, 80, 80, 40, 0])
        XCTAssertEqual([tanga.score, tanga.stars, tanga.levels, tanga.calories], [960, 5, 84, 3600])
        XCTAssertEqual(sum(tanga, .sparkling), 98.13, accuracy: 0.01)
        XCTAssertEqual(sum(tanga, .alpha) + sum(tanga, .humungo) + sum(tanga, .teensy), 100, accuracy: 0.01)
        let mixed = DonutMix(["Hyper Tanga Berry": 4, "Hyper Haban Berry": 4])
        XCTAssertEqual(sum(mixed, .sparkling), 84.42, accuracy: 0.01)
        XCTAssertEqual(sum(mixed, .alpha), 33.33, accuracy: 0.01)
        XCTAssertEqual(sum(mixed, .catching), 95.78, accuracy: 0.01)
        XCTAssertEqual(sum(mixed, .encounter), 19.80, accuracy: 0.01)
        // Every level of Sparkling Power is as likely as the others.
        XCTAssertEqual(tanga.chances[.sparkling]![0], tanga.chances[.sparkling]![2], accuracy: 1e-9)
        XCTAssertTrue(DonutMix().chances.isEmpty)
        XCTAssertEqual(DonutMix(raw: tanga.raw), tanga)
        XCTAssertEqual(DonutMix(raw: "Nothing,Hyper Tanga Berry").berries.count, 1)
    }

    func testToolPages() throws {
        let rows = OddsCalculatorView.rows(.scarlet, HuntSettings())
        XCTAssertEqual(Set(rows.map(\.method)), Set(Game.scarlet.methods))
        XCTAssertEqual(rows.map(\.half), rows.map(\.half).sorted())
        XCTAssertNotNil(rows.first { $0.method == .massOutbreak }?.best)
        let games = EventsView.games
        XCTAssertEqual(Set(games.map(\.game)).count, games.count)
        XCTAssertEqual(Set(EventList.shared.all.flatMap(\.games)), Set(games.map(\.game)))
        for (name, sizes) in try XCTUnwrap(DonutBook.shared.recipes) {
            let power = try XCTUnwrap(DonutPower(rawValue: name))
            for (n, counts) in sizes {
                XCTAssertEqual(DonutMix(counts).berries.count, Int(n), name)
                XCTAssertNotNil(DonutMix(counts).chances[power], name)
            }
        }
        for goal in DonutGoal.allCases { XCTAssertNotNil(DonutBook.shared.recipe(for: goal.power, berries: 8), goal.rawValue) }
    }
}
