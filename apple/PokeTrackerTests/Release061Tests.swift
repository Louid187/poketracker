import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class Release061Tests: XCTestCase {
    private func container() throws -> ModelContainer {
        try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self,
                           HuntDay.self, SyncMeta.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func record(_ id: Int, shiny: Bool = true, game: Game = .scarlet, encounters: Int = 0, odds: String = "1/4096",
                        date: Date = Date()) -> CaughtRecord {
        CaughtRecord(pokemonID: id, isShiny: shiny, game: game, method: .randomEncounter, encounters: encounters,
                     totalHuntEncounters: encounters, oddsLabel: odds, date: date, elapsedSeconds: 0, huntID: nil,
                     isPhase: false, needsEvolution: false, nickname: "", notes: "")
    }

    // MARK: Milestones

    func testMilestoneThresholds() {
        let odds = Odds(probability: 1.0 / 4096, isApproximate: false)
        XCTAssertEqual(HuntMilestone.reached(encounters: 2838, odds: odds), [])
        XCTAssertEqual(HuntMilestone.reached(encounters: 2839, odds: odds), [.chance(50)])
        XCTAssertEqual(HuntMilestone.reached(encounters: 4095, odds: odds), [.chance(50)])
        XCTAssertEqual(HuntMilestone.reached(encounters: 4096, odds: odds), [.chance(50), .odds(1)])
        XCTAssertEqual(HuntMilestone.reached(encounters: 8192, odds: odds), [.chance(50), .odds(1), .odds(2)])
        XCTAssertEqual(HuntMilestone.reached(encounters: 9431, odds: odds), [.chance(50), .odds(1), .odds(2), .chance(90)])
        XCTAssertEqual(HuntMilestone.reached(encounters: 12288, odds: odds), Set(HuntMilestone.all))
    }

    func testMilestonesStartOverAfterAPhase() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.addEncounters(5000)
        XCTAssertTrue(hunt.milestones.contains(.odds(1)))
        _ = hunt.recordShiny(pokemonID: 16, isTarget: false, nickname: "", notes: "")
        XCTAssertEqual(hunt.milestones, [])
    }

    // MARK: Done Today

    func testDayLogCountsEncountersUndoAndTime() throws {
        let c = try container(), context = c.mainContext
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        context.insert(hunt)
        hunt.carryOver(encounters: 500, seconds: 3600)   // from another counter: not done today
        hunt.addEncounters(3)
        hunt.addEncounters(-1)
        let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(7200)
        hunt.startTimer(at: now)
        hunt.pauseTimer(at: now.addingTimeInterval(90))
        let days = try context.fetch(FetchDescriptor<HuntDay>())
        XCTAssertEqual(days.count, 1)
        XCTAssertEqual(days.first?.encounters, 2)
        XCTAssertEqual(days.first?.seconds ?? 0, 90, accuracy: 0.01)
        XCTAssertEqual(hunt.encounters, 502)

        let s = DaySummary(day: Date(), days: days, hunts: [hunt], records: [record(25), record(1, shiny: false)])
        XCTAssertEqual(s.encounters, 2)
        XCTAssertEqual(s.shinies.count, 1)
        XCTAssertEqual(s.caught.count, 1)
    }

    func testTimerOverMidnightSplits() {
        let midnight = Calendar.current.startOfDay(for: Date())
        let parts = HuntDay.split(from: midnight.addingTimeInterval(-600), to: midnight.addingTimeInterval(300))
        XCTAssertEqual(parts.map(\.seconds), [600, 300])
        XCTAssertNotEqual(HuntDay.key(parts[0].day), HuntDay.key(parts[1].day))
    }

    func testRunningTimerCountsForToday() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(43200)
        hunt.startTimer(at: noon)
        let s = DaySummary(day: noon, days: [], hunts: [hunt], records: [], now: noon.addingTimeInterval(120))
        XCTAssertEqual(s.seconds, 120, accuracy: 0.01)
    }

    func testDayLogWithoutItsTableIsIgnored() throws {
        let c = try ModelContainer(for: Hunt.self, CaughtRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        c.mainContext.insert(hunt)
        hunt.addEncounters(1)
        XCTAssertEqual(hunt.encounters, 1)
    }

    func testBackupKeepsTheDayLog() throws {
        let a = try container(), hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        a.mainContext.insert(hunt)
        hunt.addEncounters(40)
        let days = try a.mainContext.fetch(FetchDescriptor<HuntDay>())
        let data = try Backup(hunts: [hunt], shinies: [], huntDays: days).data()
        let b = try container()
        XCTAssertEqual(try Backup.load(data).restore(into: b.mainContext), 1)
        _ = try Backup.load(data).restore(into: b.mainContext)
        let restored = try b.mainContext.fetch(FetchDescriptor<HuntDay>())
        XCTAssertEqual(restored.map(\.encounters), [40])
        // Older backups have no day log.
        XCTAssertNil(try Backup.load(Backup(hunts: [], shinies: []).data()).huntDays)
    }

    // MARK: Achievements

    private func achievements(_ records: [CaughtRecord], hunts: [Hunt] = []) -> [String: Achievement] {
        Dictionary(uniqueKeysWithValues: Achievements.all(records: records, hunts: hunts, profiles: [], wishes: [], cards: [])
            .map { ($0.id, $0) })
    }

    func testAchievementValues() {
        // The whole Charmander line, two games, one found at 3× odds.
        let a = achievements([record(4), record(5, game: .x, encounters: 12288), record(6), record(1, shiny: false)])
        XCTAssertEqual(a["shinies"]?.value, 3)
        XCTAssertEqual(a["shinies"]?.tier, 1)
        XCTAssertEqual(a["shinies"]?.next, 10)
        XCTAssertEqual(a["families"]?.value, 1)
        XCTAssertEqual(a["games"]?.value, 2)
        XCTAssertEqual(a["overodds"]?.value, 3)
        XCTAssertEqual(a["overodds"]?.tier, 2)
        XCTAssertEqual(a["day"]?.tier, 2)
        XCTAssertEqual(a["livingdex"]?.value, 1)
        XCTAssertEqual(achievements([])["shinies"]?.tier, 0)
        XCTAssertEqual(achievements([])["shinies"]?.status, "0 / 1 Shiny")
        XCTAssertEqual(a["shinies"]?.status, "3 / 10 Shinies")
        XCTAssertEqual(a["shinies"]?.reachedLabel(1), "1 Shiny")
    }

    func testCelebratesOnlyNewTiers() throws {
        let name = "Release061Tests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let one = Array(achievements([record(4)]).values)
        XCTAssertTrue(Achievements.newlyReached(one, defaults: defaults).isEmpty, "first run stays quiet")
        XCTAssertTrue(Achievements.newlyReached(one, defaults: defaults).isEmpty)
        let line = Array(achievements([record(4), record(5), record(6)]).values)
        XCTAssertEqual(Set(Achievements.newlyReached(line, defaults: defaults).map(\.id)), ["families", "day"])
        // Deleting and catching again doesn't celebrate twice.
        _ = Achievements.newlyReached(one, defaults: defaults)
        XCTAssertTrue(Achievements.newlyReached(line, defaults: defaults).isEmpty)
    }

    // MARK: Newer games' encounters

    private func file(_ game: Game) throws -> EncounterFile {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("shared/data/encounters/\(game.rawValue).json")
        return try JSONDecoder().decode(EncounterFile.self, from: Data(contentsOf: url))
    }

    func testEveryGameHasAReadableFile() throws {
        for g in EncounterStore.games {
            let f = try file(g)
            XCTAssertEqual(f.game, g.rawValue)
            for loc in f.locations { for area in loc.areas { for t in area.tables {
                XCTAssertNotNil(f.methods[t.method], "\(g) \(t.method)")
                for e in t.entries {
                    XCTAssertNotNil(Pokedex.shared.entry(e.p), "\(g) \(e.p)")
                    for c in e.c ?? [] { XCTAssertNotNil(f.conditions[c], "\(g) \(c)") }
                }
                XCTAssertFalse(f.rows(for: t, chosen: f.defaultChoice(for: t)).isEmpty && f.choices(for: t).isEmpty)
            } } }
        }
    }

    func testBrilliantDiamondRates() throws {
        let f = try file(.brilliantDiamond)
        let route = try XCTUnwrap(f.locations.first { $0.name == "Route 201" })
        let table = try XCTUnwrap(route.areas.first?.tables.first { $0.method == "walk" })
        let rows = f.rows(for: table, chosen: f.defaultChoice(for: table))
        XCTAssertEqual(rows.compactMap(\.rate).reduce(0, +), 100, accuracy: 0.01)
        XCTAssertTrue(rows.contains { $0.pokemonID == 396 })   // Starly
        XCTAssertEqual(f.supports(.grandUnderground, pokemonID: 74), true)     // Geodude
        XCTAssertEqual(f.supports(.grandUnderground, pokemonID: 447), false)   // Riolu: only the egg
    }

    func testNewGamesMethods() throws {
        let sv = try file(.scarlet)
        XCTAssertEqual(sv.supports(.teraRaid, pokemonID: 633), true)     // Deino
        XCTAssertEqual(try file(.violet).supports(.teraRaid, pokemonID: 633), false)
        XCTAssertEqual(sv.supports(.massOutbreak, pokemonID: 194), true)      // Wooper, Kitakami
        XCTAssertEqual(sv.supports(.massOutbreak, pokemonID: 1007), false)    // Koraidon
        XCTAssertEqual(try file(.legendsArceus).supports(.massiveMassOutbreak, pokemonID: 403), true)   // Shinx
        XCTAssertEqual(HuntMethod.from(encounterMethod: "hyperspace", game: .legendsZA), .hyperspace)
        XCTAssertEqual(HuntMethod.from(encounterMethod: "overworld", game: .violet), .randomEncounter)
    }

    func testNewerVersionExclusives() {
        let a = Availability.shared
        XCTAssertEqual(a.exclusiveTo(species: 633, missingFrom: .violet), [.scarlet])
        XCTAssertEqual(a.exclusiveTo(species: 1008, missingFrom: .scarlet), [.violet])
        XCTAssertEqual(a.exclusiveTo(species: 937, missingFrom: .scarlet), [.violet])
        XCTAssertEqual(a.exclusiveTo(species: 408, missingFrom: .shiningPearl), [.brilliantDiamond])
        XCTAssertEqual(a.exclusiveTo(species: 200, missingFrom: .brilliantDiamond), [.shiningPearl])
    }
}
