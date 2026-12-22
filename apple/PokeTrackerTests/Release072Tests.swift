import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class Release072Tests: XCTestCase {
    private var containers: [ModelContainer] = []

    private func store() throws -> (ModelContext, SyncStore) {
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        containers.append(c)
        return (c.mainContext, SyncStore(context: c.mainContext, device: UUID()))
    }
    private func hunt() -> Hunt {
        Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings(shinyCharm: true))
    }

    // MARK: Phases

    func testUndoStopsAtThePhase() {
        let area = hunt()
        area.slots = [AreaSlot(pokemonID: 25, isTarget: true), AreaSlot(pokemonID: 6)]
        for _ in 0..<3 { area.tap(6) }
        _ = area.recordShiny(pokemonID: 6, isTarget: false, complete: false, nickname: "", notes: "")
        area.tap(6, by: -1)
        XCTAssertEqual([area.encounters, area.phaseEncounters, area.slots[1].count], [3, 0, 3])
        area.tap(25)
        area.tap(6, by: -1)
        XCTAssertEqual([area.encounters, area.phaseEncounters], [3, 0])

        let single = hunt()
        single.addEncounters(10)
        _ = single.recordShiny(pokemonID: 6, isTarget: false, nickname: "", notes: "")
        single.addEncounters(2)
        single.addEncounters(-5)
        XCTAssertEqual([single.encounters, single.phaseEncounters], [10, 0])
        // Total corrected below the earlier phases: counting goes on from there.
        single.encounters = 4
        XCTAssertEqual(single.phaseEncounters, 0)
        single.addEncounters(1)
        XCTAssertEqual([single.encounters, single.phaseEncounters], [5, 1])
    }

    // MARK: Luck

    func testLuckFollowsTheOddsCountedAt() throws {
        let h = hunt()
        h.addEncounters(50)
        h.settings.shinyCharm = false
        h.addEncounters(3)
        let chance = h.history.chanceNow
        let r = h.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: "")
        XCTAssertEqual(try XCTUnwrap(Luck.value(r)), 1 - chance, accuracy: 1e-12)
        XCTAssertEqual(r.oddsText, "1/4096 – 1/1366")
        r.encounters = 60   // Corrected by hand: back to the odds label.
        XCTAssertEqual(try XCTUnwrap(Luck.value(r)), try XCTUnwrap(Luck.value(encounters: 60, odds: Odds(label: "1/4096")!)), accuracy: 1e-12)
        XCTAssertEqual(r.oddsText, "1/4096")

        let plain = hunt()
        plain.addEncounters(50)
        XCTAssertNil(plain.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: "").oddsSoFar)
    }

    func testCatchOddsTravelAndSurviveOlderApps() throws {
        let (context, mine) = try store()
        let h = hunt()
        h.addEncounters(50)
        h.settings.sparklingPower = 3
        h.addEncounters(3)
        let r = h.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: "")
        context.insert(r)
        try context.save()

        let (other, theirs) = try store()
        try theirs.receive(SyncBatch(mine.refresh(), missingFrom: SyncInventory(theirs.refresh())).changes)
        let copy = try XCTUnwrap(try other.fetch(FetchDescriptor<CaughtRecord>()).first)
        XCTAssertEqual(copy.oddsSoFar, r.oddsSoFar)
        XCTAssertNotNil(copy.oddsSoFar)

        let backup = try Backup.load(Backup(hunts: [], shinies: [r]).data())
        XCTAssertEqual(backup.shinies[0].oddsSoFar, r.oddsSoFar)
        var old = backup.shinies[0]
        old.oddsSoFar = nil
        old.nickname = "Edited"
        old.apply(to: copy)
        XCTAssertEqual(copy.nickname, "Edited")
        XCTAssertEqual(copy.oddsSoFar, r.oddsSoFar)
    }

    // MARK: Catch form

    func testTheSuggestedGameHasThePokemon() {
        let a = Availability.shared
        XCTAssertEqual(a.catchGame(for: 25, last: .scarlet, saveFiles: []), .scarlet)
        XCTAssertNotEqual(a.catchGame(for: 19, last: .scarlet, saveFiles: []), .scarlet) // Rattata
        XCTAssertEqual(a.catchGame(for: 19, last: .scarlet, saveFiles: [.x, .soulSilver]), .soulSilver)
        let klawf = Pokedex.shared.entries.first { $0.name == "Klawf" }!.id
        XCTAssertTrue([.scarlet, .violet].contains(a.catchGame(for: klawf, last: .soulSilver, saveFiles: [.soulSilver])))
        let wooper = Pokedex.shared.entries.first { $0.dex == 194 && $0.form != nil }!.id
        XCTAssertTrue([.scarlet, .violet].contains(a.catchGame(for: wooper, last: .soulSilver, saveFiles: [.soulSilver])))
        XCTAssertEqual(a.catchGame(for: nil, last: .black, saveFiles: []), .black)

        let one = GameProfile(game: .soulSilver, name: "")
        XCTAssertEqual(GameProfile.only(for: .soulSilver, in: [one]), one.id)
        XCTAssertNil(GameProfile.only(for: .soulSilver, in: [one, GameProfile(game: .soulSilver, name: "2")]))
    }

    // MARK: Best Odds

    func testBestOddsSayWhatTheyNeed() {
        XCTAssertEqual(OddsCalculator.bestOddsNeed(game: .diamond, method: .pokeRadar), "Chain 40")
        XCTAssertEqual(OddsCalculator.bestOddsNeed(game: .scarlet, method: .masuda), "Shiny Charm")
        XCTAssertEqual(OddsCalculator.bestOddsNeed(game: .scarlet, method: .randomEncounter), "Shiny Charm · Sparkling Power 3")
        XCTAssertEqual(OddsCalculator.bestOddsNeed(game: .soulSilver, method: .randomEncounter), "")
    }

    // MARK: What's New and layout

    func testWhatsNewCoversSkippedVersions() {
        let log = "# Changelog\n\n## [Unreleased]\n- x\n\n## [0.7.2] – d\n### Added\n- c\n\n## [0.7.1] – d\n- b\n\n## [0.6.9] – d\n- a\n"
        XCTAssertEqual(Changelog.news(since: "0.7.1", current: "0.7.2", in: log).map(\.text), ["Added", "c"])
        XCTAssertEqual(Changelog.news(since: "0.6.9", current: "0.7.2", in: log).map(\.text), ["0.7.2", "Added", "c", "0.7.1", "b"])
        XCTAssertEqual(Changelog.news(since: "", current: "0.7.2", in: log).map(\.text), ["Added", "c"])
    }

    func testTheNewLayoutIsOnUnlessSwitchedOff() {
        let before = AppData.defaults.object(forKey: TestLayout.key)
        defer { AppData.defaults.set(before, forKey: TestLayout.key) }
        AppData.defaults.removeObject(forKey: TestLayout.key)
        XCTAssertTrue(TestLayout.isOn)
        AppData.defaults.set(false, forKey: TestLayout.key)
        XCTAssertFalse(TestLayout.isOn)
    }
}
