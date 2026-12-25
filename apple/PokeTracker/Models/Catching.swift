import Foundation

/// The chance to catch a wild Pokémon with one ball, per game (0.8.7).
/// Formulas: https://www.dragonflycave.com/mechanics/ (each generation's page on capturing). Not covered, because there is no
/// source for them: Let's Go, Legends: Arceus, Legends: Z-A, Colosseum and XD.
struct CatchChance {
    /// Games that share a formula and catch rates, oldest first.
    enum Era: Int, CaseIterable {
        case gsc, gen3, gen4, gen5, xy, oras, sm, usum, swsh, bdsp, sv
        var id: String { ["gsc", "gen3", "gen4", "gen5", "xy", "oras", "sm", "usum", "swsh", "bdsp", "sv"][rawValue] }

        init?(_ game: Game) {
            switch game {
            case .gold, .silver, .crystal: self = .gsc
            case .ruby, .sapphire, .emerald, .fireRed, .leafGreen: self = .gen3
            case .diamond, .pearl, .platinum, .heartGold, .soulSilver: self = .gen4
            case .black, .white, .black2, .white2: self = .gen5
            case .x, .y: self = .xy
            case .omegaRuby, .alphaSapphire: self = .oras
            case .sun, .moon: self = .sm
            case .ultraSun, .ultraMoon: self = .usum
            case .sword, .shield: self = .swsh
            case .brilliantDiamond, .shiningPearl: self = .bdsp
            case .scarlet, .violet: self = .sv
            default: return nil
            }
        }
    }

    enum Status: String, CaseIterable, Identifiable {
        case none, sleep, paralysis
        var id: String { rawValue }
        var name: String {
            switch self {
            case .none: "None"
            case .sleep: "Asleep or Frozen"
            case .paralysis: "Paralyzed, Burned or Poisoned"
            }
        }
    }

    enum HP: String, CaseIterable, Identifiable {
        case full, half, quarter, one
        var id: String { rawValue }
        var name: String {
            switch self {
            case .full: "Full"
            case .half: "Half"
            case .quarter: "Quarter"
            case .one: "1 HP"
            }
        }
        func left(of most: Int) -> Int {
            switch self {
            case .full: most
            case .half: max(most / 2, 1)
            case .quarter: max(most / 4, 1)
            case .one: 1
            }
        }
    }

    enum Water: String, CaseIterable, Identifiable {
        case none, surfing, fishing
        var id: String { rawValue }
    }

    /// What the catch depends on besides the Pokémon and the ball.
    struct Situation: Equatable {
        var level = 30
        var hp = HP.one
        var status = Status.none
        var turn = 1
        var dark = false
        var water = Water.none
        /// Caught before, for the Repeat Ball.
        var caught = false
        var yourLevel = 50
        /// Yours is the same species of the other gender (Generation 2: of the same one), for the Love Ball.
        var love = false
        /// Species caught in this save file, for critical captures.
        var species = 0
        var charm = false
        /// Scarlet/Violet: 0 to 8.
        var badges = 8
        /// Sword/Shield and BDSP.
        var allBadges = true
        /// Scarlet/Violet: level of Capture Power for its type, 0 to 3.
        var power = 0
        var offGuard = false
    }

    let era: Era
    let species: Int
    let rate: Int
    /// In 100 g.
    let weight: Int
    let baseHP: Int
    let baseSpeed: Int
    let waterOrBug: Bool

    init?(_ entry: PokemonEntry, in game: Game) {
        guard let era = Era(game), let d = Facts.shared.details(entry.id) else { return nil }
        let stats = Facts.shared.stats(entry.id, generation: game.generation)
        guard stats.count == 6 else { return nil }
        self.era = era
        species = entry.dex
        rate = CatchRates.shared.rate(entry.dex, in: era) ?? d.catchRate
        weight = Int((d.weight * 10).rounded())
        baseHP = stats[0]
        baseSpeed = stats[5]
        waterOrBug = !Set(Facts.shared.types(entry, generation: game.generation)).isDisjoint(with: ["water", "bug"])
    }

    /// With average IVs.
    func maxHP(level: Int) -> Int {
        baseHP == 1 ? 1 : (2 * baseHP + 15) * level / 100 + level + 10
    }

    /// Catches everything, whatever the situation.
    func alwaysWorks(_ ball: String) -> Bool {
        ball == "master" || (ball == "dream" && era.rawValue < Era.swsh.rawValue) || (ball == "park" && era == .gen4)
    }

    /// 0…1
    func chance(_ ball: String, _ s: Situation) -> Double {
        let most = maxHP(level: s.level)
        return chance(ball, s, maxHP: most, hp: s.hp.left(of: most))
    }

    func chance(_ ball: String, _ s: Situation, maxHP m: Int, hp h: Int) -> Double {
        if alwaysWorks(ball) { return 1 }
        switch era {
        case .gsc: return second(ball, s, m, h)
        case .gen3, .gen4: return third(ball, s, m, h)
        default: return modern(ball, s, m, h)
        }
    }

    // MARK: Generation 2

    private func second(_ ball: String, _ s: Situation, _ maxHP: Int, _ hp: Int) -> Double {
        var c = rate
        switch ball {
        case "great", "park": c = c * 3 / 2
        case "ultra": c *= 2
        // The games check for these three only, whatever their Speed.
        case "fast": if [81, 88, 114].contains(species) { c *= 4 }
        case "heavy": c += weight >= 4096 ? 40 : weight >= 3072 ? 30 : weight >= 2048 ? 20 : weight < 1024 ? -20 : 0
        case "level":
            // The games leave HP and status out for this ball.
            return Double(min(c * levelFactor(s, orEqual: false), 255) + 1) / 256
        case "love": if s.love { c *= 8 }
        case "lure": if s.water == .fishing { c *= 3 }
        // The Moon Ball looks for the wrong item and never works.
        default: break
        }
        c = c < 0 ? 1 : min(c, 255)
        var m = 3 * maxHP, h = 2 * hp
        if m > 255 {
            m = m / 4 % 256
            h = max(h / 4 % 256, 1)
        }
        guard m > 0 else { return 0 }
        let left = m >= h ? m - h : m - h + 256
        let x = max(left * c / m, 1) % 256
        return Double(min(x + (s.status == .sleep ? 10 : 0), 255) + 1) / 256
    }

    // MARK: Generation 3 and 4

    private func third(_ ball: String, _ s: Situation, _ m: Int, _ h: Int) -> Double {
        var c = rate, b = 1.0
        switch ball {
        case "great", "safari", "sport": b = 1.5
        case "ultra": b = 2
        case "net": if waterOrBug { b = 3 }
        case "nest": b = max(Double(40 - s.level) / 10, 1)
        case "dive": if s.water != .none { b = 3.5 }
        case "repeat": if s.caught { b = 3 }
        case "timer": b = min(Double(s.turn + 9) / 10, 4)
        case "quick": if s.turn == 1 { b = 4 }
        case "dusk": if s.dark { b = 3.5 }
        case "fast": if baseSpeed >= 100 { c *= 4 }
        case "heavy": c += weight >= 4096 ? 40 : weight >= 3072 ? 30 : weight >= 2048 ? 20 : -20
        case "level": c *= levelFactor(s, orEqual: false)
        case "love": if s.love { c *= 8 }
        case "lure": if s.water == .fishing { c *= 3 }
        case "moon": if (29...36).contains(species) || [39, 40, 173, 174, 300, 301].contains(species) { c *= 4 }
        default: break
        }
        c = c < 0 ? 1 : min(c, 255)
        let status = s.status == .sleep ? 2 : s.status == .paralysis ? 1.5 : 1
        let x = max(Int(Double((3 * m - 2 * h) * Int(Double(c) * b) / (3 * m)) * status), 1)
        guard x < 255 else { return 1 }
        let y = 1_048_560 / Int(Double(Int(Double(16_711_680 / x).squareRoot())).squareRoot())
        return pow(min(Double(y) / 65_536, 1), 4)
    }

    // MARK: Generation 5 and later

    /// The games count in steps of 1/4096.
    private static func down(_ x: Double) -> Double { (x * 4096).rounded(.down) / 4096 }
    private static func round(_ x: Double) -> Double { (x * 4096 + 0.5).rounded(.down) / 4096 }

    private func modern(_ ball: String, _ s: Situation, _ m: Int, _ h: Int) -> Double {
        let new = era.rawValue >= Era.swsh.rawValue
        var c = rate
        if ball == "heavy" {
            c += weight >= 3000 ? 30 : weight >= 2000 ? 20 : weight < 1000 ? -20 : 0
            // In Sun and Moon it could end up at 0: then nothing catches it.
            c = min(max(c, era == .sm ? 0 : 1), 255)
        }
        let status = s.status == .sleep ? 2.5 : s.status == .paralysis ? 1.5 : 1
        var x = Self.round(Double(3 * m - 2 * h) * Double(c) * modernBall(ball, s))
        if era == .sv, s.badges < 8 {
            // A fifth less for every badge missing for its level.
            var penalty = Float(1)
            for limit in Self.badgeLevels.dropFirst(s.badges) where limit < s.level { penalty *= 0.8 }
            x = Self.round(x * Self.round(Double(penalty)))
        }
        x = Self.down(x / Double(3 * m))
        if new {
            let low = era == .sv ? (s.level < 13 ? 36 - 2 * s.level : 10) : (s.level < 21 ? 30 - s.level : 10)
            x = Self.round(Self.down(x * Double(low) / 10) * status)
            x = Self.round(x * (era == .sv ? [1, 1.1, 1.25, 2][s.power] * (s.offGuard ? 2 : 1)
                                : !s.allBadges && s.yourLevel < s.level ? 410.0 / 4096 : 1))
        } else {
            x = Self.round(x * status)
        }
        x = min(x, 255)
        guard x > 0 else { return 0 }
        guard x < 255 else { return 1 }
        let ratio = Self.round(255 / x)
        let root = era == .gen5 ? Self.round(Self.round(ratio.squareRoot()).squareRoot())
            : Self.round(new ? Double(Float(pow(ratio, 3.0 / 16))) : pow(ratio, 3.0 / 16))
        let shake = min(Self.round(65_536 / root).rounded(.down) / 65_536, 1)
        let caught = [30, 150, 300, 450, 600].filter { s.species > $0 }.count
        let sixth = Self.round(x * Double(caught) / 2 * (new && s.charm ? 2 : 1)) / 6
        let critical = min((new ? sixth : Self.round(sixth)).rounded(.down) / 256, 1)
        return critical * shake + (1 - critical) * pow(shake, era == .gen5 ? 3 : 4)
    }

    /// Highest level without a penalty with 0 to 7 badges, and with all of them.
    private static let badgeLevels = [25, 30, 35, 40, 45, 50, 55, 60, 100]
    static let ultraBeasts = Set(793...799).union(803...806)

    private func modernBall(_ ball: String, _ s: Situation) -> Double {
        let beast = Self.ultraBeasts.contains(species), seventh = era.rawValue >= Era.sm.rawValue
        if ball == "beast" { return beast ? 5 : 410.0 / 4096 }
        if beast { return 410.0 / 4096 }
        switch ball {
        case "great": return 1.5
        case "ultra": return 2
        case "safari": return era == .swsh || era == .sv ? 1 : 1.5
        case "net": return !waterOrBug ? 1 : seventh ? 3.5 : 3
        case "nest": return era != .gen5 && s.level >= 30 ? 1 : max(Double(41 - s.level) / 10, 1)
        case "dive": return s.water != .none ? 3.5 : 1
        case "repeat": return !s.caught ? 1 : seventh ? 3.5 : 3
        case "timer": return min(1 + Double(s.turn - 1) * 1229 / 4096, 4)
        case "quick": return s.turn == 1 ? 5 : 1
        case "dusk": return !s.dark ? 1 : seventh ? 3 : 3.5
        case "fast": return baseSpeed >= 100 ? 4 : 1
        case "level": return Double(levelFactor(s, orEqual: true))
        case "love": return s.love ? 8 : 1
        case "lure":
            if era == .sv { return s.water != .none ? 4 : 1 }
            return s.water != .fishing ? 1 : era.rawValue >= Era.swsh.rawValue ? 4 : 5
        case "moon": return [30, 33, 35, 39, 300, 517].contains(species) ? 4 : 1
        // Komala is always asleep.
        case "dream": return s.status == .sleep || species == 775 ? 4 : 1
        default: return 1
        }
    }

    private func levelFactor(_ s: Situation, orEqual: Bool) -> Int {
        func over(_ n: Int) -> Bool { orEqual ? n >= s.level : n > s.level }
        return over(s.yourLevel / 4) ? 8 : over(s.yourLevel / 2) ? 4 : s.yourLevel > s.level ? 2 : 1
    }

    // MARK: What a game has

    static let games = Game.allCases.filter { Era($0) != nil }

    /// The balls you can throw in a game: Poké Ball first, then in the order of the ball list.
    static func balls(in game: Game) -> [Ball] {
        let names = Set(Items.shared.all.filter { $0.kind == .balls && $0.games.contains(game) }.map(\.english))
        return Ball.all.filter { names.contains($0.english) }
    }

    /// Games where it can be met: the save file's first, then the newest.
    static func games(for entry: PokemonEntry) -> [Game] {
        games.filter { g in
            entry.generation <= g.generation && (!Availability.shared.hasData(g) || Availability.shared.hasSpecies(entry.dex, in: g))
        }
    }
}

/// Catch rates that differ between games (shared/data/catching.json); facts.json has the newest ones.
struct CatchRates {
    static let shared = CatchRates()
    private let rates: [Int: [(era: Int, rate: Int)]]

    init(data: Data? = DataFiles.url("catching").flatMap { try? Data(contentsOf: $0) }) {
        struct Change: Decodable {
            let era: String, rate: Int
            init(from decoder: Decoder) throws {
                var c = try decoder.unkeyedContainer()
                era = try c.decode(String.self); rate = try c.decode(Int.self)
            }
        }
        struct File: Decodable { let eras: [String]; let rates: [String: [Change]] }
        let f = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        rates = Dictionary((f?.rates ?? [:]).compactMap { k, v in
            Int(k).map { ($0, v.compactMap { c in f!.eras.firstIndex(of: c.era).map { (era: $0, rate: c.rate) } }) }
        }, uniquingKeysWith: { a, _ in a })
    }

    /// The first entry that reaches up to this era.
    func rate(_ species: Int, in era: CatchChance.Era) -> Int? { rates[species]?.first { $0.era >= era.rawValue }?.rate }
}

/// Moves of a wild Pokémon that can cost you the catch: they end the battle, or it faints or hurts itself (user, 2026-12-24).
struct RiskyMove: Identifiable, Equatable {
    enum Risk: Int, Comparable {
        case endsBattle, faints, hurtsItself
        var name: String {
            switch self {
            case .endsBattle: "Ends the Battle"
            case .faints: "It Faints"
            case .hurtsItself: "Hurts Itself"
            }
        }
        static func < (a: Risk, b: Risk) -> Bool { a.rawValue < b.rawValue }
    }
    let id: Int
    let risk: Risk
    /// The levels at which a wild one knows it.
    let levels: [ClosedRange<Int>]

    /// "Lv. 22–35, 40+"
    var label: String {
        "Lv. " + levels.map { $0.upperBound == 100 ? "\($0.lowerBound)+" : $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)–\($0.upperBound)" }
            .joined(separator: ", ")
    }
    func known(at level: Int) -> Bool { levels.contains { $0.contains(level) } }

    /// Healing Wish and Lunar Dance are left out: they fail without another Pokémon to send in.
    static func risk(_ move: Int, ghost: Bool) -> Risk? {
        switch move {
        // Whirlwind, Roar, Teleport, Circle Throw, Dragon Tail
        case 18, 46, 100, 509, 525: .endsBattle
        // Self-Destruct, Explosion, Perish Song, Memento, Final Gambit, Misty Explosion
        case 120, 153, 195, 262, 515, 802: .faints
        // Recoil, a kick that misses, or half its HP
        case 26, 36, 38, 66, 136, 344, 394, 413, 452, 457, 528, 543, 617, 720, 796, 834, 835, 853, 916: .hurtsItself
        // Curse
        case 174: ghost ? .hurtsItself : nil
        default: nil
        }
    }

    /// What a wild one knows: the last four moves it learned by leveling up.
    static func wildMoves(_ learned: [[Int]], level: Int) -> [Int] {
        var known: [Int] = []
        // Level 0 is learned by evolving.
        for l in learned where l[0] > 0 && l[0] <= level && !known.contains(l[1]) {
            known.append(l[1])
            if known.count > 4 { known.removeFirst() }
        }
        return known
    }

    /// The worst first.
    static func all(_ learned: [[Int]], ghost: Bool) -> [RiskyMove] {
        var found: [Int: [ClosedRange<Int>]] = [:]
        for level in 1...100 {
            for move in wildMoves(learned, level: level) where risk(move, ghost: ghost) != nil {
                if let last = found[move]?.last, last.upperBound == level - 1 {
                    found[move]![found[move]!.count - 1] = last.lowerBound...level
                } else {
                    found[move, default: []].append(level...level)
                }
            }
        }
        return found.map { RiskyMove(id: $0, risk: risk($0, ghost: ghost)!, levels: $1) }
            .sorted { ($0.risk, $0.levels[0].lowerBound, $0.id) < ($1.risk, $1.levels[0].lowerBound, $1.id) }
    }
}
