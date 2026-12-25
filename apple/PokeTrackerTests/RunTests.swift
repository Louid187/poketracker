import XCTest
@testable import PokeTracker

final class RunTests: XCTestCase {
    private func made(_ kind: Run.Kind = .nuzlocke, _ places: String...) -> Run {
        var r = Run.new(kind)
        for p in places { r.save(Run.Encounter(place: p, pokemon: 16), inTeam: true) }
        return r
    }

    func testTeamHoldsSixOfTheLiving() {
        var r = made(.nuzlocke, "Route 29", "Route 30", "Route 31", "Route 32", "Route 33", "Route 34", "Route 35")
        XCTAssertEqual(r.inTeam.count, 6)
        XCTAssertEqual(r.inBox.map(\.place), ["Route 35"])
        // A lost one makes room.
        r.lose(r.encounters[0].id, Run.Loss(name: "Falkner", level: 9))
        XCTAssertEqual([r.alive.count, r.graveyard.count, r.inTeam.count], [6, 1, 5])
        XCTAssertEqual(r.graveyard[0].lost?.text, "Lost to Falkner, Lv. 9")
        r.setTeam(r.encounters[6].id, true)
        XCTAssertEqual(r.inTeam.last?.place, "Route 35")
        // The dead can't join.
        r.setTeam(r.encounters[0].id, true)
        XCTAssertFalse(r.team.contains(r.encounters[0].id))
        r.lose(r.encounters[0].id, nil)
        XCTAssertEqual(r.inBox.map(\.place), ["Route 29"])
        r.remove(r.encounters[1].id)
        XCTAssertEqual([r.encounters.count, r.team.count], [6, 5])
    }

    func testMissedHalfBreaksThePair() {
        var r = made(.soulLink, "Route 29")
        XCTAssertEqual(r.alive.count, 1)
        r.encounters[0].partner = Run.Side(result: .missed, pokemon: 19)
        XCTAssertEqual([r.alive.count, r.inTeam.count, r.graveyard.count], [0, 0, 0])
        // Alone it would be fine.
        r.kind = .nuzlocke
        XCTAssertEqual(r.alive.count, 1)
    }

    func testNextPlace() {
        let all = ["New Bark Town", "Route 29", "Route 30", "Route 31", "Union Cave"]
        XCTAssertNil(made(.nuzlocke, "New Bark Town").nextPlace(in: all))
        XCTAssertEqual(made(.nuzlocke, "Route 29", "Union Cave").nextPlace(in: all), "Route 30")
        XCTAssertNil(made(.nuzlocke, "Route 30", "Route 29").nextPlace(in: all))
        XCTAssertNil(made(.nuzlocke, "Route 31").nextPlace(in: all))
    }

    func testDuplicatesCountTheFamily() {
        // Pidgeotto: Pidgey to Pidgeot. Flareon: Eevee and all of its evolutions.
        XCTAssertEqual(Run.families(of: [17]), [16, 17, 18])
        XCTAssertTrue(Run.families(of: [136]).isSuperset(of: [133, 134, 135, 136, 196, 700]))
        XCTAssertEqual(Run.families(of: []), [])
    }

    func testRules() {
        var r = made()
        XCTAssertEqual(r.rulesOn, 5)
        r.cap = 17
        XCTAssertNil(r.levelCap)
        r.set(.levelCap, true)
        XCTAssertEqual(r.levelCap, 17)
        // Only for two players.
        r.set(.types, true)
        XCTAssertEqual(r.rulesOn, 6)
        r.kind = .soulLink
        XCTAssertEqual(r.rulesOn, 7)
    }

    func testBackupAndDeleting() throws {
        let p = GameProfile(game: .soulSilver, name: ""), other = GameProfile(game: .soulSilver, name: "")
        XCTAssertNil(Backup.ProfileDTO(p).run)
        var r = made(.soulLink, "Route 29", "Route 30")
        r.partner = Run.Partner(name: "Alex", game: "heartGold")
        r.encounters[0].partner = Run.Side(pokemon: 19, nickname: "Nibbles", level: 4)
        r.lose(r.encounters[1].id, Run.Loss(to: .wild))
        p.run = r
        XCTAssertEqual(p.title(of: r), "Soul Link")
        let data = try Backup(hunts: [], shinies: [], profiles: [p]).data()
        try XCTUnwrap(Backup.load(data).profiles?.first).apply(to: other)
        XCTAssertEqual(other.run, r)
        // An older app leaves it out: nothing is lost.
        var old = Backup.ProfileDTO(p)
        old.run = nil
        old.apply(to: other)
        XCTAssertEqual(other.run, r)
        // A deleted run is deleted on the other device too.
        p.run = nil
        Backup.ProfileDTO(p).apply(to: other)
        XCTAssertNil(other.run)
        XCTAssertEqual(other.savedRun, Run())
        // A save file that never had one stays as it is.
        let new = GameProfile(game: .soulSilver, name: "")
        new.run = nil
        XCTAssertNil(new.savedRun)
    }

    func testWaysAtAPlace() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "shared/data/encounters/soulSilver.json")
        let file = try JSONDecoder().decode(EncounterFile.self, from: Data(contentsOf: url))
        let ways = file.ways(at: "Route 29")
        XCTAssertEqual(ways.first?.name, "Walking")
        let rates = try XCTUnwrap(ways.first).pokemon.map { $0.rate ?? 101 }
        XCTAssertEqual(rates, rates.sorted(by: >))
        XCTAssertTrue(ways[0].pokemon.contains { $0.id == 16 })
        XCTAssertEqual(file.ways(at: "Nowhere"), [])
    }
}
