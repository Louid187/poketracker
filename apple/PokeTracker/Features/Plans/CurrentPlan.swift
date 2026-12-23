import SwiftUI

/// The plan the Mac shows beside the Collection.
@MainActor
enum CurrentPlan {
    static let key = "currentPlan"

    /// The plans that belong to a save file: linked to it, or for its game and not linked yet. All of them in the Collection.
    static func fitting(_ plans: [RoutePlan], profile: GameProfile?, profiles: [GameProfile]) -> [RoutePlan] {
        guard let profile else { return plans }
        let linked = plans.filter { $0.profileIDsRaw?.contains(profile.id) == true }
        let open = plans.filter { p in
            !linked.contains { $0 === p } && p.profile(for: profile.game, in: profiles) == nil && p.file.gameChoices.contains(profile.game)
        }
        return linked + open
    }

    /// The chosen plan if it is among them, else the first that isn't finished.
    static func pick(_ fitting: [RoutePlan], chosen: String, caught: Set<Int>) -> RoutePlan? {
        fitting.first { $0.id.uuidString == chosen }
            ?? fitting.first { !PlanProgress(file: $0.file, checked: $0.checked, caught: caught).isComplete }
    }
}

/// Set for a plan that stands beside the Collection instead of being opened from a list.
struct PlanBeside {
    /// The plans to choose from.
    let plans: [RoutePlan]
    /// The save file it stands beside; nil = the Collection.
    let profile: GameProfile?
    @Binding var chosen: String
    /// Shows a Pokémon's box in the Collection.
    let show: (BoxPlaceRoute) -> Void
}
extension EnvironmentValues { @Entry var planBeside: PlanBeside? = nil }
