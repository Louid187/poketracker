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
    func apply(to r: CaughtRecord) {
        let old = CatchDraft(r)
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

/// The fields of a catch, the same for adding and editing. Filled ones stay in sight without More.
struct CatchFields: View {
    @Binding var draft: CatchDraft
    /// The catch being edited; nil when adding.
    var record: CaughtRecord?
    @State private var more = false
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    /// Filled when the form opened (or when More was closed), so a field never vanishes while typing.
    @State private var kept: Set<CatchDraft.Field>

    init(draft: Binding<CatchDraft>, record: CaughtRecord? = nil) {
        _draft = draft
        self.record = record
        _kept = State(initialValue: draft.wrappedValue.filled)
    }

    private var linked: Bool { record?.huntID != nil }

    var body: some View {
        Section {
            Toggle("Shiny", isOn: $draft.shiny)
            GamePicker(game: Binding(get: { draft.game }, set: {
                draft.change(game: $0, linked: linked)
                if record == nil { draft.profileID = GameProfile.only(for: $0, in: profiles) }
            }))
            row(.profile)
            FormPicker(pokemonID: draft.current, form: $draft.form, shiny: draft.shiny)
            SpotsPicker(pokemonID: draft.pokemonID, spots: $draft.spots, shiny: draft.shiny, game: draft.game)
            if draft.shiny {
                if linked {
                    if let name = record?.methodName { LabeledContent("Method", value: name) }
                } else {
                    FoundByPicker(chance: Binding(get: { draft.chance }, set: { draft.change(chance: $0) }))
                    MethodPicker(game: draft.game, method: $draft.method, allowNone: draft.chance)
                }
                if !draft.chance {
                    LabeledContent("Encounters") {
                        CountField(value: $draft.encounters).multilineTextAlignment(.trailing)
                    }
                }
            }
            if !draft.noDate { DatePicker("Date", selection: $draft.date, displayedComponents: .date) }
        }
        Section {
            ForEach(CatchDraft.Field.allCases.filter { $0 != .profile && draft.applies($0) && (more || kept.contains($0)) }, id: \.self) { row($0) }
            Button(more ? "Less" : "More", systemImage: more ? "chevron.up" : "chevron.down") {
                kept = draft.filled
                withAnimation { more.toggle() }
            }
        }
    }

    @ViewBuilder private func row(_ field: CatchDraft.Field) -> some View {
        switch field {
        case .profile: ProfilePicker(game: draft.game, profileID: $draft.profileID)
        case .currentlyIn: LocationPicker(raw: $draft.currentlyIn)
        case .time:
            Toggle("No Duration", isOn: $draft.noDuration)
            if !draft.noDuration {
                if linked {
                    if draft.seconds > 0 { LabeledContent("Time", value: Format.duration(draft.seconds)) }
                } else {
                    DurationField(title: "Hunt Time", seconds: $draft.seconds)
                }
            }
        case .ball: BallPicker(ballID: $draft.ball)
        case .gender: GenderPicker(pokemonID: draft.pokemonID, genderRaw: $draft.gender)
        case .event:
            Toggle("Event", isOn: Binding(get: { draft.event != nil }, set: { draft.change(event: $0 ? EventList.other : nil) }))
            if let event = draft.event {
                NavigationLink {
                    EventPicker(pokemonID: draft.pokemonID, game: draft.game, shiny: draft.shiny,
                                selection: Binding(get: { draft.event }, set: { draft.change(event: $0) }))
                } label: {
                    LabeledContent("Which Event", value: EventList.shared.title(event))
                }
            }
        case .details:
            CatchDetailsLink(details: $draft.details, pokemonID: draft.evolvedTo ?? draft.pokemonID, game: draft.game)
        case .collector:
            CollectorLink(details: $draft.collector, scope: CollectorScope(game: draft.game, location: draft.location), profileID: draft.profileID)
        case .evolvedTo:
            OptionalPokemonPicker(title: "Evolved To", pokemonID: Binding(get: { draft.evolvedTo }, set: { draft.change(evolvedTo: $0) }),
                                  choices: Pokedex.shared.evolutions(of: draft.pokemonID ?? 0))
        case .tags: TagsLink(tags: $draft.tags)
        case .nickname: TextField("Nickname", text: $draft.nickname)
        case .notes: TextField("Notes", text: $draft.notes, axis: .vertical)
        case .noDate: Toggle("No Date", isOn: $draft.noDate)
        case .phase:
            Toggle("Phase", isOn: $draft.isPhase)
            if draft.isPhase { PhaseOfPicker(pokemonID: $draft.phaseOf) }
        case .needsEvolution:
            Toggle("Needs Evolution", isOn: Binding(get: { draft.needsEvolution }, set: { draft.change(needsEvolution: $0) }))
            if draft.needsEvolution { targetPicker }
        case .charm: Toggle("Shiny Charm", isOn: $draft.charm)
        }
    }
}

extension CatchFields {
    /// Only when there is something to choose.
    @ViewBuilder private var targetPicker: some View {
        let (here, elsewhere) = draft.targetChoices
        if here.count + elsewhere.count > 1 {
            Picker("Evolves To", selection: Binding(get: { draft.target }, set: { draft.evolvesTo = $0 })) {
                if draft.target == nil { Text("Choose").tag(Int?.none) }
                ForEach(here) { Text($0.displayName).tag(Optional($0.id)) }
                if !elsewhere.isEmpty {
                    Section("Other Games") { ForEach(elsewhere) { Text($0.displayName).tag(Optional($0.id)) } }
                }
            }
        }
    }
}

/// Add Catch and Add Shiny.
struct CatchFormView: View {
    let request: CatchRequest
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CatchDraft
    @State private var initial: CatchDraft
    @State private var loaded = false
    @State private var gameWarning: String?
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]

    init(request: CatchRequest) {
        self.request = request
        let last = AppData.defaults.string(forKey: "lastGame").flatMap(Game.init(rawValue:)) ?? .scarlet
        var draft = CatchDraft(pokemonID: request.pokemonID, shiny: request.shiny,
                               game: request.profile?.game ?? request.game ?? last, profileID: request.profile?.id)
        if let event = request.event { draft.change(event: event) }
        _draft = State(initialValue: draft)
        _initial = State(initialValue: draft)
    }

    /// Something was entered beyond the game and save file.
    private var changed: Bool {
        var other = draft
        other.game = initial.game
        other.profileID = initial.profileID
        return other != initial
    }

    /// Outside a save file: a game that has the Pokémon, with its save file. Leaves a game chosen by hand alone.
    private func suggestGame() {
        guard request.profile == nil, draft.game == initial.game else { return }
        guard request.event == nil && request.game == nil else {
            if draft.profileID == nil { draft.profileID = GameProfile.only(for: draft.game, in: profiles) }
            return
        }
        let game = Availability.shared.catchGame(for: draft.pokemonID, last: initial.game, saveFiles: profiles.map(\.game))
        draft.change(game: game, linked: false)
        draft.profileID = GameProfile.only(for: game, in: profiles)
        initial.game = game
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        PokemonPickerView(selection: Binding(get: { draft.pokemonID }, set: { draft.change(pokemonID: $0) }))
                    } label: {
                        if let id = draft.pokemonID {
                            HStack {
                                SpriteView(id: draft.look ?? id, shiny: draft.shiny, spots: draft.spots).frame(width: 44, height: 44)
                                Text(Pokedex.shared.name(id))
                            }
                        } else {
                            Label("Choose Pokémon", systemImage: "magnifyingglass")
                        }
                    }
                }
                CatchFields(draft: $draft)
            }
            .keyboardDismissable()
            .themed()
            .pageTitle(draft.shiny ? "Add Shiny" : "Add Catch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton(changed: changed) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { check() }.disabled(draft.pokemonID == nil)
                }
            }
            .interactiveDismissDisabled(changed)
            .alert("Check This Catch", isPresented: Binding(get: { gameWarning != nil }, set: { if !$0 { gameWarning = nil } })) {
                Button("Add Anyway") { save() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(gameWarning ?? "")
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                suggestGame()
            }
            .onChange(of: draft.pokemonID) { suggestGame() }
        }
    }

    /// Asks first when the Pokémon can't be shiny or the game doesn't have it.
    private func check() {
        // Events give what a game doesn't have otherwise.
        gameWarning = draft.event != nil ? nil : draft.pokemonID.flatMap {
            (draft.shiny ? ShinyLocks.shared.catchWarning($0, in: draft.game, method: draft.method) : nil) ??
            Availability.shared.huntWarning($0, in: draft.game, method: draft.method ?? .randomEncounter)
        }
        if gameWarning == nil { save() }
    }

    private func save() {
        guard let record = draft.record() else { return }
        AppData.defaults.set(draft.game.rawValue, forKey: "lastGame")
        CatchActions.add([record], in: context)
        dismiss()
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

/// One catch: the form's fields, saved as they change.
struct CatchPageView: View {
    let record: CaughtRecord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    @State private var sharing = false
    @State private var linkedHunt: Hunt?

    var body: some View {
        Form {
            Section {
                SpriteView(id: record.evolvedToPokemonID == nil ? record.spriteID : record.pokemonID, shiny: record.isShiny, spots: record.spots).frame(width: 160, height: 160)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
            CatchFields(draft: Binding(get: { CatchDraft(record) }, set: { $0.apply(to: record) }), record: record)
            Section {
                NavigationLink("Where Can It Go?") { TransferView(record: record) }
            }
            if record.isShiny && (!record.oddsLabel.isEmpty || record.huntID != nil) {
                Section("Hunt") {
                    if record.totalHuntEncounters > record.encounters {
                        LabeledContent("Hunt Total", value: Format.number(record.totalHuntEncounters))
                    }
                    if !record.oddsLabel.isEmpty { LabeledContent("Odds", value: record.oddsText) }
                    if let luck = Luck.value(record) { LabeledContent("Luck", value: Luck.label(luck)) }
                    if let id = record.huntID { NavigationLink("Phases") { PhaseTimelineView(huntID: id) } }
                }
            }
            Section {
                Button("Delete", role: .destructive) {
                    linkedHunt = findHunt()
                    confirmingDelete = true
                }
                .confirmationDialog(linkedHunt == nil ? "Delete this Pokémon from your collection?"
                                                      : "This shiny came from a hunt. Delete the hunt too?",
                                    isPresented: $confirmingDelete, titleVisibility: .visible) {
                    if let hunt = linkedHunt {
                        Button("Delete Pokémon Only", role: .destructive) { delete([record]) }
                        Button("Delete Pokémon and Hunt", role: .destructive) { delete([record, hunt]) }
                    } else {
                        Button("Delete", role: .destructive) { delete([record]) }
                    }
                }
            }
        }
        .keyboardDismissable()
        .themed()
        .pageTitle(record.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { sharing = true } label: { Label("Share Card", systemImage: "square.and.arrow.up") }
            }
        }
        .appSheet(isPresented: $sharing) { ShareCardView(record: record) }
    }

    private func findHunt() -> Hunt? {
        guard let id = record.huntID else { return nil }
        return try? context.fetch(FetchDescriptor<Hunt>(predicate: #Predicate { $0.id == id })).first
    }

    private func delete(_ models: [any PersistentModel]) {
        dismiss()
        Trash.delete(models, in: context)
    }
}
