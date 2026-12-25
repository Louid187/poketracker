import CryptoKit
import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class LiveSyncTests: XCTestCase {
    struct Fixture: Decodable {
        struct Migration: Decodable {
            let oldVersion: Int
            let running: Bool
            let newVersion: Int
        }
        let start, stop, resume, check: Int64
        let elapsed: Double
        let preferences: [String: String]
        let counters: [[Int?]]
        let migration: [Migration]
    }

    private func fixture() throws -> Fixture {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "sync-v2", withExtension: "json"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    @MainActor
    struct Device {
        let id = UUID()
        let context: ModelContext
        let store: SyncStore
        let defaults: UserDefaults

        init() throws {
            defaults = try XCTUnwrap(UserDefaults(suiteName: id.uuidString))
            let container = try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self, SyncMeta.self,
                                               configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            context = ModelContext(container)
            store = SyncStore(context: context, device: id, defaults: defaults)
        }

        func create() -> Hunt {
            let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
            context.insert(hunt)
            return hunt
        }

        func hunt() throws -> Hunt { try XCTUnwrap(context.fetch(FetchDescriptor<Hunt>()).first) }

        func send(_ destination: Device) throws {
            let batch = try SyncBatch(store.refresh(), missingFrom: SyncInventory(destination.store.refresh()))
            let bytes = try Backup.encoder.encode(batch)
            try destination.store.receive(Backup.decoder.decode(SyncBatch.self, from: bytes).changes)
        }
    }

    func testTimerTimelineRelaunchAndDelayedReplay() throws {
        let fixture = try fixture()
        func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
        let a = try Device(), b = try Device(), c = try Device()
        let h = a.create()
        h.startTimer(at: date(fixture.start))
        let stale = try Array(a.store.refresh().values)
        try a.send(b)
        let restarted = ModelContext(b.context.container)
        let running = try XCTUnwrap(restarted.fetch(FetchDescriptor<Hunt>()).first)
        XCTAssertEqual(running.timerStartedAt, date(fixture.start))
        let reopened = SyncStore(context: restarted, device: b.id, defaults: b.defaults)
        XCTAssertEqual(try reopened.refresh().values.first?.version, stale.first?.version)
        try b.hunt().pauseTimer(at: date(fixture.stop))
        try b.send(c)
        try c.store.receive(stale)
        XCTAssertFalse(try c.hunt().isTimerRunning)
        try c.hunt().startTimer(at: date(fixture.resume))
        try c.send(b)
        try b.send(a)
        for device in [a, b, c] {
            try device.store.receive(stale)
            XCTAssertEqual(try device.hunt().elapsed(at: date(fixture.check)), fixture.elapsed)
            XCTAssertEqual(try device.store.refresh().mapValues(\.version), try a.store.refresh().mapValues(\.version))
        }
        XCTAssertFalse(String(decoding: try Backup(hunts: [h], shinies: []).data(), as: UTF8.self)
            .contains("timerStartedAtMS"))
    }

    func testIndependentStopAndNotes() throws {
        let a = try Device(), b = try Device()
        let h = a.create()
        let start = Date(timeIntervalSince1970: 123.456)
        h.startTimer(at: start)
        try a.send(b)
        h.notes = "Keep this"
        try b.hunt().pauseTimer(at: start.addingTimeInterval(100))
        try b.send(a)
        try a.send(b)
        XCTAssertFalse(h.isTimerRunning)
        XCTAssertEqual(h.elapsedSeconds, 100, accuracy: 0.001)
        XCTAssertEqual(try b.hunt().notes, "Keep this")
        h.startTimer(at: start)
        h.correctTime(30, at: start.addingTimeInterval(20))
        XCTAssertEqual(h.elapsed(at: start.addingTimeInterval(10)), 30)
        XCTAssertEqual(h.elapsed(at: start.addingTimeInterval(25)), 35)
        h.setOnHold(true)
        try a.send(b)
        XCTAssertFalse(try b.hunt().isTimerRunning)
    }

    func testCounterFixturesAndIntentionalDecrease() throws {
        for row in try fixture().counters {
            let a = try Device(), b = try Device()
            let h = a.create()
            h.encounters = try XCTUnwrap(row[0])
            try a.send(b)
            h.encounters = try XCTUnwrap(row[1])
            try b.hunt().encounters = XCTUnwrap(row[2])
            try b.send(a)
            if let expected = row[3] {
                XCTAssertEqual(h.encounters, expected)
                try a.send(b)
                h.encounters = 1
                try a.send(b)
                XCTAssertEqual(try b.hunt().encounters, 1)
            } else {
                XCTAssertEqual(h.encounters, 0)
                XCTAssertEqual(try a.context.fetch(FetchDescriptor<SyncMeta>()).first?.conflicts.count, 1)
            }
        }
    }

    func testPreferencesFiltersAndLocalIsolation() throws {
        for (key, id) in try fixture().preferences {
            XCTAssertEqual(SyncPreference(key, "1").id.uuidString, id)
        }
        let a = try Device(), b = try Device(), c = try Device()
        let h = b.create()
        let filter = SavedFilter(name: "Mine", filter: CollectionFilter())
        a.defaults.set(FilterStore.encode([filter]), forKey: FilterStore.savedKey)
        a.defaults.set("scarlet", forKey: "charmGames")
        a.defaults.set("violet", forKey: RandomShinyGames.storageKey)
        a.defaults.set("ruby", forKey: "lastGame")
        b.defaults.set("gold", forKey: "charmGames")
        let local = ["collectionLayout", "collectionMode", "filter.shiny", "sync.find", "checkForUpdates"]
        for key in local { a.defaults.set("A", forKey: key); b.defaults.set("B", forKey: key) }
        try a.send(b)
        try b.send(c)
        XCTAssertEqual(c.defaults.string(forKey: "charmGames"), "gold,scarlet")
        XCTAssertEqual(c.defaults.string(forKey: RandomShinyGames.storageKey), "violet")
        XCTAssertEqual(c.defaults.string(forKey: "lastGame"), "ruby")
        XCTAssertFalse(h.settings.shinyCharm)
        XCTAssertEqual(try SyncPreferences(c.defaults).filters, [filter])
        for key in local { XCTAssertEqual(b.defaults.string(forKey: key), "B") }
        a.defaults.set("", forKey: "charmGames")
        a.defaults.set("[]", forKey: FilterStore.savedKey)
        try a.send(b)
        try b.send(c)
        XCTAssertEqual(c.defaults.string(forKey: "charmGames"), "gold")
        XCTAssertTrue(try SyncPreferences(c.defaults).filters.isEmpty)
        XCTAssertEqual(try b.store.refresh().mapValues(\.version), try c.store.refresh().mapValues(\.version))
    }

    func testProtocolOneMetadataUpgrade() throws {
        for row in try fixture().migration {
            let device = try Device()
            let h = device.create()
            let dto = try XCTUnwrap(Backup(hunts: [h], shinies: []).hunts.first)
            let data = try Backup.encoder.encode(dto)
            let meta = SyncMeta(SyncItem(kind: .hunt, id: h.id, payload: data))
            meta.vectorData = try Backup.encoder.encode([device.id.uuidString: row.oldVersion])
            meta.digest = Data(SHA256.hash(data: data))
            device.context.insert(meta)
            if row.running { h.startTimer() }
            for _ in 0..<2 {
                let item = try XCTUnwrap(device.store.refresh().values.first)
                XCTAssertEqual(item.version[device.id.uuidString], row.newVersion)
                XCTAssertFalse(item.fields.isEmpty)
            }
        }
    }

    func testWishesCardsAndTagsSync() throws {
        let a = try Device(), b = try Device()
        let wish = Wish(pokemonID: 133, game: .sword, priority: .high)
        let card = BingoCard(name: "Kanto", size: 3, cells: [1, 4, 7, 25, 0, 133, 147, 150, 151])
        let record = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        record.tags = ["Event"]
        a.context.insert(wish)
        a.context.insert(card)
        a.context.insert(record)
        try a.context.save()
        try a.send(b)
        XCTAssertEqual(try b.context.fetch(FetchDescriptor<Wish>()).first?.priority, .high)
        XCTAssertEqual(try b.context.fetch(FetchDescriptor<BingoCard>()).first?.cells, card.cells)
        let r = try XCTUnwrap(b.context.fetch(FetchDescriptor<CaughtRecord>()).first)
        XCTAssertEqual(r.tags, ["Event"])
        r.tags = ["Event", "Favorite"]
        let bc = try XCTUnwrap(b.context.fetch(FetchDescriptor<BingoCard>()).first)
        bc.cells = [0, 4, 7, 25, 0, 133, 147, 150, 151]
        try b.context.save()
        try b.send(a)
        XCTAssertEqual(record.tags, ["Event", "Favorite"])
        XCTAssertEqual(card.cells.first, 0)
        a.context.delete(wish)
        try a.context.save()
        try a.send(b)
        XCTAssertTrue(try b.context.fetch(FetchDescriptor<Wish>()).isEmpty)
    }

    func testVersionGateBeforeSync() throws {
        XCTAssertThrowsError(try SyncPeer.checkVersion(SyncMessage(type: "hello", protocol: 1, dataVersion: 2), name: "B"))
        XCTAssertThrowsError(try SyncPeer.checkVersion(SyncMessage(type: "hello", protocol: 2, dataVersion: 2), name: "B"))
        XCTAssertThrowsError(try SyncPeer.checkVersion(SyncMessage(type: "hello", protocol: 3, dataVersion: 3), name: "B"))
        XCTAssertThrowsError(try SyncPeer.checkVersion(SyncMessage(type: "hello", protocol: 4, dataVersion: 3), name: "B"))
        try SyncPeer.checkVersion(SyncMessage(type: "hello", protocol: 4, dataVersion: 4), name: "B")
    }

    func testTimerConflictAndInvalidFieldClock() throws {
        let a = try Device(), b = try Device()
        let h = a.create()
        let start = Date(timeIntervalSince1970: 1000)
        h.startTimer(at: start)
        try a.send(b)
        h.pauseTimer(at: start.addingTimeInterval(80))
        try b.hunt().correctTime(20, at: start.addingTimeInterval(30))
        try b.send(a)
        let meta = try XCTUnwrap(a.context.fetch(FetchDescriptor<SyncMeta>()).first)
        let conflict = try XCTUnwrap(meta.conflicts.first)
        XCTAssertFalse(h.isTimerRunning)
        try a.store.resolve(conflict, choice: .local)
        try a.send(b)
        XCTAssertFalse(try b.hunt().isTimerRunning)
        XCTAssertEqual(try b.hunt().elapsedSeconds, 80)
        var malformed = conflict
        malformed.fields["elapsedSeconds"] = [UUID().uuidString: 1]
        XCTAssertThrowsError(try a.store.receive([malformed]))
    }

    func testShinyAndHuntTravelTogether() throws {
        let a = try Device(), b = try Device()
        let hunt = a.create()
        hunt.elapsedSeconds = 120
        a.context.insert(hunt.recordShiny(pokemonID: 1, isTarget: false, nickname: "", notes: ""))
        try a.send(b)
        let other = try b.hunt()
        XCTAssertEqual(other.lastShinyElapsed, 120)
        other.correctTime(300)
        b.context.insert(other.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: ""))
        try b.send(a)
        XCTAssertFalse(hunt.isActive)
        let records = try a.context.fetch(FetchDescriptor<CaughtRecord>())
        XCTAssertEqual(records.map(\.elapsedSeconds).sorted(), [120, 180])
        XCTAssertTrue(records.allSatisfy { $0.huntID == hunt.id })
    }

    func testConcurrentReplyDoesNotEcho() throws {
        let a = try Device(), b = try Device()
        let hunt = a.create()
        try a.send(b)
        hunt.notes = "A"
        try b.hunt().notes = "B"
        var inventory = SyncInventory()
        let sent = try XCTUnwrap(a.store.refresh().values.first)
        inventory.note(sent)
        inventory.note(try XCTUnwrap(b.store.refresh().values.first))
        XCTAssertFalse(inventory.needs(sent))
        hunt.notes = "C"
        XCTAssertTrue(try inventory.needs(XCTUnwrap(a.store.refresh().values.first)))
    }
}
