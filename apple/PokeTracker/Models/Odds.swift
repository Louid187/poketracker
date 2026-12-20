import Foundation

/// Species Research level in Legends: Arceus.
enum ResearchLevel: String, CaseIterable, Codable, Identifiable {
    case none, level10, perfect
    var id: String { rawValue }
    var name: String {
        switch self {
        case .none: "Below 10"
        case .level10: "Level 10"
        case .perfect: "Perfect"
        }
    }
    var rolls: Int {
        switch self {
        case .none: 0
        case .level10: 1
        case .perfect: 3
        }
    }
}

/// The odds modifiers a hunt is set up with. Only the ones that apply to the hunt's game and method are shown.
struct HuntSettings: Codable, Equatable {
    var shinyCharm = false
    /// Let's Go: Lure active.
    var lure = false
    /// Scarlet/Violet and Legends: Z-A: Sparkling Power level 0–3.
    var sparklingPower = 0
    /// Legends: Arceus.
    var researchLevel: ResearchLevel = .none
    /// BDSP Grand Underground: Diglett bonus active.
    var diglettBonus = false
    /// Gen 2 breeding: one parent is shiny.
    var shinyParent = false
}

/// Which settings make sense for a game and method.
struct SettingOptions: OptionSet {
    let rawValue: Int
    static let shinyCharm = SettingOptions(rawValue: 1 << 0)
    static let lure = SettingOptions(rawValue: 1 << 1)
    static let sparklingPower = SettingOptions(rawValue: 1 << 2)
    static let researchLevel = SettingOptions(rawValue: 1 << 3)
    static let diglettBonus = SettingOptions(rawValue: 1 << 4)
    static let shinyParent = SettingOptions(rawValue: 1 << 5)
}

/// The chance of a single encounter being shiny.
struct Odds: Equatable {
    /// Probability per encounter, 0…1.
    let probability: Double
    /// True when the real odds depend on things the app doesn't track (DexNav search level, wormhole distance…).
    let isApproximate: Bool

    /// The odds as "1 in N".
    var oneIn: Double { 1 / probability }

    /// "1/4096", "1/1366", "≈1/100".
    var label: String {
        let n = oneIn
        let text = n >= 10 ? String(Int(n.rounded())) : String(format: "%.1f", n)
        return (isApproximate ? "≈" : "") + "1/" + text
    }

    /// Chance of having found at least one shiny after `encounters` encounters at these odds.
    func chance(after encounters: Int) -> Double {
        guard encounters > 0 else { return 0 }
        return 1 - pow(1 - probability, Double(encounters))
    }

    /// Encounters needed to reach the given cumulative chance (e.g. 0.5 for 50 %).
    func encounters(forChance chance: Double) -> Int {
        guard probability > 0, probability < 1 else { return 1 }
        return Int((log(1 - chance) / log(1 - probability)).rounded(.up))
    }
}

/// Shiny odds for every game and method.
///
/// Odds are built from "rolls": the game checks for a shiny once per roll, each at 1/base.
/// Sources: ShinyHunt.com's odds engine and Serebii's per-game shiny pages; see docs/technical.md.
enum OddsCalculator {

    static func options(game: Game, method: HuntMethod) -> SettingOptions {
        var o: SettingOptions = []
        if charmApplies(game: game, method: method) { o.insert(.shinyCharm) }
        switch (game, method) {
        case (.letsGoPikachu, .catchCombo), (.letsGoEevee, .catchCombo),
             (.letsGoPikachu, .randomEncounter), (.letsGoEevee, .randomEncounter):
            o.insert(.lure)
        case (.scarlet, .randomEncounter), (.violet, .randomEncounter),
             (.scarlet, .massOutbreak), (.violet, .massOutbreak),
             (.legendsZA, .hyperspace):
            o.insert(.sparklingPower)
        case (.legendsArceus, .randomEncounter), (.legendsArceus, .massOutbreak),
             (.legendsArceus, .massiveMassOutbreak):
            o.insert(.researchLevel)
        case (.brilliantDiamond, .grandUnderground), (.shiningPearl, .grandUnderground):
            o.insert(.diglettBonus)
        default:
            break
        }
        if game.generation == 2 && method == .breeding { o.insert(.shinyParent) }
        return o
    }

    /// Whether the Shiny Charm changes the odds for this game and method.
    static func charmApplies(game: Game, method: HuntMethod) -> Bool {
        guard game.hasShinyCharm else { return false }
        switch method {
        case .maxRaid, .teraRaid:
            return false
        case .softReset where game == .scarlet || game == .violet:
            return false // fixed encounters can't be boosted in Scarlet/Violet
        default:
            break
        }
        if game == .brilliantDiamond || game == .shiningPearl {
            return method == .breeding || method == .masuda // BDSP: charm only works on eggs
        }
        return true
    }

    static func odds(game: Game, method: HuntMethod, settings s: HuntSettings, chain: Int) -> Odds {
        let base = game.baseOdds
        let applicable = options(game: game, method: method)
        let charm = applicable.contains(.shinyCharm) && s.shinyCharm ? game.charmRolls : 0

        func rolls(_ extra: Int, approximate: Bool = false) -> Odds {
            let n = Double(1 + charm + extra)
            return Odds(probability: 1 - pow(1 - 1 / base, n), isApproximate: approximate)
        }

        switch method {
        case .randomEncounter, .softReset, .runAway, .fossil, .islandScan, .pokePelago:
            var extra = 0
            if applicable.contains(.lure) && s.lure { extra += 1 }
            if applicable.contains(.sparklingPower) { extra += clampSparkling(s.sparklingPower) }
            if applicable.contains(.researchLevel) { extra += s.researchLevel.rolls }
            return rolls(extra)

        case .breeding:
            if game.generation == 2 && s.shinyParent {
                return Odds(probability: 1.0 / 64, isApproximate: false)
            }
            return rolls(0)

        case .masuda:
            // Gen 4: +4 rolls (5/8192). Gen 5 on: +5 rolls.
            return rolls(game.generation == 4 ? 4 : 5)

        case .pokeRadar:
            return radarOdds(game: game, chain: chain, charm: charm)

        case .chainFishing:
            // +2 rolls per consecutive catch, capped at a chain of 20.
            return rolls(2 * min(max(chain, 0), 20))

        case .friendSafari:
            return rolls(4)

        case .horde:
            // Odds are per Pokémon; each horde counts as 5 encounters.
            return rolls(0)

        case .dexNav:
            // Real odds also rise with the DexNav search level, which the app doesn't track.
            return rolls(0, approximate: true)

        case .sosChain:
            let c = max(chain, 0)
            let extra = c <= 10 ? 0 : c <= 20 ? 4 : c <= 30 ? 8 : 12
            return rolls(extra)

        case .ultraWormhole:
            // Real odds depend on wormhole distance and the Pokémon's rarity.
            return rolls(0, approximate: true)

        case .catchCombo:
            let c = max(chain, 0)
            var extra = c <= 10 ? 0 : c <= 20 ? 3 : c <= 30 ? 7 : 11
            if s.lure { extra += 1 }
            return rolls(extra)

        case .numberBattled:
            let c = max(chain, 0)
            let extra = c >= 500 ? 5 : c >= 300 ? 4 : c >= 200 ? 3 : c >= 100 ? 2 : c >= 50 ? 1 : 0
            return rolls(extra)

        case .dynamaxAdventure:
            return Odds(probability: charm > 0 ? 1.0 / 100 : 1.0 / 300, isApproximate: false)

        case .maxRaid, .teraRaid:
            return rolls(0)

        case .grandUnderground:
            return rolls(s.diglettBonus ? 1 : 0)

        case .massOutbreak:
            if game == .legendsArceus {
                return rolls(25 + s.researchLevel.rolls)
            }
            let c = max(chain, 0)
            let cleared = c >= 60 ? 2 : c >= 30 ? 1 : 0
            return rolls(cleared + clampSparkling(s.sparklingPower))

        case .massiveMassOutbreak:
            return rolls(12 + s.researchLevel.rolls)

        case .hyperspace:
            return rolls(clampSparkling(s.sparklingPower))
        }
    }

    private static func clampSparkling(_ level: Int) -> Int { min(max(level, 0), 3) }

    /// Poké Radar chain odds, out of 65536.
    private static func radarOdds(game: Game, chain: Int, charm: Int) -> Odds {
        let o = max(chain, 0)
        switch game {
        case .brilliantDiamond, .shiningPearl:
            let v: Int
            switch o {
            case ..<1: v = 15
            case 1..<30: v = o + 15
            case 30...35: v = o + 19
            case 36: v = 65
            case 37: v = 81
            case 38: v = 163
            case 39: v = 327
            default: v = 660
            }
            return Odds(probability: Double(v + 1) / 65536, isApproximate: false)
        case .x, .y:
            // XY uses the Gen 4 curve at twice the rate (≈1/100 at chain 40); the Shiny Charm adds its rolls on top.
            let p = 2 * gen4Radar(o) + Double(charm) / 4096
            return Odds(probability: min(p, 1), isApproximate: true)
        default:
            return Odds(probability: gen4Radar(o), isApproximate: false)
        }
    }

    private static func gen4Radar(_ o: Int) -> Double {
        let table: [Int: Int] = [27: 23, 28: 25, 29: 27, 30: 29, 31: 32, 32: 36, 33: 40, 34: 46,
                                 35: 54, 36: 65, 37: 81, 38: 109, 39: 163]
        let v: Int
        switch o {
        case ..<1: v = 7
        case 1...4: v = 8
        case 5...8: v = 9
        case 9...11: v = 10
        case 12...13: v = 11
        case 14...15: v = 12
        case 16...17: v = 13
        case 18...19: v = 14
        case 20...26: v = o - 20 + 15
        case 27...39: v = table[o]!
        default: v = 327
        }
        return Double(v + 1) / 65536
    }
}
