import Foundation

/// A game you can hunt in, with its base odds and the hunting methods it supports.
enum Game: String, CaseIterable, Identifiable, Codable {
    case gold, silver, crystal
    case ruby, sapphire, emerald, fireRed, leafGreen, colosseum, xd
    case diamond, pearl, platinum, heartGold, soulSilver
    case black, white, black2, white2
    case x, y, omegaRuby, alphaSapphire
    case sun, moon, ultraSun, ultraMoon
    case letsGoPikachu, letsGoEevee
    case sword, shield
    case brilliantDiamond, shiningPearl
    case legendsArceus
    case scarlet, violet
    case legendsZA

    var id: String { rawValue }

    // Everything below comes from shared/data/odds.json (OddsTable).
    /// In the language of the Pokémon names (0.9.4).
    var name: String { Terms.current?.games[rawValue] ?? englishName }
    var englishName: String { OddsTable.game(self).name }

    var generation: Int { OddsTable.game(self).generation }

    /// The generation whose Pokémon this game's Dex introduced: 2 for SoulSilver.
    var dexGeneration: Int { OddsTable.game(self).dexGeneration ?? generation }

    /// Pokédex id of the box-art Pokémon, used as the game's picture.
    var mascot: Int? { OddsTable.game(self).mascot }

    /// Base odds denominator: 1/8192 up to Gen 5, 1/4096 from Gen 6 on.
    var baseOdds: Double { OddsTable.game(self).baseOdds }

    /// Extra rolls the Shiny Charm adds, or 0 if the game has no Shiny Charm.
    var charmRolls: Int { OddsTable.game(self).charmRolls }

    var hasShinyCharm: Bool { charmRolls > 0 }

    /// Pokémon roam the overworld, so random encounters are called "Overworld".
    var isOpenWorld: Bool { OddsTable.game(self).openWorld ?? false }

    var methods: [HuntMethod] { OddsTable.game(self).methods.compactMap { HuntMethod(rawValue: $0.method) } }

    /// Games grouped by generation, newest first, for pickers.
    static var byGeneration: [(generation: Int, games: [Game])] {
        Dictionary(grouping: allCases, by: \.generation)
            .map { ($0.key, $0.value) }
            .sorted { $0.0 > $1.0 }
    }
}
