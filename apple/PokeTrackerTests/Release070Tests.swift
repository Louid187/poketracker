import SwiftData
import SwiftUI
import XCTest
@testable import PokeTracker

@MainActor
final class Release070Tests: XCTestCase {
    private var containers: [ModelContainer] = []

    private func store() throws -> (ModelContext, SyncStore) {
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        containers.append(c)
        return (c.mainContext, SyncStore(context: c.mainContext, device: UUID()))
    }
    private func send(_ a: SyncStore, _ b: SyncStore) throws {
        try b.receive(SyncBatch(a.refresh(), missingFrom: SyncInventory(b.refresh())).changes)
    }
    private func hunt(_ method: HuntMethod = .randomEncounter) -> Hunt {
        Hunt(pokemonID: 25, game: .scarlet, method: method, settings: HuntSettings(shinyCharm: true))
    }


    // MARK: Odds

    func testEarlierEncountersKeepTheirOdds() {
        let h = hunt()
        h.addEncounters(420)
        let before = h.history.chanceNow
        h.settings.sparklingPower = 3
        XCTAssertEqual(h.history.chanceNow, before, accuracy: 1e-12)
        h.addEncounters(100)
        XCTAssertEqual(h.stretches.map(\.label), ["1/1366", "1/683"])
        XCTAssertEqual(h.stretches.map(\.encounters), [420, 100])
        let p1 = h.stretches[0].odds, p2 = h.odds.probability
        XCTAssertEqual(h.history.chanceNow, 1 - pow(1 - p1, 420) * pow(1 - p2, 100), accuracy: 1e-12)
        h.settings.sparklingPower = 0
        h.addEncounters(1)
        XCTAssertEqual(h.stretches.map(\.encounters), [421, 100])
        h.addEncounters(-1)
        XCTAssertEqual(h.stretches.map(\.encounters), [420, 100])
        h.useCurrentOddsForAll()
        XCTAssertEqual(h.stretches.map(\.encounters), [520])
    }

    func testOneStretchIsTheOldFormula() {
        let h = hunt()
        h.carryOver(encounters: 1000, seconds: 0)
        XCTAssertEqual(h.history.chanceNow, h.odds.chance(after: 1000), accuracy: 1e-12)
        XCTAssertEqual(h.history.equivalent, 1000)
        XCTAssertEqual(h.history.encounters(forChance: 0.5), h.odds.encounters(forChance: 0.5))
        // Carried-over encounters keep the odds they came with.
        h.settings.sparklingPower = 3
        XCTAssertEqual(h.stretches.map(\.label), ["1/1366"])
        XCTAssertLessThan(h.history.equivalent, 1000)
    }

    func testStretchesFollowEditsPhasesAndResets() {
        let h = hunt()
        h.addEncounters(100)
        h.settings.sparklingPower = 3
        h.addEncounters(50)
        h.encounters = 120
        XCTAssertEqual(h.stretches.map(\.encounters), [100, 20])
        h.encounters = 200
        XCTAssertEqual(h.stretches.map(\.encounters), [100, 100])
        _ = h.recordShiny(pokemonID: 6, isTarget: false, nickname: "", notes: "")
        XCTAssertEqual(h.stretches, [])
        h.addEncounters(5)
        XCTAssertEqual(h.stretches.map(\.encounters), [5])
        h.encounters = 0; h.phaseStartEncounters = 0
        XCTAssertEqual(h.stretches, [])
    }

    func testBackupAndOldBackups() throws {
        let (a, _) = try store()
        let h = hunt()
        a.insert(h)
        h.addEncounters(10); h.settings.sparklingPower = 3; h.addEncounters(4)
        let data = try Backup(hunts: [h], shinies: []).data()
        let (b, _) = try store()
        try Backup.load(data).restore(into: b)
        XCTAssertEqual(try XCTUnwrap(b.fetch(FetchDescriptor<Hunt>()).first).stretches.map(\.encounters), [10, 4])

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var hunts = try XCTUnwrap(json["hunts"] as? [[String: Any]])
        XCTAssertNotNil(hunts[0].removeValue(forKey: "oddsSoFar"))
        json["hunts"] = hunts
        let (c, _) = try store()
        try Backup.load(JSONSerialization.data(withJSONObject: json)).restore(into: c)
        XCTAssertEqual(try XCTUnwrap(c.fetch(FetchDescriptor<Hunt>()).first).stretches.map(\.encounters), [14])
    }

    // MARK: Sync

    func testStretchesSyncAndSurviveAnOlderApp() throws {
        let (left, a) = try store(), (right, b) = try store()
        let mine = hunt()
        left.insert(mine)
        mine.addEncounters(10); mine.settings.sparklingPower = 3; mine.addEncounters(4)
        try send(a, b)
        let theirs = try XCTUnwrap(right.fetch(FetchDescriptor<Hunt>()).first)
        XCTAssertEqual(theirs.stretches.map(\.encounters), [10, 4])

        // An older app counts on and sends the hunt without the field.
        theirs.addEncounters(6)
        var changes = try SyncBatch(b.refresh(), missingFrom: SyncInventory(a.refresh())).changes
        let i = try XCTUnwrap(changes.firstIndex { $0.kind == .hunt })
        var dto = try Backup.decoder.decode(Backup.HuntDTO.self, from: XCTUnwrap(changes[i].payload))
        dto.oddsSoFar = nil
        changes[i].payload = try Backup.encoder.encode(dto)
        try a.receive(changes)
        XCTAssertEqual(mine.encounters, 20)
        XCTAssertEqual(mine.stretches.map(\.encounters), [10, 10])
    }

    func testCountingOnBothSidesIsNoConflict() throws {
        let (left, a) = try store(), (right, b) = try store()
        let mine = hunt()
        left.insert(mine)
        mine.addEncounters(10)
        try send(a, b)
        let theirs = try XCTUnwrap(right.fetch(FetchDescriptor<Hunt>()).first)
        mine.addEncounters(5)
        theirs.addEncounters(9)
        try send(a, b)
        try send(b, a)
        XCTAssertEqual(try right.fetch(FetchDescriptor<SyncMeta>()).filter { $0.pending != nil }.count, 0)
        XCTAssertEqual([mine.encounters, theirs.encounters], [19, 19])
        XCTAssertEqual(mine.stretches.map(\.encounters), [19])
    }

    // MARK: Sandwich

    func testTheTimerSwitchesThePowerOnAndBack() throws {
        let (context, _) = try store()
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "sandwich-070"))
        defaults.removePersistentDomain(forName: "sandwich-070")
        let h = hunt()
        h.settings.sparklingPower = 1
        context.insert(h)
        try context.save()
        let start = Date()
        SandwichTimer.start(type: "water", minutes: 30, hunt: h, context: context, now: start, defaults: defaults)
        XCTAssertEqual(h.settings.sparklingPower, 1, "a sandwich of another type doesn't help")
        SandwichTimer.start(type: "electric", minutes: 30, hunt: h, context: context, now: start, defaults: defaults)
        XCTAssertEqual(h.settings.sparklingPower, 3)
        SandwichTimer.start(type: "electric", minutes: 30, hunt: h, context: context, now: start, defaults: defaults)
        SandwichTimer.expire(context, now: start.addingTimeInterval(1799), defaults: defaults)
        XCTAssertEqual(h.settings.sparklingPower, 3)
        SandwichTimer.expire(context, now: start.addingTimeInterval(1801), defaults: defaults)
        XCTAssertEqual(h.settings.sparklingPower, 1)
        // Chosen by hand afterwards: the old timer leaves it alone.
        h.settings.sparklingPower = 3
        SandwichTimer.expire(context, now: start.addingTimeInterval(1900), defaults: defaults)
        XCTAssertEqual(h.settings.sparklingPower, 3)
    }

    // MARK: Catch form

    func testTheDraftKeepsEveryField() {
        var d = CatchDraft(pokemonID: 172, shiny: true, game: .scarlet, profileID: UUID())
        d.change(chance: false)
        XCTAssertNotNil(d.method)
        d.encounters = 12; d.seconds = 60; d.isPhase = true; d.phaseOf = 6; d.needsEvolution = true; d.evolvedTo = 25
        d.charm = true; d.ball = "poke-ball"; d.gender = "female"; d.tags = ["A"]; d.nickname = "N"; d.notes = "M"
        d.currentlyIn = Location.homeRaw; d.details.level = 50; d.collector.place = "Lab"; d.event = EventList.other
        let r = d.record()!
        XCTAssertEqual(CatchDraft(r), d)
        XCTAssertEqual(r.totalHuntEncounters, 12)
        XCTAssertEqual(r.oddsLabel, "1/1366")
        var e = CatchDraft(r)
        e.encounters = 20; e.notes = ""
        e.apply(to: r)
        XCTAssertEqual(CatchDraft(r), e)
        XCTAssertEqual(r.totalHuntEncounters, 20)
        XCTAssertEqual(d.filled, Set(CatchDraft.Field.allCases).subtracting([.noDate]))
        d.change(game: .soulSilver, linked: false)
        XCTAssertNil(d.profileID)
        XCTAssertFalse(d.applies(.charm))
    }

    func testAddedUndo() throws {
        let (context, _) = try store()
        let p = GameProfile(game: .soulSilver, name: "")
        p.registered = [25, 133]
        context.insert(p)
        let r = try XCTUnwrap(CatchDraft(pokemonID: 25, shiny: false, game: .soulSilver, profileID: p.id).record())
        CatchActions.add([r], in: context)
        XCTAssertEqual(p.registered, [133])
        XCTAssertEqual(TrashUndo.shared.title, "Pikachu added")
        TrashUndo.shared.perform(in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
        XCTAssertEqual(p.registered, [25, 133])
        XCTAssertFalse(TrashUndo.shared.isShowing)
        XCTAssertEqual(CaughtRecord.chanceName, "No Hunt")
    }

    func testUndoOfAFoundShinyPutsTheHuntBack() {
        let h = hunt()
        h.addEncounters(100)
        h.settings.sparklingPower = 3
        h.addEncounters(20)
        let phase = h.shinyUndo(for: 6)
        _ = h.recordShiny(pokemonID: 6, isTarget: false, nickname: "", notes: "")
        h.addEncounters(3)
        phase()
        XCTAssertEqual(h.phaseEncounters, 123)
        XCTAssertEqual(h.stretches.map(\.encounters), [100, 23])
        h.startTimer()
        let done = h.shinyUndo(for: 25)
        _ = h.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: "")
        XCTAssertFalse(h.isActive)
        done()
        XCTAssertTrue(h.isActive && h.isTimerRunning)
        XCTAssertEqual(h.stretches.map(\.encounters), [100, 23])

        let area = hunt()
        area.slots = [AreaSlot(pokemonID: 25, isTarget: true), AreaSlot(pokemonID: 6)]
        let undo = area.shinyUndo(for: 25)
        _ = area.recordShiny(pokemonID: 25, isTarget: true, complete: true, nickname: "", notes: "")
        undo()
        XCTAssertTrue(area.isActive && area.slots.allSatisfy { !$0.found })
    }
}

/// New Hunt and Found a Shiny in the 0.9 look.
@MainActor final class HuntFormTests: XCTestCase {
    /// The share card's catch has the same numbers as the saved one, and making it changes nothing.
    func testPreviewLeavesTheHuntAlone() {
        let h = Hunt(pokemonID: 327, game: .brilliantDiamond, method: .randomEncounter, settings: HuntSettings())
        h.encounters = 840
        h.elapsedSeconds = 600
        let preview = h.shinyRecord(pokemonID: 16, isTarget: false, nickname: "", notes: "", now: h.elapsed())
        XCTAssertTrue(h.isActive)
        XCTAssertEqual(h.phaseEncounters, 840)
        XCTAssertEqual(h.lastShinyElapsed, 0)
        let saved = h.recordShiny(pokemonID: 16, isTarget: false, nickname: "", notes: "")
        XCTAssertEqual([preview.encounters, saved.encounters], [840, 840])
        XCTAssertEqual(preview.oddsLabel, saved.oddsLabel)
        XCTAssertEqual(preview.isPhase, saved.isPhase)
        XCTAssertEqual(h.phaseEncounters, 0)
    }

    func testMethodsBestFirst() {
        for g in Game.allCases {
            let rows = MethodList.rows(game: g, settings: HuntSettings())
            XCTAssertEqual(Set(rows.map(\.method)), Set(g.methods))
            XCTAssertEqual(rows.map(\.top), rows.map(\.top).sorted(by: >))
        }
        let radar = MethodList.rows(game: .brilliantDiamond, settings: HuntSettings()).first
        XCTAssertEqual(radar?.method, .pokeRadar)
        XCTAssertEqual(radar?.best?.label, "1/99")
    }

    func testQuickGamesAndBalls() {
        XCTAssertEqual(GameTiles.quick(.soulSilver, last: [.scarlet, .soulSilver, .scarlet]), [.soulSilver, .scarlet, .heartGold])
        let r = CaughtRecord(pokemonID: 25, game: .soulSilver, method: nil)
        r.ballRaw = "dusk"
        XCTAssertEqual(FoundShinyView.quickBalls(.soulSilver, wished: "moon", records: [r]).map(\.id), ["moon", "dusk", "poke", "great", "ultra"])
    }
}
