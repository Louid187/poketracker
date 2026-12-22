import Foundation
import SwiftData

/// One tap on a hunt's counter, the same from the hunt screen and from the hunt list.
@MainActor
enum HuntCounting {
    /// `pokemonID`: the Pokémon met in an Area Hunt.
    static func add(to hunt: Hunt, pokemonID: Int? = nil, in context: ModelContext, defaults: UserDefaults = AppData.defaults) {
        guard hunt.isActive, !hunt.isOnHold else { return }
        SandwichTimer.expire(context, defaults: defaults)
        if hunt.isArea {
            guard let pokemonID else { return }
            hunt.tap(pokemonID, by: hunt.increment)
            var taps = FilterStore.decode(defaults.string(forKey: AreaTaps.key) ?? "", as: AreaTaps.self) ?? AreaTaps()
            taps.add(pokemonID, count: hunt.increment, in: hunt)
            defaults.set(FilterStore.encode(taps), forKey: AreaTaps.key)
        } else {
            hunt.addEncounters(hunt.increment)
        }
        hunt.startTimer()
    }
}
