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

    var name: String {
        switch self {
        case .gold: "Gold"
        case .silver: "Silver"
        case .crystal: "Crystal"
        case .ruby: "Ruby"
        case .sapphire: "Sapphire"
        case .emerald: "Emerald"
        case .fireRed: "FireRed"
        case .leafGreen: "LeafGreen"
        case .colosseum: "Colosseum"
        case .xd: "XD: Gale of Darkness"
        case .diamond: "Diamond"
        case .pearl: "Pearl"
        case .platinum: "Platinum"
        case .heartGold: "HeartGold"
        case .soulSilver: "SoulSilver"
        case .black: "Black"
        case .white: "White"
        case .black2: "Black 2"
        case .white2: "White 2"
        case .x: "X"
        case .y: "Y"
        case .omegaRuby: "Omega Ruby"
        case .alphaSapphire: "Alpha Sapphire"
        case .sun: "Sun"
        case .moon: "Moon"
        case .ultraSun: "Ultra Sun"
        case .ultraMoon: "Ultra Moon"
        case .letsGoPikachu: "Let's Go, Pikachu!"
        case .letsGoEevee: "Let's Go, Eevee!"
        case .sword: "Sword"
        case .shield: "Shield"
        case .brilliantDiamond: "Brilliant Diamond"
        case .shiningPearl: "Shining Pearl"
        case .legendsArceus: "Legends: Arceus"
        case .scarlet: "Scarlet"
        case .violet: "Violet"
        case .legendsZA: "Legends: Z-A"
        }
    }

    var generation: Int {
        switch self {
        case .gold, .silver, .crystal: 2
        case .ruby, .sapphire, .emerald, .fireRed, .leafGreen, .colosseum, .xd: 3
        case .diamond, .pearl, .platinum, .heartGold, .soulSilver: 4
        case .black, .white, .black2, .white2: 5
        case .x, .y, .omegaRuby, .alphaSapphire: 6
        case .sun, .moon, .ultraSun, .ultraMoon, .letsGoPikachu, .letsGoEevee: 7
        case .sword, .shield, .brilliantDiamond, .shiningPearl, .legendsArceus: 8
        case .scarlet, .violet, .legendsZA: 9
        }
    }

    /// Base odds denominator: 1/8192 up to Gen 5, 1/4096 from Gen 6 on.
    var baseOdds: Double { generation >= 6 ? 4096 : 8192 }

    /// Extra rolls the Shiny Charm adds, or 0 if the game has no Shiny Charm.
    var charmRolls: Int {
        switch self {
        case .legendsArceus, .legendsZA: 3
        case .black2, .white2: 2
        default: generation >= 6 ? 2 : 0
        }
    }

    var hasShinyCharm: Bool { charmRolls > 0 }

    /// Pokémon roam the overworld, so random encounters are called "Overworld".
    var isOpenWorld: Bool { [.legendsArceus, .scarlet, .violet, .legendsZA].contains(self) }

    var methods: [HuntMethod] {
        switch self {
        case .gold, .silver, .crystal:
            [.randomEncounter, .softReset, .runAway, .breeding]
        case .ruby, .sapphire, .emerald, .fireRed, .leafGreen:
            [.randomEncounter, .softReset, .runAway, .fossil, .breeding]
        case .colosseum, .xd:
            [.randomEncounter, .softReset]
        case .diamond, .pearl, .platinum:
            [.randomEncounter, .pokeRadar, .softReset, .runAway, .fossil, .breeding, .masuda]
        case .heartGold, .soulSilver, .black, .white, .black2, .white2:
            [.randomEncounter, .softReset, .runAway, .fossil, .breeding, .masuda]
        case .x, .y:
            [.randomEncounter, .pokeRadar, .chainFishing, .friendSafari, .horde, .softReset, .runAway, .fossil, .breeding, .masuda]
        case .omegaRuby, .alphaSapphire:
            [.randomEncounter, .dexNav, .chainFishing, .horde, .softReset, .runAway, .fossil, .breeding, .masuda]
        case .sun, .moon:
            [.randomEncounter, .sosChain, .islandScan, .pokePelago, .softReset, .runAway, .fossil, .breeding, .masuda]
        case .ultraSun, .ultraMoon:
            [.randomEncounter, .sosChain, .ultraWormhole, .islandScan, .pokePelago, .softReset, .runAway, .fossil, .breeding, .masuda]
        case .letsGoPikachu, .letsGoEevee:
            [.catchCombo, .randomEncounter, .softReset, .runAway, .fossil]
        case .sword, .shield:
            [.randomEncounter, .numberBattled, .dynamaxAdventure, .maxRaid, .softReset, .runAway, .fossil, .breeding, .masuda]
        case .brilliantDiamond, .shiningPearl:
            [.randomEncounter, .pokeRadar, .grandUnderground, .softReset, .runAway, .fossil, .breeding, .masuda]
        case .legendsArceus:
            [.randomEncounter, .massOutbreak, .massiveMassOutbreak, .softReset]
        case .scarlet, .violet:
            [.randomEncounter, .massOutbreak, .masuda, .breeding, .teraRaid, .softReset]
        case .legendsZA:
            [.randomEncounter, .hyperspace, .softReset]
        }
    }

    /// Games grouped by generation, newest first, for pickers.
    static var byGeneration: [(generation: Int, games: [Game])] {
        Dictionary(grouping: allCases, by: \.generation)
            .map { ($0.key, $0.value) }
            .sorted { $0.0 > $1.0 }
    }
}
