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

    /// The IVs that give this value; nil when none does.
    func ivs(_ stat: Int, value seen: Int, ev: Int) -> ClosedRange<Int>? {
        let fits = (0...maxIV).filter { value(stat, iv: $0, ev: ev) == seen }
        guard let low = fits.first, let high = fits.last else { return nil }
        return low...high
    }
}
