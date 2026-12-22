import Foundation

/// Species Research level in Legends: Arceus.
enum ResearchLevel: String, CaseIterable, Codable, Identifiable {
    case none, level10, perfect
    var id: String { rawValue }
    private var option: OddsTable.Bonus.Option? {
        OddsTable.shared.bonuses["researchLevel"]?.options?.first { $0.id == rawValue }
    }
    var name: String { option?.name ?? rawValue }
    var rolls: Int { option?.rolls ?? 0 }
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

/// Shiny odds for every game and method, computed from `shared/data/odds.json`.
///
/// Odds are built from "rolls": the game checks for a shiny once per roll, each at 1/base.
/// Sources: ShinyHunt.com's odds engine and Serebii's per-game shiny pages; see docs/technical.md.
enum OddsCalculator {

    private static let bonusOption: [String: SettingOptions] = [
        "lure": .lure, "sparklingPower": .sparklingPower, "researchLevel": .researchLevel,
        "diglettBonus": .diglettBonus, "shinyParent": .shinyParent,
    ]

    static func options(game: Game, method: HuntMethod) -> SettingOptions {
        guard let e = OddsTable.entry(game, method) else { return [] }
        var o: SettingOptions = e.charm ? [.shinyCharm] : []
        for b in e.bonuses ?? [] { if let opt = bonusOption[b] { o.insert(opt) } }
        return o
    }

    /// Whether the Shiny Charm changes the odds for this game and method.
    static func charmApplies(game: Game, method: HuntMethod) -> Bool {
        OddsTable.entry(game, method)?.charm ?? false
    }

    /// The odds of the next encounters while the chain grows with each of them. The last stretch goes on for good and
    /// has no encounters. Empty when a longer chain changes nothing.
    static func ahead(game: Game, method: HuntMethod, settings: HuntSettings, chain: Int) -> [OddsStretch] {
        guard let rule = OddsTable.entry(game, method)?.rule else { return [] }
        let changes: [Int] = switch rule.type {
        case "radar": Array(0..<OddsTable.shared.radarCurves.curve(rule.curve ?? "gen4").count)
        case "chainLinear": Array(0...(rule.cap ?? 0))
        case "chainSteps": (rule.steps ?? []).compactMap(\.first).sorted()
        default: []
        }
        let now = max(chain, 0)
        let later = changes.filter { $0 > now }
        guard !later.isEmpty else { return [] }
        let points = [now] + later
        return points.indices.map { i in
            OddsStretch(odds(game: game, method: method, settings: settings, chain: points[i]),
                        encounters: i + 1 < points.count ? points[i + 1] - points[i] : 0)
        }
    }

    static func odds(game: Game, method: HuntMethod, settings s: HuntSettings, chain: Int) -> Odds {
        let table = OddsTable.shared
        let g = OddsTable.game(game)
        guard let e = OddsTable.entry(game, method) else {
            return Odds(probability: 1 / g.baseOdds, isApproximate: true)
        }
        let rule = e.rule
        let charm = e.charm && s.shinyCharm ? g.charmRolls : 0
        let c = max(chain, 0)
        let approximate = rule.approximate ?? false

        var extra = 0
        for id in e.bonuses ?? [] {
            guard let b = table.bonuses[id] else { continue }
            switch id {
            case "shinyParent":
                if s.shinyParent, let n = b.fixedOneIn { return Odds(probability: 1 / n, isApproximate: false) }
            case "lure":
                if s.lure { extra += b.rolls ?? 0 }
            case "diglettBonus":
                if s.diglettBonus { extra += b.rolls ?? 0 }
            case "sparklingPower":
                extra += min(max(s.sparklingPower, 0), b.max ?? 3) * (b.rollsPerLevel ?? 1)
            case "researchLevel":
                extra += s.researchLevel.rolls
            default:
                break
            }
        }

        switch rule.type {
        case "fixed":
            let n = charm > 0 ? (rule.charmOneIn ?? rule.oneIn ?? g.baseOdds) : (rule.oneIn ?? g.baseOdds)
            return Odds(probability: 1 / n, isApproximate: approximate)
        case "radar":
            let curve = table.radarCurves.curve(rule.curve ?? "gen4")
            var p = Double(curve[min(c, curve.count - 1)]) / 65536 * (rule.multiplier ?? 1)
            if rule.charmAddsRolls == true { p += Double(charm) / 4096 }
            return Odds(probability: min(p, 1), isApproximate: approximate)
        case "chainLinear":
            extra += (rule.perChain ?? 0) * min(c, rule.cap ?? c)
        case "chainSteps":
            extra += (rule.steps ?? []).filter { $0.count == 2 && c >= $0[0] }.map { $0[1] }.max() ?? 0
        default: // "rolls"
            extra += rule.extra ?? 0
        }
        let n = Double(1 + charm + extra)
        return Odds(probability: 1 - pow(1 - 1 / g.baseOdds, n), isApproximate: approximate)
    }
}
