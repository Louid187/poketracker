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
    /// What the save file counts towards (`DexGoal`, 0.7.4); nil = never chosen.
    var goalRaw: String?
    /// TMs ticked off in this save file ("TM01"…, 0.7.5); nil = never used.
    var machinesRaw: [String]?
    /// JSON of `TrainerInfo` (0.8.5); read it through `trainer`.
    var trainerData: Data = Data()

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

    var machines: Set<String> {
        get { Set(machinesRaw ?? []) }
        set { machinesRaw = newValue.sorted() }
    }

    /// The save file to preselect for a game: the only one it has.
    static func only(for game: Game, in profiles: [GameProfile]) -> UUID? {
        let choices = profiles.filter { $0.game == game }
        return choices.count == 1 ? choices[0].id : nil
    }

    var displayName: String { name.isEmpty ? game.name : name }
}
