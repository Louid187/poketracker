import XCTest
@testable import PokeTracker

/// Every form on its Pokémon's page (0.8.15).
final class DexFormTests: XCTestCase {
    private let dex = Pokedex.shared
    private let forms = DexForms.shared

    func testEveryFormIsComplete() {
        XCTAssertEqual(forms.all.count, 162)
        XCTAssertEqual(forms.all.count { $0.kind == .mega }, 97)
        XCTAssertEqual(Set(forms.all.map(\.id)).count, forms.all.count)
        XCTAssertTrue(Set(forms.all.map(\.id)).isDisjoint(with: dex.entries.map(\.id)))
        for f in forms.all {
            XCTAssertEqual(dex.owned(f).dex, f.dex, f.englishName)
            XCTAssertFalse(dex.owned(f).isPassing)
            XCTAssertEqual(Facts.shared.stats(f.id).count, 6, f.englishName)
            // PokeAPI doesn't have the abilities of these yet: Zygarde, Darkrai, both Magearna, Zeraora.
            XCTAssertEqual(Facts.shared.abilities(f.id).isEmpty, [10301, 10312, 10317, 10318, 10319].contains(f.id), f.englishName)
            XCTAssertNotNil(Facts.shared.details(f.id), f.englishName)
            XCTAssertEqual(Facts.shared.learnsetID(f), Facts.shared.learnsetID(dex.owned(f)))
        }
        XCTAssertEqual(dex.entry(10178)?.of, 10177)
        XCTAssertEqual(dex.entry(10296)?.of, 10061)
        XCTAssertEqual(dex.name(10034), "Mega Charizard X")
        XCTAssertEqual(Facts.shared.types(dex.entry(10034)!), ["fire", "dragon"])
    }

    func testLooks() {
        XCTAssertEqual(dex.looks(of: 6).map(\.id), [6, 10034, 10035, 10196])
        XCTAssertEqual(dex.looks(of: 1).count, 1)
        XCTAssertTrue(dex.looks(of: 37).map(\.id).contains(10103))
    }

    /// They never count as something to own.
    func testNotCollected() {
        XCTAssertFalse(dex.entries.contains(where: \.isPassing))
        XCTAssertFalse(FormSlots(forms: true, genders: true).entries.contains(where: \.isPassing))
        var f = DexFilter()
        f.status = .missing
        XCTAssertFalse(f.entries(dex.entries + forms.all, caught: [], shiny: []).contains(where: \.isPassing))
    }

    func testListIsGrouped() {
        let rows = DexRow.rows(dex.entries + forms.all)
        XCTAssertEqual(rows.count, 1025)
        XCTAssertTrue(rows.allSatisfy { $0.entry.id == dex.base(of: $0.id)?.id })
        XCTAssertEqual(rows[5].forms, 4)
        XCTAssertEqual(DexRow.rows(dex.search("mega charizard", in: dex.entries + forms.all)).map(\.entry.id), [10034])
        XCTAssertEqual(DexRow.rows(dex.search("Alolan Vulpix") + dex.search("Vulpix (Alolan)")).map(\.entry.id), [10103])
        var f = DexFilter()
        f.types = ["dragon"]
        XCTAssertEqual(DexRow.rows(f.entries(dex.entries + forms.all, caught: [], shiny: [])).first { $0.id == 6 }?.entry.id, 10034)
        f.includeForms = false
        XCTAssertNil(DexRow.rows(f.entries(dex.entries + forms.all, caught: [], shiny: [])).first { $0.id == 6 })
    }

    /// Given away, so they neither evolve nor come from evolving.
    func testGiftsDontEvolve() {
        XCTAssertTrue(dex.evolutions(of: 10061).isEmpty)
        XCTAssertTrue(dex.earlierStages(of: 10094).isEmpty)
        XCTAssertFalse(Evolutions.shared.canEvolve(10061))
        XCTAssertFalse(dex.evolutions(of: 669).contains { $0.id == 10061 })
        XCTAssertEqual(Evolutions.shared.targets(of: 172, in: nil).map(\.id).filter { $0 != 25 && dex.entry($0)?.dex == 25 }, [])
        XCTAssertEqual(Set(Evolutions.shared.targets(of: 206, in: nil).map(\.id)), [982, 10255])
        XCTAssertEqual(Evolutions.shared.targets(of: 10263, in: nil).map(\.id), [1000])
        XCTAssertTrue(ShinyLocks.shared.neverShiny(10094) && ShinyLocks.shared.neverShiny(10061))
    }

    func testSprites() {
        XCTAssertTrue(SpriteStyle.home.remoteURL(id: 10094, shiny: true).path.hasSuffix("sprites/pokemon/shiny/10094.png"))
        XCTAssertTrue(SpriteStyle.home.remoteURL(id: 10094, shiny: false).path.hasSuffix("other/home/10094.png"))
        XCTAssertTrue(SpriteStyle.home.remoteURL(id: 10080, shiny: false).path.hasSuffix("sprites/pokemon/10080.png"))
        XCTAssertTrue(SpriteStyle.home.remoteURL(id: 100421, shiny: true).path.hasSuffix("home/shiny/421-sunshine.png"))
        XCTAssertTrue(SpriteStyle.blackWhiteMoving.remoteURL(id: 10034, shiny: true).path.hasSuffix("animated/shiny/10034.gif"))
    }

    func testNames() {
        XCTAssertEqual(dex.entry(10181)?.englishName, "Zygarde (10%)")
        XCTAssertEqual(PokemonEntry.shortForm("Therian Forme"), "Therian")
        XCTAssertEqual(PokemonEntry.shortForm("Alolan Form"), "Alolan")
        let names = PokemonNames(defaults: UserDefaults(suiteName: "DexFormTests")!)
        names.code = "de"
        XCTAssertEqual(names.name(dex.entry(10034)!), "Mega-Glurak X")
        names.code = "es"
        XCTAssertEqual(names.name(dex.entry(10034)!), "Charizard (Mega X)")
        names.code = PokemonNames.english
    }
}
