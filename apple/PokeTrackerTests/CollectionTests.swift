import SwiftData
import XCTest
@testable import PokeTracker

final class CollectionTests: XCTestCase {

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    func testBackupKeepsProfilesBallAndGender() throws {
        let profile = GameProfile(game: .violet, name: "Violet 2")
        profile.registered = [912, 906, 906]
        let record = CaughtRecord(pokemonID: 906, isShiny: false, game: .violet, method: nil)
        record.profileID = profile.id
        record.ballRaw = "premier"
        record.genderRaw = "female"
        let hunt = Hunt(pokemonID: 25, game: .violet, method: .massOutbreak, settings: HuntSettings())
        hunt.profileID = profile.id
        let data = try Backup(hunts: [hunt], shinies: [record], profiles: [profile]).data()
        let context = try makeContext()
        XCTAssertEqual(try Backup.load(data).restore(into: context), 3)
        let p = try XCTUnwrap(context.fetch(FetchDescriptor<GameProfile>()).first)
        XCTAssertEqual(p.id, profile.id)
        XCTAssertEqual(p.displayName, "Violet 2")
        XCTAssertEqual(p.registered, [906, 912])
        let r = try XCTUnwrap(context.fetch(FetchDescriptor<CaughtRecord>()).first)
        XCTAssertEqual(r.profileID, profile.id)
        XCTAssertEqual(r.ballRaw, "premier")
        XCTAssertEqual(r.genderRaw, "female")
        XCTAssertEqual(try context.fetch(FetchDescriptor<Hunt>()).first?.profileID, profile.id)
        // A backup without the 0.5.0 fields still loads.
        XCTAssertNil(try Backup.load(Data(#"{"version":2,"exportedAt":"2026-12-20T00:00:00Z","hunts":[],"shinies":[]}"#.utf8)).profiles)
    }

    func testMethodNames() {
        let hunted = CaughtRecord(pokemonID: 25, game: .scarlet, method: .masuda)
        XCTAssertEqual(hunted.methodName, "Masuda Method")
        let random = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        XCTAssertEqual(random.methodName, CaughtRecord.chanceName)
        let normal = CaughtRecord(pokemonID: 25, isShiny: false, game: .scarlet, method: nil)
        XCTAssertNil(normal.methodName)
    }

    /// Backups from ShinyTracker 0.0.1 have no isShiny / needsEvolution: everything imports as shiny.
    func testImportsOldBackupAsShiny() throws {
        let json = """
        {"version":1,"exportedAt":"2026-12-20T00:00:00Z","hunts":[],
         "shinies":[{"id":"6A3F9C6E-1111-4C1B-9D51-2B0A3C1F0001","pokemonID":6,"game":"scarlet",
                     "method":"massOutbreak","encounters":120,"totalHuntEncounters":120,"oddsLabel":"1/1366",
                     "date":"2026-12-19T10:00:00Z","elapsedSeconds":60,"isPhase":false,"nickname":"","notes":""}]}
        """
        let context = try makeContext()
        let added = try Backup.load(Data(json.utf8)).restore(into: context)
        XCTAssertEqual(added, 1)
        let record = try XCTUnwrap(context.fetch(FetchDescriptor<CaughtRecord>()).first)
        XCTAssertTrue(record.isShiny)
        XCTAssertFalse(record.needsEvolution)
        XCTAssertEqual(record.method, .massOutbreak)
        // Importing again adds nothing.
        XCTAssertEqual(try Backup.load(Data(json.utf8)).restore(into: context), 0)
    }

    func testBackupKeepsNormalAndEvolutionFlag() throws {
        let normal = CaughtRecord(pokemonID: 4, isShiny: false, game: .violet, method: nil, needsEvolution: true)
        let data = try Backup(hunts: [], shinies: [normal]).data()
        let context = try makeContext()
        try Backup.load(data).restore(into: context)
        let record = try XCTUnwrap(context.fetch(FetchDescriptor<CaughtRecord>()).first)
        XCTAssertFalse(record.isShiny)
        XCTAssertTrue(record.needsEvolution)
        XCTAssertEqual(record.game, .violet)
    }

    func testSpriteURLs() {
        XCTAssertEqual(SpriteStyle.home.remoteURL(id: 25, shiny: true).absoluteString,
                       "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/25.png")
        XCTAssertEqual(SpriteStyle.pixel.remoteURL(id: 25, shiny: false).absoluteString,
                       "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/25.png")
    }
}

final class StatsTests: XCTestCase {
    func testRandomShiniesAndUnknownDurations() {
        let hunted = CaughtRecord(pokemonID: 1, game: .scarlet, method: .masuda, encounters: 300, elapsedSeconds: 3600)
        let random = CaughtRecord(pokemonID: 2, game: .scarlet, method: nil, encounters: 999, elapsedSeconds: 600)
        let unknown = CaughtRecord(pokemonID: 3, game: .scarlet, method: .randomEncounter, encounters: 100, elapsedSeconds: 7200)
        unknown.durationUnknown = true
        XCTAssertTrue(random.isChance)
        XCTAssertFalse(hunted.isChance)

        let s = ShinyStats(records: [hunted, random, unknown], hunts: [])
        // Random shinies don't count as encounters.
        XCTAssertEqual(s.totalEncounters, 400)
        XCTAssertEqual(s.averageEncounters, 200)
        // Unknown durations and chance finds are left out of the average and the total.
        XCTAssertEqual(s.averageSeconds ?? 0, 3600, accuracy: 0.1)
        XCTAssertEqual(s.totalSeconds, 3600, accuracy: 0.1)
    }
}

final class PhaseTests: XCTestCase {
    func testHuntPhaseRemembersTarget() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.addEncounters(10)
        let phase = hunt.recordShiny(pokemonID: 26, isTarget: false, nickname: "", notes: "")
        XCTAssertEqual(phase.phaseOfPokemonID, 25)
        let target = hunt.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: "")
        XCTAssertNil(target.phaseOfPokemonID)
    }
}

final class RandomShinyGamesTests: XCTestCase {
    func testExcludedGamesLeftOutOfRandomShinyCount() {
        let a = CaughtRecord(pokemonID: 1, game: .scarlet, method: nil)
        let b = CaughtRecord(pokemonID: 2, game: .sword, method: nil)
        let c = CaughtRecord(pokemonID: 3, game: .sword, method: .masuda, encounters: 50)
        let excluded = RandomShinyGames.excluded(from: RandomShinyGames.raw([.sword]))
        XCTAssertEqual(excluded, [.sword])
        let s = ShinyStats(records: [a, b, c], hunts: [], randomShinyExcluded: excluded)
        let byMethod = Dictionary(uniqueKeysWithValues: s.byMethod)
        XCTAssertEqual(byMethod[CaughtRecord.chanceName], 1)
        XCTAssertEqual(byMethod[HuntMethod.masuda.name], 1)
        XCTAssertEqual(s.totalShinies, 3)
    }
}

final class ShinyCharmTests: XCTestCase {
    func testHuntShinyKeepsCharm() {
        var settings = HuntSettings()
        settings.shinyCharm = true
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: settings)
        XCTAssertTrue(hunt.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: "").shinyCharm)
        let old = Hunt(pokemonID: 25, game: .gold, method: .randomEncounter, settings: settings)
        XCTAssertFalse(old.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: "").shinyCharm)
    }
}

final class EvolvedToTests: XCTestCase {
    func testListedAsEvolvedFormButKeepsCaughtForm() throws {
        let r = CaughtRecord(pokemonID: 4, game: .scarlet, method: nil)
        XCTAssertEqual(r.currentPokemonID, 4)
        r.evolvedToPokemonID = 6
        XCTAssertEqual(r.currentPokemonID, 6)
        XCTAssertEqual(r.pokemonID, 4)
        let s = ShinyStats(records: [r, CaughtRecord(pokemonID: 6, game: .scarlet, method: nil)], hunts: [])
        XCTAssertEqual(s.uniquePokemon, 1)
    }
}

final class EvolutionDataTests: XCTestCase {
    func testEvolutionsComeFromBundledDex() {
        let dex = Pokedex.shared
        let charmander = dex.evolutions(of: 4).map(\.id)
        XCTAssertEqual(Set(charmander), [5, 6])
        // Pikachu: Raichu and Alolan Raichu.
        XCTAssertEqual(dex.evolutions(of: 25).map(\.dex), [26, 26])
        XCTAssertTrue(dex.evolutions(of: 6).isEmpty)
        // Eevee has all eight eeveelutions.
        XCTAssertEqual(Set(dex.evolutions(of: 133).map(\.dex)).count, 8)
    }
}

final class LocationAndAverageTests: XCTestCase {
    func testCurrentlyIn() {
        let r = CaughtRecord(pokemonID: 25, game: .sword, method: nil)
        XCTAssertEqual(r.location, .game(.sword))
        XCTAssertEqual(r.gameLabel, "Sword")
        r.currentlyIn = .home
        XCTAssertEqual(r.currentlyInRaw, "home")
        XCTAssertEqual(r.gameLabel, "Sword → Pokémon HOME")
        r.currentlyIn = .game(.sword)   // same as caught → cleared
        XCTAssertNil(r.currentlyInRaw)
        XCTAssertEqual(Location(raw: "scarlet"), .game(.scarlet))
        XCTAssertNil(Location(raw: "bank"))
    }

    func testHuntedWithoutCountIsNotRandomAndNotAveraged() {
        // Random Encounter with 0 encounters: a hunt without a count.
        let noCount = CaughtRecord(pokemonID: 1, game: .scarlet, method: .randomEncounter, encounters: 0)
        let counted = CaughtRecord(pokemonID: 2, game: .scarlet, method: .randomEncounter, encounters: 400)
        let random = CaughtRecord(pokemonID: 3, game: .scarlet, method: nil)
        XCTAssertFalse(noCount.isChance)
        XCTAssertTrue(random.isChance)
        let s = ShinyStats(records: [noCount, counted, random], hunts: [])
        XCTAssertEqual(s.averageEncounters, 400)
        XCTAssertEqual(s.luckiest?.pokemonID, 2)
        let byMethod = Dictionary(uniqueKeysWithValues: s.byMethod)
        XCTAssertEqual(byMethod[HuntMethod.randomEncounter.name(in: .scarlet)], 2)
        XCTAssertEqual(byMethod[CaughtRecord.chanceName], 1)
    }
}

final class AreaHuntTests: XCTestCase {
    private func areaHunt() -> Hunt {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.slots = [AreaSlot(pokemonID: 25, isTarget: true, rate: 20),
                      AreaSlot(pokemonID: 16, rate: 50),
                      AreaSlot(pokemonID: 19, rate: 30)]
        return hunt
    }

    func testTapsCountPerPokemonAndTotal() {
        let hunt = areaHunt()
        hunt.tap(25); hunt.tap(16); hunt.tap(16)
        XCTAssertEqual(hunt.encounters, 3)
        XCTAssertEqual(hunt.slots.first { $0.pokemonID == 16 }?.count, 2)
        hunt.tap(16, by: -1)
        XCTAssertEqual(hunt.encounters, 2)
        hunt.tap(19, by: -1)   // nothing to undo for 19
        XCTAssertEqual(hunt.encounters, 2)
    }

    func testTargetOddsUseRates() {
        let hunt = areaHunt()
        XCTAssertEqual(hunt.targetShare, 0.2, accuracy: 0.0001)
        XCTAssertEqual(hunt.targetOdds?.oneIn ?? 0, 4096 * 5, accuracy: 1)
        // Rates that don't add to 100 are scaled; unknown rates share what's left.
        let shares = Hunt.shares(of: [AreaSlot(pokemonID: 1, rate: 30), AreaSlot(pokemonID: 2, rate: 30),
                                      AreaSlot(pokemonID: 3)])
        XCTAssertEqual(shares[3] ?? 0, 0.4, accuracy: 0.0001)
        XCTAssertEqual(Hunt.shares(of: [AreaSlot(pokemonID: 1), AreaSlot(pokemonID: 2)])[1] ?? 0, 0.5, accuracy: 0.0001)
    }

    func testFoundShinyPhaseThenComplete() {
        let hunt = areaHunt()
        hunt.carryOver(encounters: 100, seconds: 3600)
        let phase = hunt.recordShiny(pokemonID: 16, isTarget: false, complete: false, nickname: "", notes: "")
        XCTAssertTrue(phase.isPhase)
        XCTAssertEqual(phase.phaseOfPokemonID, 25)
        XCTAssertEqual(phase.encounters, 100)
        XCTAssertEqual(phase.elapsedSeconds, 3600, accuracy: 0.1)
        XCTAssertTrue(hunt.isActive)
        hunt.tap(25, by: 50)
        hunt.elapsedSeconds = 5400
        let target = hunt.recordShiny(pokemonID: 25, isTarget: true, complete: true, nickname: "", notes: "")
        XCTAssertFalse(target.isPhase)
        XCTAssertEqual(target.encounters, 50)
        XCTAssertEqual(target.speciesEncounters, 50)
        // Time since the previous shiny, so the two add up to the hunt's timer.
        XCTAssertEqual(target.elapsedSeconds, 1800, accuracy: 0.1)
        XCTAssertFalse(hunt.isActive)
        XCTAssertTrue(hunt.slots.first { $0.pokemonID == 25 }?.found ?? false)
    }

    func testOldSlotDataStillLoads() throws {
        let json = #"[{"pokemonID":25,"isTarget":true}]"#.data(using: .utf8)!
        let slots = try JSONDecoder().decode([AreaSlot].self, from: json)
        XCTAssertEqual(slots.first?.count, 0)
    }
}

final class MigrationTests: XCTestCase {
    func testShinyTimesSplitPerHunt() throws {
        let container = try ModelContainer(for: Hunt.self, CaughtRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .masuda, settings: HuntSettings())
        context.insert(hunt)
        let a = CaughtRecord(pokemonID: 1, game: .scarlet, method: .masuda, date: Date(timeIntervalSince1970: 1),
                             elapsedSeconds: 3600, huntID: hunt.id, isPhase: true)
        let b = CaughtRecord(pokemonID: 25, game: .scarlet, method: .masuda, date: Date(timeIntervalSince1970: 2),
                             elapsedSeconds: 10_800, huntID: hunt.id)
        let old = CaughtRecord(pokemonID: 7, game: .leafGreen, method: nil)
        [a, b, old].forEach(context.insert)
        let defaults = UserDefaults(suiteName: "migration-test")!
        defaults.removePersistentDomain(forName: "migration-test")
        DataMigration.runIfNeeded(context, defaults: defaults)
        XCTAssertEqual(a.elapsedSeconds, 3600, accuracy: 0.1)
        XCTAssertEqual(b.elapsedSeconds, 7200, accuracy: 0.1)
        XCTAssertEqual(hunt.lastShinyElapsed, 10_800, accuracy: 0.1)
        XCTAssertTrue(old.foundByChance)
        // Runs only once.
        b.elapsedSeconds = 99
        DataMigration.runIfNeeded(context, defaults: defaults)
        XCTAssertEqual(b.elapsedSeconds, 99, accuracy: 0.1)
    }
}

final class FilterTests: XCTestCase {
    func testRecordAndPokemonSections() {
        let charizardHome = CaughtRecord(pokemonID: 6, game: .sword, method: .masuda, encounters: 500)
        charizardHome.currentlyIn = .home
        charizardHome.shinyCharm = true
        let pikachu = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        pikachu.foundByChance = true
        let byPokemon = Dictionary(grouping: [charizardHome, pikachu], by: \.currentPokemonID)
        let dex = Pokedex.shared.entries

        var f = CollectionFilter()
        f.currentlyIn = [Location.homeRaw]
        XCTAssertEqual(f.entries(dex, byPokemon: byPokemon).map(\.id), [6])

        f = CollectionFilter()
        f.foundBy = .chance
        XCTAssertEqual(f.entries(dex, byPokemon: byPokemon).map(\.id), [25])

        f = CollectionFilter()
        f.types = ["fire"]
        f.status = .caught
        XCTAssertEqual(f.entries(dex, byPokemon: byPokemon).map(\.id), [6])

        f = CollectionFilter()
        f.flags = [.shinyCharm]
        f.minEncounters = 600
        XCTAssertTrue(f.entries(dex, byPokemon: byPokemon).isEmpty)

        // Missing ignores record sections and needs no records.
        f = CollectionFilter()
        f.status = .missing
        f.generations = [1]
        let missing = f.entries(dex, byPokemon: byPokemon)
        XCTAssertFalse(missing.contains { $0.id == 6 || $0.id == 25 })
        XCTAssertTrue(missing.contains { $0.id == 1 })
        XCTAssertEqual(f.activeCount, 2)
    }

    func testSavedFilterRoundTrip() throws {
        var f = CollectionFilter()
        f.types = ["water"]
        f.dateFrom = Date(timeIntervalSince1970: 0)
        let raw = FilterStore.encode([SavedFilter(name: "Water", filter: f)])
        XCTAssertEqual(FilterStore.decode(raw, as: [SavedFilter].self)?.first?.filter, f)
        // Older saved filters with fewer keys still load.
        XCTAssertEqual(FilterStore.decode(#"{"types":["fire"]}"#, as: CollectionFilter.self)?.types, ["fire"])
    }

    func testOverworldName() {
        XCTAssertEqual(HuntMethod.randomEncounter.name(in: .scarlet), "Overworld")
        XCTAssertEqual(HuntMethod.randomEncounter.name(in: .leafGreen), HuntMethod.randomEncounter.name)
        let r = CaughtRecord(pokemonID: 25, game: .legendsArceus, method: .randomEncounter)
        r.foundByChance = true
        XCTAssertEqual(r.methodName, "Overworld (\(CaughtRecord.chanceName))")
        XCTAssertNil(r.knownDuration)
    }
}

final class AreaHuntNoTargetTests: XCTestCase {
    func testNoTargetsGiveNoTargetOddsAndNoPhases() {
        let hunt = Hunt(pokemonID: 519, game: .black, method: .randomEncounter, settings: HuntSettings())
        hunt.slots = [AreaSlot(pokemonID: 519, rate: 40), AreaSlot(pokemonID: 504, rate: 20)]
        XCTAssertFalse(hunt.hasTargets)
        XCTAssertNil(hunt.targetOdds)
        XCTAssertEqual(hunt.title, "Pidove, Patrat")
        let shiny = hunt.recordShiny(pokemonID: 504, isTarget: false, complete: false, nickname: "", notes: "")
        XCTAssertFalse(shiny.isPhase)
        XCTAssertNil(shiny.phaseOfPokemonID)
    }

    func testRemovingLastTargetDoesNotBreakOdds() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.slots = [AreaSlot(pokemonID: 25, isTarget: true), AreaSlot(pokemonID: 16)]
        XCTAssertNotNil(hunt.targetOdds)
        var s = hunt.slots
        s[0].isTarget = false
        hunt.slots = s
        XCTAssertNil(hunt.targetOdds)
        XCTAssertEqual(hunt.odds.oneIn, 4096, accuracy: 1)
    }

    func testEditingACountMovesTheTotal() {
        let hunt = Hunt(pokemonID: 16, game: .black, method: .randomEncounter, settings: HuntSettings())
        hunt.slots = [AreaSlot(pokemonID: 16), AreaSlot(pokemonID: 504)]
        hunt.carryOver(encounters: 3610, seconds: 0)
        hunt.setCount(1427, for: 16)
        XCTAssertEqual(hunt.encounters, 3610 + 1427)
        hunt.setCount(1400, for: 16)
        XCTAssertEqual(hunt.encounters, 3610 + 1400)
        XCTAssertEqual(hunt.slots.first?.count, 1400)
    }
}

final class MassEditTests: XCTestCase {
    func testMarkCaughtAlsoMovesAlreadyCaughtToTheChosenGame() throws {
        let container = try ModelContainer(for: Hunt.self, CaughtRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let bulbasaur = CaughtRecord(pokemonID: 1, isShiny: false, game: .scarlet, method: nil)
        context.insert(bulbasaur)
        MassEdit.markCaught([1, 4], isShiny: false, game: .sword, existing: [bulbasaur], in: context)
        let all = try context.fetch(FetchDescriptor<CaughtRecord>())
        XCTAssertEqual(all.count, 2)
        XCTAssertTrue(all.allSatisfy { $0.game == .sword })
    }
}

final class FilterProgressTests: XCTestCase {
    func testProgressTotalLeavesOutFormsWhenFiltered() {
        var f = CollectionFilter()
        f.includeForms = false
        let (_, total) = f.progress(byPokemon: [:])
        XCTAssertEqual(total, Pokedex.shared.entries.filter { $0.form == nil }.count)
        XCTAssertEqual(total, 1025)
    }
}

final class RoutePlanTests: XCTestCase {
    private let json = """
    ```json
    { "title": "Test Plan", "game": "SoulSilver", "steps": [
      { "title": "Prep", "stops": [
        { "title": "Day Care", "items": [ { "pokemon": 132, "role": "helper" }, { "pokemon": 132, "action": "catch" } ],
          "tasks": ["King's Rock"], "sources": ["https://www.serebii.net/x"] } ] },
      { "title": "Johto", "stops": [
        { "title": "Route 32", "unverified": true, "items": [ { "pokemon": 194 }, { "pokemon": 195, "action": "evolve" } ] } ] } ] }
    ```
    """

    func testImportToleratesCodeFenceAndNames() throws {
        let file = try PlanImport.load(Data(json.utf8))
        XCTAssertEqual(file.gameValue, .soulSilver)
        XCTAssertEqual(file.steps[0].stops[0].sources.first?.label, "serebii.net")
        XCTAssertTrue(file.steps[1].stops[0].unverified)
        XCTAssertThrowsError(try PlanImport.load(Data(#"{"hello": 1}"#.utf8)))
    }

    func testProgressFollowsCollectionAndIgnoresHelpers() throws {
        let file = try PlanImport.load(Data(json.utf8))
        var p = PlanProgress(file: file, checked: [], caught: [132])
        XCTAssertEqual(p.count().total, 3)          // Ditto, Wooper, Quagsire; the helper Ditto isn't counted
        XCTAssertEqual(p.count().have, 1)
        XCTAssertFalse(p.isDone(step: 0, stop: 0))  // helper and task not ticked
        XCTAssertEqual(p.nextStop?.stop, 0)
        p = PlanProgress(file: file, checked: [RoutePlan.helperKey(step: 0, stop: 0, item: 0), RoutePlan.taskKey(step: 0, stop: 0, task: 0)],
                         caught: [132, 194])
        XCTAssertTrue(p.isDone(step: 0, stop: 0))
        XCTAssertEqual(p.nextStop?.step, 1)
        XCTAssertFalse(p.isComplete)
        p = PlanProgress(file: file, checked: [], caught: [132, 194, 195])
        XCTAssertTrue(p.isComplete)
    }

    func testRequestListsMissingAndOwned() {
        let r = PlanRequest.make(game: .soulSilver, generations: [1, 2], includeForms: false, caught: [1, 4])
        XCTAssertEqual(r.missing.count + r.owned.count, 251)
        XCTAssertEqual(r.owned.map(\.id), [1, 4])
        XCTAssertEqual(r.scope, "Gen 1–2")
        let each = PlanRequest.missing(includeForms: false, caught: [1, 4])
        XCTAssertEqual([each[1], each[2], each[3]], [149, 100, 135])
        XCTAssertEqual(AllowedGameTiles.shown([.heartGold], main: .soulSilver, last: []).first, .heartGold)
        XCTAssertEqual(AllowedGameTiles.shown([], main: .soulSilver, last: []).count, 3)
        XCTAssertFalse(r.missing.contains { $0.id == 1 })
    }

    func testMarkdownHasNestedCheckboxes() throws {
        let file = try PlanImport.load(Data(json.utf8))
        let md = PlanMarkdown.make(file, progress: PlanProgress(file: file, checked: [], caught: [194]))
        XCTAssertTrue(md.contains("- [ ] **Route 32**"))
        XCTAssertTrue(md.contains("    - [x] Wooper"))
        XCTAssertTrue(md.contains("    - [ ] King's Rock"))
    }

    func testOnHoldStopsTheTimer() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.startTimer()
        hunt.setOnHold(true)
        XCTAssertTrue(hunt.isOnHold)
        XCTAssertNil(hunt.timerStartedAt)
        hunt.setOnHold(false)
        XCTAssertFalse(hunt.isOnHold)
    }
}

final class BundledPlanTests: XCTestCase {
    func testSoulSilverPlanLoads() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("plans/Gen 1-2 SoulSilver Plan.json")
        // plans/ is local only (not in git): skip on a fresh clone.
        try XCTSkipUnless(FileManager.default.fileExists(atPath: url.path), "plans/ not present")
        let file = try PlanImport.load(Data(contentsOf: url))
        XCTAssertEqual(file.gameValue, .soulSilver)
        XCTAssertGreaterThan(PlanProgress(file: file, checked: [], caught: []).count().total, 80)
    }

    func testAlphaSapphirePlanLoadsWithAllGen3() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("plans/Gen 3 Alpha Sapphire Plan.json")
        // plans/ is local only (not in git): skip on a fresh clone.
        try XCTSkipUnless(FileManager.default.fileExists(atPath: url.path), "plans/ not present")
        let file = try PlanImport.load(Data(contentsOf: url))
        XCTAssertEqual(file.gameChoices, [.alphaSapphire, .omegaRuby])
        XCTAssertEqual(PlanProgress(file: file, checked: [], caught: []).dexPokemon(), Set(252...386))
    }
}

final class AllowedGamesTests: XCTestCase {
    func testCounterpartsAreDefaultAllowed() {
        XCTAssertEqual(Game.alphaSapphire.counterparts, [.omegaRuby])
        XCTAssertEqual(Game.fireRed.counterparts, [.leafGreen])
        XCTAssertEqual(Set(Game.emerald.counterparts), [.ruby, .sapphire])
        XCTAssertEqual(Game.legendsArceus.counterparts, [])
    }

    func testRequestCarriesAllowedGamesAndItemsResolveTheirGame() throws {
        let r = PlanRequest.make(game: .alphaSapphire, generations: [3], includeForms: false, caught: [],
                                 allowed: [.omegaRuby, .alphaSapphire])
        XCTAssertEqual(r.allowedGames, ["Omega Ruby"])
        XCTAssertEqual(r.missing.count, 135)
        let json = #"""
        { "title": "Gen 3", "game": "alphaSapphire", "allowedGames": ["Omega Ruby"], "steps": [
          { "title": "OR", "stops": [ { "title": "Route 102", "items": [
            { "pokemon": 273, "game": "Omega Ruby" }, { "pokemon": 270 }, { "pokemon": 385, "game": "other" } ] } ] } ] }
        """#
        let file = try PlanImport.load(Data(json.utf8))
        XCTAssertEqual(file.gameChoices, [.alphaSapphire, .omegaRuby])
        let items = file.steps[0].stops[0].items
        XCTAssertEqual(items[0].target, .game(.omegaRuby))
        XCTAssertEqual(items[1].target, .planGame)
        XCTAssertEqual(items[2].target, .unknown)
    }
}

final class Release032Tests: XCTestCase {
    func testInstructionsCoverPerVersionChoices() {
        XCTAssertTrue(PlanInstructions.text.contains("Never put all options in `game`"))
        XCTAssertTrue(PlanInstructions.text.contains("10. Answer with the plan JSON only"))
    }

    func testCharmDoesNotChangeOddsWhereItDoesNotApply() {
        // Scarlet Tera Raids: the charm toggle is shown, but raid odds ignore it.
        var on = HuntSettings(); on.shinyCharm = true
        XCTAssertTrue(Game.scarlet.hasShinyCharm)
        XCTAssertEqual(OddsCalculator.odds(game: .scarlet, method: .teraRaid, settings: on, chain: 0).probability,
                       OddsCalculator.odds(game: .scarlet, method: .teraRaid, settings: HuntSettings(), chain: 0).probability)
    }
}

final class UpdateTests: XCTestCase {
    private func release(_ tag: String, assets: [String], pre: Bool = false) -> UpdateCheck.Release {
        UpdateCheck.Release(tag_name: tag, html_url: URL(string: "https://github.com/x/y/releases/tag/\(tag)")!,
                            draft: false, prerelease: pre, assets: assets.map { .init(name: $0) })
    }

    func testVersionCompare() {
        XCTAssertTrue(UpdateCheck.isNewer("0.3.10", than: "0.3.9"))
        XCTAssertTrue(UpdateCheck.isNewer("1.0", than: "0.9.9"))
        XCTAssertFalse(UpdateCheck.isNewer("0.3.3", than: "0.3.3"))
        XCTAssertFalse(UpdateCheck.isNewer("0.3.2", than: "0.3.3"))
        XCTAssertEqual(UpdateCheck.version(fromTag: "v0.4.0"), "0.4.0")
    }

    /// The file this platform's build has on a release.
    private static func ownFile(_ version: String) -> String {
        #if os(macOS)
        "PokeTracker-macOS-\(version).zip"
        #else
        "PokeTracker-\(version).ipa"
        #endif
    }

    func testAnnouncesOnlyNewerFullReleasesWithAnIPA() {
        XCTAssertNotNil(UpdateCheck.announce(release("v0.4.0", assets: [Self.ownFile("0.4.0")]), current: "0.3.3", debug: false))
        XCTAssertNil(UpdateCheck.announce(release("v0.3.3", assets: [Self.ownFile("0.3.3")]), current: "0.3.3", debug: false))
        XCTAssertNil(UpdateCheck.announce(release("v0.4.0", assets: ["PokeTracker-Windows-0.4.0.zip"]), current: "0.3.3", debug: false))
        XCTAssertNil(UpdateCheck.announce(release("v0.4.0", assets: [Self.ownFile("0.4.0")], pre: true), current: "0.3.3", debug: false))
        // A debug build hears of the finished version with its own number, not of older ones.
        XCTAssertNotNil(UpdateCheck.announce(release("v0.9.0", assets: [Self.ownFile("0.9.0")]), current: "0.9.0", debug: true))
        XCTAssertNil(UpdateCheck.announce(release("v0.8.15", assets: [Self.ownFile("0.8.15")]), current: "0.9.0", debug: true))
    }

    func testWhatsNewAfterDebugBuilds() {
        func news(_ seen: String, _ release: String, data: Bool = true, debug: Bool = false) -> Bool {
            UpdateCheck.hasNews(current: "0.9.0", lastSeen: seen, lastRelease: release, hasData: data, debug: debug)
        }
        XCTAssertTrue(news("0.9.0", ""), "first real build after debug ones")
        XCTAssertFalse(news("0.9.0", "0.9.0"), "seen already")
        XCTAssertFalse(news("0.9.0", "", debug: true))
        XCTAssertTrue(news("0.8.15", ""))
        XCTAssertTrue(news("0.8.15", "0.8.15"))
        XCTAssertFalse(news("", "", data: false), "new on this device")
    }

    func testDecodesGitHubRelease() throws {
        let json = #"{"tag_name":"v0.3.2","html_url":"https://github.com/Louid187/poketracker/releases/tag/v0.3.2","draft":false,"prerelease":false,"assets":[{"name":"PokeTracker-0.3.2.ipa","size":1}],"body":"x"}"#
        let r = try JSONDecoder().decode(UpdateCheck.Release.self, from: Data(json.utf8))
        XCTAssertEqual(r.version, "0.3.2")
        XCTAssertEqual(r.assets.first?.name, "PokeTracker-0.3.2.ipa")
    }

    func testChangelogSectionAndBlocks() throws {
        let log = """
        # Changelog

        ## [0.3.3] – 2026-12-20

        ### Added
        - **Update notice**: a pop-up
          with a link.
        - Second.

        ## [0.3.2] – 2026-12-20
        - old
        """
        let section = try XCTUnwrap(Changelog.section(for: "0.3.3", in: log))
        XCTAssertFalse(section.contains("old"))
        let blocks = Changelog.blocks(section)
        XCTAssertEqual(blocks.map(\.kind), [.heading, .bullet, .bullet])
        XCTAssertEqual(blocks[1].text, "**Update notice**: a pop-up with a link.")
        XCTAssertNil(Changelog.section(for: "9.9.9", in: log))
    }

    func testBundledChangelogHasThisVersion() {
        XCTAssertNotNil(Changelog.section(for: UpdateCheck.appVersion, in: Changelog.bundled()))
    }
}
