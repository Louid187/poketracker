import Foundation
import Observation

/// A spot of a map, counted from the top left.
struct MapSpot: Hashable { var x: Int, y: Int }

enum MapSide: String, Decodable {
    case up, left, right, down
    var step: MapSpot { switch self { case .up: .init(x: 0, y: -1); case .left: .init(x: -1, y: 0); case .right: .init(x: 1, y: 0); case .down: .init(x: 0, y: 1) } }
}

/// What the ground and the things on a map are. The ids and letters are those of the files.
struct MapKind: Hashable {
    /// Scenery is drawn in one piece, blocks and marks with their symbol. Marks are round and stand on the ground.
    enum Look { case ground, scenery, block, mark }
    let id: String, name: String, symbol: String, color: UInt32, look: Look

    static func of(_ id: String) -> MapKind { byID[id] ?? MapKind(id: id, name: "Something", symbol: "questionmark", color: 0x888888, look: .mark) }
    static func ground(_ letter: Character) -> MapKind { byLetter[letter] ?? floor }
    static let floor = MapKind(id: "floor", name: "Floor", symbol: "square.fill", color: 0x8A8A94, look: .ground)

    static let byLetter: [Character: MapKind] = {
        func g(_ id: String, _ name: String, _ symbol: String, _ color: UInt32) -> MapKind { .init(id: id, name: name, symbol: symbol, color: color, look: .ground) }
        return [
            "1": floor, "p": g("path", "Path", "road.lanes", 0xD9B873), "g": g("grass", "Grass", "leaf", 0x7DB86A), "G": g("tallgrass", "Tall Grass", "leaf.fill", 0x3F8A45),
            "V": g("verytallgrass", "Very Tall Grass", "laurel.leading", 0x2A6636), "f": g("flowers", "Flowers", "camera.macro", 0xE58AA8), "s": g("sand", "Sand", "circle.dotted", 0xE8D49A),
            "S": g("deepsand", "Deep Sand", "circle.grid.3x3.fill", 0xC9A95E), "n": g("snow", "Snow", "snowflake", 0xE6EEF5), "m": g("mud", "Mud", "drop.halffull", 0x8B6545),
            "a": g("ashgrass", "Ash Grass", "smoke.fill", 0x9A9A8C), "M": g("marsh", "Marsh", "humidity.fill", 0x6B7A45), "w": g("water", "Water", "water.waves", 0x4F8FE0),
            "D": g("deepwater", "Deep Water", "water.waves.and.arrow.down", 0x2C5DA8), "h": g("shallowwater", "Shallow Water", "drop", 0x8CC3EE), "W": g("waterfall", "Waterfall", "arrow.down.to.line", 0x73B4F5),
            "o": g("whirlpool", "Whirlpool", "hurricane", 0x3A70C4), "e": g("seaweed", "Seaweed", "fish.fill", 0x2F8C80), "u": g("puddle", "Puddle", "drop.fill", 0x7FA8C9),
            "H": g("hotspring", "Hot Spring", "humidity", 0x79CFC9), "L": g("lava", "Lava", "flame.fill", 0xE4572E), "i": g("ice", "Ice", "diamond", 0xA9E3F2),
            "t": g("thinice", "Thin Ice", "diamond.lefthalf.filled", 0xCBEFF7), "c": g("crackedfloor", "Cracked Floor", "bolt", 0x9C8468), "b": g("bridge", "Bridge", "line.3.horizontal", 0xB07B4A),
            "T": g("steps", "Steps", "stairs", 0xB9B2A0),
        ]
    }()

    static let byID: [String: MapKind] = {
        func k(_ look: Look) -> (String, String, String, UInt32) -> MapKind { { .init(id: $0, name: $1, symbol: $2, color: $3, look: look) } }
        let scenery = k(.scenery), block = k(.block), mark = k(.mark)
        let all = [
            scenery("wall", "Wall", "square.grid.2x2.fill", 0x5C5A66), scenery("tree", "Tree", "tree.fill", 0x2F7A3B), scenery("fence", "Fence", "square.split.2x1", 0xC4B59A),
            scenery("building", "Building", "building.2.fill", 0xB5677A), scenery("furniture", "Furniture", "chair.fill", 0xA87B52), scenery("counter", "Counter", "table.furniture.fill", 0xC79A6B),
            block("statue", "Statue", "figure.stand", 0xA3A3AD), block("cuttree", "Small Tree · Cut", "scissors", 0x69B34C), block("rocksmash", "Cracked Rock · Rock Smash", "hammer.fill", 0xA88560),
            block("boulder", "Boulder · Strength", "circle.hexagongrid.fill", 0x8E8E9C), block("rockclimb", "Climbable Wall · Rock Climb", "figure.climbing", 0x8A6B4C), block("locked", "Locked Door", "lock.fill", 0xD8A73A),
            block("gate", "Gate", "door.sliding.left.hand.closed", 0x9AA5B8), block("inway", "Pokémon in the Way", "zzz", 0x5F7FA0), block("ledge", "Ledge", "arrow.down.to.line.compact", 0xD98F4A),
            block("current", "Current", "wind", 0x3E7BD6), block("mudslope", "Muddy Slope", "arrow.down.right", 0x7A5738), block("bikerail", "Bike Rail", "bicycle", 0xC2C2CC),
            block("spin", "Spin Tile", "arrow.triangle.2.circlepath", 0xB58BE0), block("slide", "Sliding Floor", "chevron.right.2", 0x8FA6E8),
            block("switch", "Switch", "switch.2", 0xE0C04F), block("boulderswitch", "Boulder Switch", "circle.square.fill", 0xC9C9D2),
            mark("person", "Person", "person.fill", 0x5B9BE8), mark("trainer", "Trainer", "figure.boxing", 0xE8743B), mark("leader", "Gym Leader or Boss", "crown.fill", 0xD93A3A),
            mark("rival", "Rival", "person.2.fill", 0xB84FC4), mark("nurse", "Nurse", "cross.case.fill", 0xF08CA6), mark("shop", "Shop", "cart.fill", 0x4A90D9),
            mark("tutor", "Move Tutor", "graduationcap.fill", 0x5AAE8C), mark("namerater", "Name Rater", "character.cursor.ibeam", 0x9BB04C), mark("daycare", "Day Care", "oval.portrait.fill", 0xE6C98A),
            mark("trade", "Trade", "arrow.left.arrow.right", 0x55B8C9), mark("gift", "Gift", "gift.fill", 0xE05F8E), mark("pokemon", "Pokémon", "pawprint.fill", 0x7CC46B),
            mark("legendary", "Legendary Pokémon", "star.fill", 0xF2C230), mark("roaming", "Roaming Pokémon", "point.bottomleft.forward.to.point.topright.scurvepath", 0x9A7FE0),
            mark("item", "Item", "bag.fill", 0xD9622B), mark("hidden", "Hidden Item", "eye.fill", 0x7E5FC0), mark("tm", "TM or HM", "opticaldisc.fill", 0x4FA8D8), mark("key", "Key Item", "key.fill", 0xE3B23C),
            mark("berry", "Berry Tree", "carrot.fill", 0xE0524F), mark("apricorn", "Apricorn Tree", "leaf.circle.fill", 0xC98B3A), mark("honey", "Honey Tree", "hexagon.fill", 0xF0B429), mark("headbutt", "Headbutt Tree", "tree", 0x4C9950),
            mark("sign", "Sign", "signpost.right.fill", 0xC7B08A), mark("pc", "PC", "desktopcomputer", 0x6E8BB5), mark("heal", "Healing Spot", "heart.fill", 0xF0708A), mark("gym", "Gym", "trophy.fill", 0xD8A73A),
            mark("mart", "Poké Mart", "storefront.fill", 0x3F7FD0), mark("fishing", "Fishing Spot", "figure.fishing", 0x3FA0B8), mark("rare", "Rare Spot", "sparkles", 0xF5D65A),
        ]
        return Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    }()
    /// Nobody walks through these, so nothing wild appears on them. A ledge can be jumped over.
    static let closed: Set<String> = [
        "wall", "tree", "fence", "building", "statue", "furniture", "counter", "cuttree", "rocksmash", "boulder", "rockclimb", "locked", "gate", "inway",
    ]
}

/// One map of a game: a floor of blocks in layers, with what stands on it. Read only.
struct GameMap: Decodable, Identifiable {
    struct Layer: Decodable {
        let id: String, name: String, height: Int, color: Int
        let hidden: Bool
        /// Wild Pokémon appear on every bit of floor, as in a cave.
        let wild: Bool
        /// "." is empty, the letters are in `MapKind.byLetter`.
        let rows: [[Character]]

        private enum Key: String, CodingKey { case id, name, height, color, hidden, wild, rows }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            id = try c.decode(String.self, forKey: .id); name = try c.decode(String.self, forKey: .name)
            height = try c.decode(Int.self, forKey: .height); color = try c.decode(Int.self, forKey: .color)
            hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
            wild = try c.decodeIfPresent(Bool.self, forKey: .wild) ?? false
            rows = try c.decode([String].self, forKey: .rows).map(Array.init)
        }
        func has(_ x: Int, _ y: Int) -> Bool { rows.indices.contains(y) && rows[y].indices.contains(x) && rows[y][x] != "." }
    }
    /// One end of a way to somewhere else. `to` is the other end.
    struct Door: Decodable, Identifiable, Equatable {
        let id: String, kind: String, letter: String, layer: String, x: Int, y: Int
        let to: String?
        var spot: MapSpot { .init(x: x, y: y) }
        var isEdge: Bool { kind == "Map Edge" }
        var symbol: String {
            switch kind {
            case "Door": "door.left.hand.open"
            case "Cave Entrance": "mountain.2.fill"
            case "Ladder": "arrow.up.arrow.down"
            case "Stairs": "stairs"
            case "Escalator": "figure.stairs"
            case "Elevator": "arrow.up.arrow.down.square"
            case "Hole": "circle.dashed"
            case "Warp Tile": "sparkle"
            case "Map Edge": "rectangle.portrait.and.arrow.right"
            case "Dive Spot": "arrow.down.circle"
            case "Landing Spot": "mappin"
            default: "arrow.right"
            }
        }
    }
    /// The entry of the encounter tables a gift, a trade or a standing Pokémon is.
    struct Entry: Decodable, Hashable { let place: String, area: String, method: String, p: Int? }
    struct Thing: Decodable, Equatable {
        let kind: String, layer: String, x: Int, y: Int
        let name: String?
        let faces: [MapSide]?
        let sight: Int?
        /// Only in these games; nil is all of them.
        let only: [String]?
        let entry: Entry?
        var spot: MapSpot { .init(x: x, y: y) }
    }
    /// A part of a layer with Pokémon of its own. Without a place there are none in it.
    struct Zone: Decodable {
        let layer: String, place: String?, area: String?
        let spots: Set<MapSpot>
        private enum Key: String, CodingKey { case layer, place, area, runs }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            layer = try c.decode(String.self, forKey: .layer)
            place = try c.decodeIfPresent(String.self, forKey: .place); area = try c.decodeIfPresent(String.self, forKey: .area)
            var spots: Set<MapSpot> = []
            for r in try c.decode([[Int]].self, forKey: .runs) where r.count == 3 && r[1] >= 0 && r[1] <= r[2] && r[2] < 200 {
                for x in r[1]...r[2] { spots.insert(.init(x: x, y: r[0])) }
            }
            self.spots = spots
        }
    }

    let format: Int, id: String, name: String, width: Int, depth: Int
    let layers: [Layer], doors: [Door], things: [Thing], zones: [Zone]
    let folder: String?
    /// The place in `encounters/<game>.json` it shows, and one area of it.
    let place: String?, area: String?

    private enum Key: String, CodingKey { case format, id, name, width, depth, layers, doors, things, zones, folder, place, area }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        format = try c.decode(Int.self, forKey: .format); id = try c.decode(String.self, forKey: .id); name = try c.decode(String.self, forKey: .name)
        width = try c.decode(Int.self, forKey: .width); depth = try c.decode(Int.self, forKey: .depth)
        layers = try c.decode([Layer].self, forKey: .layers)
        doors = try c.decodeIfPresent([Door].self, forKey: .doors) ?? []
        things = try c.decodeIfPresent([Thing].self, forKey: .things) ?? []
        zones = try c.decodeIfPresent([Zone].self, forKey: .zones) ?? []
        folder = try c.decodeIfPresent(String.self, forKey: .folder)
        place = try c.decodeIfPresent(String.self, forKey: .place); area = try c.decodeIfPresent(String.self, forKey: .area)
    }

    /// Checked before it is drawn, so a broken file can't crash the app.
    var isValid: Bool {
        format == 1 && (1...200).contains(width) && (1...200).contains(depth) && !layers.isEmpty
            && layers.allSatisfy { $0.rows.count == depth && $0.rows.allSatisfy { $0.count == width } && (-50...50).contains($0.height) }
    }
    /// The heights one can be at, from the top. A layer of nothing but walls, trees and roofs isn't one.
    var levels: [Layer] {
        layers.filter { layer in
            let taken = Set(things.filter { $0.layer == layer.id }.map(\.spot))
            return !layer.hidden && layer.rows.indices.contains { y in layer.rows[y].indices.contains { layer.has($0, y) && !taken.contains(.init(x: $0, y: y)) } }
        }
        .sorted { $0.height > $1.height }
    }

    private var floor: Int? {
        guard let m = name.wholeMatch(of: /(B?)([0-9]{1,2})F/) else { return nil }
        return (Int(m.2) ?? 0) * (m.1.isEmpty ? 1 : -1)
    }
    /// 3F, 2F, 1F, B1F from top to bottom, everything else by name.
    static func before(_ a: GameMap, _ b: GameMap) -> Bool {
        if let x = a.floor, let y = b.floor { return x > y }
        return a.name.localizedStandardCompare(b.name) == .orderedAscending
    }
}

struct MapFolder: Decodable, Identifiable {
    let id: String, name: String
    let parent: String?
    /// The games everything inside belongs to.
    let games: [String]?
}

/// All maps with their folders: the game, its region, then the places.
struct MapBook {
    let maps: [String: GameMap], folders: [String: MapFolder]
    private let doors: [String: String]
    private let mapsIn: [String: [GameMap]], foldersIn: [String: [MapFolder]]
    private static let top = ""

    init(maps: [GameMap] = [], folders: [MapFolder] = []) {
        let maps = maps.filter(\.isValid)
        let known = Dictionary(folders.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.folders = known
        self.maps = Dictionary(maps.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        doors = Dictionary(maps.flatMap { m in m.doors.map { ($0.id, m.id) } }, uniquingKeysWith: { a, _ in a })
        // What is in a folder that is gone shows at the top.
        mapsIn = Dictionary(grouping: self.maps.values) { m in m.folder.flatMap { known[$0]?.id } ?? Self.top }.mapValues { $0.sorted(by: GameMap.before) }
        foldersIn = Dictionary(grouping: known.values) { f in f.parent.flatMap { known[$0]?.id } ?? Self.top }
            .mapValues { $0.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    }

    var isEmpty: Bool { maps.isEmpty }
    func maps(in folder: String?) -> [GameMap] { mapsIn[folder ?? Self.top] ?? [] }
    func folders(in folder: String?) -> [MapFolder] { foldersIn[folder ?? Self.top] ?? [] }
    /// From the top down to the folder itself.
    func path(_ id: String?) -> [MapFolder] {
        var list: [MapFolder] = [], next = id.flatMap { folders[$0] }
        while let f = next, !list.contains(where: { $0.id == f.id }) { list.insert(f, at: 0); next = f.parent.flatMap { folders[$0] } }
        return list
    }
    /// The games of a folder, from itself or the nearest one above.
    func games(_ folder: String?) -> [Game] { (path(folder).last { !($0.games ?? []).isEmpty }?.games ?? []).compactMap(Game.init(rawValue:)) }
    /// Every map in a folder and in those inside it.
    func all(in folder: String?) -> [GameMap] { maps(in: folder) + folders(in: folder).flatMap { all(in: $0.id) } }

    /// The regions of a game's folder; the folder itself if it has maps of its own.
    func regions(_ folder: MapFolder) -> [MapFolder] {
        maps(in: folder.id).isEmpty ? folders(in: folder.id).filter { !all(in: $0.id).isEmpty } : [folder]
    }
    /// One entry per game (user, 2026-12-25), oldest first.
    var starts: [(folder: MapFolder, games: [Game])] {
        folders(in: nil).filter { !all(in: $0.id).isEmpty }.map { ($0, games($0.id)) }
        .sorted { ($0.games.first.flatMap(Self.order.firstIndex) ?? 999) < ($1.games.first.flatMap(Self.order.firstIndex) ?? 999) }
    }
    private static let order = Game.allCases

    /// The other end of a way.
    func other(_ door: GameMap.Door) -> (map: GameMap, door: GameMap.Door)? {
        guard let to = door.to, let map = doors[to].flatMap({ maps[$0] }), let end = map.doors.first(where: { $0.id == to }) else { return nil }
        return (map, end)
    }
    /// The names of the maps behind its doors, by the door's id.
    func leads(_ map: GameMap) -> [String: String] {
        Dictionary(map.doors.compactMap { d in other(d).map { (d.id, $0.map.name) } }, uniquingKeysWith: { a, _ in a })
    }
    /// "1F" alone says little: with the building or cave it's in, unless that is where it's read.
    func name(_ map: GameMap, from here: GameMap? = nil) -> String {
        let path = path(map.folder)
        guard path.count > 2, let folder = path.last, folder.id != here?.folder, folder.name != here?.name else { return map.name }
        return "\(folder.name) · \(map.name)"
    }
}

/// The maps: downloaded the first time Maps is opened, and kept. They have a repo of their own, with one file per pair of games
/// and a list of the files with their hashes (0.9.9).
@MainActor @Observable
final class MapStore {
    static let shared = MapStore()
    nonisolated static let baseURL = URL(string: "https://raw.githubusercontent.com/Louid187/poketracker-maps/main/")!
    /// Goes up when older apps can't read the maps any more: they then keep what they have.
    nonisolated static let format = 1

    /// nil until they were read.
    private(set) var book: MapBook?
    private(set) var failed = false
    @ObservationIgnored private var busy = false
    /// Newer files came while the maps may be open: read the next time Maps is opened.
    @ObservationIgnored private var stale = false
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let fetch: (URL) async throws -> Data

    init(folder: URL? = nil, fetch: @escaping (URL) async throws -> Data = DataUpdater.fresh) {
        self.folder = folder ?? Platform.supportFolder.appending(path: "Maps", directoryHint: .isDirectory)
        self.fetch = fetch
    }

    private var list: URL { folder.appending(path: "versions.json") }
    /// What is on this device; nil without maps.
    private var saved: DataFiles.Manifest? { DataFiles.manifest(list) }
    var isDownloaded: Bool { FileManager.default.fileExists(atPath: list.path) }

    /// Reads the maps, downloading them first if there are none.
    func load() async {
        guard !busy, book == nil || stale else { return }
        busy = true
        failed = false
        defer { busy = false }
        var read = await Self.open(folder)
        if read.isEmpty, (try? await download()) != nil { read = await Self.open(folder) }
        stale = false
        if !read.isEmpty { book = read } else if book == nil { failed = true }
    }

    /// Downloads newer maps if there are any on the device. Says whether something changed.
    func refresh() async throws -> Bool {
        guard isDownloaded, !busy else { return false }
        busy = true
        defer { busy = false }
        let changed = try await download()
        if changed { stale = true }
        return changed
    }

    private func download() async throws -> Bool {
        let data = try await fetch(Self.baseURL.appending(path: "versions.json"))
        let latest = try JSONDecoder().decode(DataFiles.Manifest.self, from: data)
        guard latest.format == Self.format else { throw URLError(.cannotParseResponse) }
        var new: [String: Data] = [:]
        for (name, hash) in latest.files {
            // Only plain names: nothing is written outside the folder.
            guard !name.contains("/"), name.hasSuffix(".json"), name != "versions.json" else { throw URLError(.cannotParseResponse) }
            if let old = try? Data(contentsOf: folder.appending(path: name)), DataFiles.hash(old) == hash { continue }
            let file = try await fetch(Self.baseURL.appending(path: name))
            guard DataFiles.hash(file) == hash else { throw URLError(.cannotParseResponse) }
            new[name] = file
        }
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, file) in new { try file.write(to: folder.appending(path: name), options: .atomic) }
        // Last: only now the new files count.
        try data.write(to: list, options: .atomic)
        for f in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where f != "versions.json" && latest.files[f] == nil {
            try? files.removeItem(at: folder.appending(path: f))
        }
        return !new.isEmpty
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: folder)
        book = nil
        failed = false
    }

    private struct File: Decodable {
        /// A map that can't be read doesn't take the others with it.
        struct Item: Decodable { let map: GameMap?; init(from decoder: Decoder) throws { map = try? GameMap(from: decoder) } }
        let folders: [MapFolder], maps: [Item]
    }
    nonisolated static func open(_ folder: URL) async -> MapBook {
        guard let list = DataFiles.manifest(folder.appending(path: "versions.json")), list.format == format else { return MapBook() }
        let files = await withTaskGroup(of: File?.self) { group in
            for name in list.files.keys {
                group.addTask { try? JSONDecoder().decode(File.self, from: Data(contentsOf: folder.appending(path: name))) }
            }
            var all: [File] = []
            for await file in group { if let file { all.append(file) } }
            return all
        }
        return MapBook(maps: files.flatMap { $0.maps.compactMap(\.map) }, folders: files.flatMap(\.folders))
    }
}

/// The Pokémon of a map. The tables stay in `encounters/<game>.json`; the map says where: on which ground, or at which thing.
struct MapWild {
    struct Table: Identifiable {
        let id: String, name: String, area: String
        let table: VersionPlaces.Table
        let rows: [VersionPlaces.Row]
        /// By layer.
        let spots: [String: Set<MapSpot>]
        /// The spots of single Pokémon, such as gifts.
        fileprivate(set) var single: [Int: [String: Set<MapSpot>]] = [:]

        func spots(of pokemonID: Int) -> [String: Set<MapSpot>] { single[pokemonID] ?? spots }
    }
    private(set) var tables: [Table] = []

    enum Where: Equatable { case ground(Set<Character>, floor: Bool), things(Set<String>), single, elsewhere }
    static func spot(_ method: String) -> Where {
        switch method {
        case "walk", "horde", "sos", "dexnav", "overworld", "overworld-special": .ground(["G", "V", "M", "a"], floor: true)
        case "grass-spots", "bug-contest": .ground(["G"], floor: false)
        case "dark-grass": .ground(["V"], floor: false)
        case "cave-spots": .ground([], floor: true)
        case "surf", "surf-spots", "old-rod", "good-rod", "super-rod", "super-rod-spots", "bubbling-spots", "overworld-water", "overworld-water-special": .ground(["w", "D"], floor: false)
        case "seaweed": .ground(["e"], floor: false)
        case "bridge-spots": .ground(["b"], floor: false)
        case "red-flowers", "yellow-flowers", "purple-flowers": .ground(["f"], floor: false)
        case "rock-smash": .things(["rocksmash"])
        case "headbutt", "headbutt-low", "headbutt-normal", "headbutt-high": .things(["headbutt"])
        case "honey-tree": .things(["honey"])
        case "berry-trees": .things(["berry"])
        case "feebas-tile-fishing": .things(["fishing"])
        case "static", "gift", "gift-egg", "npc-trade", "pokeflute", "squirt-bottle", "wailmer-pail", "devon-scope": .single
        default: .elsewhere
        }
    }
    private static let notFloor: Set<Character> = [".", "w", "D", "h", "W", "o", "e"]

    init() {}
    /// Only what has a spot on this map in this game.
    init(_ map: GameMap, game: Game, file: EncounterFile) {
        let places = VersionPlaces(versions: [(game: game, file: file)])
        let things = map.things.filter { $0.only?.contains(game.rawValue) ?? true }
        // The map itself, then every zone with a place.
        let parts: [(zone: Int?, place: String, area: String?)] = (map.place.map { [(nil, $0, map.area)] } ?? [])
            + map.zones.enumerated().compactMap { i, z in z.place.map { (i, $0, z.area) } }
        for part in parts {
            for area in places.areas(of: part.place) where part.area == nil || part.area == area {
                for t in places.tables(at: part.place, area: area) { add(t, part, area, map, things) }
            }
        }
        // Gifts and trades of a place nothing else on the map belongs to.
        let named = Set(parts.map(\.place))
        for place in VersionPlaces.together([things.compactMap(\.entry?.place)]) where !named.contains(place) {
            for area in places.areas(of: place) {
                for t in places.tables(at: place, area: area) where Self.spot(t.parts[0].table.method) == .single { add(t, (nil, place, nil), area, map, things) }
            }
        }
    }

    private mutating func add(_ t: VersionPlaces.Table, _ part: (zone: Int?, place: String, area: String?), _ area: String, _ map: GameMap, _ things: [GameMap.Thing]) {
        let method = t.parts[0].table.method, all = t.all(chosen: t.defaultChoice), where_ = Self.spot(method)
        var rows = all.now + all.other, spots: [String: Set<MapSpot>] = [:], single: [Int: [String: Set<MapSpot>]] = [:]
        for layer in map.layers {
            let zones = map.zones.enumerated().filter { $0.element.layer == layer.id }
            func mine(_ s: MapSpot) -> Bool { zones.first { $0.element.spots.contains(s) }?.offset == part.zone }
            let here = things.filter { $0.layer == layer.id }
            var found: Set<MapSpot> = []
            switch where_ {
            case .ground(let letters, let floor):
                let closed = Set(here.filter { MapKind.closed.contains($0.kind) }.map(\.spot))
                for y in layer.rows.indices {
                    for x in layer.rows[y].indices {
                        let l = layer.rows[y][x], s = MapSpot(x: x, y: y)
                        if letters.contains(l) || floor && layer.wild && !Self.notFloor.contains(l), !closed.contains(s), mine(s) { found.insert(s) }
                    }
                }
            case .things(let kinds): found = Set(here.filter { kinds.contains($0.kind) && mine($0.spot) }.map(\.spot))
            case .single:
                for thing in here {
                    guard let e = thing.entry, e.place == part.place, e.area == area, e.method == method else { continue }
                    found.insert(thing.spot)
                    for id in e.p.map({ [$0] }) ?? rows.map(\.pokemonID) { single[id, default: [:]][layer.id, default: []].insert(thing.spot) }
                }
            case .elsewhere: break
            }
            if !found.isEmpty { spots[layer.id] = found }
        }
        if where_ == .single { rows = rows.filter { single[$0.pokemonID] != nil } }
        guard !spots.isEmpty, !rows.isEmpty else { return }
        // Area names only where they tell something apart.
        tables.append(Table(id: "\(part.zone ?? -1)|\(part.place)|\(area)|\(t.id)", name: t.shortName, area: part.area == nil ? area : "", table: t, rows: rows, spots: spots, single: single))
    }
}
