import Foundation
import SwiftData

/// Encounters of the current phase that were counted at the same odds (0.7.0).
struct OddsStretch: Codable, Hashable {
    /// Chance per encounter, 0…1.
    var odds: Double
    var encounters: Int
    var approximate: Bool?

    init(_ odds: Odds, encounters: Int) {
        self.odds = odds.probability
        self.encounters = encounters
        approximate = odds.isApproximate ? true : nil
    }

    var label: String { Odds(probability: odds, isApproximate: approximate ?? false).label }
    func matches(_ other: Odds) -> Bool { abs(odds - other.probability) < 1e-12 }

    /// Makes the stretches add up to `total`: extra encounters get the current odds, missing ones come off the
    /// stretch with the current odds first, then off the end.
    static func settled(_ list: [OddsStretch], total: Int, odds: Odds) -> [OddsStretch] {
        var out = list.filter { $0.encounters > 0 && $0.odds > 0 && $0.odds <= 1 }
        let gap = max(total, 0) - out.reduce(0) { $0 + $1.encounters }
        let current = out.lastIndex { $0.matches(odds) }
        if gap > 0 {
            if let current { out[current].encounters += gap } else { out.append(OddsStretch(odds, encounters: gap)) }
        } else if gap < 0 {
            var left = -gap
            if let current {
                let n = min(left, out[current].encounters)
                out[current].encounters -= n
                left -= n
            }
            while left > 0, let i = out.lastIndex(where: { $0.encounters > 0 }) {
                let n = min(left, out[i].encounters)
                out[i].encounters -= n
                left -= n
            }
            out.removeAll { $0.encounters == 0 }
        }
        return out
    }
}

/// The odds a phase was hunted at so far, and the odds from here on.
struct OddsHistory {
    let stretches: [OddsStretch]
    /// The odds now.
    let odds: Odds
    /// Share of the encounters that count (the open targets of an Area Hunt).
    var share = 1.0
    /// The odds from here on while a chain grows (`OddsCalculator.ahead`); empty = they stay as they are.
    var ahead: [OddsStretch] = []

    /// Natural logarithm of the chance that nothing was found in `n` encounters.
    private func miss(_ probability: Double, _ n: Int) -> Double {
        let p = probability * share
        return n <= 0 ? 0 : p >= 1 ? -.infinity : Double(n) * log1p(-p)
    }

    /// The same for the next `n` encounters, along the growing chain.
    private func missAhead(_ n: Int) -> Double {
        var left = max(n, 0), sum = 0.0
        for s in ahead.dropLast() where left > 0 {
            let used = min(left, s.encounters)
            sum += miss(s.odds, used)
            left -= used
        }
        return sum + miss(ahead.last?.odds ?? odds.probability, left)
    }

    /// Chance within the next `n` encounters.
    func chance(next n: Int) -> Double { 1 - exp(missAhead(n)) }

    /// Encounters from here to a shiny on average.
    var expected: Double {
        var open = 1.0, sum = 0.0
        for s in ahead.dropLast() {
            let after = exp(miss(s.odds, s.encounters))
            sum += open * (1 - after) / (s.odds * share)
            open *= after
        }
        return sum + open / ((ahead.last?.odds ?? odds.probability) * share)
    }

    /// Chance after `n` encounters: the stretches in order, then the odds from here on.
    func chance(after n: Int) -> Double {
        var left = max(n, 0), sum = 0.0
        for s in stretches where left > 0 {
            let used = min(left, s.encounters)
            sum += miss(s.odds, used)
            left -= used
        }
        return 1 - exp(sum + missAhead(left))
    }

    var total: Int { stretches.reduce(0) { $0 + $1.encounters } }
    var chanceNow: Double { chance(after: total) }

    /// The encounters at the current odds that give the same chance as the ones counted so far.
    var equivalent: Int {
        if stretches.allSatisfy({ $0.matches(odds) }) { return total }
        let one = miss(odds.probability, 1)
        guard one < 0, one.isFinite else { return total }
        return Int((log1p(-chanceNow) / one).rounded())
    }

    /// Encounters of the phase needed for a chance.
    func encounters(forChance chance: Double) -> Int {
        var low = 0, high = max(total, 1)
        while self.chance(after: high) < chance && high < 1 << 40 { high *= 2 }
        while low < high {
            let mid = (low + high) / 2
            if self.chance(after: mid) >= chance { high = mid } else { low = mid + 1 }
        }
        return low
    }
}

extension Hunt {
    private var storedStretches: [OddsStretch] {
        get { stretchesData.isEmpty ? [] : ((try? JSONDecoder().decode([OddsStretch].self, from: stretchesData)) ?? []) }
        set {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let data = newValue.isEmpty ? Data() : ((try? encoder.encode(newValue)) ?? Data())
            if data != stretchesData { stretchesData = data }
        }
    }

    /// What is saved, for backup and sync; nil = nothing yet.
    var savedStretches: [OddsStretch]? {
        get { storedStretches.isEmpty ? nil : storedStretches }
        set { storedStretches = newValue ?? [] }
    }

    /// The current phase by odds, always adding up to its encounters.
    var stretches: [OddsStretch] {
        OddsStretch.settled(storedStretches, total: phaseEncounters, odds: odds)
    }

    /// Fixes what was counted so far to the odds it was counted at. Call before the odds change.
    func settleOdds() {
        if encounters == 0 && stretchesData.isEmpty { return }
        storedStretches = stretches
    }

    /// Forgets the earlier odds: the whole phase counts at the current ones.
    func useCurrentOddsForAll() { storedStretches = [] }

    var history: OddsHistory { OddsHistory(stretches: stretches, odds: odds, ahead: oddsAhead) }

    private var oddsAhead: [OddsStretch] { OddsCalculator.ahead(game: game, method: method, settings: settings, chain: chain) }

    /// Towards the open targets of an Area Hunt; nil without targets.
    var targetHistory: OddsHistory? {
        targetOdds == nil ? nil : OddsHistory(stretches: stretches, odds: odds, share: targetShare, ahead: oddsAhead)
    }
}

/// The 30-minute sandwich timer. Started from a hunt of its type, it turns Sparkling Power Lv. 3 on in that
/// hunt and back to what it was when the time is up (0.7.0).
@MainActor
enum SandwichTimer {
    static let huntKey = "sandwichHunt"
    static let beforeKey = "sandwichBefore"

    static func start(type: String, minutes: Int, hunt: Hunt?, context: ModelContext, now: Date = Date(),
                      defaults: UserDefaults = AppData.defaults) {
        restore(context, defaults)
        defaults.set(type, forKey: SandwichBook.typeKey)
        defaults.set(now.timeIntervalSince1970 + Double(minutes * 60), forKey: SandwichBook.endKey)
        guard let hunt, hunt.isActive, SandwichBook.helps(game: hunt.game, method: hunt.method),
              hunt.pokemonTypes.contains(type) else { return }
        defaults.set(hunt.id.uuidString, forKey: huntKey)
        defaults.set(hunt.settings.sparklingPower, forKey: beforeKey)
        hunt.settings.sparklingPower = 3
    }

    static func stop(_ context: ModelContext, defaults: UserDefaults = AppData.defaults) {
        restore(context, defaults)
        defaults.set(0.0, forKey: SandwichBook.endKey)
    }

    /// Turns the power back once the time is up. Cheap when nothing is running.
    static func expire(_ context: ModelContext, now: Date = Date(), defaults: UserDefaults = AppData.defaults) {
        guard defaults.string(forKey: huntKey) != nil,
              defaults.double(forKey: SandwichBook.endKey) <= now.timeIntervalSince1970 else { return }
        restore(context, defaults)
    }

    private static func restore(_ context: ModelContext, _ defaults: UserDefaults) {
        guard let raw = defaults.string(forKey: huntKey) else { return }
        if let id = UUID(uuidString: raw),
           let hunt = try? context.fetch(FetchDescriptor<Hunt>(predicate: #Predicate { $0.id == id })).first,
           hunt.settings.sparklingPower == 3 {
            hunt.settings.sparklingPower = defaults.integer(forKey: beforeKey)
        }
        defaults.removeObject(forKey: huntKey)
        defaults.removeObject(forKey: beforeKey)
    }
}

extension Hunt {
    /// Types of what is hunted: the open targets, else everything in the area.
    var pokemonTypes: [String] {
        let ids = isArea ? (hasTargets ? openTargets : slots).map(\.pokemonID) : [pokemonID]
        var out: [String] = []
        for t in ids.flatMap({ Pokedex.shared.entry($0)?.types ?? [] }) where !out.contains(t) { out.append(t) }
        return out
    }
}
