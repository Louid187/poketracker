import Foundation

/// The berries for donuts in Legends: Z-A: Mega Dimension (shared/data/donuts.json, 0.9.0).
struct DonutBook: Decodable {
    struct Berry: Decodable, Hashable, Identifiable {
        let n: String
        /// Sweet, Spicy, Sour, Bitter, Fresh.
        let f: [Int]
        /// Levels.
        let l: Int
        /// Calories.
        let c: Int
        var id: String { n }
        var isHyper: Bool { n.hasPrefix("Hyper ") }
        /// The item with its picture: Hyper Berries look like the usual ones.
        var pictureName: String { n.replacingOccurrences(of: "Hyper ", with: "") }
        /// In the chosen language; Hyper stays, it has no translated name.
        var name: String { translated.map { (isHyper ? "Hyper " : "") + $0 } ?? n }
        /// "Tanga"
        var short: String { translated ?? pictureName.replacingOccurrences(of: " Berry", with: "") }
        private var translated: String? {
            guard let language = Terms.current, let item = Items.shared.all.first(where: { $0.english == pictureName }) else { return nil }
            return language.items[String(item.id)]
        }
    }

    let flavors: [String]
    /// The flavor score each star needs.
    let stars: [Int]
    let berries: [Berry]
    /// Power → number of berries → the best recipe.
    let recipes: [String: [String: [String: Int]]]?

    static let shared: DonutBook = {
        let data = DataFiles.url("donuts").flatMap { try? Data(contentsOf: $0) } ?? Data()
        return (try? JSONDecoder().decode(DonutBook.self, from: data)) ?? DonutBook(flavors: [], stars: [], berries: [], recipes: nil)
    }()

    private static let byName = Dictionary(shared.berries.map { ($0.n, $0) }, uniquingKeysWith: { a, _ in a })
    static func berry(_ name: String) -> Berry? { byName[name] }

    /// The fewest and most berries a donut takes; better butter allows more.
    static let sizes = 3...8

    func recipe(for power: DonutPower, berries: Int) -> DonutMix? {
        recipes?[power.rawValue]?["\(berries)"].map { DonutMix($0) }
    }
}

/// The berries of one donut, in the order they were added.
struct DonutMix: Hashable {
    var berries: [String] = []

    init(berries: [String] = []) { self.berries = berries.filter { DonutBook.berry($0) != nil }.prefix(DonutBook.sizes.upperBound).map { $0 } }
    /// The most first.
    init(_ counts: [String: Int]) {
        self.init(berries: counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.flatMap { Array(repeating: $0.key, count: $0.value) })
    }
    /// As it is saved.
    init(raw: String) { self.init(berries: raw.split(separator: ",").map(String.init)) }
    var raw: String { berries.joined(separator: ",") }

    var list: [DonutBook.Berry] { berries.compactMap(DonutBook.berry) }
    var isFull: Bool { berries.count >= DonutBook.sizes.upperBound }
    /// "8× Hyper Tanga Berry"
    var lines: [(count: Int, berry: DonutBook.Berry)] {
        var out: [(count: Int, berry: DonutBook.Berry)] = []
        for b in list {
            if let i = out.firstIndex(where: { $0.berry == b }) { out[i].count += 1 } else { out.append((1, b)) }
        }
        return out
    }

    var flavors: [Int] { list.reduce(into: [0, 0, 0, 0, 0]) { sum, b in for i in 0..<5 { sum[i] += b.f[i] } } }
    var score: Int { flavors.reduce(0, +) }
    var stars: Int { DonutBook.shared.stars.count { score >= $0 } }
    private func boosted(_ n: Int) -> Int { (n * (10 + stars) + 5) / 10 }
    var levels: Int { boosted(list.reduce(0) { $0 + $1.l }) }
    var calories: Int { boosted(list.reduce(0) { $0 + $1.c }) }
    /// Empty until there are enough berries for a donut.
    var chances: [DonutPower: [Double]] { berries.count < DonutBook.sizes.lowerBound ? [:] : DonutPower.chances(flavors) }
}

/// What a donut can give, up to three of them.
enum DonutPower: String, CaseIterable, Identifiable {
    case sparkling, alpha, humungo, teensy
    case move, attack, spAtk, speed
    case berries, candies, treasure, balls, special, coins, bigHaul, charging, conservation
    case resistance, defense, spDef
    case encounter, catching

    var id: String { rawValue }

    var name: String {
        switch self {
        case .sparkling: "Sparkling Power"
        case .alpha: "Alpha Power"
        case .humungo: "Humungo Power"
        case .teensy: "Teensy Power"
        case .move: "Move Power"
        case .attack: "Attack Power"
        case .spAtk: "Sp. Atk Power"
        case .speed: "Speed Power"
        case .berries: "Item Power: Berries"
        case .candies: "Item Power: Candies"
        case .treasure: "Item Power: Treasure"
        case .balls: "Item Power: Poké Balls"
        case .special: "Item Power: Special"
        case .coins: "Item Power: Coins"
        case .bigHaul: "Big Haul Power"
        case .charging: "Mega Power Charging"
        case .conservation: "Mega Power Conservation"
        case .resistance: "Resistance Power"
        case .defense: "Defense Power"
        case .spDef: "Sp. Def Power"
        case .encounter: "Encounter Power"
        case .catching: "Catching Power"
        }
    }

    /// Its place in `DonutBook.flavors`.
    var flavor: Int {
        switch self {
        case .sparkling, .alpha, .humungo, .teensy: 0
        case .move, .attack, .spAtk, .speed: 1
        case .berries, .candies, .treasure, .balls, .special, .coins, .bigHaul, .charging, .conservation: 2
        case .resistance, .defense, .spDef: 3
        case .encounter, .catching: 4
        }
    }

    /// Each flavor has two groups; a donut gets one power of each at most.
    private var group: Int {
        switch self {
        case .sparkling, .move, .berries, .candies, .treasure, .balls, .special, .coins, .resistance, .encounter: 0
        default: 1
        }
    }

    /// How many entries it has in the game's list per level: one for each type, some also one for all of them.
    private var entries: Int {
        switch self {
        case .sparkling, .catching: 19
        case .move, .resistance: 18
        default: 1
        }
    }

    /// What level 1 to 3 does.
    func effect(_ level: Int) -> String {
        let i = level - 1
        return switch self {
        case .sparkling: ["+1 roll", "+2 rolls", "+3 rolls"][i]
        case .alpha: ["11 % Alphas", "21 % Alphas", "51 % Alphas"][i]
        case .humungo, .teensy: ["Size", "Size +", "Size ++"][i]
        case .berries, .candies, .treasure, .balls, .special, .coins: ["+1 weight", "+2 weight", "+1000 weight"][i]
        case .bigHaul: ["+2 items", "+3 items", "+5 items"][i]
        case .conservation: ["+30 %", "+50 %", "+100 %"][i]
        case .encounter: ["70 % wait", "50 % wait", "30 % wait"][i]
        case .catching: ["+10 %", "+20 %", "+30 %"][i]
        case .resistance: ["−10 %", "−20 %", "−35 %"][i]
        default: ["+10 %", "+25 %", "+50 %"][i]
        }
    }

    // MARK: Chances, as the game rolls them (Lusamine's write-up)

    private static let flavorSteps = [120, 160, 200, 300, 360, 420, 525, 700, 760]
    private static let totalSteps = [120, 240, 350, 420, 500, 600, 700, 800, 960]
    /// Points left → how often a power that costs 1, 2 or 3 comes next.
    private static let costs = [[], [1, 0, 0], [1, 0, 0], [2, 2, 0], [1, 3, 0], [4, 9, 8], [1, 2, 4], [2, 7, 12], [0, 1, 2], [0, 0, 1]]

    /// Every way to spend a flavor's points: how many powers of cost 1, 2 and 3, two bits each.
    private static let spendings: [[Int: Double]] = {
        var all: [[Int: Double]] = [[0: 1]]
        for points in 1...9 {
            var out: [Int: Double] = [:]
            let sum = Double(costs[points].reduce(0, +))
            for cost in 1...3 where costs[points][cost - 1] > 0 {
                let shift = (cost - 1) * 2
                for (list, p) in all[points - cost] {
                    // More than three of a cost never matter.
                    let more = (list >> shift) & 3 == 3 ? list : list + 1 << shift
                    out[more, default: 0] += p * Double(costs[points][cost - 1]) / sum
                }
            }
            all.append(out)
        }
        return all
    }()

    private struct State: Hashable {
        /// Six bits for each flavor.
        var lists: Int
        var left: Int
        var used: Int
        var slots: Int
    }

    private static let cache = Cache()
    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var known: [[Int]: [DonutPower: [Double]]] = [:]
        subscript(_ key: [Int]) -> [DonutPower: [Double]]? {
            get { lock.withLock { known[key] } }
            set { lock.withLock { if known.count > 300 { known = [:] }; known[key] = newValue } }
        }
    }

    /// The chance of level 1, 2 and 3 of each power for a donut with these flavors.
    static func chances(_ flavors: [Int]) -> [DonutPower: [Double]] {
        if let known = cache[flavors] { return known }
        let sums = roll(flavors)
        var out: [DonutPower: [Double]] = [:]
        for (i, power) in allCases.enumerated() where sums[i * 3] + sums[i * 3 + 1] + sums[i * 3 + 2] > 0 {
            out[power] = Array(sums[i * 3..<i * 3 + 3])
        }
        cache[flavors] = out
        return out
    }

    private static func roll(_ flavors: [Int]) -> [Double] {
        let powers = allCases, size = powers.count * 3
        let top = flavors.max() ?? 0
        // Two flavors tied at the top: a Rainbow Donut, one more point for every flavor.
        let rainbow = top > 0 && flavors.count { $0 == top } > 1
        let total = totalSteps.count { flavors.reduce(0, +) >= $0 }
        var memo: [State: [Double]] = [:]

        func go(_ s: State) -> [Double] {
            if s.slots == 0 || s.left == 0 || s.lists == 0 { return Array(repeating: 0, count: size) }
            if let known = memo[s] { return known }
            func has(_ flavor: Int, _ cost: Int) -> Bool { (s.lists >> (flavor * 6 + (cost - 1) * 2)) & 3 > 0 }
            // The dearest power comes first, from the strongest flavor; a tie is rolled.
            let cost = (1...3).last { c in (0..<5).contains { has($0, c) } }!
            let open = (0..<5).filter { has($0, cost) }
            let strongest = open.map { flavors[$0] }.max()!
            let tied = open.filter { flavors[$0] == strongest }
            var out = Array(repeating: 0.0, count: size)
            for flavor in tied {
                var next = s
                next.lists -= 1 << (flavor * 6 + (cost - 1) * 2)
                // Without enough points left it is a lower level.
                let level = min(cost, s.left)
                var pool: [(index: Int, group: Int, level: Int, entries: Int)] = []
                for (i, p) in powers.enumerated() where p.flavor == flavor && s.used >> (flavor * 2 + p.group) & 1 == 0 {
                    if p == .sparkling {
                        // Always costs 3, whatever its level.
                        if level == 3 { pool += (1...3).map { (i, p.group, $0, p.entries) } }
                    } else {
                        pool.append((i, p.group, level, p.entries))
                    }
                }
                let share = 1 / Double(tied.count)
                if pool.isEmpty {
                    for (i, p) in go(next).enumerated() { out[i] += p * share }
                    continue
                }
                let sum = Double(pool.reduce(0) { $0 + $1.entries })
                next.left -= level
                next.slots -= 1
                for group in 0...1 {
                    let mine = pool.filter { $0.group == group }
                    guard !mine.isEmpty else { continue }
                    var after = next
                    after.used |= 1 << (flavor * 2 + group)
                    let p = Double(mine.reduce(0) { $0 + $1.entries }) / sum * share
                    for (i, q) in go(after).enumerated() { out[i] += q * p }
                    for m in mine { out[m.index * 3 + m.level - 1] += Double(m.entries) / sum * share }
                }
            }
            memo[s] = out
            return out
        }

        var lists: [Int: Double] = [0: 1]
        for (i, value) in flavors.enumerated() {
            let points = min(9, flavorSteps.count { value >= $0 } + (rainbow ? 1 : 0))
            var next: [Int: Double] = [:]
            for (list, p) in lists { for (own, q) in spendings[points] { next[list | own << (i * 6), default: 0] += p * q } }
            lists = next
        }
        var sums = Array(repeating: 0.0, count: size)
        for (list, p) in lists {
            for (i, q) in go(State(lists: list, left: total, used: 0, slots: 3)).enumerated() { sums[i] += p * q }
        }
        return sums
    }
}
