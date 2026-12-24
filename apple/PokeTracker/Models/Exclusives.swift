import Foundation

/// Two versions and what only one of them has (user, 2026-12-24).
struct VersionPair: Identifiable, Hashable {
    let left: Game
    let right: Game
    /// The generation's third version (Crystal, Emerald, Platinum). It has much of both.
    var third: Game?

    var id: String { left.rawValue }
    var games: [Game] { [left, right] }
    var name: String { "\(left.name) · \(right.name)" }

    /// Oldest first.
    static let all: [VersionPair] = {
        var seen: Set<Game> = [], pairs: [VersionPair] = []
        for game in Game.byGeneration.sorted(by: { $0.generation < $1.generation }).flatMap(\.games) where !seen.contains(game) {
            let group = game.versionGroup
            seen.formUnion(group)
            guard group.count > 1, !Availability.shared.exclusives(of: group[0]).isEmpty else { continue }
            pairs.append(VersionPair(left: group[0], right: group[1], third: group.count > 2 ? group[2] : nil))
        }
        return pairs
    }()

    /// The pair of the game played last, else the newest one.
    static func start(_ game: Game?) -> VersionPair? {
        all.first { $0.games.contains { $0 == game } || $0.third == game && game != nil } ?? all.last
    }

    /// Ids that belong together by evolution, earliest stage first, in Dex order.
    static func lines(_ ids: [Int], pokedex: Pokedex = .shared) -> [[Int]] {
        let all = Set(ids)
        /// The stage before it that is in the list: by the exact form where the evolutions name it (Galarian Farfetch’d → Sirfetch’d).
        func before(_ id: Int) -> Int? {
            Evolutions.shared.ways(to: id, in: nil).flatMap(\.from).first { all.contains($0) && $0 != id }
                ?? pokedex.earlierStages(of: id).map(\.id).last(where: all.contains)
        }
        func dex(_ id: Int) -> Int { pokedex.entry(id)?.dex ?? id }
        var lines: [Int: [(id: Int, stage: Int)]] = [:]
        for id in ids {
            var root = id, stage = 0
            while stage < 3, let earlier = before(root) { root = earlier; stage += 1 }
            lines[root, default: []].append((id, stage))
        }
        return lines.values
            .map { $0.sorted { ($0.stage, dex($0.id)) < ($1.stage, dex($1.id)) }.map(\.id) }
            .sorted { (dex($0[0]), $0[0]) < (dex($1[0]), $1[0]) }
    }

    @MainActor private static var known: [Game: [[Int]]] = [:]
    /// The lines of what only this version has, worked out once.
    @MainActor static func lines(of game: Game) -> [[Int]] {
        if let lines = known[game] { return lines }
        let lines = lines(Availability.shared.exclusives(of: game))
        known[game] = lines
        return lines
    }

    /// A line and its counterpart in the other version.
    struct Row: Hashable {
        var left: [Int]?
        var right: [Int]?
        var sides: [[Int]?] { [left, right] }
    }

    /// Both versions side by side, counterparts in the same row, in the left version's Dex order. What has none comes last.
    static func rows(_ left: [[Int]], _ right: [[Int]], counterparts: [[Int]] = Availability.shared.counterparts) -> [Row] {
        var facing: [Int: [Int]] = [:]
        var openLeft = Dictionary(uniqueKeysWithValues: left.map { ($0[0], $0) })
        var openRight = Dictionary(uniqueKeysWithValues: right.map { ($0[0], $0) })
        for pair in counterparts {
            for (a, b) in [(pair[0], pair[1]), (pair[1], pair[0])] where openLeft[a] != nil && openRight[b] != nil {
                facing[a] = openRight.removeValue(forKey: b)
                openLeft[a] = nil
            }
        }
        let alone = (left.filter { openLeft[$0[0]] != nil }, right.filter { openRight[$0[0]] != nil })
        return left.compactMap { line in facing[line[0]].map { Row(left: line, right: $0) } }
            + (0..<max(alone.0.count, alone.1.count)).map {
                Row(left: $0 < alone.0.count ? alone.0[$0] : nil, right: $0 < alone.1.count ? alone.1[$0] : nil)
            }
    }
}
