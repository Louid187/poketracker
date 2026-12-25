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

    /// Counts and saves, and says which milestone that reached.
    static func tap(_ hunt: Hunt, pokemonID: Int? = nil, in context: ModelContext) -> HuntMilestone? {
        let before = hunt.milestones
        add(to: hunt, pokemonID: pokemonID, in: context)
        let new = hunt.milestones.subtracting(before)
        try? context.save()
        NotificationCenter.default.post(name: Achievements.checkNotification, object: nil)
        return HuntMilestone.all.last(where: new.contains)
    }

    private static func taps(_ defaults: UserDefaults) -> AreaTaps {
        FilterStore.decode(defaults.string(forKey: AreaTaps.key) ?? "", as: AreaTaps.self) ?? AreaTaps()
    }

    static func canTakeBack(from hunt: Hunt, defaults: UserDefaults = AppData.defaults) -> Bool {
        hunt.isActive && !hunt.isOnHold && (hunt.isArea ? taps(defaults).last(hunt) != nil : hunt.phaseEncounters > 0)
    }

    /// Undoes the last count: one step, or the last Pokémon tapped in an Area Hunt.
    static func takeBack(from hunt: Hunt, defaults: UserDefaults = AppData.defaults) {
        guard canTakeBack(from: hunt, defaults: defaults) else { return }
        guard hunt.isArea else { return hunt.addEncounters(-hunt.increment) }
        var all = taps(defaults)
        guard let last = all.takeBack(in: hunt) else { return }
        defaults.set(FilterStore.encode(all), forKey: AreaTaps.key)
        hunt.tap(last.pokemonID, by: -last.count)
    }
}
