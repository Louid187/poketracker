import XCTest
@testable import PokeTracker

final class SaveFileTests: XCTestCase {
    private func parts(_ game: Game, _ goal: DexGoal) -> [DexPart] {
        DexPart.parts(DexGoals.shared.dex(for: game, goal: goal)!, shows: { _ in true }, has: { $0 == 152 })
    }

    func testRegionalDexInFifties() {
        let p = parts(.soulSilver, .regional)
        XCTAssertEqual(p.map(\.total), [50, 50, 50, 50, 50, 6])
        XCTAssertEqual(p.first?.name, "001 – 050")
        XCTAssertEqual(p.first?.have, 1)
        XCTAssertEqual(p.last?.name, "251 – 256")
    }

    func testNationalDexByRegion() {
        let p = parts(.soulSilver, .national)
        XCTAssertEqual(p.map(\.name), ["Kanto", "Johto", "Hoenn", "Sinnoh"])
        XCTAssertEqual(p.map(\.total), [151, 100, 135, 107])
    }

    func testDexWithSeveralParts() {
        let p = parts(.scarlet, .regional), dex = DexGoals.shared.dex(for: .scarlet, goal: .regional)!
        XCTAssertEqual(p.map(\.name), ["Paldea", "Kitakami", "Blueberry"])
        XCTAssertEqual(p.flatMap(\.places), dex.species)
    }

    func testShownAsItsRegion() throws {
        let p = GameProfile(game: .soulSilver, name: "")
        XCTAssertEqual(p.cover, 249)
        XCTAssertEqual(p.displayName, "SoulSilver")
        XCTAssertNil(Backup.ProfileDTO(p).asRegion)
        p.asRegionRaw = true
        XCTAssertEqual(p.cover, 251)
        XCTAssertEqual(p.displayName, "Johto")
        XCTAssertEqual(p.game, .soulSilver)
        p.name = "My Johto"
        XCTAssertEqual(p.displayName, "My Johto")

        let other = GameProfile(game: .soulSilver, name: "")
        Backup.ProfileDTO(p).apply(to: other)
        XCTAssertEqual(other.region, .johto)
        // An older app leaves it out: nothing is lost.
        var old = Backup.ProfileDTO(p)
        old.asRegion = nil
        old.apply(to: other)
        XCTAssertEqual(other.region, .johto)

        for game in RegionalDexes.shared.games {
            let p = GameProfile(game: game, name: "")
            p.asRegionRaw = true
            XCTAssertNotNil(p.region, game.name)
            XCTAssertNotNil(p.cover.flatMap(Pokedex.shared.entry), game.name)
        }
    }

    func testOwnPokemonOnTop() {
        let p = GameProfile(game: .soulSilver, name: "")
        XCTAssertNil(Backup.ProfileDTO(p).cover)
        var v = ProfileValues(p)
        v.ownCover = 157
        v.asRegion = true
        v.apply(to: p)
        XCTAssertEqual(p.cover, 157)
        let other = GameProfile(game: .soulSilver, name: "")
        Backup.ProfileDTO(p).apply(to: other)
        XCTAssertEqual(other.cover, 157)
        // Back to the usual one also has to reach the other devices.
        v = ProfileValues(p)
        v.ownCover = nil
        v.apply(to: p)
        XCTAssertEqual(p.cover, 251)
        Backup.ProfileDTO(p).apply(to: other)
        XCTAssertEqual(other.cover, 251)
        // An untouched form leaves nothing behind.
        let new = GameProfile(game: .soulSilver, name: "")
        ProfileValues(new).apply(to: new)
        XCTAssertNil(new.coverRaw)
        XCTAssertNil(new.asRegionRaw)
        XCTAssertNil(Backup.ProfileDTO(new).trainer)
    }

    func testBestPlace() throws {
        let file = try JSONDecoder().decode(EncounterFile.self, from: Data(contentsOf: XCTUnwrap(Self.data("encounters/soulSilver.json"))))
        let missing = Array(1...251)
        let best = try XCTUnwrap(file.bestPlace(missing, in: file.speciesByLocation()))
        XCTAssertNotEqual(best.name, "Johto Safari Zone")
        XCTAssertGreaterThanOrEqual(best.count, best.top.count)
        XCTAssertEqual(best.top.compactMap(\.rate), best.top.compactMap(\.rate).sorted(by: >))
        XCTAssertNil(file.bestPlace([], in: file.speciesByLocation()))
        XCTAssertNotNil(file.commonest(98)?.rate)
        XCTAssertNil(file.commonest(1000))
    }

    private static func data(_ name: String) -> URL? {
        URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "shared/data/\(name)")
    }

    func testMachinePlaces() throws {
        let data = try JSONDecoder().decode(ItemPlaces.self, from: Data("""
        {"items": {}, "machines": {
          "TM01": {"m": 264, "l": ["Cianwood City (Chuck)"]},
          "TM14": {"m": 59, "l": ["Department Store (5,500 ₽)"]},
          "TM15": {"m": 63, "l": ["Department Store (7,500 ₽)", "Cianwood City"]},
          "TM16": {"m": 113, "s": ["Craft: 400 LP"]},
          "TM17": {"m": 182, "l": ["Department Store"], "s": ["Craft: 400 LP", "Market (32 B.P.)"]}}}
        """.utf8))
        let groups = MachinePlace.groups(data.machineNames, data)
        XCTAssertEqual(groups.map(\.name), ["Department Store", "Cianwood City", "TM Machine", "Market"])
        XCTAssertEqual(groups.map(\.isShop), [true, false, true, true])
        XCTAssertEqual(groups[0].rows.map(\.name), ["TM14", "TM15", "TM17"])
        XCTAssertEqual(groups[1].rows.map(\.detail), ["Chuck", nil])
        XCTAssertEqual(MachinePlace.text(data.machines["TM15"]!), "Department Store · Cianwood City")
    }
}
