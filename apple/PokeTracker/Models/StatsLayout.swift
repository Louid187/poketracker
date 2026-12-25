import CoreGraphics
import Foundation

/// The tiles of the Stats page, in order and with their sizes (0.9.3). Kept per device.
struct StatsLayout: Equatable {
    enum Size: String, CaseIterable, Comparable {
        case small = "s", half = "h", wide = "w", large = "l"

        /// Of six.
        var columns: Int {
            switch self {
            case .small: 2
            case .half: 3
            case .wide, .large: 6
            }
        }
        var name: String {
            switch self {
            case .small: "Small"
            case .half: "Medium"
            case .wide: "Wide"
            case .large: "Large"
            }
        }
        private var rank: Int { Self.allCases.firstIndex(of: self)! }
        static func < (a: Size, b: Size) -> Bool { a.rank < b.rank }
    }

    enum Kind: String, CaseIterable {
        case today, achievements, calendar, goals, year
        case unique, phases, active, luck, average, normal
        case luckiest, longest, unluckiest, ranking, games, places, methods, balls, types

        /// Not on the usual page.
        var isExtra: Bool { [.balls, .types, .unluckiest, .ranking].contains(self) }

        var title: String {
            switch self {
            case .today: "Done Today"
            case .achievements: "Achievements"
            case .calendar: "Hunting Calendar"
            case .goals: "Goals"
            case .year: "Year in Shinies"
            case .unique: "Unique Shinies"
            case .phases: "Phases"
            case .active: "Active Hunts"
            case .luck: "Luck"
            case .average: "Average Hunt"
            case .normal: "Normal"
            case .luckiest: "Luckiest"
            case .longest: "Longest"
            case .unluckiest: "Unluckiest"
            case .ranking: "Luck Ranking"
            case .games: "By Game"
            case .places: "Where They Are Now"
            case .methods: "By Method"
            case .balls: "By Ball"
            case .types: "By Type"
            }
        }
        var symbol: String {
            switch self {
            case .today: "checkmark.circle.fill"
            case .achievements: "medal.fill"
            case .calendar: "calendar"
            case .goals: "target"
            case .year: "sparkles"
            case .unique: "star.fill"
            case .phases: "arrow.triangle.2.circlepath"
            case .active: "play.fill"
            case .luck: "dice.fill"
            case .average: "clock.fill"
            case .normal: "square.grid.3x3.fill"
            case .luckiest: "trophy.fill"
            case .longest: "hourglass"
            case .unluckiest: "cloud.rain.fill"
            case .ranking: "list.number"
            case .games: "gamecontroller.fill"
            case .places: "map.fill"
            case .methods: "chart.bar.fill"
            case .balls: "circle.circle.fill"
            case .types: "drop.fill"
            }
        }
        /// Just a number: nothing more to show in a large tile.
        var isNumber: Bool { [.unique, .phases, .active, .luck, .average, .normal].contains(self) }
        var sizes: [Size] { isNumber ? [.small, .half, .wide] : Size.allCases }
        var usual: Size {
            switch self {
            case .today, .achievements, .goals, .year: .half
            case .unique, .phases, .active, .luck, .average, .normal: .small
            case .calendar, .luckiest, .longest, .unluckiest: .wide
            case .ranking, .games, .places, .methods, .balls, .types: .large
            }
        }
    }

    struct Tile: Identifiable, Equatable {
        /// A kind, or "goal/" and the id of a pinned goal.
        let id: String
        var size: Size

        static let goalPrefix = "goal/"
        init(_ kind: Kind, _ size: Size? = nil) { id = kind.rawValue; self.size = size ?? kind.usual }
        init(goal: String, _ size: Size = .wide) { id = Self.goalPrefix + goal; self.size = size }

        var kind: Kind? { Kind(rawValue: id) }
        var goalID: String? { id.hasPrefix(Self.goalPrefix) ? String(id.dropFirst(Self.goalPrefix.count)) : nil }
        var sizes: [Size] { kind?.sizes ?? Size.allCases }
    }

    static let key = "statsLayout"
    var tiles: [Tile]

    static let usual = StatsLayout(tiles: Kind.allCases.filter { !$0.isExtra }.map { Tile($0) })

    init(tiles: [Tile]) { self.tiles = tiles }

    /// Nothing saved = the usual page. What this version doesn't know is left out.
    init(raw: String) {
        guard raw.hasPrefix("1;") else { self = .usual; return }
        var seen: Set<String> = []
        tiles = raw.dropFirst(2).split(separator: ",").compactMap { part in
            let p = part.split(separator: "=").map(String.init)
            guard p.count == 2, let size = Size(rawValue: p[1]), seen.insert(p[0]).inserted else { return nil }
            var tile: Tile? = Kind(rawValue: p[0]).map { Tile($0, size) }
            if tile == nil, p[0].hasPrefix(Tile.goalPrefix) { tile = Tile(goal: String(p[0].dropFirst(Tile.goalPrefix.count)), size) }
            guard let tile, tile.sizes.contains(size) else { return nil }
            return tile
        }
    }

    var raw: String { "1;" + tiles.map { "\($0.id)=\($0.size.rawValue)" }.joined(separator: ",") }

    /// With a tile for every pinned goal. The Goals tile already shows the first one.
    func with(pins: [String]) -> StatsLayout {
        let own = tiles.contains { $0.kind == .goals } ? Array(pins.dropFirst()) : pins
        var list = tiles.filter { t in t.goalID.map(own.contains) ?? true }
        for id in own where !list.contains(where: { $0.goalID == id }) {
            let after = list.lastIndex { $0.goalID != nil } ?? list.firstIndex { $0.kind == .year } ?? list.firstIndex { $0.kind == .goals }
            list.insert(Tile(goal: id), at: after.map { $0 + 1 } ?? list.count)
        }
        return StatsLayout(tiles: list)
    }

    /// The kinds that aren't on the page.
    var missing: [Kind] { Kind.allCases.filter { k in !tiles.contains { $0.kind == k } } }

    mutating func move(_ id: String, to target: String) {
        guard id != target, let from = tiles.firstIndex(where: { $0.id == id }), let to = tiles.firstIndex(where: { $0.id == target }) else { return }
        tiles.insert(tiles.remove(at: from), at: to)
    }

    mutating func move(_ id: String, by steps: Int) {
        guard let from = tiles.firstIndex(where: { $0.id == id }), tiles.indices.contains(from + steps) else { return }
        tiles.insert(tiles.remove(at: from), at: from + steps)
    }

    mutating func resize(_ id: String, _ size: Size) {
        guard let i = tiles.firstIndex(where: { $0.id == id }), tiles[i].sizes.contains(size) else { return }
        tiles[i].size = size
    }

    /// The size a corner dragged this far gives. Down counts like to the right, for tiles that already touch the edge.
    static func size(from start: Size, dragged: CGSize, width: CGFloat, allowed: [Size]) -> Size {
        func edge(_ s: Size) -> CGFloat { s == .large ? width + 110 : width * CGFloat(s.columns) / 6 }
        let way = abs(dragged.width) > abs(dragged.height) ? dragged.width : dragged.height
        let to = edge(start) + way
        return allowed.min { abs(edge($0) - to) < abs(edge($1) - to) } ?? start
    }

    /// The tiles of each row for these sizes.
    static func rows(_ columns: [Int]) -> [Range<Int>] {
        var rows: [Range<Int>] = [], start = 0, used = 0
        for (i, c) in columns.enumerated() {
            if used + c > 6 { rows.append(start..<i); start = i; used = 0 }
            used += c
        }
        if start < columns.count { rows.append(start..<columns.count) }
        return rows
    }
}

/// The big number at the top of Stats, and the Pokémon beside it.
enum StatsTop {
    static let numberKey = "statsTopNumber", pokemonKey = "statsTopPokemon"
    enum Number: String, CaseIterable, Identifiable {
        case shinies = "Shinies", unique = "Unique Shinies", encounters = "Encounters", time = "Time Hunted", normal = "Normal", luck = "Luck"
        var id: String { rawValue }
    }
    enum Face: String, CaseIterable, Identifiable {
        case latest = "Latest Shiny", luckiest = "Luckiest", longest = "Longest"
        var id: String { rawValue }
    }
}
