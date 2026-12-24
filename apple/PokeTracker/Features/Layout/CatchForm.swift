import SwiftData
import SwiftUI

/// Every field of a catch: the add form fills one, the catch page edits the record through one.
struct CatchDraft: Equatable {
    var pokemonID: Int?
    var shiny = false
    var game: Game = .scarlet
    var currentlyIn: String?
    var profileID: UUID?
    var chance = true
    var method: HuntMethod?
    var encounters = 0
    var seconds = 0.0
    var noDuration = false
    var date = Date()
    var noDate = false
    var isPhase = false
    var phaseOf: Int?
    var needsEvolution = false
    var evolvesTo: Int?
    var evolvedTo: Int?
    var charm = false
    var ball: String?
    var gender: String?
    var tags: [String] = []
    var nickname = ""
    var notes = ""
    var details = CatchDetails()
    var collector = CollectorDetails()
    /// An id from the event list, or `EventList.other` (0.8.7).
    var event: String?
    /// A form id of what it is now (0.8.9).
    var form: String?
    /// The spots of a Spinda (0.8.10).
    var spots: SpindaSpots?

    /// `pokemonID` may be a form's slot.
    init(pokemonID: Int?, shiny: Bool, game: Game, profileID: UUID?) {
        take(pokemonID)
        self.shiny = shiny
        self.game = game
        self.profileID = profileID
    }

    init(_ r: CaughtRecord) {
        pokemonID = r.pokemonID; shiny = r.isShiny; game = r.game; currentlyIn = r.currentlyInRaw
        profileID = r.profileID; chance = r.isChance; method = r.method; encounters = r.encounters
        seconds = r.elapsedSeconds; noDuration = r.durationUnknown; date = r.date; noDate = r.dateUnknown
        isPhase = r.isPhase; phaseOf = r.phaseOfPokemonID; needsEvolution = r.needsEvolution
        evolvesTo = r.evolutionTargetID
        evolvedTo = r.evolvedToPokemonID; charm = r.shinyCharm; ball = r.ballRaw; gender = r.genderRaw
        tags = r.tags; nickname = r.nickname; notes = r.notes; details = r.details; collector = r.collector
        event = r.event; form = r.form; spots = r.spots
    }

    /// Writes what differs, so an untouched catch stays untouched (sync).
    /// `start` is what the form opened with: what sync changed meanwhile stays.
    func apply(to r: CaughtRecord, since start: CatchDraft? = nil) {
        let old = start ?? CatchDraft(r)
        if shiny != old.shiny { r.isShiny = shiny }
        if game != old.game { r.game = game }
        if currentlyIn != old.currentlyIn { r.currentlyInRaw = currentlyIn }
        if profileID != old.profileID { r.profileID = profileID }
        if chance != old.chance { r.foundByChance = chance }
        if method != old.method { r.method = method }
        if encounters != old.encounters {
            if r.huntID == nil && r.totalHuntEncounters == old.encounters { r.totalHuntEncounters = encounters }
            r.encounters = encounters
        }
        if seconds != old.seconds { r.elapsedSeconds = seconds }
        if noDuration != old.noDuration { r.durationUnknown = noDuration }
        if date != old.date { r.date = date }
        if noDate != old.noDate { r.dateUnknown = noDate }
        if isPhase != old.isPhase { r.isPhase = isPhase }
        if phaseOf != old.phaseOf { r.phaseOfPokemonID = phaseOf }
        if needsEvolution != old.needsEvolution { r.needsEvolution = needsEvolution }
        if evolvesTo != old.evolvesTo { r.evolutionTargetID = evolvesTo }
        if evolvedTo != old.evolvedTo { r.evolvedToPokemonID = evolvedTo }
        if charm != old.charm { r.shinyCharm = charm }
        if ball != old.ball { r.ballRaw = ball }
        if gender != old.gender { r.genderRaw = gender }
        if tags != old.tags { r.tags = tags }
        if nickname != old.nickname { r.nickname = nickname }
        if notes != old.notes { r.notes = notes }
        if details != old.details { r.details = details }
        if collector != old.collector { r.collector = collector }
        if event != old.event { r.event = event }
        if form != old.form { r.form = form }
        if spots != old.spots { r.spots = spots }
    }

    /// A new record. Finds without a hunt have no encounters or hunt time.
    func record() -> CaughtRecord? {
        guard let pokemonID else { return nil }
        let hunted = shiny && !chance
        let count = hunted ? encounters : 0
        let r = CaughtRecord(pokemonID: pokemonID, isShiny: shiny, game: game, method: shiny ? method : nil,
                             encounters: count, totalHuntEncounters: count, date: date,
                             elapsedSeconds: hunted && !noDuration ? seconds : 0, needsEvolution: needsEvolution && canEvolve,
                             nickname: nickname.trimmingCharacters(in: .whitespaces),
                             notes: notes.trimmingCharacters(in: .whitespacesAndNewlines))
        r.dateUnknown = noDate
        r.durationUnknown = hunted && noDuration
        r.foundByChance = shiny && chance
        r.isPhase = shiny && isPhase
        r.phaseOfPokemonID = shiny && isPhase ? phaseOf : nil
        r.shinyCharm = shiny && charm && game.hasShinyCharm
        r.evolvedToPokemonID = evolvedTo
        r.evolutionTargetID = r.needsEvolution ? evolvesTo : nil
        r.currentlyInRaw = currentlyIn == game.rawValue ? nil : currentlyIn
        r.profileID = profileID
        r.ballRaw = ball
        r.genderRaw = gender
        r.tags = Tags.normalize(tags)
        r.details = details
        r.collector = collector
        r.event = event
        r.form = form
        r.spots = spots
        if shiny, let method {
            r.oddsLabel = OddsCalculator.odds(game: game, method: method, settings: HuntSettings(shinyCharm: r.shinyCharm), chain: 0).label
        }
        return r
    }

    // MARK: What a form shows

    /// The fields under More, in order.
    enum Field: CaseIterable {
        case profile, currentlyIn, time, ball, gender, event, details, collector, evolvedTo, tags, nickname, notes, noDate, phase, needsEvolution, charm
    }

    func applies(_ field: Field) -> Bool {
        switch field {
        case .time: shiny && !chance
        case .phase: shiny
        case .charm: shiny && game.hasShinyCharm
        case .evolvedTo: evolvedTo != nil || pokemonID.map { !Pokedex.shared.evolutions(of: $0).isEmpty } ?? false
        case .needsEvolution: canEvolve
        default: true
        }
    }

    func isFilled(_ field: Field) -> Bool {
        switch field {
        case .profile: profileID != nil
        case .currentlyIn: currentlyIn != nil
        case .time: seconds > 0 || noDuration
        case .ball: ball != nil
        case .gender: gender != nil
        case .evolvedTo: evolvedTo != nil
        case .details: !details.isEmpty
        case .collector: !collector.isEmpty
        case .event: event != nil
        case .tags: !tags.isEmpty
        case .nickname: !nickname.isEmpty
        case .notes: !notes.isEmpty
        case .noDate: noDate
        case .phase: isPhase
        case .needsEvolution: needsEvolution
        case .charm: charm
        }
    }

    var filled: Set<Field> { Set(Field.allCases.filter(isFilled)) }

    // MARK: Changes that move other fields

    mutating func change(game new: Game, linked: Bool) {
        guard new != game else { return }
        game = new
        profileID = nil
        if !linked, let m = method, !new.methods.contains(m) { method = chance ? nil : new.methods.first }
    }

    mutating func change(chance new: Bool) {
        chance = new
        if new {
            encounters = 0
            seconds = 0
        } else if method == nil {
            method = game.methods.first
        }
    }

    private mutating func take(_ slot: Int?) {
        let pick = slot.map(FormList.shared.pick)
        pokemonID = pick?.pokemonID
        form = pick?.form
        if let g = pick?.gender { gender = g.rawValue }
    }

    mutating func change(pokemonID slot: Int?) {
        let old = form, before = pokemonID
        take(slot)
        if form == nil, pokemonID == before { form = old }
        let new = pokemonID
        if new != SpindaSpots.pokemonID { spots = nil }
        let later = Pokedex.shared.evolutions(of: new ?? 0)
        if let e = evolvedTo, !later.contains(where: { $0.id == e }) { evolvedTo = nil }
        if let e = evolvesTo, !later.contains(where: { $0.id == e }) { evolvesTo = nil }
        if !canEvolve { change(needsEvolution: false) }
    }

    mutating func change(needsEvolution new: Bool) {
        needsEvolution = new
        if !new { evolvesTo = nil }
    }

    /// Once it has become what it was meant to, or its last stage, it no longer waits.
    mutating func change(evolvedTo new: Int?) {
        let done = new != nil && new == target
        let before = current
        evolvedTo = new
        form = FormList.shared.carry(form, from: before, to: current)
        if done || !canEvolve { change(needsEvolution: false) }
    }

    // MARK: What it is waiting to become

    var current: Int { evolvedTo ?? pokemonID ?? 0 }
    /// The sprite to show for it.
    var look: Int? { pokemonID.map { _ in FormList.shared.slot(current, form: form, gender: knownGender) } }
    var location: Location { currentlyIn.flatMap(Location.init(raw:)) ?? .game(game) }
    private var knownGender: Gender? {
        if let g = gender.flatMap(Gender.init(rawValue:)) { return g }
        let options = pokemonID.flatMap { Pokedex.shared.entry($0)?.genders } ?? []
        return options.count == 1 ? options[0] : nil
    }
    var canEvolve: Bool { Evolutions.shared.canEvolve(current, gender: knownGender) }
    var target: Int? {
        needsEvolution && canEvolve ? Evolutions.shared.target(chosen: evolvesTo, of: current, gender: knownGender, at: location) : nil
    }
    var targetChoices: (here: [PokemonEntry], elsewhere: [PokemonEntry]) {
        var c = Evolutions.shared.choices(of: current, gender: knownGender, at: location)
        // A target chosen before the gender or game changed stays in sight.
        if let t = target, !(c.here + c.elsewhere).contains(where: { $0.id == t }), let e = Pokedex.shared.entry(t) { c.elsewhere.append(e) }
        return c
    }
}

@MainActor
enum CatchActions {
    /// Saves new catches and offers Undo. Species owned in a save file lose their Registered mark there.
    static func add(_ records: [CaughtRecord], in context: ModelContext) {
        records.forEach { context.insert($0) }
        var before: [(GameProfile, [Int])] = []
        for profile in (try? context.fetch(FetchDescriptor<GameProfile>())) ?? [] {
            let species = Set(records.filter { $0.profileID == profile.id && $0.currentlyIn == nil }
                .compactMap { Pokedex.shared.entry($0.currentPokemonID)?.dex })
            guard !species.isDisjoint(with: profile.registered) else { continue }
            before.append((profile, profile.registered))
            profile.registered.removeAll(where: species.contains)
        }
        try? context.save()
        offerUndo(records, in: context) { before.forEach { $0.0.registered = $0.1 } }
    }

    /// A catch became what it was waiting for. Offers Undo.
    static func evolve(_ record: CaughtRecord, to target: Int, in context: ModelContext) {
        let before = (record.evolvedToPokemonID, record.needsEvolution, record.evolutionTargetID), form = record.formRaw
        let plans = ((try? context.fetch(FetchDescriptor<RoutePlan>())) ?? []).compactMap { plan in
            let keys = plan.checked.filter { PlanTargets.parse($0)?.record == record.id }
            return keys.isEmpty ? nil : (plan, keys)
        }
        let title = "\(Pokedex.shared.name(record.currentPokemonID)) evolved to \(Pokedex.shared.name(target))"
        if record.form != nil { record.form = FormList.shared.carry(record.form, from: record.currentPokemonID, to: target) }
        record.evolvedToPokemonID = target
        record.needsEvolution = false
        record.evolutionTargetID = nil
        plans.forEach { $0.0.checked.subtract($0.1) }
        try? context.save()
        TrashUndo.shared.offerAdded(title) {
            (record.evolvedToPokemonID, record.needsEvolution, record.evolutionTargetID) = before
            record.formRaw = form
            plans.forEach { $0.0.checked.formUnion($0.1) }
            try? context.save()
        }
    }

    /// Offers Undo for catches that are already saved.
    static func offerUndo(_ records: [CaughtRecord], in context: ModelContext, also: @escaping () -> Void = {}) {
        guard let first = records.first else { return }
        TrashUndo.shared.offerAdded(records.count == 1 ? "\(first.displayName) added" : "\(records.count) Pokémon added") {
            records.filter { $0.modelContext != nil }.forEach { context.delete($0) }
            also()
            try? context.save()
        }
    }
}
