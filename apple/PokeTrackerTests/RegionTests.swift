import XCTest
@testable import PokeTracker

@MainActor final class RegionTests: XCTestCase {
    func testEveryGameHasOneRegion() {
        let games = Region.allCases.flatMap(\.games)
        XCTAssertEqual(games.count, Set(games).count)
        XCTAssertEqual(Set(games), Set(EncounterStore.games))
    }

    func testTogether() {
        XCTAssertEqual(VersionPlaces.together([["a", "c"], ["a", "b", "c", "d"]]), ["a", "b", "c", "d"])
        XCTAssertEqual(VersionPlaces.together([["b"], ["a", "b"]]), ["a", "b"])
        XCTAssertEqual(VersionPlaces.together([[String]]()), [])
    }

    private func file(_ game: String, rate: Int, extra: String) throws -> EncounterFile {
        let json = """
        {"game":"\(game)","methods":{"walk":{"name":"Walking","random":true}},"conditions":{},"locations":[
        {"name":"Route 1","areas":[{"name":"","tables":[{"method":"walk","entries":[
        {"p":16,"min":2,"max":\(rate == 60 ? 4 : 5),"s":1,"r":\(rate)},{"p":19,"min":2,"max":3,"s":2,"r":20},{"p":\(extra),"min":2,"max":2,"s":3,"r":\(80 - rate)}]}]}]},
        {"name":"Only \(game)","areas":[{"name":"","tables":[]}]}]}
        """
        return try JSONDecoder().decode(EncounterFile.self, from: Data(json.utf8))
    }

    func testVersionsTogether() throws {
        let v = VersionPlaces(versions: [(.scarlet, try file("scarlet", rate: 60, extra: "10")), (.violet, try file("violet", rate: 50, extra: "13"))])
        XCTAssertEqual(v.places.map(\.name), ["Route 1", "Only violet", "Only scarlet"])
        XCTAssertEqual(v.places[0].games, [.scarlet, .violet])
        XCTAssertEqual(v.places[1].games, [.violet])
        let tables = v.tables(at: "Route 1", area: "")
        XCTAssertEqual(tables.count, 1)
        let rows = tables[0].rows(chosen: tables[0].defaultChoice)
        func row(_ id: Int) throws -> VersionPlaces.Row { try XCTUnwrap(rows.first { $0.pokemonID == id }) }
        XCTAssertEqual(rows.map(\.topRate), [60, 30, 20, 20], "best rate first")
        XCTAssertEqual(try row(16).rates.map(\.text), ["60 %", "50 %"])
        XCTAssertEqual(try row(16).levels, "Lv. 2–5")
        XCTAssertEqual(try row(19).rates.map(\.games), [[.scarlet, .violet]], "the same in both")
        XCTAssertEqual(try row(10).games, [.scarlet])
        XCTAssertEqual(try row(13).games, [.violet])
    }

    func testOtherConditions() throws {
        let json = """
        {"game":"diamond","methods":{"walk":{"name":"Walking","random":true}},
        "conditions":{"time-day":{"name":"During the day","group":"Time","default":true},"time-night":{"name":"At night","group":"Time","default":false}},
        "locations":[{"name":"Route 1","areas":[{"name":"","tables":[{"method":"walk","entries":[
        {"p":16,"min":2,"max":2,"s":1,"r":70},{"p":19,"min":2,"max":2,"s":2,"r":30,"c":["time-day"]},{"p":16,"min":3,"max":3,"s":2,"r":10,"c":["time-night"]},
        {"p":92,"min":4,"max":4,"s":3,"r":20,"c":["time-night"]}]}]}]}]}
        """
        let file = try JSONDecoder().decode(EncounterFile.self, from: Data(json.utf8))
        let table = try XCTUnwrap(VersionPlaces(versions: [(.diamond, file)]).tables(at: "Route 1", area: "").first)
        let day = table.all(chosen: table.defaultChoice)
        XCTAssertEqual(day.now.map(\.pokemonID), [16, 19])
        XCTAssertEqual(day.other.map(\.pokemonID), [92])
        XCTAssertEqual(day.other[0].rates.map(\.text), ["20 %"], "its rate at night")
        XCTAssertEqual(day.other[0].needs[0].needs.map(\.text), ["At night"])
        XCTAssertEqual(day.now[0].needs[0].needs, [])
        XCTAssertEqual(day.now[0].best.map(\.best.rate), [80], "more at night")
        let night = table.all(chosen: ["Time": "time-night"])
        XCTAssertEqual(night.now.map(\.pokemonID), [16, 92])
        XCTAssertEqual(night.other.map(\.pokemonID), [19])
        XCTAssertTrue(night.now[0].best.isEmpty, "already chosen")
    }

    func testNeedsByVersion() throws {
        func file(_ game: String, _ need: String) throws -> EncounterFile {
            try JSONDecoder().decode(EncounterFile.self, from: Data("""
            {"game":"\(game)","methods":{"walk":{"name":"Walking","random":true}},
            "conditions":{"radar-off":{"name":"Not using PokéRadar","group":"Poké Radar","default":true},"radar-on":{"name":"Using PokéRadar","group":"Poké Radar","default":false}},
            "locations":[{"name":"Route 1","areas":[{"name":"","tables":[{"method":"walk","entries":[
            {"p":16,"min":2,"max":2,"s":1,"r":90},{"p":79,"min":2,"max":2,"s":2,"r":10,"c":["\(need)"]},{"p":19,"min":2,"max":2,"s":2,"r":10,"c":["\(need == "radar-on" ? "radar-off" : "radar-on")"]}]}]}]}]}
            """.utf8))
        }
        let table = try XCTUnwrap(VersionPlaces(versions: [(.pearl, file("pearl", "radar-off")), (.platinum, file("platinum", "radar-on"))])
            .tables(at: "Route 1", area: "").first)
        let all = table.all(chosen: table.defaultChoice)
        XCTAssertEqual(all.now.first { $0.pokemonID == 79 }?.games, [.pearl])
        let other = try XCTUnwrap(all.other.first { $0.pokemonID == 79 })
        XCTAssertEqual(other.games, [.platinum])
        XCTAssertEqual(other.needs[0].needs.map(\.text), ["Using PokéRadar"])
    }

    func testLockedHere() {
        let locks = ShinyLocks.shared
        XCTAssertTrue(locks.isLocked(1003, in: .scarlet, encounterMethod: "static"), "Ting-Lu")
        XCTAssertTrue(locks.isLocked(10024, in: .sword, encounterMethod: "static"), "Keldeo's other form")
        XCTAssertTrue(locks.isLocked(10258, in: .scarlet, encounterMethod: "static"), "the Droopy Titan")
        XCTAssertFalse(locks.isLocked(79, in: .sword, encounterMethod: "static"), "only the Galarian Slowpoke")
        XCTAssertFalse(locks.isLocked(901, in: .scarlet, encounterMethod: "static"), "only Bloodmoon Ursaluna")
        XCTAssertFalse(locks.isLocked(978, in: .scarlet, encounterMethod: "overworld"), "a wild Tatsugiri, not the Titan")
        XCTAssertTrue(locks.isLocked(793, in: .sun, encounterMethod: "walk"), "Nihilego")
        XCTAssertFalse(locks.isLocked(25, in: .letsGoPikachu, encounterMethod: "overworld"), "only the partner is locked")
        XCTAssertEqual(locks.locks(999, in: .scarlet), ["Paldea"], "once, not per form")
    }

    func testShortMethods() throws {
        let names = Array(EncounterFile.shortMethods.values)
        XCTAssertEqual(names.count, Set(names).count, "two buttons with the same name")
        XCTAssertLessThanOrEqual(try XCTUnwrap(names.map(\.count).max()), 20)
    }

    func testShortNeeds() {
        XCTAssertEqual(["At night", "During the day", "Using PokéRadar", "Friday"].map(PlaceNeed.short), ["Night", "Day", "PokéRadar", "Friday"])
        XCTAssertEqual(["In the morning or during the day", "During foggy weather or during overcast weather", "Enter the Hall of Fame", "At least 8 Water block points placed"].map(PlaceNeed.short),
                       ["Morning or day", "Foggy or overcast", "Hall of Fame", "At least 8 Water block points placed"])
        XCTAssertEqual(PlaceNeed.icon("Time", "At night"), "moon.fill")
        XCTAssertEqual(PlaceNeed.icon("Time", "In the morning or at night"), "clock.fill")
    }
}
