import SwiftData
import XCTest
@testable import PokeTracker

/// Evolution targets, save file filters and the new facts (0.8.0).
final class Release080Tests: XCTestCase {
    private func names(_ id: Int, _ gender: Gender? = nil, _ game: Game?) -> [Int] {
        Evolutions.shared.targets(of: id, gender: gender, in: game).map(\.id)
    }

    func testTargets() {
        XCTAssertEqual(names(191, nil, .soulSilver), [192])            // Sunkern
        XCTAssertEqual(names(4, nil, .fireRed), [5, 6])                // Charmander: both stages
        XCTAssertEqual(names(25, nil, .soulSilver), [26])              // Raichu; Alolan only in Alola
        XCTAssertEqual(names(133, nil, .soulSilver).sorted(), [134, 135, 136, 196, 197])
        XCTAssertEqual(Set(names(133, nil, nil)), [134, 135, 136, 196, 197, 470, 471, 700])
        XCTAssertEqual(names(19, nil, .sun), [20])                     // Rattata stays Kantonian
        XCTAssertEqual(names(10091, nil, .sun), [10092])               // its Alolan form doesn't
        XCTAssertEqual(names(10174, nil, .sword), [10175, 862])        // Galarian Zigzagoon
        XCTAssertEqual(names(56, nil, .soulSilver), [57])              // Annihilape came later
        XCTAssertEqual(names(361, .male, .platinum), [362])            // Froslass is female
        XCTAssertEqual(Set(names(361, .female, .platinum)), [362, 478])
        XCTAssertEqual(names(677, .female, .x), [10025])               // Meowstic by gender
        XCTAssertEqual(names(677, .male, .x), [678])
        XCTAssertEqual(names(217, nil, nil), [901])                    // no Bloodmoon
        XCTAssertEqual(names(192, nil, nil), [])
    }

    /// Everything with a later stage has a target somewhere, and every target is a later stage.
    func testTargetsOfEveryPokemon() {
        let dex = Pokedex.shared
        for e in dex.entries {
            let later = Set(dex.evolutions(of: e.id).map(\.id)), found = Set(names(e.id, nil, nil))
            XCTAssertTrue(found.isSubset(of: later), "\(e.englishName)")
            // Forms that don't evolve, such as a Kantonian Farfetch'd, have none.
            if e.form == nil, found.isEmpty, !later.isEmpty {
                XCTAssertFalse(Evolutions.shared.ways(to: later.compactMap { dex.entry($0)?.dex }.min()!, in: nil).contains { $0.from.contains(e.id) }, e.englishName)
            }
            XCTAssertEqual(found.count, names(e.id, nil, nil).count, "twice: \(e.englishName)")
        }
    }

    @MainActor private func context() throws -> ModelContext {
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        containers.append(c)
        return c.mainContext
    }
    private var containers: [ModelContainer] = []

    private func marked(_ id: Int, target: Int? = nil, shiny: Bool = false, _ game: Game = .soulSilver) -> CaughtRecord {
        let r = CaughtRecord(pokemonID: id, isShiny: shiny, game: game, method: nil, needsEvolution: true)
        r.evolutionTargetID = target
        return r
    }

    @MainActor func testWaiting() throws {
        let context = try context()
        let sunkern = marked(191), open = marked(4), charizard = marked(4, target: 6), charmeleon = marked(4, target: 5), plain = marked(4)
        plain.needsEvolution = false
        let all = [sunkern, open, charizard, charmeleon, plain]
        all.forEach(context.insert)
        let waiting = WaitingToEvolve(all)
        XCTAssertEqual(waiting.byPokemon.mapValues { $0.map(\.id) }, [192: [sunkern.id], 6: [charizard.id], 5: [charmeleon.id]])
        XCTAssertEqual(Set(waiting.bySpecies.keys), [192, 5, 6])
        // A spare that is meant for something else isn't offered.
        let gaps = Evolutions.shared.gaps(missing: [5, 6], records: [charizard, charmeleon], game: .soulSilver)
        XCTAssertEqual(gaps, [])

        CatchActions.evolve(charizard, to: 6, in: context)
        XCTAssertEqual(charizard.currentPokemonID, 6)
        XCTAssertFalse(charizard.needsEvolution)
        XCTAssertNil(charizard.evolvesTo)
        TrashUndo.shared.perform(in: context)
        XCTAssertEqual(charizard.evolvesTo, 6)
        XCTAssertEqual(charizard.currentPokemonID, 4)
    }

    func testDraft() {
        var d = CatchDraft(pokemonID: 191, shiny: false, game: .soulSilver, profileID: nil)
        d.change(needsEvolution: true)
        XCTAssertEqual(d.target, 192)
        d.change(pokemonID: 133)
        XCTAssertNil(d.target)
        d.evolvesTo = 197
        XCTAssertEqual(d.target, 197)
        XCTAssertEqual(d.record()?.evolvesTo, 197)
        XCTAssertEqual(CatchDraft(d.record()!), { var x = CatchDraft(d.record()!); x.date = d.date; return x }())
        d.change(evolvedTo: 197)                        // done by hand
        XCTAssertFalse(d.needsEvolution)
        XCTAssertNil(d.evolvesTo)
        // A target of another Pokémon is dropped.
        d = CatchDraft(pokemonID: 133, shiny: false, game: .soulSilver, profileID: nil)
        d.change(needsEvolution: true)
        d.evolvesTo = 197
        d.change(pokemonID: 4)
        XCTAssertNil(d.evolvesTo)
    }

    /// A Pokémon at its last stage can't need evolution (0.8.1).
    @MainActor func testNothingLeftToEvolve() {
        var d = CatchDraft(pokemonID: 177, shiny: false, game: .soulSilver, profileID: nil)   // Natu
        XCTAssertTrue(d.applies(.needsEvolution))
        d.change(needsEvolution: true)
        XCTAssertEqual(d.target, 178)
        d.change(evolvedTo: 178)
        XCTAssertFalse(d.needsEvolution)
        XCTAssertFalse(d.applies(.needsEvolution))
        d.change(evolvedTo: nil)
        XCTAssertTrue(d.applies(.needsEvolution))
        // Became something else than planned.
        d = CatchDraft(pokemonID: 133, shiny: false, game: .soulSilver, profileID: nil)
        d.change(needsEvolution: true)
        d.evolvesTo = 196
        d.change(evolvedTo: 197)
        XCTAssertFalse(d.needsEvolution)
        XCTAssertNil(d.evolvesTo)
        // Halfway there still waits, and can be marked.
        d = CatchDraft(pokemonID: 4, shiny: false, game: .soulSilver, profileID: nil)
        d.change(needsEvolution: true)
        d.evolvesTo = 6
        d.change(evolvedTo: 5)
        XCTAssertEqual(d.target, 6)
        // Another Pokémon chosen in the form.
        d.change(pokemonID: 178)
        XCTAssertFalse(d.needsEvolution)
        // A mark left over from before it evolved doesn't count.
        let natu = marked(177)
        natu.evolvedToPokemonID = 178
        XCTAssertFalse(natu.isWaitingToEvolve)
        XCTAssertNil(natu.evolvesTo)
        XCTAssertTrue(WaitingToEvolve([natu]).byPokemon.isEmpty)
        var f = CollectionFilter()
        f.status = .needsEvolution
        XCTAssertFalse(f.matches(species: 178, state: .owned, records: [natu]))
        XCTAssertTrue(marked(177).isWaitingToEvolve)
        // Only female Combee evolve.
        XCTAssertFalse(Evolutions.shared.canEvolve(415, gender: .male))
        XCTAssertTrue(Evolutions.shared.canEvolve(415, gender: .female))
        XCTAssertFalse(Evolutions.shared.canEvolve(83))         // Farfetch'd, unlike the Galarian one
    }

    @MainActor func testPlans() throws {
        let context = try context()
        let plan = RoutePlan(file: PlanFile(title: "T", game: "soulSilver", steps: [PlanStep(title: "S", stops: [
            PlanStop(title: "Route 30", items: [PlanItem(pokemon: 192), PlanItem(pokemon: 134)])])]))
        context.insert(plan)
        // Marked in the collection, not in the plan.
        let sunkern = marked(191)
        context.insert(sunkern)
        XCTAssertEqual(plan.evolving(to: 192, in: [sunkern])?.id, sunkern.id)
        // Marked in the plan before 0.8.0: only the key knows.
        let eevee = marked(133)
        context.insert(eevee)
        plan.checked = [RoutePlan.evolvingKey(134, record: eevee.id), "0.0.t1"]
        XCTAssertNil(eevee.evolvesTo)
        XCTAssertEqual(plan.evolving(to: 134, in: [eevee])?.id, eevee.id)
        PlanTargets.adopt(in: context)
        XCTAssertEqual(eevee.evolvesTo, 134)
        // Changed since: the catch counts, not the old key.
        eevee.evolutionTargetID = 135
        PlanTargets.adopt(in: context)
        XCTAssertNil(plan.evolving(to: 134, in: [eevee]))
        CatchActions.evolve(eevee, to: 135, in: context)
        XCTAssertEqual(plan.checked, ["0.0.t1"])
        XCTAssertNil(PlanTargets.parse("0.0.t1"))
        XCTAssertNil(PlanTargets.parse("e134"))
    }

    @MainActor func testBackupAndSync() throws {
        let r = marked(133, target: 196)
        let dto = Backup(hunts: [], shinies: [r]).shinies[0]
        XCTAssertEqual(dto.evolvesTo, 196)
        let context = try context()
        try Backup(hunts: [], shinies: [r]).restore(into: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CaughtRecord>()).first?.evolutionTargetID, 196)
        // Left out when none was chosen, and an older app that leaves it out doesn't remove it.
        XCTAssertFalse(String(decoding: try Backup.encoder.encode(Backup(hunts: [], shinies: [marked(133)]).shinies[0]), as: UTF8.self).contains("evolvesTo"))
        let full = try Backup.encoder.encode(dto)
        var old = dto
        old.evolvesTo = nil
        let base = try Backup.encoder.encode(old)
        old.nickname = "Sunny"
        let without = try Backup.encoder.encode(old)
        var x = SyncItem(kind: .record, id: r.id, version: ["A": 1], payload: full)
        try x.stamp(previous: base)
        var y = SyncItem(kind: .record, id: r.id, version: ["B": 1], payload: without)
        try y.stamp(previous: full)
        let joined = try Backup.decoder.decode(Backup.ShinyDTO.self, from: XCTUnwrap(x.joining(y)?.payload))
        XCTAssertEqual(joined.evolvesTo, 196)
        XCTAssertEqual(joined.nickname, "Sunny")
    }

    func testSaveFileFilter() {
        let sunkern = marked(191), pidgey = CaughtRecord(pokemonID: 16, isShiny: false, game: .soulSilver, method: nil)
        var f = CollectionFilter()
        f.status = .needsEvolution
        XCTAssertTrue(f.matches(species: 191, state: .owned, records: [sunkern]))
        XCTAssertFalse(f.matches(species: 16, state: .owned, records: [pidgey]))
        XCTAssertFalse(f.matches(species: 192, state: .missing, records: []))
        f.status = .missing
        XCTAssertTrue(f.matches(species: 192, state: .missing, records: []))
        XCTAssertFalse(f.matches(species: 192, state: .registered, records: []))
        f = CollectionFilter()
        f.types = ["grass"]
        f.includeForms = false
        XCTAssertTrue(f.matches(species: 191, state: .owned, records: [sunkern]))
        XCTAssertTrue(f.matches(species: 10103, state: .missing, records: []) == (Pokedex.shared.entry(10103)?.types.contains("grass") ?? false))
        XCTAssertFalse(f.matches(species: 16, state: .owned, records: [pidgey]))
    }

    func testDetails() throws {
        let facts = Facts.shared
        let eevee = try XCTUnwrap(facts.details(133))
        XCTAssertEqual(eevee.catchRate, 45)
        XCTAssertEqual(eevee.female, 12.5)
        XCTAssertEqual(eevee.eggGroups.map(facts.eggGroupName), ["Field"])
        XCTAssertEqual(eevee.height, 0.3)
        XCTAssertEqual(eevee.weight, 6.5)
        XCTAssertEqual(eevee.effort.map(\.stat), [4])
        XCTAssertNil(try XCTUnwrap(facts.details(81)).female)
        for e in Pokedex.shared.entries { XCTAssertNotNil(facts.details(e.id), e.englishName) }
        // Every held item is known, with a chance and games that have the Pokémon's generation.
        for e in Pokedex.shared.entries {
            for h in facts.heldItems(e.id) {
                XCTAssertNotNil(Items.shared.item(h.item), "\(e.englishName) \(h.item)")
                XCTAssertTrue(h.percent > 0 && h.percent <= 100)
                XCTAssertTrue(h.games.allSatisfy { $0.generation >= e.generation }, "\(e.englishName) \(h.games)")
            }
        }
        func held(_ id: Int, _ g: Game) -> [String: Double] {
            Dictionary(uniqueKeysWithValues: facts.heldItems(id, in: g).map { (Items.shared.item($0.item)!.name, $0.percent) })
        }
        XCTAssertEqual(held(25, .gold), ["Oran Berry": 2])
        XCTAssertEqual(held(25, .soulSilver), ["Oran Berry": 50, "Light Ball": 5])
        XCTAssertEqual(held(25, .sword), ["Light Ball": 5])
        XCTAssertEqual(held(25, .legendsArceus), [:])
        XCTAssertTrue(facts.holders(of: 213, in: .soulSilver).contains { $0.entry.id == 25 })
    }

    func testDexFilter() {
        var f = DexFilter()
        f.eggGroups = [14]
        let dragons = f.entries(Pokedex.shared.entries, caught: [], shiny: []).map(\.id)
        XCTAssertTrue(dragons.contains(147) && dragons.contains(6) && !dragons.contains(25))
        f = DexFilter()
        f.abilities = [26]
        let levitate = f.entries(Pokedex.shared.entries, caught: [], shiny: []).map(\.id)
        XCTAssertTrue(levitate.contains(109) && !levitate.contains(25))
        XCTAssertEqual(FilterStore.decode(FilterStore.encode(f), as: DexFilter.self), f)
        XCTAssertEqual(FilterStore.decode(#"{"status":"missing","generations":[2],"types":[],"games":[],"includeForms":true}"#, as: DexFilter.self)?.generations, [2])
    }

    func testSteps() {
        let sunkern = Evolutions.shared.steps(in: [191, 192], game: nil)
        XCTAssertEqual(sunkern.map { "\($0.from)>\($0.to) \($0.ways.map(\.how))" }, [#"191>192 ["Use Sun Stone"]"#])
        let cubone = Evolutions.shared.steps(in: [104, 105], game: nil)
        XCTAssertEqual(cubone.first?.ways.map(\.games.isEmpty), [true, false])
        XCTAssertEqual(Evolutions.shared.steps(in: [104, 105], game: .sun).first?.ways.map(\.how), ["Level 28 at night"])
        XCTAssertEqual(Evolutions.shared.steps(in: [710, 711], game: .x).count, 1)      // sizes evolve alike
        XCTAssertEqual(Evolutions.shared.how(from: 4, to: 6, at: .game(.fireRed)), "Level 16, then Level 36")
    }

    /// Every TM has a place in every game, Colosseum and XD included.
    func testPlaces() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../shared/data/items").standardizedFileURL
        for g in Game.allCases {
            let file = folder.appendingPathComponent("\(g.rawValue).json")
            guard let data = try? Data(contentsOf: file) else { continue }
            let places = try JSONDecoder().decode(ItemPlaces.self, from: data)
            for (name, m) in places.machines { XCTAssertFalse(m.places.isEmpty, "\(g.name) \(name)") }
            XCTAssertFalse(places.items.isEmpty, g.name)
        }
    }

    func testNatures() {
        XCTAssertEqual(Nature.all.count, 25)
        for stat in 1...5 { XCTAssertEqual(Nature.all.filter { $0.up == stat && $0.down != stat }.count, 4) }
    }

    /// Names are found without their exact punctuation, accents or word order.
    func testSearchForgivesSpelling() {
        let dex = Pokedex.shared
        for (query, id) in [("mr mime", 122), ("Mr. Mime", 122), ("farfetchd", 83), ("farfetch'd", 83), ("ho oh", 250),
                            ("hooh", 250), ("porygon z", 474), ("type null", 772), ("flabebe", 669), ("alolan vulpix", 10103),
                            ("vulpix alolan", 10103), ("jangmo o", 782), ("mime jr ", 439), ("#0177", 177), ("natu", 177)] {
            XCTAssertTrue(dex.search(query).contains { $0.id == id }, query)
        }
        XCTAssertEqual(dex.search("xatu").map(\.id), [178])
        XCTAssertTrue(dex.search("hopip").isEmpty)
        XCTAssertTrue(dex.search("?").isEmpty)
        XCTAssertEqual(dex.search(" ").count, dex.entries.count)
        XCTAssertFalse("Mareep".matchesSearch("♀"))
    }
}
