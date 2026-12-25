import XCTest
@testable import PokeTracker

/// Plans made in the app: the route from tapped or filled places, and editing.
final class PlanMakerTests: XCTestCase {
    private func spot(_ place: String, _ id: Int, _ rate: Double, usual: Bool = true) -> PlanSpot {
        PlanSpot(place: place, pokemon: id, action: "catch", value: rate, rate: rate, isUsual: usual)
    }
    private var spots: [PlanSpot] {
        [spot("A", 16, 40), spot("A", 19, 10), spot("A", 41, 5), spot("B", 19, 50), spot("B", 74, 30), spot("C", 74, 60), spot("C", 95, 5, usual: false),
         spot("D", 95, 5), spot("D", 16, 1, usual: false)]
    }

    func testTapping() {
        var r = PlanRoute()
        r.toggle("A", in: spots); r.toggle("B", in: spots)
        XCTAssertEqual(r.stops.map { $0.spots.map(\.pokemon) }, [[16, 19, 41], [74]])   // Rattata is at A already
        XCTAssertEqual(r.number(of: "B"), 2)
        r.toggle("A", in: spots)   // Rattata goes to B, the others aren't there
        XCTAssertEqual(r.stops.map(\.place), ["B"])
        XCTAssertEqual(r.stops[0].spots.map(\.pokemon), [19, 74])
        let file = r.file(title: "T", game: .heartGold)
        XCTAssertEqual(file.gameChoices, [.heartGold, .soulSilver])
        XCTAssertEqual(file.steps[0].stops[0].items.map(\.pokemon), [19, 74])
    }

    func testFilling() {
        let few = PlanRoute.filled(.fewestPlaces, from: spots)
        XCTAssertEqual(few.stops.map(\.place), ["A", "B", "D"])
        XCTAssertEqual(few.pokemon, [16, 19, 41, 74, 95])
        let best = PlanRoute.filled(.bestRates, from: spots)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: best.stops.map { ($0.place, $0.spots.map(\.pokemon)) }), ["A": [16, 41], "B": [19], "C": [74], "D": [95]])
        XCTAssertEqual(best.stops.first?.place, "A")
    }

    func testSpots() throws {
        let json = #"{"game":"heartGold","methods":{"walk":{"name":"Walking","random":true},"gift":{"name":"Gift","random":false},"npc-trade":{"name":"Trade","random":false}},"conditions":{"swarm-yes":{"name":"During a swarm","group":"Swarm","default":false},"swarm-no":{"name":"No swarm","group":"Swarm","default":true}},"locations":[{"name":"Route 1","areas":[{"name":"","tables":[{"method":"walk","entries":[{"p":16,"min":2,"max":2,"s":1,"r":80},{"p":19,"min":2,"max":2,"s":2,"r":20,"c":["swarm-no"]},{"p":113,"min":2,"max":2,"s":2,"r":20,"c":["swarm-yes"]}]},{"method":"gift","entries":[{"p":133,"min":5,"max":5}]},{"method":"npc-trade","entries":[{"p":95,"min":5,"max":5},{"p":10091,"min":5,"max":5}]}]}]}]}"#
        let found = try JSONDecoder().decode(EncounterFile.self, from: Data(json.utf8)).spots(caught: [16])
        let by = Dictionary(uniqueKeysWithValues: found.map { ($0.pokemon, $0) })
        XCTAssertEqual(Set(by.keys), [19, 113, 133, 95, 10091])   // Alolan Rattata is a Pokémon of its own
        XCTAssertEqual(by[19]?.rate, 20)
        XCTAssertEqual([19, 113, 133, 95].map { by[$0]?.isUsual }, [true, false, true, false])
        XCTAssertEqual([133, 95].map { by[$0]?.action }, ["gift", "trade"])
    }

    func testEditing() throws {
        let file = PlanFile(title: "P", game: "soulSilver", allowedGames: ["HeartGold"], steps: [
            PlanStep(title: "Step 1: A", stops: [
                PlanStop(title: "Route 29", items: [PlanItem(pokemon: 16), PlanItem(pokemon: 132, role: "helper")], tasks: ["Buy balls", "Sleep"], sources: [PlanSource(url: "https://example.com")]),
                PlanStop(title: "Route 30", items: [PlanItem(pokemon: 19)]),
            ]),
            PlanStep(title: "B", stops: []),
        ])
        let checked: Set<String> = ["0.0.h1", "0.0.t1", "e6.X"]
        var d = PlanDraft(file, checked: checked)
        XCTAssertEqual(d.file, file)
        XCTAssertEqual(d.checked, checked)

        // Ticks go with their rows, and nothing empty is kept.
        let first = d.steps[0].stops[0].id
        d.move(stop: first, to: d.steps[0].stops[1].id)
        XCTAssertEqual(d.steps[0].stops.map(\.title), ["Route 30", "Route 29"])
        d.steps[0].stops[1].tasks.removeFirst()
        d.steps[0].stops[1].tasks.append(.init(text: " "))
        d.steps[1].stops.append(.init(title: ""))
        XCTAssertEqual(d.checked, ["0.1.h1", "0.1.t0", "e6.X"])
        XCTAssertEqual(d.file.steps[0].stops[1].tasks, ["Sleep"])
        XCTAssertEqual(d.file.steps[1].stops, [])

        d.move(stop: first, toStep: d.steps[1].id)
        d.step(stop: first, by: -1)   // past the empty stop, then into the step before
        d.step(stop: first, by: -1)
        XCTAssertEqual(d.steps[0].stops.map(\.title), ["Route 30", "Route 29"])
        let pidgey = d.steps[0].stops[1].items[0].id
        d.move(item: pidgey, toStop: d.steps[0].stops[0].id)
        d.move(item: pidgey, to: d.steps[0].stops[0].items[0].id)
        XCTAssertEqual(d.steps[0].stops.map { $0.items.map(\.value.pokemon) }, [[16, 19], [132]])
        XCTAssertEqual(d.checked, ["0.1.h0", "0.1.t0", "e6.X"])
    }
}
