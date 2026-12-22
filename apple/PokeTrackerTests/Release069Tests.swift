import SwiftData
import SwiftUI
import XCTest
@testable import PokeTracker

@MainActor
final class ConflictScreenTests: XCTestCase {
    /// A context doesn't keep its container alive.
    private var containers: [ModelContainer] = []

    private func peer() throws -> (ModelContext, SyncStore) {
        let container = try ModelContainer(for: Schema(AppData.models),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        containers.append(container)
        return (container.mainContext, SyncStore(context: container.mainContext, device: UUID()))
    }

    private func send(_ a: SyncStore, _ b: SyncStore) throws {
        try b.receive(SyncBatch(a.refresh(), missingFrom: SyncInventory(b.refresh())).changes)
    }

    /// Two open conflicts (different notes; deleted here and counted there) must not keep the screen busy.
    func testTheConflictsScreenSettles() async throws {
        let (left, a) = try peer()
        let (right, b) = try peer()
        for id in [25, 6] {
            left.insert(Hunt(pokemonID: id, game: .scarlet, method: .randomEncounter, settings: HuntSettings()))
        }
        try send(a, b)
        let mine = try right.fetch(FetchDescriptor<Hunt>()), theirs = try left.fetch(FetchDescriptor<Hunt>())
        mine.first { $0.pokemonID == 25 }?.notes = "here"
        theirs.first { $0.pokemonID == 25 }?.notes = "there"
        right.delete(try XCTUnwrap(mine.first { $0.pokemonID == 6 }))
        theirs.first { $0.pokemonID == 6 }?.encounters = 5
        try send(a, b)

        let rows = try SyncConflictRow.load(b, right)
        XCTAssertEqual(rows.count, 2)
        let edited = try XCTUnwrap(rows.first { $0.canKeepBoth }), deleted = try XCTUnwrap(rows.first { !$0.canKeepBoth })
        XCTAssertEqual(edited.mine.fields.map(\.key), ["Game", "Notes"])
        XCTAssertEqual(edited.mine.fields.map(\.value), ["Scarlet", "here"])
        XCTAssertEqual(edited.other.fields.map(\.value), ["Scarlet", "there"])
        XCTAssertTrue(deleted.mine.deleted && !deleted.other.deleted)
        XCTAssertEqual(deleted.other.fields.map(\.key), ["Encounters", "Game"])

        let sync = SyncService(defaults: UserDefaults(suiteName: "conflict-screen")!)
        sync.store = b
        let screen = NavigationStack { SyncConflicts() }.environment(sync).modelContainer(right.container)
        #if os(macOS)
        let window = NSWindow(contentViewController: NSHostingController(rootView: screen))
        window.isReleasedWhenClosed = false
        window.orderFront(nil)
        defer { window.close() }
        #else
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert
        window.rootViewController = UIHostingController(rootView: screen)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        #endif
        // The main thread has to stay free: 40 short sleeps take about a second, not many.
        let start = Date()
        for _ in 0..<40 { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
        XCTAssertEqual(try right.fetch(FetchDescriptor<SyncMeta>()).filter { $0.pending != nil }.count, 2)

        for row in rows { try b.resolve(row.remote, choice: .other) }
        XCTAssertTrue(try SyncConflictRow.load(b, right).isEmpty)
        XCTAssertEqual(try right.fetch(FetchDescriptor<Hunt>()).count, 2)
    }
}

@MainActor
final class Release069Tests: XCTestCase {
    func testLocksOnlyWarnForTheEncountersTheyMean() {
        let locks = ShinyLocks.shared
        XCTAssertNotNil(locks.warning(810, in: .sword, method: .softReset))   // Grookey, the starter
        XCTAssertNil(locks.warning(810, in: .sword, method: .masuda))
        XCTAssertNil(locks.warning(909, in: .scarlet, method: .masuda))       // Fuecoco
        XCTAssertNotNil(locks.warning(494, in: .black, method: .masuda))      // Victini is never shiny
    }

    func testHuntsWarnWhenThePokemonIsNotInTheGame() {
        let a = Availability.shared
        XCTAssertNotNil(a.huntWarning(20, in: .scarlet, method: .randomEncounter))   // Raticate
        XCTAssertNotNil(a.huntWarning(906, in: .sun, method: .randomEncounter))      // Sprigatito
        XCTAssertNil(a.huntWarning(25, in: .scarlet, method: .randomEncounter))
        XCTAssertNil(a.huntWarning(20, in: .scarlet, method: .masuda))
    }

    func testARegionalDexUsesItsOwnForms() throws {
        let scarlet = try XCTUnwrap(RegionalDexes.shared.dex(for: .scarlet))
        XCTAssertEqual(scarlet.pokemonID(194), 10253)
        XCTAssertEqual(scarlet.pokemonID(128), 10250)
        XCTAssertEqual(scarlet.pokemonID(50), 50)
        XCTAssertEqual(try XCTUnwrap(RegionalDexes.shared.dex(for: .soulSilver)).pokemonID(194), 194)
        XCTAssertEqual(try XCTUnwrap(RegionalDexes.shared.dex(for: .sun)).pokemonID(19), 10091)
        for game in RegionalDexes.shared.games {
            let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: game))
            for s in dex.species { XCTAssertEqual(Pokedex.shared.entry(dex.pokemonID(s))?.dex, s) }
        }
    }

    func testCountFieldsStartEmpty() {
        var value = 0
        let field = CountField.optional(Binding(get: { value }, set: { value = $0 }))
        XCTAssertNil(field.wrappedValue)
        field.wrappedValue = 50
        XCTAssertEqual(value, 50)
        field.wrappedValue = nil
        XCTAssertEqual(value, 0)
    }

    func testTheBackupIsNamedAfterTheLocalDay() throws {
        let berlin = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let justAfterMidnight = Date(timeIntervalSince1970: 1_797_894_000)   // 2026-12-21 23:00 UTC
        XCTAssertEqual(SettingsView.fileDay(justAfterMidnight, timeZone: berlin), "2026-12-22")
    }

    func testStatsKeepTheShiniesOfADeletedHunt() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.encounters = 100
        let kept = CaughtRecord(pokemonID: 25, game: .scarlet, method: .randomEncounter, encounters: 100)
        kept.huntID = hunt.id
        let left = CaughtRecord(pokemonID: 6, game: .scarlet, method: .randomEncounter, encounters: 40)
        left.huntID = UUID()
        XCTAssertEqual(ShinyStats(records: [kept, left], hunts: [hunt]).totalEncounters, 140)
    }

    func testAResumedHuntCanBeCompletedAgain() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.startTimer()
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        hunt.complete(at: day)
        XCTAssertFalse(hunt.isActive || hunt.isTimerRunning || hunt.isOnHold)
        XCTAssertEqual(hunt.completedAt, day)
    }
}
