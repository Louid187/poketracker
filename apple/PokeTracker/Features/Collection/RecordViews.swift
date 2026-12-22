import SwiftData
import SwiftUI

/// Every catch of one Pokémon in the shiny or normal collection, or in both (`mode` nil).
struct PokemonRecordsView: View {
    let entry: PokemonEntry
    let mode: CollectionMode?
    @AppStorage(TestLayout.key) private var testLayout = true

    var body: some View {
        if testLayout {
            PokemonPageView(entry: entry, startShiny: mode?.isShiny)
        } else {
            ClassicRecordsView(entry: entry, mode: mode)
        }
    }
}

private struct ClassicRecordsView: View {
    let entry: PokemonEntry
    let mode: CollectionMode?
    @Query(sort: \CaughtRecord.date, order: .reverse) private var allRecords: [CaughtRecord]
    @State private var adding: AddKind?

    var body: some View {
        // Listed under the current (evolved) form.
        let records = allRecords.filter { $0.currentPokemonID == entry.id && (mode == nil || $0.isShiny == mode?.isShiny) }
        let shinies = records.filter(\.isShiny), normals = records.filter { !$0.isShiny }
        List {
            Section {
                HStack {
                    Spacer()
                    SpriteView(id: entry.id, shiny: mode?.isShiny ?? !shinies.isEmpty).frame(width: 160, height: 160)
                    Spacer()
                }
                .listRowBackground(Color.clear)
            }
            section(mode == nil ? "Shiny" : "Caught", shinies)
            section(mode == nil ? "Normal" : "Caught", normals)
        }
        .themed()
        .navigationTitle(entry.displayName)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let mode {
                    Button { add(shiny: mode.isShiny) } label: { Label("Add", systemImage: "plus") }
                } else {
                    Menu {
                        Button("Add Catch", systemImage: "plus") { add(shiny: false) }
                        Button("Add Shiny", systemImage: "sparkles") { add(shiny: true) }
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }
            }
        }
        .sheet(item: $adding) { AddPokemonView(pokemonID: entry.id, isShiny: $0.shiny) }
    }

    @ViewBuilder
    private func section(_ title: String, _ records: [CaughtRecord]) -> some View {
        if !records.isEmpty {
            Section(title) {
                ForEach(records) { r in
                    NavigationLink(value: r) { RecordRow(record: r) }
                }
            }
        }
    }

    private func add(shiny: Bool) {
        adding = AddKind(shiny: shiny)
    }
}

struct RecordRow: View {
    let record: CaughtRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(record.displayName).font(.headline)
                if record.isPhase {
                    Badge(text: record.phaseOfPokemonID.map { "Phase of \(Pokedex.shared.name($0))" } ?? "Phase",
                          color: .orange)
                }
                if record.needsEvolution { Badge(text: "Needs Evolution", color: .orange) }
                if record.shinyCharm { Badge(text: "Charm", color: .yellow) }
                if let g = record.gender, g != .genderless {
                    Text(g.symbol).font(.headline).foregroundStyle(g.color)
                }
                if let b = Ball.named(record.ballRaw) { BallImage(ball: b).frame(width: 22, height: 22) }
                if let to = record.evolvedToPokemonID {
                    Badge(text: "Evolved to \(Pokedex.shared.name(to))", color: .green)
                }
            }
            (record.methodName.map { Text("\(record.gameText) · \($0)") } ?? record.gameText)
                .font(.subheadline).foregroundStyle(.secondary)
            Text(record.isShiny && record.encounters > 0
                 ? "\(record.dateLabel) · \(Format.number(record.encounters)) encounters"
                 : record.dateLabel)
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}

struct Badge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text).font(.caption.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.2), in: Capsule())
    }
}

/// View and edit one catch.
struct RecordDetailView: View {
    let record: CaughtRecord
    @AppStorage(TestLayout.key) private var testLayout = true

    var body: some View {
        if testLayout { CatchPageView(record: record) } else { ClassicRecordView(record: record) }
    }
}

private struct ClassicRecordView: View {
    @Bindable var record: CaughtRecord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    @State private var sharing = false
    @State private var linkedHunt: Hunt?

    var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    SpriteView(id: record.pokemonID, shiny: record.isShiny).frame(width: 160, height: 160)
                    Spacer()
                }
                .listRowBackground(Color.clear)
            }
            Section {
                LabeledContent("Pokémon", value: record.pokemonName)
                GamePicker(game: Binding(get: { record.game }, set: {
                    if $0 != record.game { record.profileID = nil }
                    record.game = $0
                }))
                LocationPicker(raw: $record.currentlyInRaw)
                ProfilePicker(game: record.game, profileID: $record.profileID)
                if record.isShiny {
                    if record.huntID == nil {
                        FoundByPicker(chance: Binding(
                            get: { record.isChance },
                            set: { chance in
                                record.foundByChance = chance
                                if chance {
                                    record.encounters = 0
                                    record.totalHuntEncounters = 0
                                    record.elapsedSeconds = 0
                                } else if record.method == nil {
                                    record.method = record.game.methods.first
                                }
                            }))
                        MethodPicker(game: record.game, method: $record.method, allowNone: record.isChance)
                    } else if let name = record.methodName {
                        LabeledContent("Method", value: name)
                    }
                    if !record.isChance && (record.encounters > 0 || record.huntID == nil) {
                        LabeledContent("Encounters") {
                            CountField(title: "Encounters", value: $record.encounters)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    if record.totalHuntEncounters > record.encounters {
                        LabeledContent("Hunt Total", value: Format.number(record.totalHuntEncounters))
                    }
                    if !record.oddsLabel.isEmpty { LabeledContent("Odds", value: record.oddsText) }
                    if let id = record.huntID {
                        NavigationLink("Phases") { PhaseTimelineView(huntID: id) }
                    }
                    if let luck = Luck.value(record) { LabeledContent("Luck", value: Luck.label(luck)) }
                    if !record.isChance {
                    Toggle("No Duration", isOn: $record.durationUnknown)
                    }
                    if !record.durationUnknown && !record.isChance {
                        if record.huntID == nil {
                            DurationField(title: "Hunt Time", seconds: $record.elapsedSeconds)
                        } else if record.elapsedSeconds > 0 {
                            LabeledContent("Time", value: Format.duration(record.elapsedSeconds))
                        }
                    }
                }
                Toggle("No Date", isOn: $record.dateUnknown)
                if !record.dateUnknown {
                    DatePicker("Date", selection: $record.date, displayedComponents: .date)
                }
            }
            Section {
                Toggle("Shiny", isOn: $record.isShiny)
                if record.isShiny {
                    Toggle("Phase", isOn: $record.isPhase)
                    if record.isPhase { PhaseOfPicker(pokemonID: $record.phaseOfPokemonID) }
                }
                Toggle("Needs Evolution", isOn: $record.needsEvolution)
                let evolutions = Pokedex.shared.evolutions(of: record.pokemonID)
                if !evolutions.isEmpty || record.evolvedToPokemonID != nil {
                    OptionalPokemonPicker(title: "Evolved To", pokemonID: $record.evolvedToPokemonID,
                                          choices: evolutions)
                }
                if record.isShiny && record.game.hasShinyCharm {
                    Toggle("Shiny Charm", isOn: $record.shinyCharm)
                }
            }
            Section {
                BallPicker(ballID: $record.ballRaw)
                GenderPicker(pokemonID: record.pokemonID, genderRaw: $record.genderRaw)
                TagsLink(tags: $record.tags)
            }
            Section {
                TextField("Nickname", text: $record.nickname)
                TextField("Notes", text: $record.notes, axis: .vertical)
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
                        Button("Delete Pokémon Only", role: .destructive) { delete(hunt: nil) }
                        Button("Delete Pokémon and Hunt", role: .destructive) { delete(hunt: hunt) }
                    } else {
                        Button("Delete", role: .destructive) { delete(hunt: nil) }
                    }
                }
            }
        }
        .keyboardDismissable()
        .themed()
        .navigationTitle(record.displayName)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { sharing = true } label: { Label("Share Card", systemImage: "square.and.arrow.up") }
            }
        }
        .sheet(isPresented: $sharing) { ShareCardView(record: record) }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func findHunt() -> Hunt? {
        guard let huntID = record.huntID else { return nil }
        return try? context.fetch(FetchDescriptor<Hunt>(predicate: #Predicate { $0.id == huntID })).first
    }

    private func delete(hunt: Hunt?) {
        Trash.delete([record as any PersistentModel] + (hunt.map { [$0] } ?? []), in: context)
        dismiss()
    }
}

/// Method choice for shinies added by hand; "None" only for chance finds.
struct MethodPicker: View {
    let game: Game
    @Binding var method: HuntMethod?
    /// Chance finds may have no method.
    var allowNone = true

    var body: some View {
        Picker("Method", selection: $method) {
            if allowNone { Text("None").tag(HuntMethod?.none) }
            ForEach(game.methods) { Text($0.name(in: game)).tag(HuntMethod?.some($0)) }
        }
    }
}

/// Hunt (counted, with a method) or Chance (found without hunting).
struct FoundByPicker: View {
    @Binding var chance: Bool

    var body: some View {
        Picker("Found By", selection: $chance) {
            Text("Hunt").tag(false)
            Text(CaughtRecord.chanceName).tag(true)
        }
        .pickerStyle(.segmented)
    }
}

/// Add a Pokémon caught outside the app's hunts.
struct AddPokemonView: View {
    var pokemonID: Int?
    var isShiny: Bool

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue

    @State private var selected: Int?
    @State private var shiny = true
    @State private var game: Game = .scarlet
    @State private var method: HuntMethod?
    @State private var chance = true
    @State private var encounters = 0
    @State private var date = Date()
    @State private var noDate = false
    @State private var huntSeconds: Double = 0
    @State private var noDuration = false
    @State private var isPhase = false
    @State private var shinyCharm = false
    @State private var evolvedTo: Int?
    @State private var currentlyIn: String?
    @State private var phaseOf: Int?
    @State private var needsEvolution = false
    @State private var nickname = ""
    @State private var notes = ""
    @State private var loaded = false
    @State private var profileID: UUID?
    @Query private var allProfiles: [GameProfile]
    @State private var ballID: String?
    @State private var genderRaw: String?

    private var changed: Bool {
        loaded && (selected != pokemonID || encounters > 0 || huntSeconds > 0 || !nickname.isEmpty || !notes.isEmpty
            || ballID != nil || genderRaw != nil || evolvedTo != nil || currentlyIn != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        PokemonPickerView(selection: $selected)
                    } label: {
                        if let id = selected {
                            HStack {
                                SpriteView(id: id, shiny: shiny).frame(width: 44, height: 44)
                                Text(Pokedex.shared.name(id))
                            }
                        } else {
                            Label("Choose Pokémon", systemImage: "magnifyingglass")
                        }
                    }
                    Toggle("Shiny", isOn: $shiny)
                }
                Section {
                    GamePicker(game: $game)
                    LocationPicker(raw: $currentlyIn)
                    ProfilePicker(game: game, profileID: $profileID)
                    if shiny {
                        FoundByPicker(chance: $chance)
                        MethodPicker(game: game, method: $method, allowNone: chance)
                        if !chance {
                            LabeledContent("Encounters") {
                                CountField(title: "Encounters", value: $encounters)
                                    .multilineTextAlignment(.trailing)
                            }
                            Toggle("No Duration", isOn: $noDuration)
                            if !noDuration {
                                DurationField(title: "Hunt Time", seconds: $huntSeconds)
                            }
                        }
                    }
                    Toggle("No Date", isOn: $noDate)
                    if !noDate {
                        DatePicker("Date", selection: $date, displayedComponents: .date)
                    }
                    if shiny {
                        Toggle("Phase", isOn: $isPhase)
                        if isPhase { PhaseOfPicker(pokemonID: $phaseOf) }
                    }
                    Toggle("Needs Evolution", isOn: $needsEvolution)
                    if let selected, case let evolutions = Pokedex.shared.evolutions(of: selected),
                       !evolutions.isEmpty {
                        OptionalPokemonPicker(title: "Evolved To", pokemonID: $evolvedTo, choices: evolutions)
                    }
                    if shiny && game.hasShinyCharm {
                        Toggle("Shiny Charm", isOn: $shinyCharm)
                    }
                }
                Section {
                    BallPicker(ballID: $ballID)
                    GenderPicker(pokemonID: selected, genderRaw: $genderRaw)
                }
                Section {
                    TextField("Nickname", text: $nickname)
                    TextField("Notes", text: $notes, axis: .vertical)
                }
            }
            .keyboardDismissable()
            .themed()
            .navigationTitle(shiny ? "Add Shiny" : "Add Pokémon")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(changed)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton(changed: changed) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(selected == nil)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                selected = pokemonID
                shiny = isShiny
                game = Game(rawValue: lastGameRaw) ?? .scarlet
            }
            .onChange(of: game) { _, g in
                if let m = method, !g.methods.contains(m) { method = chance ? nil : g.methods.first }
            }
            .onChange(of: chance) { _, c in if !c && method == nil { method = game.methods.first } }
            .onChange(of: selected) { _, id in
                if let e = evolvedTo, !Pokedex.shared.evolutions(of: id ?? 0).contains(where: { $0.id == e }) {
                    evolvedTo = nil
                }
            }
        }
    }

    private func save() {
        guard let selected else { return }
        lastGameRaw = game.rawValue
        // Chance finds have no encounter count or hunt time.
        let hunted = shiny && !chance
        let count = hunted ? encounters : 0
        let record = CaughtRecord(pokemonID: selected, isShiny: shiny, game: game,
                                  method: shiny ? method : nil,
                                  encounters: count, totalHuntEncounters: count,
                                  date: date, elapsedSeconds: hunted && !noDuration ? huntSeconds : 0,
                                  needsEvolution: needsEvolution,
                                  nickname: nickname.trimmingCharacters(in: .whitespaces),
                                  notes: notes.trimmingCharacters(in: .whitespacesAndNewlines))
        record.dateUnknown = noDate
        record.durationUnknown = hunted && noDuration
        record.foundByChance = shiny && chance
        record.isPhase = shiny && isPhase
        record.shinyCharm = shiny && shinyCharm && game.hasShinyCharm
        record.evolvedToPokemonID = evolvedTo
        record.currentlyInRaw = currentlyIn == game.rawValue ? nil : currentlyIn
        if shiny, let method {
            var settings = HuntSettings()
            settings.shinyCharm = record.shinyCharm
            record.oddsLabel = OddsCalculator.odds(game: game, method: method, settings: settings, chain: 0).label
        }
        record.phaseOfPokemonID = shiny && isPhase ? phaseOf : nil
        record.ballRaw = ballID
        record.genderRaw = genderRaw
        record.profileID = allProfiles.contains { $0.id == profileID && $0.game == game } ? profileID : nil
        context.insert(record)
        try? context.save()
        dismiss()
    }
}

/// Optional choice of the Pokémon a phase happened during.
struct PhaseOfPicker: View {
    @Binding var pokemonID: Int?

    var body: some View {
        OptionalPokemonPicker(title: "Phase Of", pokemonID: $pokemonID)
    }
}

/// Pick a Pokémon or leave it empty.
struct OptionalPokemonPicker: View {
    let title: String
    @Binding var pokemonID: Int?
    var choices: [PokemonEntry]? = nil

    var body: some View {
        NavigationLink {
            PokemonPickerView(selection: $pokemonID, choices: choices)
        } label: {
            LabeledContent(title) {
                Text(pokemonID.map { Pokedex.shared.name($0) } ?? "None")
            }
        }
        if pokemonID != nil {
            Button("Clear \(title)", role: .destructive) { pokemonID = nil }
        }
    }
}

/// Mass edit actions that change records (kept apart from the view so they can be tested).
enum MassEdit {
    /// Marks every selected Pokémon caught in `game`: adds a record for those without one and moves
    /// the ones already caught to `game` too, so the game you pick always applies to all of them.
    static func markCaught(_ pokemonIDs: Set<Int>, isShiny: Bool, game: Game,
                           existing: [CaughtRecord], in context: ModelContext) {
        let caughtIDs = Set(existing.map(\.currentPokemonID))
        for id in pokemonIDs.sorted() where !caughtIDs.contains(id) {
            let r = CaughtRecord(pokemonID: id, isShiny: isShiny, game: game, method: nil)
            r.foundByChance = isShiny
            context.insert(r)
        }
        existing.forEach { $0.game = game }
    }
}

/// Hours and minutes input.
/// A whole number that starts empty instead of with a 0 to type behind.
struct CountField: View {
    var title = "Encounters"
    @Binding var value: Int

    var body: some View {
        TextField(title, value: Self.optional($value), format: .number, prompt: Text("0"))
            .keyboardType(.numberPad)
    }

    static func optional(_ value: Binding<Int>) -> Binding<Int?> {
        Binding(get: { value.wrappedValue == 0 ? nil : value.wrappedValue }, set: { value.wrappedValue = $0 ?? 0 })
    }
}

struct DurationField: View {
    let title: String
    @Binding var seconds: Double

    var body: some View {
        let hours = Binding<Int>(get: { Int(seconds) / 3600 },
                                 set: { seconds = Double(max($0, 0) * 3600 + (Int(seconds) % 3600)) })
        let minutes = Binding<Int>(get: { (Int(seconds) % 3600) / 60 },
                                   set: { seconds = Double((Int(seconds) / 3600) * 3600 + min(max($0, 0), 59) * 60) })
        LabeledContent(title) {
            HStack(spacing: 4) {
                CountField(title: "Hours", value: hours)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                Text("h").foregroundStyle(.secondary)
                CountField(title: "Minutes", value: minutes)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 40)
                Text("min").foregroundStyle(.secondary)
            }
            .monospacedDigit()
        }
    }
}

/// Set one field on many Pokémon of the normal collection at once.
struct MassEditView: View {
    enum Field: String, CaseIterable, Identifiable {
        case caught = "Caught", game = "Game", currentlyIn = "Currently In",
             needsEvolution = "Needs Evolution", date = "Date", profile = "Profile",
             ball = "Ball", gender = "Gender", addTag = "Add Tag", removeTag = "Remove Tag"
        var id: String { rawValue }
    }

    let pokemonIDs: Set<Int>
    var isShiny = false
    /// Shiny and normal catches together (All).
    var both = false
    var onApply: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue

    @State private var field: Field = .caught
    @State private var caught = true
    @State private var game: Game = .scarlet
    @State private var needsEvolution = true
    @State private var date = Date()
    @State private var noDate = false
    @State private var loaded = false
    @State private var confirmingRemove = false
    @State private var location: String?
    @State private var profileID: UUID?
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @State private var ballID: String?
    @State private var genderRaw: String?
    @State private var tag = ""

    var body: some View {
        let selected = allRecords.filter { (both || $0.isShiny == isShiny) && pokemonIDs.contains($0.currentPokemonID) }
        let caughtIDs = Set(selected.map(\.currentPokemonID))
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Selected", value: "\(pokemonIDs.count)")
                    LabeledContent("Caught", value: "\(caughtIDs.count)")
                }
                Section {
                    Picker("Change", selection: $field) {
                        ForEach(Field.allCases) { Text($0.rawValue).tag($0) }
                    }
                    switch field {
                    case .caught:
                        Picker("Set To", selection: $caught) {
                            Text("Caught").tag(true)
                            Text("Not Caught").tag(false)
                        }
                        .pickerStyle(.segmented)
                        if caught { GamePicker(game: $game) }
                    case .game:
                        GamePicker(game: $game)
                    case .currentlyIn:
                        LocationPicker(raw: $location)
                    case .needsEvolution:
                        Toggle("Needs Evolution", isOn: $needsEvolution)
                    case .ball:
                        BallPicker(ballID: $ballID)
                    case .gender:
                        GenderPicker(pokemonID: nil, genderRaw: $genderRaw)
                    case .addTag, .removeTag:
                        let known = field == .addTag ? Tags.all(in: allRecords) : Tags.all(in: selected)
                        TextField("Tag", text: $tag)
                        if !known.isEmpty {
                            Picker("Existing", selection: $tag) {
                                if !known.contains(tag) { Text("Choose").tag(tag) }
                                ForEach(known, id: \.self) { Text($0).tag($0) }
                            }
                        }
                    case .profile:
                        Picker("Profile", selection: $profileID) {
                            Text("None").tag(UUID?.none)
                            ForEach(profiles) { Text("\($0.displayName) (\($0.game.name))").tag(Optional($0.id)) }
                        }
                        if let p = profiles.first(where: { $0.id == profileID }) {
                            LabeledContent { Text("\(selected.filter { $0.game == p.game }.count)") } label: { Text("From \(p.game.nameText)") }
                        }
                    case .date:
                        Toggle("No Date", isOn: $noDate)
                        if !noDate {
                            DatePicker("Date", selection: $date, displayedComponents: .date)
                        }
                    }
                }
            }
            .themed()
            .navigationTitle("Edit \(pokemonIDs.count) Pokémon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(TestLayout.done("Apply")) {
                        // Removing shinies deletes their records: confirm first.
                        if (isShiny || both) && field == .caught && !caught && !selected.isEmpty {
                            confirmingRemove = true
                        } else {
                            apply(selected: selected, caughtIDs: caughtIDs)
                        }
                    }
                }
            }
            .confirmationDialog(both ? "Delete \(selected.count) catches?" : "Delete \(selected.count) shiny records?", isPresented: $confirmingRemove,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) { apply(selected: selected, caughtIDs: caughtIDs) }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                game = Game(rawValue: lastGameRaw) ?? .scarlet
            }
        }
    }

    private func apply(selected: [CaughtRecord], caughtIDs: Set<Int>) {
        switch field {
        case .caught:
            if caught {
                MassEdit.markCaught(pokemonIDs, isShiny: isShiny, game: game, existing: selected, in: context)
                lastGameRaw = game.rawValue
            } else {
                Trash.delete(selected, in: context)
            }
        case .game:
            selected.forEach {
                if $0.game != game { $0.profileID = nil }
                $0.game = game
            }
        case .ball:
            selected.forEach { $0.ballRaw = ballID }
        case .addTag:
            selected.forEach { $0.tags = Tags.normalize($0.tags + [tag]) }
        case .removeTag:
            let gone = tag.trimmingCharacters(in: .whitespaces).lowercased()
            selected.forEach { r in r.tags = r.tags.filter { $0.lowercased() != gone } }
        case .gender:
            // Pokémon that can't have the chosen gender keep theirs.
            for r in selected {
                let options = Pokedex.shared.entry(r.pokemonID)?.genders ?? [.male, .female]
                if genderRaw == nil || options.contains(where: { $0.rawValue == genderRaw }) { r.genderRaw = genderRaw }
            }
        case .profile:
            // Only catches from the profile's game can join it.
            let p = profiles.first { $0.id == profileID }
            for r in selected where p == nil || r.game == p?.game { r.profileID = p?.id }
        case .currentlyIn:
            selected.forEach { $0.currentlyInRaw = location == $0.game.rawValue ? nil : location }
        case .needsEvolution:
            selected.forEach { $0.needsEvolution = needsEvolution }
        case .date:
            selected.forEach {
                $0.dateUnknown = noDate
                if !noDate { $0.date = date }
            }
        }
        try? context.save()
        dismiss()
        onApply()
    }
}

/// A row that opens the tag editor; shows the tags.
struct TagsLink: View {
    @Binding var tags: [String]

    var body: some View {
        NavigationLink {
            TagEditor(tags: $tags)
        } label: {
            LabeledContent("Tags", value: tags.isEmpty ? "None" : tags.joined(separator: ", "))
        }
    }
}

/// Pick from every tag in use, or add a new one.
struct TagEditor: View {
    @Binding var tags: [String]
    @Query private var allRecords: [CaughtRecord]
    @State private var newTag = ""

    var body: some View {
        let known = Tags.normalize(Tags.all(in: allRecords) + tags)
        let chosen = Set(tags.map { $0.lowercased() })
        List {
            Section {
                HStack {
                    TextField("New Tag", text: $newTag)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            if !known.isEmpty {
                Section {
                    ForEach(known, id: \.self) { tag in
                        Button {
                            if chosen.contains(tag.lowercased()) {
                                tags = tags.filter { $0.lowercased() != tag.lowercased() }
                            } else {
                                tags = Tags.normalize(tags + [tag])
                            }
                        } label: {
                            HStack {
                                Text(tag).foregroundStyle(.primary)
                                Spacer()
                                if chosen.contains(tag.lowercased()) {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }
            }
        }
        .themed()
        .navigationTitle("Tags")
        .keyboardDismissable()
    }

    private func add() {
        tags = Tags.normalize(tags + [newTag])
        newTag = ""
    }
}
