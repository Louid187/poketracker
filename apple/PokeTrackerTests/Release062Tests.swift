import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class Release062Tests: XCTestCase {
    private func container() throws -> ModelContainer {
        try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self,
                           HuntDay.self, TrashItem.self, SyncMeta.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s + "T12:00:00Z")! }

    private func sharedData(_ path: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appendingPathComponent("shared/data/\(path)"))
    }

    // MARK: Pace

    func testPaceAndTimeLeft() throws {
        XCTAssertNil(HuntPace(encounters: 100, seconds: 299))
        XCTAssertNil(HuntPace(encounters: 0, seconds: 4000))
        let pace = try XCTUnwrap(HuntPace(encounters: 200, seconds: 3600))
        let odds = Odds(probability: 1.0 / 4096, isApproximate: false)
        func after(_ n: Int) -> OddsHistory { OddsHistory(stretches: [OddsStretch(odds, encounters: n)], odds: odds) }
        // 50 % needs 2,839 encounters.
        XCTAssertEqual(try XCTUnwrap(pace.secondsLeft(to: 0.5, history: after(839))), 36000, accuracy: 0.1)
        XCTAssertNil(pace.secondsLeft(to: 0.5, history: after(2839)))
        XCTAssertNotNil(pace.secondsLeft(to: 0.9, history: after(2839)))
    }

    func testPacePrefersTheDayLog() throws {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.encounters = 5000      // carried over without time
        hunt.elapsedSeconds = 1800
        let day = HuntDay(day: "2026-12-21", huntID: hunt.id, pokemonID: 25)
        day.encounters = 100
        day.seconds = 1800
        XCTAssertEqual(try XCTUnwrap(HuntPace.of(hunt, days: [day])).perHour, 200, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(HuntPace.of(hunt, days: [])).perHour, 10000, accuracy: 0.01)
        // A running timer counts although it isn't logged yet.
        let now = Date()
        hunt.timerStartedAt = now.addingTimeInterval(-1800)
        XCTAssertEqual(try XCTUnwrap(HuntPace.of(hunt, days: [day], now: now)).perHour, 100, accuracy: 0.01)
    }

    func testHoursFormat() {
        XCTAssertEqual(Format.hours(20), "1 min")
        XCTAssertEqual(Format.hours(45 * 60), "45 min")
        XCTAssertEqual(Format.hours(2 * 3600), "2 h")
        XCTAssertEqual(Format.hours(2 * 3600 + 600), "2 h 10 min")
        XCTAssertEqual(Format.hours(52 * 3600), "52 h")
    }

    // MARK: Phases

    func testPhaseSteps() {
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        hunt.addEncounters(300)
        let a = hunt.recordShiny(pokemonID: 16, isTarget: false, nickname: "", notes: "")
        hunt.addEncounters(1200)
        let b = hunt.recordShiny(pokemonID: 25, isTarget: true, nickname: "", notes: "")
        let other = CaughtRecord(pokemonID: 1, game: .scarlet, method: nil)
        let steps = PhaseStep.steps(huntID: hunt.id, records: [b, other, a])
        XCTAssertEqual(PhaseStep.perShiny(steps), Int((Double(steps[1].total) / 2).rounded()))
        XCTAssertNil(PhaseStep.perShiny([]))
        XCTAssertEqual(steps.map(\.record.pokemonID), [16, 25])
        XCTAssertEqual(steps.map(\.record.encounters), [300, 1200])
        XCTAssertEqual(steps.map(\.total), [300, 1500])
    }

    // MARK: Calendar

    func testHuntingYear() {
        let hunt = UUID()
        let days = [("2026-01-01", 10), ("2026-01-02", 20), ("2026-01-03", 30), ("2026-01-04", 40), ("2025-12-31", 99)]
            .map { key, n in let d = HuntDay(day: key, huntID: hunt, pokemonID: 25); d.encounters = n; return d }
        let shiny = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil, date: date("2026-03-05"))
        let unknown = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil, date: date("2026-03-06"))
        unknown.dateUnknown = true
        let normal = CaughtRecord(pokemonID: 25, isShiny: false, game: .scarlet, method: nil, date: date("2020-03-06"))
        let y = HuntingYear(year: 2026, days: days, records: [shiny, unknown, normal])
        XCTAssertEqual(["2026-01-01", "2026-01-02", "2026-01-03", "2026-01-04", "2026-01-05"].map(y.level), [1, 2, 3, 4, 0])
        XCTAssertEqual(y.shinies, ["2026-03-05": 1])
        XCTAssertEqual(HuntingYear.range(days: days, records: [normal], now: date("2026-12-21")), 2025...2026)
    }

    func testMonthCells() {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let cells = HuntingYear.cells(year: 2026, month: 2, calendar: cal)     // starts on a Sunday
        XCTAssertEqual(cells.prefix { $0 == nil }.count, 6)
        XCTAssertEqual(cells.compactMap { $0 }.count, 28)
    }

    // MARK: Trash

    func testDeleteAndRestoreEveryKind() throws {
        let c = try container(), context = c.mainContext
        let hunt = Hunt(pokemonID: 25, game: .scarlet, method: .randomEncounter, settings: HuntSettings(shinyCharm: true))
        hunt.encounters = 321
        let record = CaughtRecord(pokemonID: 6, game: .scarlet, method: .randomEncounter, encounters: 55, huntID: hunt.id)
        record.tags = ["home"]
        let wish = Wish(pokemonID: 150)
        let card = BingoCard(name: "Card", size: 3, cells: Array(1...9))
        let plan = RoutePlan(file: PlanInstructions.example)
        let models: [any PersistentModel] = [hunt, record, wish, card, plan]
        models.forEach { context.insert($0) }
        try context.save()
        let ids = (hunt.id, record.id, wish.id, card.id, plan.id)

        Trash.delete(models, in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Hunt>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
        let items = try context.fetch(FetchDescriptor<TrashItem>())
        XCTAssertEqual(Set(items.map(\.kind)), ["Hunt", "Catch", "Wish", "Bingo Card", "Plan"])
        XCTAssertEqual(TrashUndo.shared.items.count, 5)
        TrashUndo.shared.clear()

        try Trash.restore(items, in: context)
        let h = try XCTUnwrap(context.fetch(FetchDescriptor<Hunt>()).first)
        XCTAssertEqual(h.id, ids.0)
        XCTAssertEqual(h.encounters, 321)
        XCTAssertTrue(h.settings.shinyCharm)
        let r = try XCTUnwrap(context.fetch(FetchDescriptor<CaughtRecord>()).first)
        XCTAssertEqual(r.id, ids.1)
        XCTAssertEqual(r.tags, ["home"])
        XCTAssertEqual(r.huntID, ids.0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Wish>()).map(\.id), [ids.2])
        XCTAssertEqual(try context.fetch(FetchDescriptor<BingoCard>()).map(\.id), [ids.3])
        XCTAssertEqual(try context.fetch(FetchDescriptor<RoutePlan>()).map(\.id), [ids.4])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TrashItem>()), 0)
    }

    func testRestoredProfileGetsItsCatchesBack() throws {
        let c = try container(), context = c.mainContext
        let profile = GameProfile(game: .scarlet, name: "Mine"), other = GameProfile(game: .scarlet, name: "Other")
        let a = CaughtRecord(pokemonID: 25, isShiny: false, game: .scarlet, method: nil)
        let b = CaughtRecord(pokemonID: 26, isShiny: false, game: .scarlet, method: nil)
        a.profileID = profile.id
        b.profileID = profile.id
        [profile, other].forEach(context.insert)
        [a, b].forEach(context.insert)
        try context.save()
        let id = profile.id
        ProfileActions.delete(profile, in: context)
        XCTAssertNil(a.profileID)
        b.profileID = other.id      // joined another profile since
        try Trash.restore(context.fetch(FetchDescriptor<TrashItem>()), in: context)
        XCTAssertEqual(a.profileID, id)
        XCTAssertEqual(b.profileID, other.id)
        TrashUndo.shared.clear()
    }

    func testPurgeAfter30Days() throws {
        let c = try container(), context = c.mainContext
        let old = TrashItem(kind: "Wish", title: "Old", pokemonID: 1, isShiny: true, payload: Data())
        old.deletedAt = Date().addingTimeInterval(-31 * 86400)
        let new = TrashItem(kind: "Wish", title: "New", pokemonID: 1, isShiny: true, payload: Data())
        new.deletedAt = Date().addingTimeInterval(-29 * 86400)
        [old, new].forEach(context.insert)
        Trash.purge(context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<TrashItem>()).map(\.title), ["New"])
        XCTAssertEqual(new.daysLeft(), 1)
    }

    /// Deleted on A, gone on B through sync, restored from B's trash, back on A.
    func testDeleteAndRestoreTravelThroughSync() throws {
        let ca = try container(), cb = try container()
        let a = SyncStore(context: ca.mainContext, device: UUID()), b = SyncStore(context: cb.mainContext, device: UUID())
        let record = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        let id = record.id
        ca.mainContext.insert(record)
        try b.receive(Array(a.refresh().values))
        XCTAssertEqual(try cb.mainContext.fetchCount(FetchDescriptor<CaughtRecord>()), 1)

        Trash.delete([record], in: ca.mainContext, offerUndo: false)
        try b.receive(Array(a.refresh().values))
        XCTAssertEqual(try cb.mainContext.fetchCount(FetchDescriptor<CaughtRecord>()), 0)
        let trash = try cb.mainContext.fetch(FetchDescriptor<TrashItem>())
        XCTAssertEqual(trash.count, 1, "a delete that arrives by sync also lands in the trash")

        try Trash.restore(trash, in: cb.mainContext)
        try a.receive(Array(b.refresh().values))
        XCTAssertEqual(try ca.mainContext.fetch(FetchDescriptor<CaughtRecord>()).map(\.id), [id])
        // Nothing left to argue about.
        try b.receive(Array(a.refresh().values))
        XCTAssertEqual(try cb.mainContext.fetch(FetchDescriptor<CaughtRecord>()).map(\.id), [id])
        for m in try ca.mainContext.fetch(FetchDescriptor<SyncMeta>()) + cb.mainContext.fetch(FetchDescriptor<SyncMeta>()) {
            XCTAssertTrue(try m.conflicts.isEmpty)
        }
    }

    // MARK: Share card

    func testShareCard() throws {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: .randomEncounter, encounters: 1234, oddsLabel: "1/4096",
                             elapsedSeconds: 3600, huntID: UUID())
        XCTAssertEqual(ShareCard.stats(r).map(\.1), [Format.number(1234), "1/4096", "1:00:00"])
        r.durationUnknown = true
        XCTAssertEqual(ShareCard.stats(r).map(\.0), ["Encounters", "Odds"])
        XCTAssertTrue(ShareCard.stats(CaughtRecord(pokemonID: 25, isShiny: false, game: .scarlet, method: nil)).isEmpty)
        let url = try XCTUnwrap(ShareCard.render(r, sprite: nil, pixel: false))
        XCTAssertEqual(UIImage(contentsOfFile: url.path)?.size, CGSize(width: 1080, height: 1350))
    }

    @MainActor func testSpriteWithoutMargins() {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96), format: f).image {
            UIColor.red.setFill()
            $0.fill(CGRect(x: 30, y: 50, width: 20, height: 12))
        }
        XCTAssertEqual(image.withoutMargins.size, CGSize(width: 20, height: 12))
        // Nothing drawn: stays as it is.
        XCTAssertEqual(UIGraphicsImageRenderer(size: CGSize(width: 9, height: 9), format: f).image { _ in }.withoutMargins.size, CGSize(width: 9, height: 9))
    }

    @MainActor func testBallGroups() {
        let groups = BallGrid.groups(.scarlet, search: "")
        XCTAssertEqual(groups.map(\.name), ["In Scarlet", "Other Balls"])
        XCTAssertEqual(Set(groups.flatMap(\.balls)), Set(Ball.all))
        XCTAssertEqual(groups.flatMap(\.balls).count, Ball.all.count)
        XCTAssertEqual(BallGrid.groups(nil, search: "luxury").map(\.balls), [[Ball.named("luxury")!]])
        XCTAssertTrue(BallGrid.groups(.scarlet, search: "xyz").isEmpty)
    }

    // MARK: Names

    func testNames() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "Release062Tests"))
        defaults.removePersistentDomain(forName: "Release062Tests")
        let names = PokemonNames(data: try sharedData("names.json"), defaults: defaults)
        let gyarados = try XCTUnwrap(Pokedex.shared.entry(130)), vulpix = try XCTUnwrap(Pokedex.shared.entry(10103))
        XCTAssertNil(names.name(gyarados))
        names.code = "de"
        XCTAssertEqual(names.name(gyarados), "Garados")
        XCTAssertEqual(names.name(vulpix), "Vulpix (Alola-Form)")
        // No German form name: the English one.
        XCTAssertEqual(names.name(try XCTUnwrap(Pokedex.shared.entry(10253))), "Felino (Paldean)")
        XCTAssertEqual(PokemonNames(data: try sharedData("names.json"), defaults: defaults).code, "de")
        names.code = "en"
        XCTAssertNil(names.name(gyarados))
        XCTAssertEqual(names.languages.count, 8)
        for l in names.languages { XCTAssertEqual(l.species.count, 1025, l.code) }
    }

    func testSearchAndPlansWithAnotherLanguage() {
        let before = PokemonNames.shared.code
        defer { PokemonNames.shared.code = before }
        PokemonNames.shared.code = "de"
        XCTAssertEqual(Pokedex.shared.name(130), "Garados")
        XCTAssertTrue(Pokedex.shared.search("Garados").contains { $0.id == 130 })
        XCTAssertTrue(Pokedex.shared.search("gyarados").contains { $0.id == 130 })
        let request = PlanRequest.make(game: .fireRed, generations: [1], includeForms: false, caught: [])
        XCTAssertTrue(request.missing.contains { $0.name == "Gyarados" })
    }

    // MARK: Scarlet/Violet

    private func file(_ game: Game) throws -> EncounterFile {
        try JSONDecoder().decode(EncounterFile.self, from: sharedData("encounters/\(game.rawValue).json"))
    }

    func testOutbreaksAndWeather() throws {
        let s = try file(.scarlet), v = try file(.violet)
        XCTAssertEqual(s.revision, 3)
        XCTAssertEqual(v.revision, 3)
        XCTAssertEqual(s.supports(.massOutbreak, pokemonID: 633), true)       // Deino: Scarlet only
        XCTAssertEqual(v.supports(.massOutbreak, pokemonID: 633), false)
        let place = try XCTUnwrap(s.places(of: 1).first { $0.method == "Mass Outbreak" })
        XCTAssertEqual(place.location, "Mass Outbreaks (Terarium)")
        XCTAssertEqual(place.levels, "")
        let desert = try XCTUnwrap(s.locations.first { $0.name == "Asado Desert" })
        XCTAssertTrue(try XCTUnwrap(desert.weather).contains("Sandstorm"))
        XCTAssertNil(try file(.brilliantDiamond).locations[0].weather)
        XCTAssertEqual(HuntMethod.from(encounterMethod: "mass-outbreak", game: .violet), .massOutbreak)
    }

    func testSandwiches() {
        let book = SandwichBook.shared
        XCTAssertEqual(Set(book.recipes.keys), Set(PokemonType.all))
        for (type, recipes) in book.recipes {
            XCTAssertEqual(recipes.first?.fillings.reduce(0) { $0 + $1.servings }, 1, "\(type): one filling is enough")
            for r in recipes {
                XCTAssertEqual(r.seasonings.filter { $0.hasSuffix("Herba Mystica") }.count, 2, type)
                XCTAssertLessThanOrEqual(r.fillings.reduce(0) { $0 + $1.servings }, 6, type)
                XCTAssertLessThanOrEqual(r.seasonings.count, 4, type)
            }
        }
        XCTAssertEqual(book.recipes["steel"]?.first?.seasoningLines, ["1× Salty Herba Mystica", "1× Sweet Herba Mystica"])
        XCTAssertEqual(book.recipes["water"]?.first?.seasoningLines, ["2× Salty Herba Mystica"])
        XCTAssertTrue(SandwichBook.helps(game: .violet, method: .massOutbreak))
        XCTAssertFalse(SandwichBook.helps(game: .violet, method: .masuda))
        XCTAssertFalse(SandwichBook.helps(game: .violet, method: .teraRaid))
        XCTAssertFalse(SandwichBook.helps(game: .legendsZA, method: .randomEncounter))
        // Serebii: 60+ defeated, Lv. 3 and the charm = 1 in 512.44.
        let s = HuntSettings(shinyCharm: true, sparklingPower: 3)
        XCTAssertEqual(OddsCalculator.odds(game: .violet, method: .massOutbreak, settings: s, chain: 60).oneIn, 512.44, accuracy: 0.01)
    }

    // MARK: Logos

    func testLogos() throws {
        let logos = GameLogos(data: try sharedData("game-logos.json"))
        XCTAssertEqual(Game.allCases.filter { logos.remoteURL($0) != nil }.count, 11)
        XCTAssertNil(logos.remoteURL(.scarlet))
        XCTAssertEqual(logos.remoteURL(.gold)?.absoluteString,
                       "https://commons.wikimedia.org/wiki/Special:FilePath/Pok%C3%A9mon%20Gold%20logo.png?width=330")
    }

    func testMonthsAndBusiestDays() {
        func day(_ key: String, _ n: Int) -> HuntDay { let d = HuntDay(day: key, huntID: UUID(), pokemonID: 1); d.encounters = n; return d }
        let y = HuntingYear(year: 2026, days: [day("2026-11-30", 50), day("2026-12-01", 10), day("2026-12-01", 5), day("2026-12-24", 90)], records: [])
        XCTAssertEqual(y.total(month: 12).encounters, 105)
        XCTAssertEqual(y.total(month: 12).days, 2)
        XCTAssertEqual(y.total(month: 1).days, 0)
        XCTAssertEqual(y.busiest(2), ["2026-12-24", "2026-11-30"])
        XCTAssertEqual(HuntDay.date("2026-12-24").map { HuntDay.key($0) }, "2026-12-24")
        XCTAssertNil(HuntDay.date("today"))
    }

    func testNextUpAndPosterColumns() {
        func a(_ id: String, _ value: Int) -> Achievement { Achievement(id: id, title: id, symbol: "star", goals: [10, 100], value: value) { $0 } }
        // 5 of 10, done, 90 of 100, 5 of 10.
        XCTAssertEqual(Achievements.nextUp([a("a", 5), a("b", 100), a("c", 90), a("d", 5)]).map(\.id), ["c", "a", "d"])
        for n in 1...YearPoster.most { XCTAssertLessThanOrEqual((n + YearPoster.columns(n) - 1) / YearPoster.columns(n), 12) }
    }
}
