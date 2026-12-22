import XCTest
@testable import PokeTracker

/// Stats, abilities, type chart, moves, items and TMs (0.7.5).
final class Release075Tests: XCTestCase {
    private let facts = Facts.shared
    private let data = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../shared/data").standardizedFileURL

    private func learnset(_ g: Game) throws -> Learnset {
        let group = try XCTUnwrap(facts.group(g))
        return try JSONDecoder().decode(Learnset.self, from: Data(contentsOf: data.appendingPathComponent(GameDataStore.learnsetPath(group))))
    }
    private func items(_ g: Game) throws -> ItemPlaces {
        try JSONDecoder().decode(ItemPlaces.self, from: Data(contentsOf: data.appendingPathComponent(GameDataStore.itemsPath(g))))
    }
    private func entry(_ id: Int) throws -> PokemonEntry { try XCTUnwrap(Pokedex.shared.entry(id)) }
    private func move(_ name: String) throws -> Int { try XCTUnwrap(facts.moves.first { $0.name == name }?.id, name) }

    func testStatsOfTheGameYouAreIn() {
        XCTAssertEqual(facts.stats(25), [35, 55, 40, 50, 50, 90])
        // Pikachu's defenses went up in Generation 6.
        XCTAssertEqual(facts.stats(25, generation: 5), [35, 55, 30, 50, 40, 90])
        XCTAssertEqual(facts.stats(25, generation: 6), [35, 55, 40, 50, 50, 90])
        for e in Pokedex.shared.entries { XCTAssertEqual(facts.stats(e.id).count, 6, e.englishName) }
    }

    func testAbilities() {
        func names(_ id: Int, _ g: Int?) -> [String] { facts.abilities(id, generation: g).compactMap { facts.ability($0.id)?.n } }
        XCTAssertEqual(names(94, 4), ["Levitate"])
        XCTAssertEqual(names(94, nil), ["Cursed Body"])
        XCTAssertEqual(names(6, 4), ["Blaze"])
        XCTAssertEqual(names(6, 5), ["Blaze", "Solar Power"])
        XCTAssertTrue(facts.abilities(6, generation: 5).last?.hidden == true)
        XCTAssertEqual(names(6, 2), [])
        XCTAssertFalse(Facts.hasAbilities(.legendsZA))
    }

    func testTypeChart() throws {
        let garchomp = facts.matchups(against: ["dragon", "ground"])
        XCTAssertEqual(garchomp.first?.factor, 4)
        XCTAssertEqual(garchomp.first?.types, ["ice"])
        XCTAssertEqual(garchomp.first { $0.factor == 2 }?.types, ["dragon", "fairy"])
        XCTAssertEqual(facts.matchups(against: ["dragon", "ground"], generation: 5).first { $0.factor == 2 }?.types, ["dragon"])
        // Steel resisted Ghost and Dark up to Generation 5.
        XCTAssertEqual(facts.damage("ghost", on: ["steel"], generation: 5), 0.5)
        XCTAssertEqual(facts.damage("ghost", on: ["steel"], generation: 6), 1)
        XCTAssertEqual(facts.damage("electric", on: ["ground", "water"]), 0)
        XCTAssertEqual(facts.types(generation: 5).count, 17)
        XCTAssertEqual(facts.types(generation: 6).count, 18)
        // Clefairy was Normal.
        XCTAssertEqual(facts.types(try entry(35), generation: 5), ["normal"])
        XCTAssertEqual(facts.types(try entry(35)), ["fairy"])
    }

    func testMoveValuesByGame() throws {
        let bolt = try move("Thunderbolt")
        XCTAssertEqual(facts.move(bolt, in: .heartGold)?.power, 95)
        XCTAssertEqual(facts.move(bolt, in: .x)?.power, 90)
        XCTAssertEqual(facts.move(bolt)?.power, 90)
        // The type decided physical or special up to Generation 3.
        let bite = try move("Bite")
        XCTAssertEqual(facts.move(bite, in: .emerald)?.kind, .special)
        XCTAssertEqual(facts.move(bite, in: .diamond)?.kind, .physical)
        for m in facts.moves {
            XCTAssertFalse(m.text.isEmpty, m.name)
            XCTAssertFalse(m.groups.isEmpty && m.kind != .status && m.name.isEmpty)
        }
    }

    func testLearnsets() throws {
        let hg = try learnset(.soulSilver)
        let rows = hg.rows(try entry(4))
        XCTAssertEqual(rows.first?.way, .level)
        XCTAssertTrue(rows.first?.rows.contains { $0.move == (try? move("Ember")) && $0.label == "7" } ?? false)
        XCTAssertEqual(rows.first { $0.way == .machine }?.rows.first?.label, "TM01")
        // Charizard shows the egg moves of Charmander.
        XCTAssertEqual(hg.rows(try entry(6)).first { $0.way == .egg }?.rows, rows.first { $0.way == .egg }?.rows)
        XCTAssertEqual(hg.machine(of: try move("Earthquake")), "TM26")
        let learners = hg.learners(of: try move("Ember"))
        XCTAssertTrue(learners.first { $0.way == .level }?.pokemon.contains { $0.entry.id == 4 && $0.label == "Lv. 7" } ?? false)
    }

    func testEveryGameHasItsFiles() throws {
        XCTAssertEqual(facts.groups.flatMap(\.list), facts.groups.flatMap(\.games).compactMap(Game.init(rawValue:)))
        XCTAssertEqual(Set(facts.groups.flatMap(\.list)), Set(Game.allCases))
        for g in facts.groups {
            let l = try learnset(try XCTUnwrap(g.list.first))
            XCTAssertFalse(l.pokemon.isEmpty, g.id)
            for game in g.list {
                let i = try items(game)
                XCTAssertEqual(Set(i.machines.keys), Set(l.machines.keys), game.rawValue)
                for (name, m) in i.machines { XCTAssertEqual(m.m, l.machines[name], "\(game) \(name)") }
                for id in i.items.keys { XCTAssertTrue(Int(id).flatMap(Items.shared.item)?.games.contains(game) ?? false, "\(game) \(id)") }
            }
        }
    }

    func testItems() throws {
        XCTAssertGreaterThan(Items.shared.all.count, 600)
        for i in Items.shared.all { XCTAssertFalse(i.text.isEmpty, i.name) }
        let tms = try items(.heartGold)
        XCTAssertEqual(Array(tms.machineNames.prefix(2)), ["TM01", "TM02"])
        XCTAssertEqual(tms.machineNames.last, "HM08")
        XCTAssertEqual(tms.machines["TM01"]?.places, ["Cianwood City (Chuck)"])
        XCTAssertEqual(try items(.scarlet).machineNames.first, "TM001")
    }

    /// 0.7.5 stayed on "Downloading…": the store has to tell waiting screens that the content is there.
    @MainActor func testWaitingScreensNoticeADownload() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = data
        let base = GameDataStore.baseURL.absoluteString
        let store = GameDataStore(folder: folder) { url in
            try Data(contentsOf: source.appendingPathComponent(String(url.absoluteString.dropFirst(base.count))))
        }
        let group = try XCTUnwrap(facts.group(.soulSilver))
        let items = expectation(description: "items"), moves = expectation(description: "moves")
        withObservationTracking { XCTAssertNil(store.items(.soulSilver)) } onChange: { items.fulfill() }
        withObservationTracking { XCTAssertNil(store.learnset(group)) } onChange: { moves.fulfill() }
        await store.load(.soulSilver)
        await store.load(group)
        await fulfillment(of: [items, moves], timeout: 1)
        XCTAssertNotNil(store.items(.soulSilver))
        XCTAssertNotNil(store.learnset(group))
        XCTAssertEqual(store.downloadedCount, 2)

        let offline = GameDataStore(folder: folder.appendingPathComponent("none")) { _ in throw URLError(.notConnectedToInternet) }
        await offline.load(.gold)
        XCTAssertTrue(offline.failed.contains(GameDataStore.itemsPath(.gold)))
    }

    func testMachinesInBackupAndSync() throws {
        let p = GameProfile(game: .heartGold, name: "")
        XCTAssertNil(Backup.ProfileDTO(p).machines)
        p.machines = ["TM26", "TM01"]
        let dto = Backup.ProfileDTO(p)
        XCTAssertEqual(dto.machines, ["TM01", "TM26"])
        let other = GameProfile(game: .gold, name: "")
        dto.apply(to: other)
        XCTAssertEqual(other.machines, ["TM01", "TM26"])
        // An older app leaves the list out: nothing is lost.
        var old = dto
        old.machines = nil
        old.apply(to: other)
        XCTAssertEqual(other.machines, ["TM01", "TM26"])
        p.machines = []
        XCTAssertEqual(Backup.ProfileDTO(p).machines, [])
    }
}
