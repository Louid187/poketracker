import Foundation

/// How catching works in the Safari Zones and the Great Marsh (shared/data/safari.json, built by tools/build_safari.py).
struct SafariBook: Decodable {
    struct Rules: Decodable {
        struct Move: Decodable { let catchRate: Int?, flee: Int?
            enum CodingKeys: String, CodingKey { case catchRate = "catch", flee }
        }
        struct Throw: Decodable { let always: Move, often: Move }
        let balls: Int
        // Hoenn and Kanto
        let scale: [Int]?
        let startFlee: Int?, minFlee: Int?, fleePercent: Int?, max: Int?
        let nearCatch: [Int]?, nearFlee: [Int]?
        let pokeblock: [String: [Int]]?
        let turns: [Int]?
        let baitMinCatch: Int?, rockFlee: Int?, baitFlee: Int?
        // Sinnoh and Johto
        let stages: [[Int]]?
        let oftenPercent: Int?
        let bait: Throw?, mud: Throw?
    }
    struct Zone: Decodable { let rules: String, pokemon: [String: [Int]] }
    struct Johto: Decodable { let maxBlocks: Int, days: [String: [Int]] }

    let rules: [String: Rules]
    let games: [String: Zone]
    let johto: Johto

    static let shared: SafariBook? = DataFiles.url("safari").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(SafariBook.self, from: $0) }

    /// Oldest first.
    var playable: [Game] { Game.byGeneration.sorted { $0.generation < $1.generation }.flatMap(\.games).filter { games[$0.rawValue] != nil } }

    func odds(_ pokemon: Int, in game: Game) -> SafariOdds? {
        guard let zone = games[game.rawValue], let rules = rules[zone.rules], let rate = zone.pokemon[String(pokemon)] else { return nil }
        return SafariOdds(rules: rules, rate: rate[0], flee: rate.count > 1 ? rate[1] : 0)
    }
    func pokemon(in game: Game) -> [Int] { (games[game.rawValue]?.pokemon.keys).map { $0.compactMap(Int.init) } ?? [] }

    /// What the zone is called in the encounter data.
    static func zone(_ game: Game) -> String {
        switch game {
        case .diamond, .pearl, .platinum: "Great Marsh"
        case .heartGold, .soulSilver: "Johto Safari Zone"
        default: "Safari Zone"
        }
    }

    /// How often a block of this kind counts after so many days.
    func times(_ kind: SafariBlock, days: Int) -> Int { max(1, johto.days[kind.dataName]?.count { $0 <= days } ?? 1) }
}

enum SafariBlock: String, CaseIterable, Identifiable, Codable {
    case plains, forest, peak, water
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var dataName: String { self == .water ? "waterside" : rawValue }
    var type: String { ["plains": "grass", "forest": "bug", "peak": "rock", "water": "water"][rawValue]! }
    var symbol: String { ["plains": "leaf.fill", "forest": "tree.fill", "peak": "mountain.2.fill", "water": "drop.fill"][rawValue]! }

    /// The points a Pokémon needs, the fewest first; empty if it is also there without blocks.
    static func needs(of pokemon: Int, in file: EncounterFile) -> [SafariBlock: Int] {
        var found: [[SafariBlock: Int]] = []
        for area in file.locations.filter({ $0.name == "Johto Safari Zone" }).flatMap(\.areas) {
            for e in area.tables.flatMap(\.entries) where e.p == pokemon {
                var need: [SafariBlock: Int] = [:]
                for c in e.c ?? [] {
                    let parts = c.split(separator: "-")
                    guard c.hasPrefix("johto-safari-blocks-"), parts.count == 6, let kind = SafariBlock(rawValue: String(parts[3])), let n = Int(parts[5]) else { continue }
                    need[kind] = n
                }
                found.append(need)
            }
        }
        return found.min { $0.values.reduce(0, +) < $1.values.reduce(0, +) } ?? [:]
    }
}

enum SafariThrow: String, Codable, CaseIterable, Identifiable {
    case ball, bait, mud, rock, near, block
    var id: String { rawValue }
    var name: String {
        switch self {
        case .ball: "Ball"
        case .bait: "Bait"
        case .mud: "Mud"
        case .rock: "Rock"
        case .near: "Go Near"
        case .block: "Pokéblock"
        }
    }
    var symbol: String {
        switch self {
        case .ball: "circle.circle.fill"
        case .bait: "leaf.fill"
        case .mud: "drop.fill"
        case .rock: "mountain.2.fill"
        case .near: "figure.walk"
        case .block: "cube.fill"
        }
    }
}

/// What the game says after a throw.
enum SafariMood: String, Codable {
    case watching, eating, angry
    case curious, enthralled, ignored
    var name: String { rawValue.capitalized }
}

/// The chances against one Pokémon. It decides to flee before the throw counts, so a throw only changes the next turn.
struct SafariOdds {
    struct State: Hashable {
        /// Hoenn and Kanto: the games' factors, 0 to 20. Sinnoh and Johto: stages, −6 to 6.
        var hold: Int
        var flee: Int
        var mood = SafariMood.watching
        /// Kanto: how likely the mood lasts 1 to 6 more turns, in percent.
        var lasts: [Int] = []
        var nears = 0
        var blocks = 0
        /// Hoenn: how it took the last Pokéblock.
        var taste: SafariMood?
    }
    struct Outcome { let chance: Double, state: State, mood: SafariMood? }

    let rules: SafariBook.Rules
    let rate: Int
    let flee: Int

    private var isStaged: Bool { rules.stages != nil }
    private var isKanto: Bool { rules.rockFlee != nil }
    private var limit: Int { rules.max ?? 20 }
    private func factor(_ rate: Int) -> Int { rate * (rules.scale?[0] ?? 100) / (rules.scale?[1] ?? 1275) }

    var throwsAllowed: [SafariThrow] { isStaged ? [.ball, .bait, .mud] : isKanto ? [.ball, .bait, .rock] : [.ball, .block, .near] }

    var start: State {
        if isStaged { return State(hold: 0, flee: 0) }
        return State(hold: factor(rate), flee: isKanto ? max(rules.minFlee ?? 2, factor(flee)) : rules.startFlee ?? 3)
    }

    /// One ball. Four checks, as with every ball of that time.
    func catchChance(_ s: State) -> Double {
        let r = if let stages = rules.stages { rate * stages[s.hold + 6][0] / stages[s.hold + 6][1] } else { s.hold * (rules.scale?[1] ?? 1275) / (rules.scale?[0] ?? 100) }
        let odds = min(255, r) * 15 / 10 / 3
        guard odds > 0 else { return 0 }
        guard odds <= 254 else { return 1 }
        func root(_ n: Int) -> Int { Int(Double(n).squareRoot()) }
        return pow(min(1, Double(1_048_560 / root(root(16_711_680 / odds))) / 65536), 4)
    }

    /// In one turn.
    func fleeChance(_ s: State) -> Double {
        if let stages = rules.stages { return min(1, Double(min(255, flee * stages[s.flee + 6][0] / stages[s.flee + 6][1]) + 1) / 255) }
        let f = switch s.mood {
        case .angry: min(limit, s.flee * (rules.rockFlee ?? 2))
        case .eating: max(1, s.flee / (rules.baitFlee ?? 4))
        default: s.flee
        }
        return min(1, Double(f * (rules.fleePercent ?? 5)) / 100)
    }

    /// Where a throw can lead if the Pokémon stays, the most likely first.
    func outcomes(_ s: State, _ t: SafariThrow) -> [Outcome] {
        if isStaged {
            guard let rule = t == .bait ? rules.bait : t == .mud ? rules.mud : nil else { return [Outcome(chance: 1, state: s, mood: nil)] }
            func moved(_ s: State, _ m: SafariBook.Rules.Move) -> State {
                State(hold: min(6, max(-6, s.hold + (m.catchRate ?? 0))), flee: min(6, max(-6, s.flee + (m.flee ?? 0))))
            }
            let often = Double(rules.oftenPercent ?? 90) / 100, always = moved(s, rule.always)
            return [Outcome(chance: often, state: moved(always, rule.often), mood: nil), Outcome(chance: 1 - often, state: always, mood: nil)]
        }
        var n = s
        if isKanto {
            if t != .ball {
                let turns = rules.turns ?? [2, 6], mood = t == .bait ? SafariMood.eating : .angry
                // More throws of the same add up.
                let old = s.mood == mood ? [0] + s.lasts.map(Double.init) : [1, 0, 0, 0, 0, 0, 0]
                var sum = [Double](repeating: 0, count: 7)
                for (i, p) in old.enumerated() where p > 0 { for more in turns[0]...turns[1] { sum[min(6, i + more)] += p } }
                n.mood = mood
                n.lasts = Self.percent(Array(sum[1...]))
                n.hold = t == .bait ? max(rules.baitMinCatch ?? 3, s.hold / 2) : min(limit, s.hold * 2)
            }
            guard n.mood != .watching else { return [Outcome(chance: 1, state: n, mood: .watching)] }
            // Its turn takes one off.
            let ends = Double(n.lasts[0]) / Double(max(1, n.lasts.reduce(0, +)))
            var over = n
            over.mood = .watching
            over.lasts = []
            if n.mood == .angry { over.hold = factor(rate) }
            var on = n
            on.lasts = Self.percent((n.lasts.dropFirst() + [0]).map(Double.init))
            return [Outcome(chance: 1 - ends, state: on, mood: n.mood), Outcome(chance: ends, state: over, mood: .watching)]
                .filter { $0.chance > 0 }.sorted { $0.chance > $1.chance }
        }
        switch t {
        case .near:
            let i = min(s.nears, 3)
            n.hold = min(limit, s.hold + (rules.nearCatch?[i] ?? 0))
            n.flee = min(limit, s.flee + (rules.nearFlee?[i] ?? 0))
            n.nears = min(3, s.nears + 1)
        case .block:
            // One taste: 17 of 25 natures don't mind it, 4 like it, 4 don't. The same one is always taken the same way,
            // and after one it ignores comes another taste.
            let ways: [(Double, SafariMood)] = switch s.taste {
            case nil: [(0.68, .curious), (0.16, .enthralled), (0.16, .ignored)]
            case .ignored: [(0.75, .curious), (0.25, .enthralled)]
            case let same?: [(1, same)]
            }
            return ways.map { Outcome(chance: $0.0, state: fed(s, $0.1), mood: $0.1) }
        default: break
        }
        return [Outcome(chance: 1, state: n, mood: nil)]
    }

    private func fed(_ s: State, _ mood: SafariMood) -> State {
        var n = s
        n.taste = mood
        n.blocks = min(3, s.blocks + 1)
        let off = rules.pokeblock?[mood.rawValue]?[min(s.blocks, 2)] ?? 0
        // Taking off exactly what is left makes it 0: then it can't flee at all (a bug of the games).
        if s.flee > 1 { n.flee = s.flee < off ? 1 : s.flee - off }
        return n
    }

    /// Any answer the game can give, also an unlikely one.
    func state(after t: SafariThrow, mood: SafariMood?, from s: State) -> State {
        let all = outcomes(s, t)
        if t == .block, let mood { return fed(s, mood) }
        return (all.first { $0.mood == mood } ?? all[0]).state
    }

    private static func percent(_ list: [Double]) -> [Int] {
        let sum = list.reduce(0, +)
        return list.map { sum > 0 ? Int(($0 / sum * 100).rounded()) : 0 }
    }

    /// Balls and nothing else.
    func onlyBalls(_ s: State, balls: Int) -> Double {
        let q = catchChance(s), stay = (1 - q) * (1 - fleeChance(s))
        return (0..<max(0, balls)).reduce(0) { sum, i in sum + q * pow(stay, Double(i)) }
    }
}

/// Finds the best throw by going through everything that can happen. Kept, since later turns ask for much the same.
actor SafariSolver {
    struct Advice: Equatable, Sendable {
        /// The chance to catch it in the end, if this is thrown now and the best after it.
        var chances: [SafariThrow: Double] = [:]
        var best = SafariThrow.ball
        var chance: Double { chances[best] ?? 0 }
        /// The best throws if everything goes the likeliest way, the same ones in a row together.
        var plan: [Step] = []
        struct Step: Equatable, Sendable { let thrown: SafariThrow, times: Int }
    }
    private struct Key: Hashable { let balls: Int, state: SafariOdds.State, rest: Int }
    private let odds: SafariOdds
    private var known: [Key: Double] = [:]

    init(_ odds: SafariOdds) { self.odds = odds }

    /// Throws without a ball that can follow each other. More never helps.
    private let rest = 3

    private func value(_ t: SafariThrow, _ balls: Int, _ s: SafariOdds.State, _ rest: Int) -> Double {
        let stays = 1 - odds.fleeChance(s)
        if t == .ball {
            let q = odds.catchChance(s)
            guard balls > 1, q < 1, stays > 0 else { return balls > 0 ? q : 0 }
            return q + (1 - q) * stays * odds.outcomes(s, t).reduce(0) { $0 + $1.chance * best(balls - 1, $1.state, self.rest) }
        }
        guard stays > 0, balls > 0 else { return 0 }
        return stays * odds.outcomes(s, t).reduce(0) { $0 + $1.chance * best(balls, $1.state, rest - 1) }
    }

    private func best(_ balls: Int, _ s: SafariOdds.State, _ rest: Int) -> Double {
        guard balls > 0 else { return 0 }
        let key = Key(balls: balls, state: s, rest: rest)
        if let v = known[key] { return v }
        let v = odds.throwsAllowed.filter { $0 == .ball || rest > 0 }.map { value($0, balls, s, rest) }.max() ?? 0
        known[key] = v
        return v
    }

    private func chances(_ balls: Int, _ s: SafariOdds.State, _ rest: Int) -> (all: [SafariThrow: Double], best: SafariThrow) {
        let all = Dictionary(uniqueKeysWithValues: odds.throwsAllowed.filter { $0 == .ball || rest > 0 }.map { ($0, value($0, balls, s, rest)) })
        // A ball unless something else is really better.
        let top = all.max { $0.value < $1.value }
        return (all, top.map { $0.value > (all[.ball] ?? 0) + 0.0005 ? $0.key : .ball } ?? .ball)
    }

    func advice(balls: Int, state: SafariOdds.State, steps: Int = 8) -> Advice {
        // Every ball count in turn, so that no call goes deep.
        if balls > 1 { for n in 1..<balls { _ = best(n, state, rest) } }
        let now = chances(balls, state, rest)
        var advice = Advice(chances: now.all, best: now.best)
        var s = state, left = balls, free = rest, line: [SafariThrow] = []
        while line.count < steps, left > 0 {
            let t = line.isEmpty ? now.best : chances(left, s, free).best
            line.append(t)
            if t == .ball { left -= 1; free = rest } else { free -= 1 }
            s = odds.outcomes(s, t)[0].state
        }
        for t in line {
            if let last = advice.plan.last, last.thrown == t { advice.plan[advice.plan.count - 1] = .init(thrown: t, times: last.times + 1) }
            else { advice.plan.append(.init(thrown: t, times: 1)) }
        }
        return advice
    }
}

/// A visit to a game's Safari Zone: the balls left, and the Pokémon in front of you. Kept per device.
struct SafariVisit: Codable, Equatable {
    struct Turn: Codable, Equatable { var thrown: SafariThrow, mood: SafariMood? }
    var balls = 30
    var caught = 0
    var fled = 0
    var pokemon: Int?
    var turns: [Turn] = []
    /// Johto: the blocks placed, and the days they have been there.
    var blocks: [String: Int]?
    var days: Int?

    func turns(against id: Int) -> [Turn] { pokemon == id ? turns : [] }

    func state(_ id: Int, _ odds: SafariOdds) -> SafariOdds.State {
        turns(against: id).reduce(odds.start) { odds.state(after: $1.thrown, mood: $1.mood, from: $0) }
    }

    mutating func add(_ t: SafariThrow, against id: Int, _ odds: SafariOdds) {
        guard t != .ball || balls > 0 else { return }
        if pokemon != id { pokemon = id; turns = [] }
        let mood = odds.outcomes(state(id, odds), t).first?.mood
        turns.append(Turn(thrown: t, mood: mood))
        if t == .ball { balls -= 1 }
    }

    mutating func undo() { if turns.popLast()?.thrown == .ball { balls += 1 } }

    /// The ball that caught it is the last one thrown; without one, one more goes.
    mutating func end(_ id: Int, caught got: Bool) {
        if got {
            if turns(against: id).last?.thrown != .ball { balls = max(0, balls - 1) }
            caught += 1
        } else { fled += 1 }
        pokemon = nil
        turns = []
    }

    /// Blocks and days stay.
    mutating func restart(balls n: Int) {
        balls = n; caught = 0; fled = 0; pokemon = nil; turns = []
    }

    // MARK: all games in one setting
    static let key = "safariVisits"
    static func all(_ saved: String) -> [String: SafariVisit] { (try? JSONDecoder().decode([String: SafariVisit].self, from: Data(saved.utf8))) ?? [:] }
    static func of(_ game: Game, in saved: String) -> SafariVisit { all(saved)[game.rawValue] ?? SafariVisit() }
    static func saving(_ visit: SafariVisit, of game: Game, in saved: String) -> String {
        var list = all(saved)
        list[game.rawValue] = visit
        return (try? JSONEncoder().encode(list)).map { String(decoding: $0, as: UTF8.self) } ?? saved
    }
}
