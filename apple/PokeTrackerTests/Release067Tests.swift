import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class Release067Tests: XCTestCase {
    private func entry(_ id: Int) throws -> PokemonEntry { try XCTUnwrap(Pokedex.shared.entry(id)) }

    // MARK: Eggs

    /// Dratini has 40 cycles: about 10,240 steps, 5,120 in Sword/Shield and Scarlet/Violet (Serebii).
    func testStepsPerGame() throws {
        let dratini = try entry(147), eggs = EggData.shared
        XCTAssertEqual(eggs.steps(dratini, in: .gold, ability: false), 10240)
        XCTAssertEqual(eggs.steps(dratini, in: .soulSilver, ability: false), 40 * 255)
        XCTAssertEqual(eggs.steps(dratini, in: .x, ability: false), 40 * 257)
        XCTAssertEqual(eggs.steps(dratini, in: .sword, ability: false), 5120)
        XCTAssertEqual(eggs.steps(dratini, in: .brilliantDiamond, ability: false), 40 * 255)
        XCTAssertEqual(eggs.steps(dratini, in: .violet, ability: true), 2560)
        XCTAssertNil(eggs.steps(dratini, in: .legendsArceus, ability: false))
    }

    func testHatchAbilityStartsWithEmeraldAndRoundsUp() throws {
        let magikarp = try entry(129), eggs = EggData.shared // 5 cycles
        XCTAssertFalse(eggs.hasAbility(.ruby))
        XCTAssertFalse(eggs.hasAbility(.leafGreen))
        XCTAssertEqual(eggs.steps(magikarp, in: .ruby, ability: true), 5 * 256)
        XCTAssertEqual(eggs.steps(magikarp, in: .emerald, ability: true), 3 * 256)
    }

    func testEveryBreedingGameHasEggData() throws {
        let magikarp = try entry(129)
        for game in Game.allCases {
            XCTAssertEqual(game.methods.contains(.breeding),
                           EggData.shared.steps(magikarp, in: game, ability: false) != nil, game.rawValue)
        }
    }

    func testBreedablePokemonHaveCyclesAndHatchAsTheFirstStage() throws {
        for e in Pokedex.shared.entries { XCTAssertEqual(e.cycles == nil, e.eggs == false, e.englishName) }
        XCTAssertEqual(EggData.hatched(try entry(149)), 147)
        XCTAssertTrue(EggData.shared.games(for: try entry(150)).isEmpty)
        XCTAssertFalse(EggData.shared.games(for: try entry(448)).contains(.gold))
    }

    func testBoxes() {
        XCTAssertEqual(EggData.boxes(0), "0 eggs")
        XCTAssertEqual(EggData.boxes(1), "1 egg")
        XCTAssertEqual(EggData.boxes(30), "1 box")
        XCTAssertEqual(EggData.boxes(102), "3 boxes + 12")
    }

    // MARK: Test mode

    func testSyncChannelsAreSeparate() {
        let real = SyncService(), test = SyncService(defaults: AppData.testDefaults, test: true)
        XCTAssertEqual(real.service, "_poketracker._tcp")
        XCTAssertNotEqual(real.service, test.service)
        XCTAssertNotEqual(real.port, test.port)
        let listed = Bundle.main.object(forInfoDictionaryKey: "NSBonjourServices") as? [String] ?? []
        XCTAssertTrue(listed.contains(real.service) && listed.contains(test.service))
    }

    func testRealDataStaysWhereItWasAndTestDataIsElsewhere() throws {
        let real = AppData.container(test: false), test = AppData.container(test: true)
        let realURL = try XCTUnwrap(real.configurations.first?.url), testURL = try XCTUnwrap(test.configurations.first?.url)
        #if os(macOS)
        XCTAssertEqual(realURL.lastPathComponent, "PokeTracker.store")
        #else
        XCTAssertEqual(realURL.lastPathComponent, "default.store")
        #endif
        XCTAssertNotEqual(realURL.deletingLastPathComponent(), testURL.deletingLastPathComponent())

        let before = try real.mainContext.fetchCount(FetchDescriptor<Hunt>())
        let hunt = Hunt(pokemonID: 25, game: .violet, method: .masuda, settings: HuntSettings())
        test.mainContext.insert(hunt)
        try test.mainContext.save()
        XCTAssertEqual(try real.mainContext.fetchCount(FetchDescriptor<Hunt>()), before)
        test.mainContext.delete(hunt)
        try test.mainContext.save()
    }

    func testEraseRemovesEverythingWithoutDeleteMarkers() throws {
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = c.mainContext
        context.insert(Hunt(pokemonID: 25, game: .violet, method: .masuda, settings: HuntSettings()))
        context.insert(CaughtRecord(pokemonID: 25, game: .violet, method: nil))
        context.insert(GameProfile(game: .violet, name: ""))
        context.insert(Wish(pokemonID: 1))
        try context.save()
        _ = try SyncStore(context: context, device: UUID()).refresh()
        XCTAssertGreaterThan(try context.fetchCount(FetchDescriptor<SyncMeta>()), 0)
        try AppData.erase(context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Hunt>()) + context.fetchCount(FetchDescriptor<CaughtRecord>())
            + context.fetchCount(FetchDescriptor<GameProfile>()) + context.fetchCount(FetchDescriptor<Wish>())
            + context.fetchCount(FetchDescriptor<SyncMeta>()), 0)
    }

    func testCopiedSettingsLeaveCollectionStateOut() throws {
        let from = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let to = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        from.set("violet", forKey: AppTheme.storageKey)
        from.set("x", forKey: "sync.group")
        from.set("y", forKey: "savedFilters")
        AppData.copySettings(from: from, to: to)
        XCTAssertEqual(to.string(forKey: AppTheme.storageKey), "violet")
        XCTAssertNil(to.object(forKey: "sync.group"))
        XCTAssertNil(to.object(forKey: "savedFilters"))
        XCTAssertTrue(to.bool(forKey: DataMigration.doneKey))
    }
}
