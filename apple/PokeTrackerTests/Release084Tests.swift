import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class Release084Tests: XCTestCase {
    private func context() throws -> ModelContext {
        ModelContext(try ModelContainer(for: Hunt.self, CaughtRecord.self, GameProfile.self, SyncMeta.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
    }

    private func caught(_ id: Int, _ game: Game = .scarlet, shiny: Bool = false, method: HuntMethod? = nil) -> CaughtRecord {
        CaughtRecord(pokemonID: id, isShiny: shiny, game: game, method: method)
    }

    // MARK: Filters

    func testNewFilterSections() {
        let r = caught(25)
        r.natureRaw = "adamant"
        r.abilityID = 9
        r.heldItemID = 213
        r.moveIDs = [85, 98]
        r.level = 50
        r.ivs = [31, 31, 31, 0, -1, 31]
        r.notes = "Traded"
        r.profileID = UUID()
        r.elapsedSeconds = 0
        let plain = caught(25)

        func check(_ set: (inout CollectionFilter) -> Void, _ mine: Bool, _ other: Bool, line: UInt = #line) {
            var f = CollectionFilter()
            set(&f)
            XCTAssertEqual(f.activeCount, 1, line: line)
            XCTAssertTrue(f.hasRecordFilters, line: line)
            XCTAssertEqual(f.matches(r), mine, line: line)
            XCTAssertEqual(f.matches(plain), other, line: line)
        }
        check({ $0.natures = ["adamant"] }, true, false)
        check({ $0.natures = [CollectionFilter.notSet] }, false, true)
        check({ $0.abilities = ["9"] }, true, false)
        check({ $0.abilities = [CollectionFilter.notSet] }, false, true)
        check({ $0.heldItems = ["213"] }, true, false)
        check({ $0.heldItems = [CollectionFilter.notSet] }, false, true)
        check({ $0.moves = ["98", "1"] }, true, false)
        check({ $0.minLevel = 50 }, true, false)
        check({ $0.maxLevel = 49 }, false, false)
        check({ $0.perfectIVs = 4 }, true, false)
        check({ $0.perfectIVs = 5 }, false, false)
        check({ $0.hasNotes = true }, true, false)
        check({ $0.profiles = [r.profileID!.uuidString] }, true, false)
        check({ $0.profiles = [CollectionFilter.notSet] }, false, true)

        let old = caught(25, .gold)
        old.ivs = Array(repeating: 15, count: 6)
        var f = CollectionFilter()
        f.perfectIVs = 6
        XCTAssertTrue(f.matches(old), "15 is the highest IV in Generation 2")
    }

    func testHuntTimeAndEggGroup() throws {
        let r = caught(25, shiny: true, method: .masuda)
        r.huntID = UUID()
        r.elapsedSeconds = 3600
        var f = CollectionFilter()
        f.minMinutes = 60
        XCTAssertTrue(f.matches(r))
        f.maxMinutes = 59
        XCTAssertFalse(f.matches(r))
        r.durationUnknown = true
        f.maxMinutes = nil
        XCTAssertFalse(f.matches(r))

        let pikachu = try XCTUnwrap(Pokedex.shared.entry(25)), group = try XCTUnwrap(Facts.shared.details(25)?.eggGroups.first)
        var g = CollectionFilter()
        g.eggGroups = [group]
        XCTAssertTrue(g.matches(pikachu))
        XCTAssertFalse(g.hasRecordFilters)
        g.eggGroups = [-1]
        XCTAssertFalse(g.matches(pikachu))
    }

    func testFilterRoundTripAndOldForm() throws {
        var f = CollectionFilter()
        f.eggGroups = [5, 1]; f.profiles = ["none"]; f.natures = ["jolly"]; f.abilities = ["9"]; f.heldItems = ["1"]; f.moves = ["2"]
        f.minLevel = 1; f.maxLevel = 2; f.perfectIVs = 3; f.minMinutes = 4; f.maxMinutes = 5; f.hasNotes = true
        XCTAssertEqual(f.activeCount, 10)
        XCTAssertEqual(FilterStore.decode(FilterStore.encode(f), as: CollectionFilter.self), f)
        // Nothing new is written until it is used, so older apps and sync see the same as before.
        let plain = FilterStore.encode(CollectionFilter())
        for key in ["eggGroups", "profiles", "natures", "abilities", "heldItems", "moves", "minLevel", "perfectIVs", "minMinutes", "hasNotes"] {
            XCTAssertFalse(plain.contains(key), key)
        }
    }

    // MARK: Stats

    func testStatsFiltersFindTheSameCatches() {
        func hunted(_ id: Int, _ game: Game, _ method: HuntMethod) -> CaughtRecord {
            let r = caught(id, game, shiny: true, method: method)
            r.huntID = UUID()
            return r
        }
        let records = [
            hunted(1, .scarlet, .masuda), hunted(4, .scarlet, .masuda), hunted(7, .violet, .randomEncounter),
            hunted(25, .gold, .randomEncounter), caught(26, .gold, shiny: true), caught(27, .scarlet, shiny: true),
        ]
        let chance = caught(28, .violet, shiny: true, method: .randomEncounter)
        chance.foundByChance = true
        chance.currentlyIn = .home
        let all = records + [chance]
        for excluded in [Set<Game>(), [.gold, .violet]] {
            let s = ShinyStats(records: all, hunts: [], randomShinyExcluded: excluded)
            for (name, count) in s.byMethod { XCTAssertEqual(all.filter(s.filter(method: name).matches).count, count, name) }
            for (game, count) in s.byGame { XCTAssertEqual(all.filter(ShinyStats.filter(game: game).matches).count, count) }
            for (name, count) in s.byLocation { XCTAssertEqual(all.filter(s.filter(location: name).matches).count, count, name) }
        }
    }

    // MARK: Places

    func testPlaceMarks() throws {
        let evolved = caught(10)
        evolved.evolvedToPokemonID = 12
        let all = PlaceOwned(records: [caught(25), caught(25, shiny: true), evolved], profile: nil)
        XCTAssertEqual(all.mark(25), .init(caught: true, shiny: true))
        XCTAssertEqual(all.mark(12), .init(caught: true))
        XCTAssertEqual(all.mark(10), .init())

        let profile = GameProfile(game: .soulSilver, name: "")
        let mine = caught(10, .soulSilver), moved = caught(16, .soulSilver)
        mine.profileID = profile.id
        mine.evolvedToPokemonID = 12
        moved.profileID = profile.id
        moved.currentlyIn = .home
        let save = PlaceOwned(records: [mine, moved, caught(25)], profile: profile)
        XCTAssertEqual(save.mark(12), .init(caught: true))
        XCTAssertEqual(save.mark(10), .init(registered: true))
        XCTAssertFalse(save.mark(16).caught)
        XCTAssertEqual(save.mark(25), .init(), "caught outside this save file")
    }

    func testOutbreaksComeFirst() {
        func place(_ name: String, _ method: String) -> EncounterPlace {
            EncounterPlace(location: name, area: "", method: method, rate: nil, minLevel: 0, maxLevel: 0, conditions: [])
        }
        let sorted = EncounterPlace.outbreaksFirst([place("A", "Overworld"), place("B", "Mass Outbreak"), place("C", "Overworld"), place("D", "Mass Outbreak")])
        XCTAssertEqual(sorted.map(\.location), ["B", "D", "A", "C"])
    }

    func testBestOddsRows() throws {
        let rows = BestOdds.rows(try XCTUnwrap(Pokedex.shared.entry(25)))
        XCTAssertFalse(rows.isEmpty)
        XCTAssertEqual(rows.map(\.odds.probability), rows.map(\.odds.probability).sorted(by: >))
        XCTAssertTrue(BestOdds.rows(try XCTUnwrap(Pokedex.shared.entry(494))).isEmpty, "Victini can never be shiny")
    }

    // MARK: Counting from the list

    func testCountingFromTheList() throws {
        let name = "Release084Tests", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let context = try context()
        let single = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        let area = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        area.slots = [AreaSlot(pokemonID: 25), AreaSlot(pokemonID: 26)]
        context.insert(single)
        context.insert(area)

        HuntCounting.add(to: single, in: context, defaults: defaults)
        XCTAssertEqual(single.encounters, single.increment)
        XCTAssertTrue(single.isTimerRunning)

        HuntCounting.add(to: area, in: context, defaults: defaults)
        XCTAssertEqual(area.encounters, 0, "an area hunt needs to know the Pokémon")
        HuntCounting.add(to: area, pokemonID: 26, in: context, defaults: defaults)
        XCTAssertEqual(area.slots.first { $0.pokemonID == 26 }?.count, area.increment)
        let taps = FilterStore.decode(defaults.string(forKey: AreaTaps.key) ?? "", as: AreaTaps.self)
        XCTAssertEqual(taps?.last(area)?.pokemonID, 26, "Undo in the hunt takes it back")

        HuntCounting.takeBack(from: area, defaults: defaults)
        XCTAssertEqual(area.encounters, 0, "and Undo in the hold menu")
        XCTAssertFalse(HuntCounting.canTakeBack(from: area, defaults: defaults))
        HuntCounting.takeBack(from: single, defaults: defaults)
        XCTAssertEqual(single.encounters, 0)
        XCTAssertFalse(HuntCounting.canTakeBack(from: single, defaults: defaults))
        HuntCounting.add(to: single, in: context, defaults: defaults)

        single.setOnHold(true)
        HuntCounting.add(to: single, in: context, defaults: defaults)
        XCTAssertEqual(single.encounters, single.increment, "on hold, nothing counts")
    }
}
