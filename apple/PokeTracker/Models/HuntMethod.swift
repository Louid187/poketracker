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
        game.isOpenWorld ? (OddsTable.method(self).overworldName ?? name) : name
    }

    var name: String { OddsTable.method(self).name }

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
        OddsTable.entry(game, self)?.chainLabel
    }

    /// Whether the chain can break (Number Battled and outbreak clears never reset).
    var chainCanBreak: Bool { OddsTable.method(self).chainCanBreak ?? false }

    /// Suggested step for the +1 button.
    var defaultIncrement: Int { OddsTable.method(self).defaultIncrement ?? 1 }
}
