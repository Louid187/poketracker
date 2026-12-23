import SwiftData
import XCTest
@testable import PokeTracker

/// Fresh game data, What's Missing → Other, battle details and transfers (0.7.8).
final class Release078Tests: XCTestCase {
    private let data = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../shared/data").standardizedFileURL
    private var folder: URL!

    override func setUp() { folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func encounters(_ g: Game) throws -> EncounterFile {
        try JSONDecoder().decode(EncounterFile.self, from: Data(contentsOf: data.appendingPathComponent("encounters/\(g.rawValue).json")))
    }

    // MARK: Fresh data

    func testVersionsMatchTheFiles() throws {
        let m = try XCTUnwrap(DataFiles.manifest(data.appendingPathComponent("versions.json")))
        XCTAssertEqual(m, DataFiles.shared.bundled)
        for (path, hash) in m.files {
            XCTAssertEqual(DataFiles.hash(try Data(contentsOf: data.appendingPathComponent(path))), hash, "\(path): run tools/build_versions.py")
        }
        for name in DataFiles.bundledNames {
            XCTAssertNotNil(m.files["\(name).json"], name)
            XCTAssertTrue(DataFiles.isReadable(name, try Data(contentsOf: data.appendingPathComponent("\(name).json"))), name)
        }
        for g in EncounterStore.games { XCTAssertNotNil(m.files["encounters/\(g.rawValue).json"], g.name) }
        for p in GameDataStore.allPaths { XCTAssertNotNil(m.files[p], p) }
        XCTAssertFalse(DataFiles.isReadable("odds", Data("{}".utf8)))
        XCTAssertFalse(DataFiles.isReadable("pokedex", Data("[]".utf8)))
    }

    @MainActor func testUpdaterDownloadsOnlyWhatChanged() async throws {
        let own = DataFiles.shared.bundled
        // The repo has new natures and new SoulSilver places; the device has old SoulSilver places.
        let natures = Data(#"{"natures":[]}"#.utf8)
        let places = try Data(contentsOf: data.appendingPathComponent("encounters/soulSilver.json"))
        var hashes = own.files
        hashes["natures.json"] = DataFiles.hash(natures)
        let latest = DataFiles.Manifest(format: 1, revision: own.revision + 1, date: "2027-01-01", files: hashes)
        let old = folder.appendingPathComponent("Encounters")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try Data(contentsOf: data.appendingPathComponent("encounters/gold.json")).write(to: old.appendingPathComponent("soulSilver.json"))

        var asked: [String] = []
        var broken = true
        let fetch: (URL) async throws -> Data = { url in
            asked.append(url.lastPathComponent)
            switch url.lastPathComponent {
            case "versions.json": return try JSONEncoder().encode(latest)
            case "natures.json": return broken ? Data("{".utf8) : natures
            case "soulSilver.json": return places
            default: throw URLError(.fileDoesNotExist)
            }
        }
        let files = DataFiles(folder: folder.appendingPathComponent("Data"))
        let store = EncounterStore(folder: old, fetch: fetch)
        let updater = DataUpdater(files: files, encounters: store,
                                  gameData: GameDataStore(folder: folder.appendingPathComponent("GameData"), fetch: fetch), fetch: fetch)

        // A damaged download changes nothing.
        let first = await updater.check()
        XCTAssertEqual(first, .failed)
        XCTAssertEqual(DataFiles(folder: files.folder).active, own)

        broken = false
        let second = await updater.check()
        XCTAssertEqual(second, .nextStart)
        XCTAssertEqual(Set(asked), ["versions.json", "natures.json", "soulSilver.json"])
        XCTAssertEqual(store.file(.soulSilver)?.game, "soulSilver")

        let next = DataFiles(folder: files.folder)
        XCTAssertEqual(next.active, latest)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(next.url("natures"))), natures)
        XCTAssertEqual(next.url("pokedex"), Bundle.main.url(forResource: "pokedex", withExtension: "json"))
        next.clean()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: files.folder.path).count, 2)

        // An app with newer files of its own goes back to those, and one check a day is enough.
        let updated = DataFiles.Manifest(format: 1, revision: latest.revision + 1, date: "2027-02-01", files: own.files)
        let after = DataFiles(folder: files.folder, bundled: updated)
        XCTAssertEqual(after.active, updated)
        after.clean()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: files.folder.path), ["versions.json"])
    }

    /// An event published by mistake and taken back again is gone after the next start (0.8.12).
    @MainActor func testTakenBackEventDisappears() async throws {
        let own = DataFiles.shared.bundled
        let real = try Data(contentsOf: data.appendingPathComponent("running.json"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: real) as? [String: Any])
        var items = try XCTUnwrap(json["items"] as? [[String: Any]])
        items.append(["id": "mistake", "title": "Mistake", "games": ["sword"], "how": "Code", "start": "2026-12-23T00:00:00Z",
                      "end": "2099-01-01T00:00:00Z", "sources": ["https://example.com"]])
        json["items"] = items
        let wrong = try JSONSerialization.data(withJSONObject: json)
        var published = wrong, revision = own.revision + 1
        let fetch: (URL) async throws -> Data = { url in
            guard url.lastPathComponent == "versions.json" else { return published }
            var hashes = own.files
            hashes["running.json"] = DataFiles.hash(published)
            return try JSONEncoder().encode(DataFiles.Manifest(format: 1, revision: revision, date: "2026-12-23", files: hashes))
        }
        /// One start of the app: what it shows, then its check.
        func start() async -> (shown: Bool, outcome: DataUpdater.Outcome) {
            let files = DataFiles(folder: folder.appendingPathComponent("Data"))
            let events = RunningEvents(data: files.url("running").flatMap { try? Data(contentsOf: $0) })
            let updater = DataUpdater(files: files, encounters: EncounterStore(folder: folder.appendingPathComponent("E"), fetch: fetch),
                                      gameData: GameDataStore(folder: folder.appendingPathComponent("G"), fetch: fetch), fetch: fetch)
            return (events.all.contains { $0.id == "mistake" }, await updater.check())
        }
        var now = await start()
        XCTAssertFalse(now.shown); XCTAssertEqual(now.outcome, .nextStart)
        published = real; revision += 1
        now = await start()
        XCTAssertTrue(now.shown); XCTAssertEqual(now.outcome, .nextStart)
        now = await start()
        XCTAssertFalse(now.shown); XCTAssertEqual(now.outcome, .current)
    }

    @MainActor func testOneCheckADayAndTheSwitch() async throws {
        let name = UUID().uuidString, defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var checks = 0
        let own = try JSONEncoder().encode(DataFiles.shared.bundled)
        let fetch: (URL) async throws -> Data = { _ in checks += 1; return own }
        let updater = DataUpdater(files: DataFiles(folder: folder), encounters: EncounterStore(folder: folder, fetch: fetch),
                                  gameData: GameDataStore(folder: folder, fetch: fetch), fetch: fetch)
        defaults.set(false, forKey: UpdateCheck.enabledKey)
        await updater.checkDaily(defaults: defaults)
        XCTAssertEqual(checks, 0)
        defaults.set(true, forKey: UpdateCheck.enabledKey)
        await updater.checkDaily(defaults: defaults)
        await updater.checkDaily(defaults: defaults)
        XCTAssertEqual(checks, 1)
        await updater.checkDaily(defaults: defaults, now: Date().addingTimeInterval(90_000))
        XCTAssertEqual(checks, 2)
    }

    // MARK: Omega Ruby and Alpha Sapphire

    func testHoennPlaces() throws {
        for g in [Game.omegaRuby, .alphaSapphire] {
            let f = try encounters(g)
            XCTAssertGreaterThan(Set(f.speciesByLocation().flatMap(\.species)).count, 245)
            for l in f.locations {
                for a in l.areas {
                    for t in a.tables where t.entries.contains(where: { $0.r != nil }) {
                        XCTAssertEqual(f.rows(for: t, chosen: [:]).reduce(0) { $0 + ($1.rate ?? 0) }, 100, accuracy: 0.01, "\(l.name) \(a.name)")
                    }
                }
            }
        }
        let or = try encounters(.omegaRuby)
        XCTAssertEqual(or.places(of: 263, at: "Route 101").first { $0.method.hasPrefix("Walking") }?.rate, 40)
        XCTAssertTrue(or.places(of: 570, at: "Route 101").contains { $0.method.hasPrefix("DexNav") && $0.rate == nil })
        XCTAssertEqual(Availability.shared.exclusiveTo(species: 302, missingFrom: .omegaRuby), [.alphaSapphire])
        XCTAssertEqual(Availability.shared.exclusiveTo(species: 303, missingFrom: .alphaSapphire), [.omegaRuby])
    }

    // MARK: What's Missing → Other

    func testOtherExplainsTheRest() throws {
        let dex = try XCTUnwrap(RegionalDexes.shared.dex(for: .soulSilver))
        let file = try encounters(.soulSilver)
        let o = MissingOther(missing: dex.species, file: file, game: .soulSilver)
        let once = Set(o.once.map(\.species)), breed = Set(o.breed.map(\.species)), evolve = Set(o.evolve.map(\.species))
        XCTAssertTrue(once.isSuperset(of: [152, 155, 158, 143, 249, 250]), "\(once.sorted())")   // starters, Snorlax, Lugia, Ho-Oh
        XCTAssertFalse(once.contains(19))
        XCTAssertTrue(evolve.isSuperset(of: [153, 154, 169]), "\(evolve.sorted())")
        XCTAssertTrue(o.elsewhere.contains(251))
        XCTAssertTrue(o.trade.contains { $0.species == 167 || $0.species == 37 }, "\(o.trade)")

        // Every missing species is in Places or in exactly one list here.
        for g in EncounterStore.games {
            guard let dex = RegionalDexes.shared.dex(for: g) else { continue }
            let file = try encounters(g)
            let o = MissingOther(missing: dex.species, file: file, game: g)
            let listed = o.once.map(\.species) + o.breed.map(\.species) + o.evolve.map(\.species) + o.trade.map(\.species) + o.elsewhere
            XCTAssertEqual(listed.count, Set(listed).count, g.name)
            let found = Set(file.sources().keys)
            XCTAssertTrue(Set(dex.species).subtracting(found).isSubset(of: listed), g.name)
        }
        XCTAssertFalse(breed.contains(152))
        let ready = MissingOther(missing: [153], file: file, game: .soulSilver, ready: [153])
        XCTAssertTrue(ready.isEmpty)
    }

    // MARK: Transfers

    private let before = Date(timeIntervalSince1970: 1_798_000_000)   // 22 Dec 2026
    private let later = Date(timeIntervalSince1970: 1_804_000_000)    // 2 Mar 2027

    private func ways(_ id: Int, _ g: Game, _ at: Location? = nil, today: Date? = nil) -> [String: Transfers.Target] {
        let t = Transfers.shared.targets(for: id, caughtIn: g, at: at ?? .game(g), today: today ?? before)
        return Dictionary(uniqueKeysWithValues: t.map { ($0.id, $0) })
    }

    func testTransferData() {
        let t = Transfers.shared
        XCTAssertEqual(Set(t.places.flatMap(\.games)), Set(Game.allCases.map(\.rawValue)))
        let ids = Set(t.places.map(\.id))
        for m in t.moves { XCTAssertTrue(ids.contains(m.from) && ids.contains(m.to)) }
    }

    func testWhereItCanGo() throws {
        // Pikachu from SoulSilver: through Generation 5 and the Bank, while that lasts.
        var w = ways(25, .soulSilver)
        XCTAssertEqual(w["gen4"]?.games, [.diamond, .pearl, .platinum, .heartGold])
        XCTAssertEqual(w["gen5"]?.via, ["Poké Transfer"])
        XCTAssertEqual(w["gen5"]?.canReturn, false)
        XCTAssertNil(w["gen5"]?.until)
        XCTAssertEqual(w["sv"]?.via, ["Poké Transfer", "Poké Transporter", "Pokémon HOME"])
        XCTAssertEqual(w["sv"]?.until, "2027-02-26")
        XCTAssertNil(w["gen3"])
        w = ways(25, .soulSilver, today: later)
        XCTAssertEqual(Set(w.keys), ["gen4", "gen5"])

        // HOME: free between the newer games, but nothing leaves Legends: Z-A.
        w = ways(25, .scarlet)
        XCTAssertEqual(w["home"]?.canReturn, true)
        XCTAssertEqual(w["swsh"]?.canReturn, true)
        XCTAssertEqual(w["za"]?.canReturn, false)
        XCTAssertNil(w["letsGo"])
        XCTAssertEqual(Set(ways(25, .legendsZA).keys), ["homeZA"])
        XCTAssertEqual(ways(25, .legendsZA)["homeZA"]?.canReturn, true)

        // Let's Go: back from HOME, but not from another game.
        w = ways(25, .letsGoPikachu)
        XCTAssertEqual(w["homeLetsGo"]?.canReturn, true)
        XCTAssertEqual(w["swsh"]?.canReturn, false)

        // Only games that have the Pokémon: no Lechonk in Sword.
        w = ways(915, .scarlet)
        XCTAssertEqual(Set(w.keys), ["sv", "home"])
        XCTAssertEqual(ways(327, .brilliantDiamond)["home"], nil)
        XCTAssertNil(ways(290, .scarlet)["bdsp"])

        // FireRed on the Switch goes straight to HOME; a Pokémon from Ruby can't.
        w = ways(25, .fireRed)
        XCTAssertEqual(w["home"]?.via, [])
        XCTAssertEqual(w["home"]?.notes, ["Switch version only"])
        XCTAssertEqual(w["gen4"]?.via, ["Pal Park"])
        XCTAssertEqual(ways(25, .ruby)["home"]?.via.first, "Pal Park")
        XCTAssertEqual(ways(25, .soulSilver, .home).keys.contains("gen4"), false)
    }

    // MARK: Battle details

    func testDetails() {
        var d = CatchDetails()
        XCTAssertEqual(d.summary, "None")
        d.setIV(5, 40, max: 31)
        XCTAssertEqual(d.ivs, [-1, -1, -1, -1, -1, 31])
        XCTAssertEqual(d.iv(0), nil)
        d.setIV(5, nil, max: 31)
        XCTAssertTrue(d.isEmpty)
        for m in [1, 2, 3, 4, 5, 1] { d.setMove(d.moves.count, m) }
        XCTAssertEqual(d.moves, [1, 2, 3, 4])
        d.setMove(1, 9)
        d.setMove(0, nil)
        XCTAssertEqual(d.moves, [9, 3, 4])
        d.level = 50
        d.nature = "adamant"
        XCTAssertEqual(d.summary, "Lv. 50 · Adamant")
        XCTAssertEqual(Nature.all.count, 25)
        XCTAssertEqual(Nature.named("adamant")?.effect, "+Attack −Sp. Atk")
        XCTAssertEqual(Nature.all.filter { $0.effect.isEmpty }.map(\.id).sorted(), ["bashful", "docile", "hardy", "quirky", "serious"])
    }

    @MainActor func testDetailsInBackupAndSync() throws {
        let r = CaughtRecord(pokemonID: 25, game: .scarlet, method: nil)
        let plain = try Backup.encoder.encode(Backup(hunts: [], shinies: [r]).shinies[0])
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("\"level\""))
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("\"ivs\""))

        var draft = CatchDraft(r)
        draft.details = CatchDetails(level: 50, nature: "jolly", ability: 9, heldItem: 213, moves: [85, 98], ivs: [31, -1, 31, 31, 31, 0])
        draft.apply(to: r)
        XCTAssertEqual(draft.record()?.details, draft.details)
        let backup = try Backup.load(Backup(hunts: [], shinies: [r]).data())
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        try backup.restore(into: c.mainContext)
        XCTAssertEqual(try c.mainContext.fetch(FetchDescriptor<CaughtRecord>()).first?.details, draft.details)

        // An older app changes the notes and leaves the details out: they stay, without a question.
        let full = try Backup.encoder.encode(backup.shinies[0])
        var other = backup.shinies[0]
        (other.level, other.nature, other.ability, other.heldItem, other.moves, other.ivs) = (nil, nil, nil, nil, nil, nil)
        other.notes = "from the old app"
        let old = try Backup.encoder.encode(other)
        var a = SyncItem(kind: .record, id: r.id, version: ["A": 1], payload: full)
        try a.stamp(previous: plain)
        var b = SyncItem(kind: .record, id: r.id, version: ["B": 1], payload: old)
        try b.stamp(previous: full)
        let joined = try XCTUnwrap(a.joining(b)?.payload)
        let dto = try Backup.decoder.decode(Backup.ShinyDTO.self, from: joined)
        XCTAssertEqual(dto.level, 50)
        XCTAssertEqual(dto.moves, [85, 98])
        XCTAssertEqual(dto.notes, "from the old app")
    }
}
