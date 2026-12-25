import SwiftData
import XCTest
@testable import PokeTracker

final class TagTests: XCTestCase {
    func testNormalize() {
        XCTAssertEqual(Tags.normalize([" event ", "Favorite", "", "EVENT", "competitive"]),
                       ["competitive", "event", "Favorite"])
    }

    func testTagFilter() {
        let tagged = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        tagged.tags = ["Event"]
        let plain = CaughtRecord(pokemonID: 26, game: .scarlet, method: nil)
        var f = CollectionFilter()
        f.tags = ["event"]
        XCTAssertTrue(f.matches(tagged))
        XCTAssertFalse(f.matches(plain))
        f.tags = [CollectionFilter.notSet]
        XCTAssertFalse(f.matches(tagged))
        XCTAssertTrue(f.matches(plain))
        // Saved filters keep tags sorted, and older ones without tags still load.
        f.tags = ["b", "a"]
        let json = String(decoding: try! JSONEncoder().encode(f), as: UTF8.self)
        XCTAssertTrue(json.contains(#""tags":["a","b"]"#))
        XCTAssertEqual(try! JSONDecoder().decode(CollectionFilter.self, from: Data("{}".utf8)).tags, [])
    }
}

final class WishlistTests: XCTestCase {
    private func shiny(_ id: Int, _ game: Game = .scarlet, date: Date) -> CaughtRecord {
        CaughtRecord(pokemonID: id, game: game, method: nil, date: date)
    }

    func testWishFulfilment() {
        let made = Date(timeIntervalSince1970: 1_000_000)
        let wish = Wish(pokemonID: 25, game: .violet)
        wish.createdAt = made
        let before = shiny(25, .violet, date: made.addingTimeInterval(-60))
        let otherGame = shiny(25, .scarlet, date: made.addingTimeInterval(60))
        let normal = CaughtRecord(pokemonID: 25, isShiny: false, game: .violet, method: nil, date: made.addingTimeInterval(60))
        XCTAssertNil(wish.fulfilment(in: [before, otherGame, normal]))
        let evolved = shiny(172, .violet, date: made.addingTimeInterval(120))
        evolved.evolvedToPokemonID = 25
        XCTAssertEqual(wish.fulfilment(in: [before, evolved])?.id, evolved.id)
        evolved.dateUnknown = true
        XCTAssertNil(wish.fulfilment(in: [evolved]))
    }

    func testBingoLines() {
        // 3 × 3, centre free.
        let card = BingoCard(name: "B", size: 3, cells: [1, 4, 7, 25, 0, 133, 147, 150, 151])
        let day = Date(timeIntervalSince1970: 2_000_000)
        XCTAssertEqual(card.progress.lines.count, 8)
        var filled = card.filled([])
        XCTAssertEqual(filled, [false, false, false, false, true, false, false, false, false])
        // Bulbasaur + Mewtwo complete a diagonal through the free centre.
        filled = card.filled([shiny(1, date: day), shiny(150, date: day)])
        XCTAssertEqual(card.progress.completedLines(filled), 0)
        filled = card.filled([shiny(1, date: day), shiny(151, date: day)])
        XCTAssertEqual(card.progress.completedLines(filled), 1)
        XCTAssertEqual(card.progress.winningCells(filled), [0, 4, 8])
        // countFrom and game limit what counts.
        card.countFrom = day
        card.game = .violet
        XCTAssertEqual(card.filled([shiny(1, .violet, date: day.addingTimeInterval(-86_400)),
                                    shiny(151, .scarlet, date: day)]).filter { $0 }.count, 1)
    }

    func testRandomCard() {
        var rng = SeededGenerator(seed: 7)
        let pool = Array(1...30)
        let cells = BingoMaker.random(size: 5, pool: pool, freeCentre: true, exclude: [1, 2, 3], using: &rng)
        XCTAssertEqual(cells.count, 25)
        XCTAssertEqual(cells[12], 0)
        let picked = cells.filter { $0 != 0 }
        XCTAssertEqual(Set(picked).count, 24)
        XCTAssertTrue(Set(picked).isDisjoint(with: [1, 2, 3]))
        // A small pool is padded with free cells.
        let small = BingoMaker.random(size: 3, pool: [10, 11], freeCentre: false, using: &rng)
        XCTAssertEqual(small.filter { $0 == 0 }.count, 7)
    }

    // MARK: Lists

    func testWishIsOnSeveralLists() {
        let a = Wish(pokemonID: 1), b = Wish(pokemonID: 4)
        a.set("Starters", true)
        a.set("next hunts", true)
        a.set("STARTERS", true)
        XCTAssertEqual(a.lists.count, 2)
        b.set("Starters", true)
        XCTAssertEqual(WishLists.names([a, b], empty: "Empty\nstarters").map { $0.lowercased() }, ["empty", "next hunts", "starters"])
        WishLists.rename("Next Hunts", to: "Soon", wishes: [a, b])
        XCTAssertTrue(a.isOn("Soon"))
        XCTAssertFalse(b.isOn("Soon"))
        XCTAssertEqual(a.lists.count, 2)
        // Off its last list, the wish says so instead of looking like one from an older app.
        b.set("Starters", false)
        XCTAssertEqual(b.listsRaw, [])
        XCTAssertNil(Wish(pokemonID: 7).listsRaw)
        XCTAssertEqual(WishLists.clean("  starters ", among: ["Starters"]), "Starters")
        XCTAssertNil(WishLists.clean("  ", among: []))
        let state = WishState([a, b], empty: "")
        XCTAssertTrue(state.isOn(1, "soon"))
        XCTAssertTrue(state.isWished(4))
        // Only the lists nobody else is on have to be kept when a wish goes.
        b.set("Soon", true)
        XCTAssertEqual(WishLists.losing([a], of: [a, b]).map { $0.lowercased() }, ["starters"])
        XCTAssertEqual(WishLists.losing([a, b], of: [a, b]).count, 2)
        XCTAssertFalse(state.isWished(7))
    }

    @MainActor
    func testListsSyncAndOlderAppsKeepThem() throws {
        let a = try LiveSyncTests.Device(), b = try LiveSyncTests.Device()
        let wish = Wish(pokemonID: 133)
        wish.lists = ["Eeveelutions", "Soon"]
        a.context.insert(wish)
        try a.context.save()
        try a.send(b)
        let w = try XCTUnwrap(b.context.fetch(FetchDescriptor<Wish>()).first)
        XCTAssertEqual(w.lists, ["Eeveelutions", "Soon"])
        w.lists = []
        try b.context.save()
        try b.send(a)
        XCTAssertEqual(wish.lists, [])
        // A payload without the field comes from an app that doesn't know it.
        wish.lists = ["Soon"]
        var dto = Backup.WishDTO(wish)
        dto.lists = nil
        dto.apply(to: wish)
        XCTAssertEqual(wish.lists, ["Soon"])
    }

    func testBackupKeepsTagsWishesAndCards() throws {
        let record = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        record.tags = ["Event", "competitive"]
        let wish = Wish(pokemonID: 133, game: .sword, priority: .high)
        wish.notes = "For the team"
        wish.lists = ["Soon"]
        let card = BingoCard(name: "Kanto", size: 3, cells: [1, 4, 7, 25, 0, 133, 147, 150, 151],
                             game: .letsGoPikachu, countFrom: Date(timeIntervalSince1970: 1_700_000_000))
        let data = try Backup(hunts: [], shinies: [record], wishes: [wish], bingoCards: [card]).data()
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains(#""tags" : ["#))
        let container = try ModelContainer(for: Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self,
                                           Wish.self, BingoCard.self, Team.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        XCTAssertEqual(try Backup.load(data).restore(into: context), 3)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CaughtRecord>()).first?.tags, ["competitive", "Event"])
        let w = try XCTUnwrap(context.fetch(FetchDescriptor<Wish>()).first)
        XCTAssertEqual(w.id, wish.id)
        XCTAssertEqual(w.priority, .high)
        XCTAssertEqual(w.game, .sword)
        XCTAssertEqual(w.notes, "For the team")
        XCTAssertEqual(w.lists, ["Soon"])
        let c = try XCTUnwrap(context.fetch(FetchDescriptor<BingoCard>()).first)
        XCTAssertEqual(c.cells, card.cells)
        XCTAssertEqual(c.game, .letsGoPikachu)
        XCTAssertEqual(c.countFrom, card.countFrom)
        // Without tags the field is left out.
        let plain = try Backup(hunts: [], shinies: [CaughtRecord(pokemonID: 1, game: .x, method: nil)]).data()
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("tags"))
    }

    func testInvalidCardsAreRejected() throws {
        let dto = Backup.BingoDTO(BingoCard(name: "Bad", size: 4, cells: [1, 2, 3]))
        XCTAssertFalse(dto.isValid)
        let item = SyncItem(kind: .bingo, id: dto.id, version: [UUID().uuidString: 1],
                            payload: try Backup.encoder.encode(dto))
        XCTAssertThrowsError(try item.validate())
    }
}

final class AvailabilityTests: XCTestCase {
    func testVersionExclusives() {
        let a = Availability.shared
        // Gold/Silver: Growlithe is Gold only, Vulpix Silver only.
        XCTAssertEqual(a.exclusiveTo(species: 58, missingFrom: .silver), [.gold, .crystal])
        XCTAssertEqual(a.exclusiveTo(species: 37, missingFrom: .gold).first, .silver)
        XCTAssertEqual(a.exclusiveTo(species: 58, missingFrom: .gold), [])
        // Sword/Shield: Deino Sword, Larvitar Shield, Ponyta (both forms) Shield.
        XCTAssertEqual(a.exclusiveTo(species: 633, missingFrom: .shield), [.sword])
        XCTAssertEqual(a.exclusiveTo(species: 246, missingFrom: .sword), [.shield])
        XCTAssertEqual(a.exclusiveTo(species: 77, missingFrom: .sword), [.shield])
        XCTAssertEqual(a.exclusiveTo(species: 25, missingFrom: .sword), [])
        // Black/White: Reshiram and Zekrom.
        XCTAssertEqual(a.exclusiveTo(species: 643, missingFrom: .white), [.black])
        XCTAssertEqual(a.exclusiveTo(species: 644, missingFrom: .black), [.white])
        // No data, no hints.
        XCTAssertEqual(a.exclusiveTo(species: 1, missingFrom: .scarlet), [])
    }
}

/// Deterministic random numbers for tests.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
