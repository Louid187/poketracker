import simd
import SwiftUI

/// A map as a little landscape: triangles with a color, ready to be drawn. North is -y, up is z, one step of height is 1.
struct MapLand {
    /// 20 bytes, as the shader reads them.
    struct Corner { var x, y, z: Float, normal: SIMD4<Int8>, color: SIMD4<UInt8> }
    /// What the shader draws on a surface; every other number is the letter of the ground.
    enum Skin { static let plain: UInt8 = 0, tiles: UInt8 = 1, cave: UInt8 = 2 }
    enum Place { case outside, cave, inside }

    private(set) var corners: [Corner] = []
    /// The letter of the ground of every spot, row by row; 0 is nothing. Walls and the like have none.
    private(set) var ground: [UInt8]
    let width: Int, depth: Int
    private(set) var low: Float = 0, high: Float = 0
    /// The ground at the middle of a spot, for what stands on it.
    private(set) var middle: [MapSpot: Float] = [:]
    /// Spots drawn as a slope.
    private(set) var slopes: Set<MapSpot> = []
    let place: Place

    typealias V = SIMD3<Float>
    static func hex(_ h: UInt32) -> V { V(Float(h >> 16 & 255), Float(h >> 8 & 255), Float(h & 255)) / 255 }
    static let water: Set<Character> = ["w", "D", "h", "o", "e", "u", "H", "L", "W"]
    static let people: Set<String> = ["person", "trainer", "leader", "rival", "nurse", "shop", "tutor", "namerater", "daycare", "trade"]
    /// Things that are models; the others keep their symbol.
    static let models: Set<String> = people.union(["wall", "tree", "building", "fence", "furniture", "counter", "statue", "cuttree", "rocksmash", "boulder", "ledge", "sign"])

    private static let grass = hex(0x93CC72), rock = hex(0xA49CA0), earth = hex(0x9A7550), trunk = hex(0x80583A), leaves = hex(0x2C8A4B), fence = hex(0xF6EFE0), plaster = hex(0xFBF3E4)
    private static let floors: [V] = [0xD9C7A4, 0xBFD0B4, 0xE0CB96, 0xD9B59C, 0xC6BCD6, 0xB4CDD2].map(hex)
    private static func color(_ c: Character) -> V? {
        switch c {
        case "g", "f": grass
        case "G": hex(0x5DB05A)
        case "V": hex(0x3F8F48)
        case "p": hex(0xEBD5A4)
        case "s": hex(0xF2E4B8)
        case "S": hex(0xDDC184)
        case "n": hex(0xF0F5FA)
        case "m": hex(0x9B7350)
        case "a": hex(0xADAD9C)
        case "M": hex(0x7F8F58)
        case "w", "o", "u", "W": hex(0x57B4E4)
        case "D": hex(0x3C8BCB)
        case "h": hex(0x8ED2EC)
        case "e": hex(0x45A79A)
        case "H": hex(0x8CDAD2)
        case "L": hex(0xF0703C)
        case "i": hex(0xBCE8F4)
        case "t": hex(0xD8F2F8)
        case "c": hex(0xB39C7E)
        case "b": hex(0xC08D5C)
        case "T": hex(0xC9C2B4)
        default: nil
        }
    }
    /// The same for the same spot, between 0 and 1.
    private static func chance(_ x: Int, _ y: Int, _ s: Int = 0) -> Float {
        var h = UInt64(bitPattern: Int64(x &* 374_761_393 &+ y &* 668_265_263 &+ s &* 987_643))
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Float(h % 10007) / 10007
    }

    /// `leads`: the names of the maps behind the doors, by the door's id. `upTo`: layers above it are left out.
    init(_ map: GameMap, game: Game?, leads: [String: String] = [:], upTo: Double? = nil) {
        let w = map.width, d = map.depth
        width = w; depth = d
        ground = Array(repeating: 0, count: w * d)
        let layers = map.layers.filter { !$0.hidden && Double($0.height) <= upTo ?? .infinity }.sorted { $0.height < $1.height }
        let things = map.things.filter { t in t.x >= 0 && t.y >= 0 && t.x < w && t.y < d && (game == nil || t.only?.contains(game!.rawValue) ?? true) }
        let letters = Set(map.layers.flatMap { $0.rows.flatMap { $0 } })
        place = map.layers.contains(where: \.wild) || !letters.contains("g") && map.doors.contains { $0.kind == "Cave Entrance" } ? .cave
            : letters.contains("g") || things.contains { $0.kind == "tree" } ? .outside : .inside
        let place = place
        guard !layers.isEmpty else { return }

        // What is on top at every spot.
        struct Spot { var z = Int.min, letter: Character = ".", color = 0, on = "" }
        var spots = Array(repeating: Spot(), count: w * d)
        // Maps with heights have their walls, trees and houses on a layer above; else they rise from their own.
        let lifted = map.layers.count > 1
        for layer in layers {
            let here = Dictionary(things.filter { $0.layer == layer.id }.map { ($0.y * w + $0.x, $0.kind) }, uniquingKeysWith: { a, b in Self.models.contains(a) ? a : b })
            for y in 0..<d { for x in 0..<w where layer.has(x, y) {
                let i = y * w + x, kind = here[i] ?? "", c = layer.rows[y][x]
                if kind == "tree" || kind == "building" {
                    let floor = lifted ? layer.height - 1 : layer.height
                    spots[i] = Spot(z: max(spots[i].z, floor), letter: spots[i].letter == "." || c != "1" ? (c == "1" ? (place == .outside ? "g" : "1") : c) : spots[i].letter, color: layer.color, on: kind)
                } else {
                    spots[i] = Spot(z: layer.height + (kind == "wall" && !lifted ? 1 : 0), letter: c, color: layer.color, on: kind)
                }
            } }
        }
        func at(_ x: Int, _ y: Int) -> Spot? { x >= 0 && y >= 0 && x < w && y < d && spots[y * w + x].z > .min ? spots[y * w + x] : nil }
        // What hangs on a house is part of it.
        for y in 0..<d { for x in 0..<w where ["heal", "mart", "gym", "hidden"].contains(spots[y * w + x].on) {
            let around = [at(x - 1, y), at(x + 1, y), at(x, y - 1), at(x, y + 1)].compactMap { $0 }.filter { $0.on == "building" }
            if around.count > 1 { spots[y * w + x] = around[0] }
        } }
        let heights = spots.filter { $0.z > .min }.map { Float($0.z) }
        guard let least = heights.min(), let most = heights.max() else { return }
        low = least; high = most + 1

        // MARK: Slopes
        // The four corners of every spot: north-west, north-east, south-east, south-west.
        var tops = spots.map { SIMD4<Float>(repeating: Float($0.z == .min ? 0 : $0.z)) }
        let closed: Set<String> = ["tree", "building", "wall", "fence", "statue", "sign", "ledge", "furniture", "counter"]
        func open(_ x: Int, _ y: Int) -> Bool { at(x, y).map { !closed.contains($0.on) } ?? false }
        // Steps and waterfalls climb north and join the ground at both ends.
        for x in 0..<w {
            var y = 0
            while y < d {
                guard let c = at(x, y)?.letter, c == "T" || c == "W" else { y += 1; continue }
                var n = 1
                while at(x, y + n)?.letter == c { n += 1 }
                if open(x, y - 1), open(x, y + n), let a = at(x, y - 1)?.z, let b = at(x, y + n)?.z, a != b {
                    for i in 0..<n {
                        let from = Float(a) + Float(b - a) * Float(i) / Float(n), to = Float(a) + Float(b - a) * Float(i + 1) / Float(n)
                        tops[(y + i) * w + x] = [from, from, to, to]
                        slopes.insert(.init(x: x, y: y + i))
                    }
                }
                y += n
            }
        }
        // Open ground in line with a row of ledges. Other edges can't be crossed and stay steep.
        for t in things where t.kind == "ledge" {
            guard let side = t.faces?.first, at(t.x, t.y)?.on == "ledge" else { continue }
            let s = side.step
            for way in [1, -1] {
                var x = t.x, y = t.y, missed = 0
                while true {
                    x += abs(s.y) * way; y += abs(s.x) * way
                    guard let here = at(x, y), here.on != "ledge" else { break }
                    guard open(x, y), open(x + s.x, y + s.y), let next = at(x + s.x, y + s.y), here.z > next.z, here.letter != "T", !Self.water.contains(here.letter) else {
                        missed += 1
                        if missed > 1 { break }
                        continue
                    }
                    let to = Float(next.z), i = y * w + x
                    slopes.insert(.init(x: x, y: y))
                    switch side {
                    case .down: tops[i][3] = to; tops[i][2] = to
                    case .up: tops[i][0] = to; tops[i][1] = to
                    case .left: tops[i][0] = to; tops[i][3] = to
                    case .right: tops[i][1] = to; tops[i][2] = to
                    }
                }
            }
        }

        // Inside, walls at the front are low, so they don't hide the room and its door.
        if place == .inside {
            for x in 0..<w {
                for y in stride(from: d - 1, through: 0, by: -1) {
                    guard let s = at(x, y) else { continue }
                    guard s.on == "wall" else { break }
                    if y > d / 2 { tops[y * w + x] -= 0.75 }
                }
            }
        }

        // MARK: Ground
        corners.reserveCapacity(w * d * 40)
        func sunk(_ s: Spot) -> Float { Self.water.contains(s.letter) && s.on != "wall" ? 0.22 : 0 }
        for y in 0..<d { for x in 0..<w {
            guard let s = at(x, y) else { continue }
            let i = y * w + x, X = Float(x), Y = Float(y), wall = s.on == "wall", wet = sunk(s) > 0
            let base: V = if wall {
                switch place {
                case .cave: Self.rock
                case .outside: s.letter == "1" ? Self.rock : Self.color(s.letter) ?? Self.rock
                case .inside: Self.hex(0xEDE3D2)
                }
            } else {
                Self.color(s.letter) ?? (place == .cave ? Self.hex(0xCDB595) : place == .outside ? Self.hex(0xD5CDBE) : Self.floors[((s.color % 6) + 6) % 6])
            }
            let t = tops[i] - sunk(s), c = [V(X, Y, t[0]), V(X + 1, Y, t[1]), V(X + 1, Y + 1, t[2]), V(X, Y + 1, t[3])]
            middle[.init(x: x, y: y)] = t.sum() / 4
            if wall, place != .inside {
                // Rock with edges.
                let top = V(X + 0.3 + Self.chance(x, y) * 0.4, Y + 0.3 + Self.chance(x, y, 3) * 0.4, t[0] + 0.08 + 0.26 * Self.chance(x, y, 5))
                for k in 0..<4 { triangle(c[k], c[(k + 1) % 4], top, base * (0.95 + 0.1 * Self.chance(x * 4 + k, y, 9))) }
            } else if wall {
                quad(c[0], c[1], c[2], c[3], base)
            } else {
                let skin = s.letter == "1" && place == .cave ? Skin.cave : s.letter.asciiValue ?? 49
                ground[i] = skin
                quad(c[0], c[1], c[2], c[3], base, skin)
            }
            // Its sides, down to what is next to it.
            for (dx, dy, p, q) in [(0, 1, 3, 2), (1, 0, 2, 1), (0, -1, 1, 0), (-1, 0, 0, 3)] {
                let a = c[p], b = c[q]
                var ta = low - (place == .inside ? 0.35 : 1.1), tb = ta
                let next = at(x + dx, y + dy)
                if let next {
                    let o = tops[(y + dy) * w + x + dx] - sunk(next)
                    (ta, tb) = dy == 1 ? (o[0], o[1]) : dx == 1 ? (o[3], o[0]) : dy == -1 ? (o[2], o[3]) : (o[1], o[2])
                }
                guard ta < a.z - 0.0001 || tb < b.z - 0.0001 else { continue }
                ta = min(ta, a.z); tb = min(tb, b.z)
                let steep = max(a.z - ta, b.z - tb) > 0.3
                let side: V = wet ? base * 0.8 : place == .inside ? base * 0.9 : place == .cave || next != nil && steep ? Self.rock : Self.earth
                // A lip of ground over the rock.
                let la: Float = !wet && place == .outside && a.z - ta > 0.3 ? 0.14 : 0, lb: Float = !wet && place == .outside && b.z - tb > 0.3 ? 0.14 : 0
                let a2 = V(a.x, a.y, a.z - la), b2 = V(b.x, b.y, b.z - lb)
                if la + lb > 0 { quad(a, b, b2, a2, base * 0.93) }
                quad(a2, b2, V(b.x, b.y, tb), V(a.x, a.y, ta), side)
            }
            plants(s.letter, x, y, t.sum() / 4, bare: s.on.isEmpty)
        } }

        // MARK: Trees, two by two where they fit
        var used: Set<Int> = []
        for y in 0..<d { for x in 0..<w where at(x, y)?.on == "tree" && !used.contains(y * w + x) {
            let z = at(x, y)!.z, four = [(x, y), (x + 1, y), (x, y + 1), (x + 1, y + 1)]
            if four.allSatisfy({ p in at(p.0, p.1).map { $0.on == "tree" && $0.z == z } ?? false && !used.contains(p.1 * w + p.0) }) {
                four.forEach { used.insert($0.1 * w + $0.0) }
                tree(V(Float(x) + 1, Float(y) + 1, Float(z)), 1.9, Self.chance(x, y, 11))
            } else {
                used.insert(y * w + x)
                tree(V(Float(x) + 0.5, Float(y) + 0.5, Float(z)), 1, Self.chance(x, y, 11))
            }
        } }

        // MARK: Houses
        let doors = Set(map.doors.filter { !$0.isEdge }.map(\.spot))
        let kinds = Dictionary(map.doors.compactMap { door in leads[door.id].flatMap(Self.kind).map { (door.spot, $0) } }, uniquingKeysWith: { a, _ in a })
        for (n, house) in Self.houses(spots.map { $0.on == "building" }, w, d, doors: doors).enumerated() {
            guard let z = at(house.x, house.y)?.z ?? at(house.x + 1, house.y)?.z else { continue }
            // What it is: from where its door leads, else from a mark on it.
            func mine(_ s: MapSpot) -> Bool { house.x <= s.x && s.x < house.x + house.width && house.y <= s.y && s.y <= house.y + house.depth }
            let kind = kinds.first { mine($0.key) }?.value ?? things.first { ["heal", "mart", "gym"].contains($0.kind) && mine($0.spot) }?.kind
            self.house(house, Float(z), kind: kind, turn: n, doors: doors)
        }

        // MARK: Everything else
        for t in things where Self.models.contains(t.kind) && layers.contains(where: { $0.id == t.layer }) {
            guard let s = at(t.x, t.y), s.on == t.kind else { continue }
            model(t, V(Float(t.x) + 0.5, Float(t.y) + 0.5, middle[t.spot] ?? Float(s.z)), color: s) { at($0, $1)?.on == t.kind && at($0, $1)?.z == s.z }
        }
        func model(_ t: GameMap.Thing, _ p: V, color s: Spot, same: (Int, Int) -> Bool) {
            let kind = Self.hex(MapKind.of(t.kind).color)
            switch t.kind {
            case "fence":
                box(p + V(-0.1, -0.1, 0), p + V(0.1, 0.1, 0.55), Self.fence)
                if same(t.x + 1, t.y) { box(p + V(0.1, -0.04, 0.3), p + V(0.9, 0.04, 0.42), Self.fence * 0.96) }
                if same(t.x, t.y + 1) { box(p + V(-0.04, 0.1, 0.3), p + V(0.04, 0.9, 0.42), Self.fence * 0.96) }
            case "ledge":
                let top = Self.color(s.letter) ?? Self.rock
                box(p + V(-0.5, -0.5, 0), p + V(0.5, 0.5, 0.22), top * 0.8, top: (place == .cave ? Self.rock : Self.grass) * 0.92)
            case "sign":
                box(p + V(-0.05, -0.05, 0), p + V(0.05, 0.05, 0.4), Self.trunk)
                box(p + V(-0.36, -0.06, 0.3), p + V(0.36, 0.06, 0.72), Self.hex(0xC99A62))
            case "furniture":
                let r = same(t.x + 1, t.y) ? Float(0.5) : 0.42, l = same(t.x - 1, t.y) ? Float(0.5) : 0.42, f = same(t.x, t.y + 1) ? Float(0.5) : 0.42, b = same(t.x, t.y - 1) ? Float(0.5) : 0.42
                box(p + V(-l, -b, 0), p + V(r, f, 0.5), Self.hex(0xA9764C), top: Self.hex(0xC79462))
            case "counter":
                box(p + V(-0.5, -0.5, 0), p + V(0.5, 0.5, 0.46), Self.hex(0xE6DCCB), top: Self.hex(0xD98B6E))
            case "statue":
                box(p + V(-0.36, -0.36, 0), p + V(0.36, 0.36, 0.3), Self.rock * 0.9)
                cone(p + V(0, 0, 0.3), 0.26, 0.6, 6, Self.rock * 1.1, topRadius: 0.16)
                ball(p + V(0, 0, 1.02), V(0.22, 0.22, 0.22), 4, Self.rock * 1.15)
            case "cuttree":
                cone(p, 0.07, 0.25, 5, Self.trunk, topRadius: 0.06)
                cone(p + V(0, 0, 0.15), 0.4, 0.75, 6, Self.hex(0x7CC95A), vary: 0.16)
            case "rocksmash":
                ball(p + V(0, 0, 0.2), V(0.42, 0.4, 0.36), 3, Self.hex(0xB08A62), vary: 0.2)
            case "boulder":
                ball(p + V(0, 0, 0.34), V(0.44, 0.44, 0.42), 4, Self.rock * 1.05, vary: 0.12)
            case _ where Self.people.contains(t.kind):
                cone(p, 0.27, 0.6, 8, kind, topRadius: 0.17)
                ball(p + V(0, 0, 0.78), V(0.24, 0.24, 0.24), 6, Self.hex(0xF6CFA8))
                // The hair is at the back of the head.
                let f = t.faces?.first?.step ?? .init(x: 0, y: 1)
                ball(p + V(Float(-f.x) * 0.06, Float(-f.y) * 0.06, 0.86), V(0.25, 0.25, 0.2), 6, [0x5A3D2B, 0x2E2A2C, 0xA8713A, 0x7A4A2E].map(Self.hex)[Int(Self.chance(t.x, t.y, 3) * 3.99)])
            default: break
            }
        }
    }

    // MARK: Houses

    private static func kind(_ name: String) -> String? {
        name.contains("Pokémon Center") ? "heal" : name.contains("Poké Mart") || name.contains("Department Store") ? "mart" : name.hasSuffix("Gym") ? "gym" : nil
    }
    struct House: Equatable { var x: Int, y: Int, width: Int, depth: Int }
    /// Cuts what is marked as building into houses: the largest rectangles, and one house per door where several share a front.
    static func houses(_ built: [Bool], _ w: Int, _ d: Int, doors: Set<MapSpot>) -> [House] {
        var left = built
        // A door is a gap in the front of its house.
        for s in doors where s.x > 0 && s.x < w - 1 && s.y > 0 && s.y < d && built[(s.y - 1) * w + s.x] && (built[s.y * w + s.x - 1] || built[s.y * w + s.x + 1]) { left[s.y * w + s.x] = true }
        var list: [House] = []
        while true {
            // The largest rectangle, from how far up each column goes.
            var best = House(x: 0, y: 0, width: 0, depth: 0), up = Array(repeating: 0, count: w)
            for y in 0..<d {
                for x in 0..<w { up[x] = left[y * w + x] ? up[x] + 1 : 0 }
                for x in 0..<w where up[x] > 0 {
                    var least = up[x], end = x
                    while end < w, up[end] > 0 {
                        least = min(least, up[end])
                        let n = end - x + 1
                        // Rather a deep house than a long thin strip.
                        if n * least > best.width * best.depth { best = House(x: x, y: y - least + 1, width: n, depth: least) }
                        end += 1
                    }
                }
            }
            guard best.width > 0 else { break }
            for y in best.y..<best.y + best.depth { for x in best.x..<best.x + best.width { left[y * w + x] = false } }
            let entries = doors.filter { best.y + best.depth - 1 <= $0.y && $0.y <= best.y + best.depth && best.x <= $0.x && $0.x < best.x + best.width }.map(\.x).sorted()
            var cuts: [Int] = []
            // Doors side by side belong together.
            for (a, b) in zip(entries, entries.dropFirst()) where b - a > 3 { cuts.append((a + b + 1) / 2) }
            var from = best.x
            for to in cuts + [best.x + best.width] { list.append(House(x: from, y: best.y, width: to - from, depth: best.depth)); from = to }
        }
        return list
    }

    private mutating func house(_ h: House, _ z: Float, kind: String?, turn: Int, doors: Set<MapSpot>) {
        let x0 = Float(h.x), y0 = Float(h.y), x1 = x0 + Float(h.width), y1 = y0 + Float(h.depth)
        // Bits that are left over are low and flat.
        guard h.width > 2, h.depth > 1 else {
            box(V(x0 + 0.05, y0 + 0.05, z), V(x1 - 0.05, y1 - 0.05, z + 0.9), Self.plaster, top: Self.hex(0xB9AFA6))
            return
        }
        let big = h.width > 6, walls: Float = big ? 1.5 : 1.35
        let roof: V = switch kind {
        case "heal": Self.hex(0xE94F45)
        case "mart": Self.hex(0x3E86E8)
        case "gym": Self.hex(0xE3AC3A)
        default: [0xCB8560, 0x8088B4, 0x7FA58A, 0xB58F6A].map(Self.hex)[turn % 4]
        }
        let a = V(x0 + 0.1, y0 + 0.3, z), b = V(x1 - 0.1, y1 - 0.12, z + walls), e: Float = 0.12
        box(a, b, Self.plaster)
        // The roof hangs over a little; its ridge runs the long way.
        let eaves = b.z - 0.05, top = b.z + min(b.y - a.y, b.x - a.x) * 0.26 + 0.2
        let nw = V(a.x - e, a.y - e, eaves), ne = V(b.x + e, a.y - e, eaves), se = V(b.x + e, b.y + e, eaves), sw = V(a.x - e, b.y + e, eaves)
        if b.x - a.x >= b.y - a.y {
            let l = V(a.x + 0.45, (a.y + b.y) / 2, top), r = V(b.x - 0.45, (a.y + b.y) / 2, top)
            quad(sw, se, r, l, roof, Skin.tiles); quad(ne, nw, l, r, roof * 0.95, Skin.tiles); triangle(se, ne, r, roof * 0.97); triangle(nw, sw, l, roof)
        } else {
            let n = V((a.x + b.x) / 2, a.y + 0.45, top), s = V((a.x + b.x) / 2, b.y - 0.45, top)
            quad(se, ne, n, s, roof * 0.97); quad(nw, sw, s, n, roof); triangle(sw, se, s, roof); triangle(ne, nw, n, roof * 0.95)
        }
        for (p, q) in [(sw, se), (se, ne), (ne, nw), (nw, sw)] { quad(p, q, q - V(0, 0, 0.12), p - V(0, 0, 0.12), simd_mix(roof, V(1, 1, 1), V(repeating: 0.35))) }
        quad(nw, ne, se, sw, roof * 0.6)
        if !big, kind == nil { box(V(b.x - 1.2, (a.y + b.y) / 2 + 0.3, eaves), V(b.x - 0.85, (a.y + b.y) / 2 + 0.65, top + 0.12), Self.rock) }
        // Doors and windows.
        let front = b.y + 0.015
        func pane(_ x: Float, _ x2: Float, _ l: Float, _ u: Float, _ out: Float, _ c: V) { quad(V(x, front + out, z + u), V(x2, front + out, z + u), V(x2, front + out, z + l), V(x, front + out, z + l), c) }
        let entries = Set(doors.filter { h.y + h.depth - 1 <= $0.y && $0.y <= h.y + h.depth && h.x <= $0.x && $0.x < h.x + h.width }.map(\.x))
        for x in entries {
            pane(Float(x) + 0.08, Float(x) + 0.92, 0, 1, 0, Self.plaster * 0.8)
            pane(Float(x) + 0.17, Float(x) + 0.83, 0, 0.92, 0.01, kind == nil ? Self.hex(0x8A5A3A) : Self.hex(0x8FD0EE))
        }
        let glass = Self.hex(0x8FD0EE)
        for x in h.x..<h.x + h.width where (x - h.x) % 2 == (big ? 1 : 0) && !entries.contains(x) && !entries.contains(x - 1) && !entries.contains(x + 1) {
            pane(Float(x) + 0.18, Float(x) + 0.86, 0.45, 1, 0, V(repeating: 0.97)); pane(Float(x) + 0.25, Float(x) + 0.79, 0.52, 0.93, 0.01, glass)
        }
        var y = a.y + 0.6
        while y + 0.7 < b.y {
            for x in [b.x + 0.015, a.x - 0.015] { quad(V(x, y + 0.6, z + 1), V(x, y, z + 1), V(x, y, z + 0.5), V(x, y + 0.6, z + 0.5), glass) }
            y += 1.4
        }
    }

    // MARK: Plants

    private mutating func tree(_ p: V, _ s: Float, _ r: Float) {
        let c = Self.leaves * (0.94 + 0.2 * r)
        cone(p, 0.09 * s, 0.3 * s, 5, Self.trunk, topRadius: 0.08 * s)
        cone(p + V(0, 0, 0.16 * s), 0.52 * s, 0.62 * s, 6, c, turn: r * 3, vary: 0.16)
        cone(p + V(0, 0, 0.52 * s), 0.4 * s, 0.68 * s, 6, c * 1.08, turn: r * 3 + 0.5, vary: 0.16)
    }
    private mutating func plants(_ letter: Character, _ x: Int, _ y: Int, _ z: Float, bare: Bool) {
        let p = V(Float(x), Float(y), z)
        if letter == "G" || letter == "V" {
            let tall: Float = letter == "V" ? 0.72 : 0.42
            for i in 0..<5 { cone(p + V(0.15 + 0.7 * Self.chance(x, y, i), 0.15 + 0.7 * Self.chance(x, y, i + 20), 0), 0.13, tall, 3, Self.color(letter)! * 1.1, turn: Self.chance(x, y, i) * 6) }
        } else if letter == "f", bare {
            for i in 0..<4 {
                let q = p + V(0.2 + 0.6 * Float(i % 2), 0.2 + 0.6 * Float(i / 2), 0)
                box(q + V(-0.015, -0.015, 0), q + V(0.015, 0.015, 0.16), Self.leaves)
                ball(q + V(0, 0, 0.2), V(0.12, 0.12, 0.08), 3, [0xF27A9B, 0xFFD84F, 0xFFFFFF, 0xF27A9B].map(Self.hex)[(i + x) % 4])
            }
        }
    }

    // MARK: Shapes

    private mutating func triangle(_ a: V, _ b: V, _ c: V, _ color: V, _ skin: UInt8 = Skin.plain) {
        let cross = simd_cross(b - a, c - a), length = simd_length(cross)
        guard length > 1e-7 else { return }
        let n = cross / length * 127, k = simd_clamp(color, V(), V(repeating: 1)) * 255
        let normal = SIMD4<Int8>(Int8(n.x), Int8(n.y), Int8(n.z), 0), paint = SIMD4<UInt8>(UInt8(k.x), UInt8(k.y), UInt8(k.z), skin)
        for p in [a, b, c] { corners.append(Corner(x: p.x, y: p.y, z: p.z, normal: normal, color: paint)) }
    }
    private mutating func quad(_ a: V, _ b: V, _ c: V, _ d: V, _ color: V, _ skin: UInt8 = Skin.plain) { triangle(a, b, c, color, skin); triangle(a, c, d, color, skin) }
    private mutating func box(_ a: V, _ b: V, _ color: V, top: V? = nil) {
        quad(V(a.x, a.y, b.z), V(b.x, a.y, b.z), V(b.x, b.y, b.z), V(a.x, b.y, b.z), top ?? color)
        quad(V(a.x, b.y, b.z), V(b.x, b.y, b.z), V(b.x, b.y, a.z), V(a.x, b.y, a.z), color)
        quad(V(b.x, b.y, b.z), V(b.x, a.y, b.z), V(b.x, a.y, a.z), V(b.x, b.y, a.z), color)
        quad(V(b.x, a.y, b.z), V(a.x, a.y, b.z), V(a.x, a.y, a.z), V(b.x, a.y, a.z), color)
        quad(V(a.x, a.y, b.z), V(a.x, b.y, b.z), V(a.x, b.y, a.z), V(a.x, a.y, a.z), color)
    }
    private mutating func cone(_ p: V, _ radius: Float, _ height: Float, _ sides: Int, _ color: V, turn: Float = 0, topRadius: Float = 0, vary: Float = 0) {
        func ring(_ i: Int, _ r: Float, _ z: Float) -> V { let a = turn + Float(i) / Float(sides) * 2 * .pi; return V(p.x + cos(a) * r, p.y + sin(a) * r, p.z + z) }
        let top = p + V(0, 0, height)
        for i in 0..<sides {
            let k = color * (1 + vary * (Self.chance(i, Int(p.x * 7 + p.y * 13)) - 0.5)), a = ring(i, radius, 0), b = ring(i + 1, radius, 0)
            if topRadius == 0 { triangle(a, b, top, k) } else {
                let c = ring(i + 1, topRadius, height), d = ring(i, topRadius, height)
                quad(a, b, c, d, k); triangle(d, c, top, k)
            }
        }
    }
    private mutating func ball(_ p: V, _ r: V, _ n: Int, _ color: V, vary: Float = 0) {
        func at(_ i: Int, _ j: Int) -> V { let t = Float(i) / Float(n) * .pi, f = Float(j) / Float(2 * n) * 2 * .pi; return p + r * V(sin(t) * cos(f), sin(t) * sin(f), cos(t)) }
        for i in 0..<n { for j in 0..<2 * n { quad(at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j), color * (1 + vary * (Self.chance(i, j, Int(p.x * 3 + p.y * 5)) - 0.5))) } }
    }
}
