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
    /// Shown as the game's region (0.9.0): Johto with Celebi instead of SoulSilver with Lugia; nil = never chosen.
    var asRegionRaw: Bool?
    /// The Pokémon chosen for the top (0.9.0), a Pokédex id; 0 = back to the usual one, nil = never chosen.
    var coverRaw: Int?
    /// JSON of `TrainerInfo` (0.8.5); read it through `trainer`.
    var trainerData: Data = Data()
    /// JSON of `Run` (0.9.5): a Nuzlocke or Soul Link; read it through `run`.
    var runData: Data = Data()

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

    /// The game's region; nil where a save file can't be shown as one.
    static func region(of game: Game) -> Region? { Region.allCases.first { $0.games.contains(game) && $0.mythical != nil } }

    /// The region this save file stands for, when it's shown as one: you collect the Dex of Johto, and do that in SoulSilver (user, 2026-12-24).
    var region: Region? { asRegionRaw == true ? Self.region(of: game) : nil }

    /// Its name without one of your own.
    var plainName: String { region?.name ?? game.name }
    var displayName: String { name.isEmpty ? plainName : name }

    /// The Pokémon you chose for the top, if this app knows it.
    var ownCover: Int? { coverRaw.flatMap { Pokedex.shared.entry($0)?.id } }

    /// The Pokémon big at the top: your own, or the usual one.
    var cover: Int? { ownCover ?? Self.usualCover(game, asRegion: region != nil) }

    /// The region's Mythical, or the game's box art.
    static func usualCover(_ game: Game, asRegion: Bool) -> Int? { (asRegion ? region(of: game)?.mythical : nil) ?? game.mascot }
}
