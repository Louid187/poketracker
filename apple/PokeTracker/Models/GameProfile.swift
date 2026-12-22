import Foundation
import SwiftData

/// One save file of one game: its regional Dex, filled by the catches linked to it (0.5.0).
/// Counts towards the global collection; global catches never count here.
@Model
final class GameProfile {
    var id: UUID = UUID()
    var gameRaw: String = Game.scarlet.rawValue
    var name: String = ""
    var createdAt: Date = Date()
    /// Species marked by hand as registered in this save's Dex but not owned (e.g. traded away).
    var registered: [Int] = []
    /// Shows only the Pokémon new in the game's generation (0.7.1); nil = never chosen.
    var newOnlyRaw: Bool?

    init(game: Game, name: String) {
        self.id = UUID()
        self.gameRaw = game.rawValue
        self.name = name
        self.createdAt = Date()
    }

    var game: Game {
        get { Game(rawValue: gameRaw) ?? .scarlet }
        set { gameRaw = newValue.rawValue }
    }

    var newOnly: Bool {
        get { newOnlyRaw ?? false }
        set { if newValue != newOnly { newOnlyRaw = newValue } }
    }

    var displayName: String { name.isEmpty ? game.name : name }
}
