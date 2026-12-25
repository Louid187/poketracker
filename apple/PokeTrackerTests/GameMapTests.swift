import XCTest
@testable import PokeTracker

final class GameMapTests: XCTestCase {
    private func map(_ id: String, name: String = "Route 1", rows: [String] = ["1gG", "wG.", "111"], folder: String? = nil, wild: Bool = false,
                     doors: String = "", things: String = "", zones: String = "", place: String? = "Route 1") throws -> GameMap {
        let list = rows.map { "\"\($0)\"" }.joined(separator: ",")
        let json = """
        {"format":1,"id":"\(id)","name":"\(name)","width":\(rows[0].count),"depth":\(rows.count),
         \(folder.map { "\"folder\":\"\($0)\"," } ?? "") \(place.map { "\"place\":\"\($0)\",\"area\":\"\"," } ?? "")
         "layers":[{"id":"L","name":"Ground","height":0,"color":1,"wild":\(wild),"rows":[\(list)]}],
         "doors":[\(doors)],"things":[\(things)],"zones":[\(zones)]}
        """
        return try JSONDecoder().decode(GameMap.self, from: Data(json.utf8))
    }

    private func encounters() throws -> EncounterFile {
        let json = """
        {"game":"fireRed","methods":{"walk":{"name":"Walking","random":true},"surf":{"name":"Surfing","random":true},"gift":{"name":"Gift","random":false}},
         "conditions":{},"locations":[
          {"name":"Route 1","areas":[{"name":"","tables":[
            {"method":"walk","entries":[{"p":16,"min":2,"max":4,"s":1,"r":60},{"p":19,"min":2,"max":4,"s":2,"r":40}]},
            {"method":"surf","entries":[{"p":72,"min":5,"max":10,"s":1,"r":100}]},
            {"method":"gift","entries":[{"p":1,"min":5,"max":5},{"p":4,"min":5,"max":5}]}]}]},
          {"name":"Cave","areas":[{"name":"","tables":[{"method":"walk","entries":[{"p":41,"min":7,"max":9,"s":1,"r":100}]}]}]}]}
        """
        return try JSONDecoder().decode(EncounterFile.self, from: Data(json.utf8))
    }

    func testWildSpots() throws {
        // A tree in the tall grass: nothing appears there.
        let tree = #"{"id":"t","kind":"tree","layer":"L","x":1,"y":1}"#
        let wild = MapWild(try map("a", things: tree), game: .fireRed, file: try encounters())
        XCTAssertEqual(wild.tables.map { $0.table.parts[0].table.method }, ["walk", "surf"])
        XCTAssertEqual(wild.tables[0].spots["L"], [.init(x: 2, y: 0)])
        XCTAssertEqual(wild.tables[0].rows.map(\.pokemonID), [16, 19])
        XCTAssertEqual(wild.tables[0].rows[0].topRate, 60, accuracy: 0.01)
        XCTAssertEqual(wild.tables[1].spots["L"], [.init(x: 0, y: 1)])
    }

    func testCaveFloorAndZone() throws {
        // Every bit of floor counts, water doesn't; the zone has its own Pokémon.
        let zone = #"{"id":"z","layer":"L","place":"Cave","area":"","runs":[[2,0,1]]}"#
        let wild = MapWild(try map("a", rows: ["11w", "111", "111"], wild: true, zones: zone), game: .fireRed, file: try encounters())
        let walks = wild.tables.filter { $0.table.parts[0].table.method == "walk" }
        XCTAssertEqual(walks.count, 2)
        XCTAssertEqual(walks[0].spots["L"]?.count, 6)
        XCTAssertEqual(walks[1].spots["L"], [.init(x: 0, y: 2), .init(x: 1, y: 2)])
        XCTAssertEqual(walks[1].rows.map(\.pokemonID), [41])
    }

    func testGiftsAndGames() throws {
        let gift = #"{"id":"g","kind":"gift","layer":"L","x":0,"y":0,"entry":{"place":"Route 1","area":"","method":"gift","p":4}}"#
        // Only that gift, and not the tables of the town around the house.
        let house = MapWild(try map("a", things: gift, place: nil), game: .fireRed, file: try encounters())
        XCTAssertEqual(house.tables.count, 1)
        XCTAssertEqual(house.tables[0].rows.map(\.pokemonID), [4])
        XCTAssertEqual(house.tables[0].spots(of: 4), ["L": [.init(x: 0, y: 0)]])
        let other = gift.replacingOccurrences(of: #""x":0"#, with: #""only":["leafGreen"],"x":0"#)
        XCTAssertTrue(MapWild(try map("a", things: other, place: nil), game: .fireRed, file: try encounters()).tables.isEmpty)
    }

    func testBook() throws {
        func folder(_ id: String, _ name: String, _ parent: String?, _ games: String = "null") throws -> MapFolder {
            try JSONDecoder().decode(MapFolder.self, from: Data(#"{"id":"\#(id)","name":"\#(name)","parent":\#(parent.map { "\"\($0)\"" } ?? "null"),"games":\#(games)}"#.utf8))
        }
        let folders = [try folder("root", "FireRed", nil, #"["fireRed","leafGreen"]"#), try folder("kanto", "Kanto", "root"), try folder("moon", "Mt. Moon", "kanto"), try folder("sevii", "Sevii Islands", "root")]
        let out = #"{"id":"d1","kind":"Cave Entrance","letter":"A","layer":"L","x":0,"y":0,"to":"d2"}"#
        let back = #"{"id":"d2","kind":"Map Edge","letter":"A","layer":"L","x":2,"y":2,"to":"d1"},{"id":"d3","kind":"Ladder","letter":"B","layer":"L","x":1,"y":2,"to":"gone"}"#
        let route = try map("r", folder: "kanto", doors: out), first = try map("f1", name: "1F", folder: "moon", doors: back)
        let book = MapBook(maps: [try map("b1", name: "B1F", folder: "moon"), first, try map("f2", name: "2F", folder: "moon"), route,
                                  try map("lost", folder: "deleted")], folders: folders)
        XCTAssertEqual(book.maps(in: "moon").map(\.name), ["2F", "1F", "B1F"])
        XCTAssertEqual(book.games("moon"), [.fireRed, .leafGreen])
        XCTAssertEqual(book.starts.map(\.folder.id), ["root"], "one entry per game")
        XCTAssertEqual(book.regions(folders[0]).map(\.id), ["kanto"], "only regions with maps")
        XCTAssertEqual(book.starts[0].games, [.fireRed, .leafGreen])
        XCTAssertEqual(book.maps(in: nil).map(\.id), ["lost"])
        XCTAssertEqual(book.other(route.doors[0])?.map.id, "f1")
        XCTAssertEqual(book.other(first.doors[0])?.door.id, "d1")
        XCTAssertNil(book.other(first.doors[1]))
        XCTAssertEqual(book.name(first, from: route), "Mt. Moon · 1F")
        XCTAssertEqual(book.name(first, from: book.maps["f2"]), "1F")
    }

    func testHeights() throws {
        // A path on two heights with a tree on its own layer above.
        let json = #"""
        {"format":1,"id":"h","name":"Hill","width":3,"depth":2,"layers":[
          {"id":"A","name":"Ground","height":0,"color":0,"rows":["...","GG."]},{"id":"B","name":"Level 1","height":1,"color":1,"rows":["GG.","..."]},
          {"id":"C","name":"Walls","height":2,"color":2,"rows":["..g","..g"]}],
         "things":[{"id":"1","kind":"tree","layer":"C","x":2,"y":0},{"id":"2","kind":"tree","layer":"C","x":2,"y":1}],"place":"Route 1","area":""}
        """#
        let map = try JSONDecoder().decode(GameMap.self, from: Data(json.utf8))
        XCTAssertTrue(map.isValid)
        XCTAssertEqual(map.levels.map(\.name), ["Level 1", "Ground"])
        let walk = MapWild(map, game: .fireRed, file: try encounters()).tables[0]
        XCTAssertEqual(walk.spots, ["A": [.init(x: 0, y: 1), .init(x: 1, y: 1)], "B": [.init(x: 0, y: 0), .init(x: 1, y: 0)]])
        let shapes = MapShapes(map, game: nil, file: nil)
        XCTAssertEqual(shapes.layers.map(\.height), [0, 1, 2])
        // The trees stand on the ground below their layer.
        let land = MapLand(map, game: nil)
        XCTAssertEqual(land.place, .outside)
        XCTAssertEqual(land.middle[.init(x: 2, y: 0)], 1)
        XCTAssertEqual(land.middle[.init(x: 0, y: 1)], 0)
        XCTAssertTrue(land.slopes.isEmpty, "no steps and no ledge: a cliff")
        XCTAssertNil(MapLand(map, game: nil, upTo: 0).middle[.init(x: 0, y: 0)], "hidden with its layer")
    }

    func testSlopes() throws {
        // Steps on the left; on the right a ledge with open path beside it.
        let json = #"""
        {"format":1,"id":"s","name":"Slope","width":5,"depth":3,"layers":[
          {"id":"A","name":"Ground","height":0,"color":0,"rows":[".....","T....","ggppp"]},{"id":"B","name":"Level 1","height":1,"color":1,"rows":["ggppp",".gppp","....."]}],
         "things":[{"id":"1","kind":"ledge","layer":"B","x":2,"y":1,"faces":["down"]},{"id":"2","kind":"wall","layer":"B","x":1,"y":1}]}
        """#
        let map = try JSONDecoder().decode(GameMap.self, from: Data(json.utf8)), land = MapLand(map, game: nil)
        XCTAssertEqual(land.slopes, [.init(x: 0, y: 1), .init(x: 3, y: 1), .init(x: 4, y: 1)])
        XCTAssertEqual(land.middle[.init(x: 0, y: 1)], 0.5); XCTAssertEqual(land.middle[.init(x: 3, y: 1)], 0.5)
        XCTAssertEqual(land.middle[.init(x: 2, y: 1)], 1)
    }

    func testHouses() {
        // Two houses that touch at a corner, and one long front with two doors.
        let rows = ["####.........", "####.........", "#.##.........", "....########.", "....########.", "....#.####.#."]
        let built = rows.flatMap { $0.map { $0 == "#" } }
        let doors: Set<MapSpot> = [.init(x: 1, y: 2), .init(x: 5, y: 5), .init(x: 10, y: 5)]
        let houses = MapLand.houses(built, 13, 6, doors: doors)
        XCTAssertEqual(Set(houses.map { [$0.x, $0.y, $0.width, $0.depth] }), [[0, 0, 4, 3], [4, 3, 4, 3], [8, 3, 4, 3]])
    }

    func testCamera() throws {
        let map = try map("a", rows: Array(repeating: String(repeating: "1", count: 40), count: 30)), size = CGSize(width: 390, height: 500)
        for tilt in [0.0, 1.0] {
            var camera = MapCamera(tilt: tilt)
            camera.fit(map, size)
            for (x, y) in [(0.0, 0.0), (40.0, 0.0), (0.0, 30.0), (40.0, 30.0)] {
                let p = camera.point(x, y, 0, size), back = camera.place(p, 0, size)
                XCTAssertTrue(CGRect(origin: .zero, size: size).contains(p))
                XCTAssertEqual(back.x, x, accuracy: 0.001); XCTAssertEqual(back.y, y, accuracy: 0.001)
            }
            // What is under the fingers stays there.
            let finger = CGPoint(x: 100, y: 180), before = camera.place(finger, 0, size)
            camera.zoom(2, at: finger, size)
            XCTAssertEqual(camera.place(finger, 0, size).x, before.x, accuracy: 0.001)
            camera.pan(CGSize(width: 99999, height: 99999), in: map)
            XCTAssertTrue((0...40).contains(camera.center.x) && (0...30).contains(camera.center.y))
        }
    }

    private func file(_ ids: [String], extra: String = "") -> Data {
        let maps = ids.map { #"{"format":1,"id":"\#($0)","name":"\#($0)","width":2,"depth":1,"layers":[{"id":"L","name":"","height":0,"color":0,"rows":["11"]}]}"# }
        return Data(#"{"format":1,"folders":[{"id":"F","name":"Game","games":["fireRed"]}],"maps":[\#((maps + (extra.isEmpty ? [] : [extra])).joined(separator: ","))]}"#.utf8)
    }

    /// Downloaded once, read again without a network, newer ones after a check, and a damaged download changes nothing.
    @MainActor func testDownload() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        var online = false, damaged = false, format = 1, asked: [String] = []
        // One map with a row too short: left out.
        var files = ["a.json": file(["x", "y"], extra: #"{"format":1,"id":"z","name":"Z","width":2,"depth":1,"layers":[{"id":"L","name":"","height":0,"color":0,"rows":["1"]}]}"#)]
        let fetch: (URL) async throws -> Data = { url in
            guard online else { throw URLError(.notConnectedToInternet) }
            let name = url.lastPathComponent
            asked.append(name)
            if name == "versions.json" { return try JSONEncoder().encode(DataFiles.Manifest(format: format, revision: 1, date: "2026-12-25", files: files.mapValues(DataFiles.hash))) }
            return damaged ? Data("{".utf8) : files[name]!
        }
        let store = MapStore(folder: folder, fetch: fetch)
        await store.load()
        XCTAssertTrue(store.failed); XCTAssertNil(store.book); XCTAssertFalse(store.isDownloaded)
        // Nothing on the device: the daily check downloads nothing.
        online = true
        let none = try await store.refresh()
        XCTAssertFalse(none); XCTAssertEqual(asked, [])
        await store.load()
        XCTAssertFalse(store.failed); XCTAssertEqual(store.book.map { Set($0.maps.keys) }, ["x", "y"])
        XCTAssertEqual(store.book?.games("F"), [.fireRed])

        online = false
        let next = MapStore(folder: folder, fetch: fetch)
        await next.load()
        XCTAssertEqual(next.book?.maps.count, 2)

        online = true; damaged = true; files = ["b.json": file(["q"])]
        do { _ = try await next.refresh(); XCTFail("damaged") } catch {}
        damaged = false; format = 2
        do { _ = try await next.refresh(); XCTFail("unknown format") } catch {}
        await next.load()
        XCTAssertEqual(next.book?.maps.count, 2)

        format = 1
        let newer = try await next.refresh()
        XCTAssertTrue(newer)
        XCTAssertEqual(next.book?.maps.count, 2, "an open map stays until Maps is opened again")
        await next.load()
        XCTAssertEqual(next.book.map { Set($0.maps.keys) }, ["q"])
        XCTAssertEqual(try Set(FileManager.default.contentsOfDirectory(atPath: folder.path)), ["versions.json", "b.json"])
        let same = try await next.refresh()
        XCTAssertFalse(same)
        next.deleteAll()
        XCTAssertNil(next.book); XCTAssertFalse(next.isDownloaded)
    }

    func testRotation() throws {
        let map = try map("a", rows: Array(repeating: String(repeating: "1", count: 40), count: 30)), size = CGSize(width: 390, height: 500)
        var camera = MapCamera(tilt: 1)
        // The sides of a block that are seen.
        func seen() -> Set<MapSide> { Set([MapSide.up, .left, .right, .down].filter { Float($0.step.x) * camera.sight.x + Float($0.step.y) * camera.sight.y > 0.001 }) }
        XCTAssertEqual(seen(), [.right, .down])
        for sides in [[MapSide.up, .right], [.up, .left], [.left, .down], [.right, .down]] {
            camera.quarter()
            XCTAssertEqual(seen(), Set(sides))
            // The whole map fits from every side.
            camera.fit(map, size)
            for (x, y) in [(0.0, 0.0), (40.0, 0.0), (0.0, 30.0), (40.0, 30.0)] {
                XCTAssertTrue(CGRect(origin: .zero, size: size).contains(camera.point(x, y, 0, size)))
            }
        }
        // It turns around the fingers.
        let finger = CGPoint(x: 120, y: 300), before = camera.place(finger, 0, size)
        camera.rotate(0.7, at: finger, size)
        XCTAssertEqual(camera.place(finger, 0, size).x, before.x, accuracy: 0.001)
        XCTAssertEqual(camera.place(finger, 0, size).y, before.y, accuracy: 0.001)
        // Flat, north stays up.
        camera.tilt = 0
        XCTAssertEqual(camera.point(5, 5, 0, size).y, camera.point(9, 5, 0, size).y, accuracy: 0.001)
    }

    @MainActor func testTool() {
        XCTAssertEqual(DexTool.maps.route, .maps)
        XCTAssertEqual(MapGroup.of("Route 21 North"), .routes)
        XCTAssertEqual(MapGroup.of("Cinnabar Island"), .towns)
        XCTAssertEqual(MapGroup.of("Mt. Moon"), .places)
    }
}
