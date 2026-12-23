import Foundation

/// What a Pokémon's stats can be, and the IVs that fit the ones you see (0.8.7).
struct StatCheck {
    let game: Game
    let base: [Int]
    let level: Int
    let nature: Nature?

    /// Let's Go and Legends: Arceus work out stats in their own way; for Legends: Z-A there is no source yet.
    static func covers(_ game: Game) -> Bool { ![.letsGoPikachu, .letsGoEevee, .legendsArceus, .legendsZA].contains(game) }

    init?(pokemonID: Int, game: Game, level: Int, nature: Nature?) {
        let base = Facts.shared.stats(pokemonID, generation: game.generation)
        guard Self.covers(game), base.count == 6, (1...100).contains(level) else { return nil }
        self.game = game
        self.base = base
        self.level = level
        self.nature = CatchDetails.hasNatures(game) ? nature : nil
    }

    var maxIV: Int { CatchDetails.maxIV(game) }
    /// Generation 1 and 2 count stat experience instead.
    static func maxEV(_ game: Game) -> Int { game.generation < 3 ? 65_535 : game.generation < 6 ? 255 : 252 }

    func value(_ stat: Int, iv: Int, ev: Int) -> Int {
        let b = base[stat]
        // Shedinja.
        if stat == 0 && b == 1 { return 1 }
        let trained: Int
        if game.generation < 3 {
            trained = (2 * (b + iv) + min(Int(Double(ev).squareRoot().rounded(.up)), 255) / 4) * level / 100
        } else {
            trained = (2 * b + iv + ev / 4) * level / 100
        }
        if stat == 0 { return trained + level + 10 }
        let plain = trained + 5
        guard let nature, nature.up != nature.down else { return plain }
        return nature.up == stat ? plain * 110 / 100 : nature.down == stat ? plain * 90 / 100 : plain
    }

    /// Without training: from no IVs to the best.
    func range(_ stat: Int, ev: Int = 0) -> ClosedRange<Int> { value(stat, iv: 0, ev: ev)...value(stat, iv: maxIV, ev: ev) }

    /// The IVs that give this value.
    func ivs(_ stat: Int, value seen: Int, ev: Int) -> [Int] {
        (0...maxIV).filter { value(stat, iv: $0, ev: ev) == seen }
    }
}

/// Everything known about one Pokémon's IVs put together: stats at several levels, its characteristic and the game's rating (0.8.11).
struct IVCheck {
    /// The stats seen at one level.
    struct Reading: Identifiable, Hashable {
        var id = UUID()
        var level: Int
        var seen = [Int?](repeating: nil, count: 6)
        var trained = [Int](repeating: 0, count: 6)
    }

    /// The highest IV's stat, and that IV modulo 5.
    struct Characteristic: Hashable, Identifiable {
        let stat: Int
        let remainder: Int
        var id: Self { self }
        var name: String { Nature.characteristics[stat][remainder] }
        static let all: [[Characteristic]] = Nature.characteristics.indices.map { s in
            Nature.characteristics[s].indices.map { Characteristic(stat: s, remainder: $0) }
        }
        static func has(_ game: Game) -> Bool { game.generation >= 4 }
    }

    /// What the game's own check says about a stat.
    enum Rating: String, CaseIterable, Identifiable {
        case best = "Best", fantastic = "Fantastic", veryGood = "Very Good", prettyGood = "Pretty Good", decent = "Decent", noGood = "No Good"
        var id: Self { self }
        var ivs: ClosedRange<Int> {
            switch self {
            case .best: 31...31
            case .fantastic: 30...30
            case .veryGood: 26...29
            case .prettyGood: 16...25
            case .decent: 1...15
            case .noGood: 0...0
            }
        }
        static func has(_ game: Game) -> Bool { game.generation >= 7 }
    }

    let maxIV: Int
    /// Per stat what still fits, in order; empty when something contradicts.
    private(set) var ivs: [[Int]]
    /// No IVs fit the stats and the characteristic at once.
    private(set) var characteristicFits = true

    init?(pokemonID: Int, game: Game, nature: Nature?, readings: [Reading], characteristic: Characteristic? = nil, ratings: [Rating?] = []) {
        let most = CatchDetails.maxIV(game)
        maxIV = most
        ivs = Array(repeating: Array(0...most), count: 6)
        for r in readings {
            guard let check = StatCheck(pokemonID: pokemonID, game: game, level: r.level, nature: nature) else { return nil }
            for (stat, value) in r.seen.enumerated() {
                guard let value else { continue }
                let fits = Set(check.ivs(stat, value: value, ev: r.trained[stat]))
                ivs[stat].removeAll { !fits.contains($0) }
            }
        }
        if Rating.has(game) {
            for (stat, rating) in ratings.enumerated() {
                if let rating { ivs[stat].removeAll { !rating.ivs.contains($0) } }
            }
        }
        guard let c = characteristic, Characteristic.has(game), !ivs.contains(where: \.isEmpty) else { return }
        // No other IV may be higher than the one it's about.
        let floor = ivs.compactMap(\.first).max() ?? 0
        let highest = ivs[c.stat].filter { $0 % 5 == c.remainder && $0 >= floor }
        guard let top = highest.last else {
            characteristicFits = false
            return
        }
        for stat in ivs.indices { ivs[stat].removeAll { $0 > top } }
        ivs[c.stat] = highest
    }

    /// Whether anything narrows this stat down.
    func isNarrowed(_ stat: Int) -> Bool { ivs[stat].count <= maxIV }

    /// The stats where only one IV fits.
    var known: [(stat: Int, iv: Int)] { ivs.indices.filter { ivs[$0].count == 1 }.map { ($0, ivs[$0][0]) } }

    /// "IV 12", "IV 12–14", "IV 6, 11, 16" or "IV 1, 6 … 31"; nil when nothing fits.
    func label(_ stat: Int) -> String? {
        let list = ivs[stat]
        guard let low = list.first, let high = list.last else { return nil }
        if list.count == 1 { return "IV \(low)" }
        if high - low == list.count - 1 { return "IV \(low)–\(high)" }
        return list.count < 4 ? "IV " + list.map(String.init).joined(separator: ", ") : "IV \(low), \(list[1]) … \(high)"
    }

    private static let hiddenTypes = ["fighting", "flying", "poison", "ground", "rock", "bug", "ghost", "steel",
                                      "fire", "water", "grass", "electric", "psychic", "ice", "dragon", "dark"]

    /// The type of Hidden Power once the IVs leave only one; the move was in Generations 2 to 7.
    func hiddenPower(in game: Game) -> String? {
        guard (2...7).contains(game.generation) else { return nil }
        if game.generation == 2 {
            let attack = Set(ivs[1].map { $0 % 4 }), defense = Set(ivs[2].map { $0 % 4 })
            guard attack.count == 1, defense.count == 1, let a = attack.first, let d = defense.first else { return nil }
            return Self.hiddenTypes[4 * a + d]
        }
        // Only odd or even counts, in the order HP, Attack, Defense, Speed, Sp. Atk, Sp. Def.
        var sum = 0
        for (bit, stat) in [0, 1, 2, 5, 3, 4].enumerated() {
            let odd = Set(ivs[stat].map { $0 % 2 })
            guard odd.count == 1, let o = odd.first else { return nil }
            sum += o << bit
        }
        return Self.hiddenTypes[sum * 15 / 63]
    }
}
