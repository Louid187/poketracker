import XCTest
@testable import PokeTracker

/// Events running now (0.8.9).
final class RunningEventTests: XCTestCase {
    private func day(_ s: String) -> Date { ISO8601DateFormatter().date(from: "\(s)T12:00:00Z")! }

    func testEveryItemIsUsable() {
        let all = RunningEvents.shared.all
        XCTAssertFalse(all.isEmpty)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        for i in all {
            XCTAssertLessThan(i.start, i.end, i.id)
            XCTAssertEqual(i.gameList.count, i.games.count, i.id)
            XCTAssertFalse(i.id.contains(","), i.id)
            if let p = i.pokemon { XCTAssertNotNil(Pokedex.shared.entry(p), i.id) }
            if let e = i.event {
                XCTAssertEqual(EventList.shared.event(e)?.pokemon, i.pokemon, i.id)
                XCTAssertEqual(EventList.shared.event(e)?.shiny, i.isShiny, i.id)
            }
        }
    }

    func testOpenOnes() {
        let list = RunningEvents(data: Data("""
        {"version": 1, "items": [
          {"id": "b", "title": "B", "games": ["scarlet"], "how": "", "start": "2026-12-01T00:00:00Z", "end": "2026-12-20T23:59:00Z"},
          {"id": "a", "title": "A", "games": ["scarlet"], "event": "e1", "how": "", "start": "2026-12-01T00:00:00Z", "end": "2026-12-10T23:59:00Z"},
          {"id": "c", "title": "C", "games": ["violet"], "how": "", "start": "2026-12-01T00:00:00Z", "end": "2026-12-30T23:59:00Z"}]}
        """.utf8))
        func open(_ now: String, games: Set<Game> = [.scarlet], got: Set<String> = [], dismissed: Set<String> = []) -> [String] {
            list.open(games: games, got: got, dismissed: dismissed, now: day(now)).map(\.id)
        }
        XCTAssertEqual(open("2026-12-05"), ["a", "b"])
        XCTAssertEqual(open("2026-12-10"), ["a", "b"])
        XCTAssertEqual(open("2026-12-11"), ["b"])
        XCTAssertEqual(open("2026-11-30"), [])
        XCTAssertEqual(open("2026-12-05", got: ["a"]), ["b"])
        XCTAssertEqual(open("2026-12-05", dismissed: ["b"]), ["a"])
        XCTAssertEqual(open("2026-12-25", games: [.scarlet, .violet]), ["c"])
        XCTAssertEqual(open("2026-12-05", games: []), [])
        let linked = CaughtRecord(pokemonID: 1, isShiny: false, game: .scarlet, method: nil)
        let raids = RunningEvents(data: Data("""
        {"items": [{"id": "r", "title": "R", "games": ["scarlet"], "pokemon": 1009, "how": "", "start": "2026-12-01T00:00:00Z", "end": "2026-12-20T23:59:00Z"},
                   {"id": "g", "title": "G", "games": ["scarlet"], "pokemon": 1, "event": "e1", "how": "", "start": "2026-12-01T00:00:00Z", "end": "2026-12-20T23:59:00Z"}]}
        """.utf8))
        XCTAssertEqual(raids.got([linked], now: day("2026-12-05")), [])
        linked.event = "e1"
        let raid = CaughtRecord(pokemonID: 1009, isShiny: false, game: .scarlet, method: nil)
        let elsewhere = CaughtRecord(pokemonID: 1009, isShiny: false, game: .violet, method: nil)
        XCTAssertEqual(raids.got([linked, elsewhere], now: day("2026-12-05")), ["g"])
        XCTAssertEqual(raids.got([linked, raid], now: day("2026-12-05")), ["r", "g"])
        XCTAssertEqual(RunningEvents.adding(["b"], to: "a"), "a,b")
    }

    func testReminder() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let item = RunningEvents(data: Data(#"{"items": [{"id": "a", "title": "A", "games": [], "how": "", "start": "2026-12-01T00:00:00Z", "end": "2026-12-20T23:59:00Z"}]}"#.utf8)).all[0]
        XCTAssertEqual(EventReminder.date(item, calendar: calendar), ISO8601DateFormatter().date(from: "2026-12-18T18:00:00Z"))
    }
}
