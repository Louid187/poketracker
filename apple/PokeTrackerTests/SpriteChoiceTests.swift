import XCTest
@testable import PokeTracker

/// The large sprite view: normal or shiny, male or female, and comparing either pair.
final class SpriteChoiceTests: XCTestCase {
    private func entry(_ id: Int) -> PokemonEntry { Pokedex.shared.entry(id)! }
    private func shown(_ c: SpriteChoice) -> [String] { c.sprites.map { "\($0.id)\($0.shiny ? "*" : "")" } }

    func testOnlyOnePairIsCompared() {
        let unfezant = entry(521), female = FormList.shared.slot(521, form: nil, gender: .female)
        var c = SpriteChoice(entry: unfezant, shiny: true)
        XCTAssertEqual(shown(c), ["521*"])
        c.setGender(.second)
        XCTAssertEqual(shown(c), ["\(female)*"])
        c.setColor(.compare)
        XCTAssertEqual(shown(c), ["\(female)", "\(female)*"])
        // Comparing genders goes back to shiny, where it was.
        c.setGender(.compare)
        XCTAssertEqual(shown(c), ["521*", "\(female)*"])
        c.setColor(.first)
        XCTAssertEqual(shown(c), ["521", "\(female)"])
        c.setColor(.compare)
        XCTAssertEqual(shown(c), ["\(female)", "\(female)*"])
    }

    func testOneCompareButton() {
        let female = FormList.shared.slot(521, form: nil, gender: .female)
        var c = SpriteChoice(entry: entry(521), shiny: true)
        c.setGender(.second)
        c.compared = .colors
        XCTAssertEqual(shown(c), ["\(female)", "\(female)*"])
        c.compared = .genders
        XCTAssertEqual(shown(c), ["521*", "\(female)*"])
        c.compared = nil
        XCTAssertEqual(shown(c), ["\(female)*"])
        // Nothing to compare without two genders.
        var bulbasaur = SpriteChoice(entry: entry(1), shiny: false)
        bulbasaur.compared = .genders
        XCTAssertNil(bulbasaur.compared)
    }

    func testWhoHasTwoGenders() {
        XCTAssertNil(SpriteChoice.pair(of: entry(1)))
        let meowstic = SpriteChoice(entry: entry(10025), shiny: false)
        XCTAssertEqual(meowstic.pair?.male, 678)
        XCTAssertEqual(shown(meowstic), ["10025"])
        // Opened on the female of a Pokémon.
        let slot = FormList.shared.entry(FormList.shared.slot(521, form: nil, gender: .female), of: entry(521))!
        XCTAssertEqual(SpriteChoice(entry: slot, shiny: false).gender, .second)
        // A form of a Pokémon keeps its own sprite.
        XCTAssertNil(SpriteChoice.pair(of: entry(10100)))
    }

    func testOpensAsItWasLeft() {
        XCTAssertEqual(SpriteChoice(entry: entry(521), shiny: false, compare: true, compareGenders: true).gender, .compare)
        // Without two genders it compares normal and shiny.
        XCTAssertEqual(SpriteChoice(entry: entry(1), shiny: false, compare: true, compareGenders: true).color, .compare)
    }
}
