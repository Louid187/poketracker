import Foundation
import SwiftData

/// One Pokémon in an Area Hunt: whether it's a target, its encounter rate and how often you met it.
struct AreaSlot: Codable, Hashable, Identifiable {
    var pokemonID: Int
    var isTarget: Bool = false
    /// Encounter rate in percent, entered by hand; nil = not known.
    var rate: Double?
    /// Encounters with this Pokémon.
    var count: Int = 0
    /// A target already found as a shiny in this hunt.
    var found: Bool = false
    /// Time already spent on this Pokémon before the hunt was added (from another counter).
    var priorSeconds: Double = 0

    var id: Int { pokemonID }

    init(pokemonID: Int, isTarget: Bool = false, rate: Double? = nil) {
        self.pokemonID = pokemonID
        self.isTarget = isTarget
        self.rate = rate
    }

    // Missing keys fall back to defaults, so slots saved by older versions still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pokemonID = try c.decode(Int.self, forKey: .pokemonID)
        isTarget = try c.decodeIfPresent(Bool.self, forKey: .isTarget) ?? false
        rate = try c.decodeIfPresent(Double.self, forKey: .rate)
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 0
        found = try c.decodeIfPresent(Bool.self, forKey: .found) ?? false
        priorSeconds = try c.decodeIfPresent(Double.self, forKey: .priorSeconds) ?? 0
    }
}

/// A shiny hunt: one game, one method and a counter, for one target or for an area with several
/// Pokémon (`slots`), some of them targets.
@Model
final class Hunt {
    var id: UUID = UUID()
    var pokemonID: Int = 0
    var gameRaw: String = Game.scarlet.rawValue
    var methodRaw: String = HuntMethod.randomEncounter.rawValue
    var settingsData: Data = Data()
    /// All encounters in this hunt, across phases.
    var encounters: Int = 0
    /// Encounters at the moment the last phase shiny was found.
    var phaseStartEncounters: Int = 0
    /// Chain / combo / battled / cleared count, for methods that use one.
    var chain: Int = 0
    var increment: Int = 1
    var startedAt: Date = Date()
    var lastEncounterAt: Date?
    /// Time on the timer before the current run.
    var elapsedSeconds: Double = 0
    /// Set while the timer runs.
    var timerStartedAt: Date?
    var completedAt: Date?
    var notes: String = ""
    /// Set while the hunt is on hold (paused, listed greyed out at the bottom of Hunts).
    var onHoldSince: Date?
    /// The game profile a shiny found in this hunt goes to (0.5.0).
    var profileID: UUID?
    /// Timer value when the previous shiny of this hunt was found (0.2.0): each shiny gets the time since then.
    var lastShinyElapsed: Double = 0
    /// Area Hunt: the area's name (optional).
    var areaName: String = ""
    /// Area Hunt: JSON of `[AreaSlot]`; empty for a single-target hunt.
    var slotsData: Data = Data()
    /// The current phase by odds: JSON of `[OddsStretch]` (0.7.0); read it through `stretches`.
    var stretchesData: Data = Data()

    init(pokemonID: Int, game: Game, method: HuntMethod, settings: HuntSettings) {
        self.id = UUID()
        self.pokemonID = pokemonID
        self.gameRaw = game.rawValue
        self.methodRaw = method.rawValue
        self.settingsData = (try? JSONEncoder().encode(settings)) ?? Data()
        self.increment = method.defaultIncrement
        self.startedAt = Date()
    }

    var game: Game {
        get { Game(rawValue: gameRaw) ?? .scarlet }
        set { gameRaw = newValue.rawValue }
    }

    var method: HuntMethod {
        get { HuntMethod(rawValue: methodRaw) ?? .randomEncounter }
        set {
            guard newValue.rawValue != methodRaw else { return }
            settleOdds()
            methodRaw = newValue.rawValue
        }
    }

    var settings: HuntSettings {
        get { (try? JSONDecoder().decode(HuntSettings.self, from: settingsData)) ?? HuntSettings() }
        set {
            guard newValue != settings else { return }
            settleOdds()
            settingsData = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }

    var isActive: Bool { completedAt == nil }

    /// Back to Completed after resuming, on the day of its last shiny.
    func complete(at date: Date) {
        pauseTimer()
        onHoldSince = nil
        completedAt = date
    }
    var isOnHold: Bool { onHoldSince != nil }

    /// Puts the hunt on hold (stopping its timer) or takes it off hold.
    func setOnHold(_ hold: Bool) {
        if hold {
            pauseTimer()
            onHoldSince = Date()
        } else {
            onHoldSince = nil
        }
    }

    var pokemonName: String { Pokedex.shared.name(pokemonID) }

    // MARK: Area Hunt

    var slots: [AreaSlot] {
        get { slotsData.isEmpty ? [] : ((try? JSONDecoder().decode([AreaSlot].self, from: slotsData)) ?? []) }
        set {
            slotsData = newValue.isEmpty ? Data() : ((try? JSONEncoder().encode(newValue)) ?? Data())
            if let first = newValue.first(where: \.isTarget) ?? newValue.first { pokemonID = first.pokemonID }
        }
    }

    var isArea: Bool { !slotsData.isEmpty }

    /// The hunt's name: the area (or its targets, or its Pokémon) for an Area Hunt, otherwise the target.
    var title: String {
        guard isArea else { return pokemonName }
        if !areaName.isEmpty { return areaName }
        let named = hasTargets ? slots.filter(\.isTarget) : slots
        let names = named.prefix(3).map { Pokedex.shared.name($0.pokemonID) }
        return names.joined(separator: ", ") + (named.count > 3 ? "…" : "")
    }

    /// An Area Hunt can run without targets (counting everything in the area).
    var hasTargets: Bool { slots.contains(where: \.isTarget) }

    /// Targets not found yet (all targets once every one is found).
    var openTargets: [AreaSlot] {
        let targets = slots.filter(\.isTarget)
        let open = targets.filter { !$0.found }
        return open.isEmpty ? targets : open
    }

    /// Each Pokémon's share of encounters (0…1). Rates you entered are scaled to 100 %; Pokémon
    /// without a rate share what's left (or count equally when no rate is known).
    static func shares(of slots: [AreaSlot]) -> [Int: Double] {
        guard !slots.isEmpty else { return [:] }
        let known = slots.compactMap(\.rate).filter { $0 > 0 }
        let knownSum = known.reduce(0, +)
        let unknown = slots.filter { ($0.rate ?? 0) <= 0 }
        var weights: [Int: Double] = [:]
        if known.isEmpty {
            for s in slots { weights[s.pokemonID] = 1 }
        } else {
            // Unknown ones split what's left of 100 %, or get the average known rate if nothing is left.
            let rest = unknown.isEmpty ? 0 : max(100 - knownSum, 0) / Double(unknown.count)
            let fill = rest > 0 ? rest : knownSum / Double(known.count)
            for s in slots { weights[s.pokemonID] = (s.rate ?? 0) > 0 ? s.rate! : fill }
        }
        let total = weights.values.reduce(0, +)
        return weights.mapValues { $0 / total }
    }

    /// Share of encounters that are an open target.
    var targetShare: Double {
        let shares = Hunt.shares(of: slots)
        return openTargets.reduce(0) { $0 + (shares[$1.pokemonID] ?? 0) }
    }

    /// Odds per encounter that the shiny is one of the open targets; nil without targets.
    var targetOdds: Odds? {
        let share = targetShare
        guard hasTargets, share > 0 else { return nil }
        let o = odds
        return Odds(probability: o.probability * share, isApproximate: o.isApproximate)
    }

    /// Change one Pokémon's count by hand; the hunt total moves by the same amount.
    func setCount(_ count: Int, for pokemonID: Int) {
        var s = slots
        guard let i = s.firstIndex(where: { $0.pokemonID == pokemonID }) else { return }
        let delta = max(count, 0) - s[i].count
        s[i].count += delta
        slots = s
        encounters = max(0, encounters + delta)
    }

    /// Count an encounter with one Pokémon of the area.
    func tap(_ pokemonID: Int, by n: Int = 1) {
        var s = slots
        guard let i = s.firstIndex(where: { $0.pokemonID == pokemonID }) else { return }
        // Earlier phases are closed: only this one's encounters can be taken back.
        let step = n < 0 ? -min(-n, s[i].count, phaseEncounters) : n
        guard step != 0 else { return }
        s[i].count += step
        slots = s
        addEncounters(step)
    }

    /// Starting point for a hunt carried over from another counter: total encounters and time.
    func carryOver(encounters: Int, seconds: Double) {
        self.encounters = max(encounters, 0)
        if chainLabel != nil { chain = 0 }
        correctTime(seconds)
    }

    func addSlot(_ pokemonID: Int) {
        guard !slots.contains(where: { $0.pokemonID == pokemonID }) else { return }
        slots.append(AreaSlot(pokemonID: pokemonID))
    }

    var odds: Odds { OddsCalculator.odds(game: game, method: method, settings: settings, chain: chain) }

    var chainLabel: String? { method.chainLabel(in: game) }

    /// Encounters since the last phase (or since the start).
    var phaseEncounters: Int { max(encounters - phaseStartEncounters, 0) }

    func elapsed(at now: Date = Date()) -> Double {
        elapsedSeconds + (timerStartedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    var isTimerRunning: Bool { timerStartedAt != nil }

    // MARK: Counter

    func addEncounters(_ n: Int) {
        // The total was corrected to less than the earlier phases: this phase starts there.
        phaseStartEncounters = min(phaseStartEncounters, encounters)
        settleOdds()
        let before = encounters
        encounters = max(phaseStartEncounters, encounters + n)
        let n = encounters - before
        guard n != 0 else { return }
        HuntDay.log(self, encounters: encounters - before)
        // New encounters count at the odds they were met at; taken back ones at the odds they return to.
        if n > 0 { settleOdds() }
        if chainLabel != nil { chain = max(0, chain + n) }
        if n < 0 { settleOdds() }
        if n > 0 { lastEncounterAt = Date() }
    }

    func breakChain() {
        settleOdds()
        chain = 0
    }

    func startTimer(at now: Date = Date()) {
        guard timerStartedAt == nil, isActive, !isOnHold else { return }
        timerStartedAt = now
    }

    func correctTime(_ seconds: Double, at now: Date = Date()) {
        elapsedSeconds = max(seconds, 0)
        if isTimerRunning { timerStartedAt = now }
    }

    func pauseTimer(at now: Date = Date()) {
        guard let start = timerStartedAt else { return }
        elapsedSeconds += max(0, now.timeIntervalSince(start))
        HuntDay.logTime(self, from: start, to: now)
        timerStartedAt = nil
    }

    /// Record a shiny found during this hunt. A phase keeps the hunt going; the target completes it.
    func recordShiny(pokemonID: Int, isTarget: Bool, nickname: String, notes: String) -> CaughtRecord {
        recordShiny(pokemonID: pokemonID, isTarget: isTarget, complete: isTarget, nickname: nickname, notes: notes)
    }

    /// The catch of a shiny found now. The hunt stays as it is.
    func shinyRecord(pokemonID: Int, isTarget: Bool, nickname: String, notes: String, now: Double) -> CaughtRecord {
        let speciesCount = slots.first(where: { $0.pokemonID == pokemonID })?.count ?? 0
        let record = CaughtRecord(
            pokemonID: pokemonID, game: game, method: method,
            encounters: phaseEncounters, totalHuntEncounters: encounters,
            oddsLabel: odds.label, date: Date(), elapsedSeconds: max(now - lastShinyElapsed, 0),
            huntID: id, isPhase: !isTarget && (!isArea || hasTargets), nickname: nickname, notes: notes)
        record.speciesEncounters = isArea ? speciesCount : 0
        let counted = stretches
        if counted.contains(where: { !$0.matches(odds) }) { record.oddsSoFar = counted }
        if record.isPhase {
            let targets = isArea ? openTargets : [AreaSlot(pokemonID: self.pokemonID, isTarget: true)]
            record.phaseOfPokemonID = targets.count == 1 ? targets[0].pokemonID : nil
        }
        record.shinyCharm = settings.shinyCharm && game.hasShinyCharm
        record.profileID = profileID
        return record
    }

    /// Record a shiny found during this hunt. Non-targets are phases. `complete` ends the hunt;
    /// otherwise it goes on and the next shiny's encounters and time start from here.
    func recordShiny(pokemonID: Int, isTarget: Bool, complete: Bool, nickname: String, notes: String) -> CaughtRecord {
        if complete { pauseTimer() }
        let now = elapsed()
        let record = shinyRecord(pokemonID: pokemonID, isTarget: isTarget, nickname: nickname, notes: notes, now: now)
        lastShinyElapsed = now
        if isTarget && isArea {
            var s = slots
            if let i = s.firstIndex(where: { $0.pokemonID == pokemonID }) { s[i].found = true }
            slots = s
        }
        if complete {
            completedAt = Date()
        } else {
            phaseStartEncounters = encounters
            savedStretches = nil
        }
        return record
    }
}
