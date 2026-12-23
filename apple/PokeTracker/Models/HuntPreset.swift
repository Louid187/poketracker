import Foundation

/// A saved setup for new hunts (0.8.8): game, method and bonuses, never a Pokémon (user's rule).
/// Kept in the settings of each device.
struct HuntPreset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var game: Game
    var method: HuntMethod
    var settings: HuntSettings

    static let key = "huntPresets"

    static func suggestedName(game: Game, method: HuntMethod) -> String { "\(game.name) · \(method.name(in: game))" }

    static func list(_ raw: String) -> [HuntPreset] { FilterStore.decode(raw, as: [HuntPreset].self) ?? [] }

    /// Replaces the preset in its place, or adds it at the end.
    static func saving(_ preset: HuntPreset, in raw: String) -> String {
        var all = list(raw)
        if let i = all.firstIndex(where: { $0.id == preset.id }) { all[i] = preset } else { all.append(preset) }
        return FilterStore.encode(all)
    }

    static func removing(_ id: UUID, from raw: String) -> String { FilterStore.encode(list(raw).filter { $0.id != id }) }
}
