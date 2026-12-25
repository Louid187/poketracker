import XCTest
@testable import PokeTracker

final class TermsTests: XCTestCase {
    func testEveryLanguageHasTheNames() {
        XCTAssertEqual(Terms.languages.map(\.code), PokemonNames.shared.languages.map(\.code))
        for l in Terms.languages {
            for m in Facts.shared.moves { XCTAssertNotNil(l.moves[String(m.id)], "\(l.code) \(m.english)") }
            for i in Items.shared.all { XCTAssertNotNil(l.items[String(i.id)], "\(l.code) \(i.english)") }
            for n in Nature.all { XCTAssertNotNil(l.natures[n.id], "\(l.code) \(n.english)") }
            XCTAssertEqual(l.types.count, 18)
            XCTAssertEqual(l.stats.count, 6)
            XCTAssertEqual(l.characteristics?.map(\.count), Array(repeating: 5, count: 6))
        }
    }

    func testPlacesAndSteps() throws {
        let de = try XCTUnwrap(Terms.language("de")), es = try XCTUnwrap(Terms.language("es"))
        XCTAssertEqual(Terms.place("Abandoned Ship (Room 1)", in: de), "Schiffswrack (Room 1)")
        XCTAssertEqual(Terms.place("Route 220", in: es), "Ruta 220")
        XCTAssertEqual(Terms.place("Somewhere", in: de), "Somewhere")
        XCTAssertEqual(Terms.step("Use Fire Stone", in: de), "Use Feuerstein")
        XCTAssertEqual(Terms.step("Level up holding Oval Stone during the day", in: de), "Level up holding \(de.items["110"]!) during the day")
        XCTAssertEqual(Terms.step("Level 16", in: de), "Level 16")
        XCTAssertEqual(Terms.step("Use Fire Stone", in: nil), "Use Fire Stone")
    }

    func testSearchInOtherLanguages() {
        let all = GlobalSearch.facts(places: [:])
        for (text, kind, language) in [("Donnerblitz", GlobalSearch.Kind.moves, "Deutsch"), ("ハイパーボール", .items, "日本語"), ("Hyperball", .items, "Deutsch"),
                                       ("10まんボルト", .moves, "日本語")] {
            let best = GlobalSearch.find(text, in: all).best
            XCTAssertEqual(best?.kind, kind, text)
            XCTAssertEqual(best?.language, language, text)
        }
        let start = Date()
        _ = GlobalSearch.find("thunder", in: all)
        let time = Date().timeIntervalSince(start)
        print("SEARCH", all.count, time)
        XCTAssertLessThan(time, 1)
    }

    func testGameTexts() throws {
        let json = """
        {"flavor_text_entries":[{"flavor_text":"old","language":{"name":"de"}},{"flavor_text":"new\\ntext","language":{"name":"de"}},{"text":"item","language":{"name":"fr"}}]}
        """
        XCTAssertEqual(try GameTexts.read(Data(json.utf8)), ["de": "new text", "fr": "item"])
    }
}
