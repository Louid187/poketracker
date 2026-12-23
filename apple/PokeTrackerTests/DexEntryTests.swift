import XCTest
@testable import PokeTracker

/// Dex entries from PokeAPI and the details added in 0.8.13. The texts here are made up.
final class DexEntryTests: XCTestCase {
    private var folder: URL!
    override func setUp() { folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func answer(_ list: [(version: String, language: String, text: String)]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["id": 1, "flavor_text_entries": list.map {
            ["flavor_text": $0.text, "language": ["name": $0.language, "url": ""], "version": ["name": $0.version, "url": ""]] as [String: Any]
        }])
    }

    func testRowsAndLanguages() throws {
        let e = try DexEntries(pokeAPI: answer([
            ("red", "en", "Old\ntext."), ("heartgold", "en", "Same."), ("soulsilver", "en", "Same."), ("scarlet", "en", "New."),
            ("x", "ja-hrkt", "あ\nい"), ("gold", "ja-hrkt", "あい"), ("scarlet", "de", "Neu."), ("something-new", "en", "Unknown game."),
        ]))
        XCTAssertEqual(e.rows("en").map(\.text), ["New.", "Same.", "Old text."])
        XCTAssertEqual(e.rows("en")[1].versions, ["heartgold", "soulsilver"])
        XCTAssertEqual(e.row("en", game: .heartGold)?.text, "Same.")
        XCTAssertEqual(e.row("en", game: .violet)?.text, "New.")
        XCTAssertEqual(e.languages.map(\.code), ["en", "de", "ja-hrkt"])
        XCTAssertEqual(e.language("de"), "de")
        XCTAssertEqual(e.language("ja"), "ja-hrkt")
        XCTAssertEqual(e.language("zh-Hans"), "en")
        XCTAssertNil(DexEntries(entries: []).language("en"))
        XCTAssertEqual(e.rows("ja-hrkt"), [DexEntries.Row(text: "あ\u{3000}い", versions: ["gold", "x"])])
    }

    func testEveryGameHasItsName() {
        XCTAssertEqual(DexEntries.version(.fireRed), "firered")
        XCTAssertEqual(DexEntries.version(.black2), "black-2")
        XCTAssertEqual(Set(DexEntries.versions).count, Game.allCases.count + 3)
        for g in Game.allCases { XCTAssertEqual(DexEntries.game(DexEntries.version(g)), g) }
        // Every language of the Pokémon names has one here.
        for l in PokemonNames.shared.languages { XCTAssertTrue(DexEntries.languages.contains { $0.code == l.code.lowercased() }, l.code) }
    }

    func testCleaning() {
        XCTAssertEqual(DexEntries.clean("One\ntwo\u{0C}three.", language: "en"), "One two three.")
        XCTAssertEqual(DexEntries.clean("Won\u{AD}\nder and well-\nknown.", language: "en"), "Wonder and well-known.")
        XCTAssertEqual(DexEntries.clean("一\n二", language: "zh-hans"), "一二")
    }

    @MainActor func testDownloadedOnceAndKept() async throws {
        var asked: [URL] = [], offline = true
        let data = try answer([("scarlet", "en", "New.")])
        let fetch: (URL) async throws -> Data = { url in
            asked.append(url)
            if offline { throw URLError(.notConnectedToInternet) }
            return data
        }
        let store = DexEntryStore(folder: folder, fetch: fetch)
        await store.load(387)
        XCTAssertNil(store.entries(387))
        XCTAssertEqual(store.failed, [387])
        offline = false
        await store.load(387)
        XCTAssertEqual(store.entries(387)?.rows("en").count, 1)
        XCTAssertTrue(store.failed.isEmpty)
        XCTAssertEqual(asked.last?.absoluteString, "https://pokeapi.co/api/v2/pokemon-species/387")
        offline = true
        let next = DexEntryStore(folder: folder, fetch: fetch)
        await next.load(387)
        XCTAssertEqual(next.entries(387), store.entries(387))
        XCTAssertEqual(asked.count, 2)
        next.deleteAll()
        XCTAssertFalse(next.hasFiles)
    }

    func testDetails() throws {
        let d = try XCTUnwrap(Facts.shared.details(387))
        XCTAssertEqual(d.growth, "Medium Slow")
        XCTAssertEqual(d.experience, 64)
        XCTAssertEqual(d.category, "Tiny Leaf Pokémon")
        XCTAssertEqual(d.feet, "1′ 4″")
        XCTAssertEqual(d.pounds, 22.5)
        for e in Pokedex.shared.entries {
            let d = try XCTUnwrap(Facts.shared.details(e.id), e.displayName)
            XCTAssertNotNil(d.growth, e.displayName); XCTAssertNotNil(d.experience, e.displayName); XCTAssertFalse(d.category?.isEmpty ?? true, e.displayName)
        }
        let names = PokemonNames.shared
        XCTAssertEqual(names.all(try XCTUnwrap(Pokedex.shared.entry(387))).count, 9)
        XCTAssertTrue(names.languages.allSatisfy { $0.categories?["387"]?.isEmpty == false })
    }
}
