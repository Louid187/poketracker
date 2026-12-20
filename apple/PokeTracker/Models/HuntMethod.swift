import Foundation

/// A way of hunting a shiny.
enum HuntMethod: String, CaseIterable, Identifiable, Codable {
    case randomEncounter
    case softReset
    case runAway
    case fossil
    case breeding
    case masuda
    case pokeRadar
    case chainFishing
    case friendSafari
    case horde
    case dexNav
    case sosChain
    case islandScan
    case ultraWormhole
    case pokePelago
    case catchCombo
    case numberBattled
    case dynamaxAdventure
    case maxRaid
    case grandUnderground
    case massOutbreak
    case massiveMassOutbreak
    case teraRaid
    case hyperspace

    var id: String { rawValue }

    /// The name as shown for a game ("Overworld" for random encounters in open-world games).
    func name(in game: Game) -> String {
        self == .randomEncounter && game.isOpenWorld ? "Overworld" : name
    }

    var name: String {
        switch self {
        case .randomEncounter: "Random Encounters"
        case .softReset: "Soft Resets"
        case .runAway: "Run Away"
        case .fossil: "Fossil Revival"
        case .breeding: "Breeding"
        case .masuda: "Masuda Method"
        case .pokeRadar: "Poké Radar"
        case .chainFishing: "Chain Fishing"
        case .friendSafari: "Friend Safari"
        case .horde: "Horde Encounters"
        case .dexNav: "DexNav"
        case .sosChain: "SOS Chaining"
        case .islandScan: "Island Scan"
        case .ultraWormhole: "Ultra Wormhole"
        case .pokePelago: "Poké Pelago"
        case .catchCombo: "Catch Combo"
        case .numberBattled: "Number Battled"
        case .dynamaxAdventure: "Dynamax Adventures"
        case .maxRaid: "Max Raid Battles"
        case .grandUnderground: "Grand Underground"
        case .massOutbreak: "Mass Outbreak"
        case .massiveMassOutbreak: "Massive Mass Outbreak"
        case .teraRaid: "Tera Raid Battles"
        case .hyperspace: "Hyperspace Lumiose"
        }
    }

    var symbol: String {
        switch self {
        case .randomEncounter: "leaf"
        case .softReset: "arrow.counterclockwise"
        case .runAway: "figure.run"
        case .fossil: "fossil.shell"
        case .breeding, .masuda: "oval.portrait"
        case .pokeRadar: "dot.radiowaves.left.and.right"
        case .chainFishing: "fish"
        case .friendSafari: "person.2"
        case .horde: "square.grid.3x2"
        case .dexNav: "binoculars"
        case .sosChain: "megaphone"
        case .islandScan: "map"
        case .ultraWormhole: "hurricane"
        case .pokePelago: "beach.umbrella"
        case .catchCombo: "link"
        case .numberBattled: "number"
        case .dynamaxAdventure: "mountain.2"
        case .maxRaid, .teraRaid: "star.circle"
        case .grandUnderground: "square.stack.3d.down.right"
        case .massOutbreak, .massiveMassOutbreak: "flame"
        case .hyperspace: "sparkles"
        }
    }

    /// What the chain counter counts in this game, or nil if the method has no chain there.
    /// Every encounter also advances the chain.
    func chainLabel(in game: Game) -> String? {
        if self == .massOutbreak && game == .legendsArceus { return nil }
        return chainLabel
    }

    private var chainLabel: String? {
        switch self {
        case .pokeRadar, .chainFishing, .sosChain, .dexNav: "Chain"
        case .catchCombo: "Combo"
        case .numberBattled: "Battled"
        case .massOutbreak: "Cleared"
        default: nil
        }
    }

    /// Whether the chain can break (Number Battled and outbreak clears never reset).
    var chainCanBreak: Bool {
        switch self {
        case .numberBattled, .massOutbreak: false
        default: chainLabel != nil
        }
    }

    /// Suggested step for the +1 button.
    var defaultIncrement: Int {
        switch self {
        case .horde: 5
        default: 1
        }
    }

}
