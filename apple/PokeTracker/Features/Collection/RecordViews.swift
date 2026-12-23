import SwiftData
import SwiftUI

/// Every catch of one Pokémon in the shiny or normal collection, or in both (`mode` nil).
struct PokemonRecordsView: View {
    let entry: PokemonEntry
    let mode: CollectionMode?

    var body: some View {
        PokemonPageView(entry: entry, startShiny: mode?.isShiny)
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
                if record.isWaitingToEvolve {
                    Badge(text: record.evolvesTo.map { "Evolves to \(Pokedex.shared.name($0))" } ?? "Needs Evolution", color: .orange)
                }
                if record.shinyCharm { Badge(text: "Charm", color: .yellow) }
                if let form = record.formName { Badge(text: form, color: .blue) }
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

    var body: some View {
        CatchPageView(record: record)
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
        .segmented()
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
                           existing: [CaughtRecord], slots: FormSlots = FormSlots(), in context: ModelContext) {
        let caughtIDs = Set(existing.map(slots.slot))
        for id in pokemonIDs.sorted() where !caughtIDs.contains(id) {
            let r = CaughtRecord(pokemonID: id, isShiny: isShiny, game: game, method: nil)
            r.take(slot: id)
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
    var slots = FormSlots()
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
        let selected = allRecords.filter { (both || $0.isShiny == isShiny) && pokemonIDs.contains(slots.slot(of: $0)) }
        let caughtIDs = Set(selected.map(slots.slot))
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
                        .segmented()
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
            .pageTitle("Edit \(pokemonIDs.count) Pokémon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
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
                MassEdit.markCaught(pokemonIDs, isShiny: isShiny, game: game, existing: selected, slots: slots, in: context)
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
            // Pokémon that can't evolve any further stay unmarked.
            for r in selected {
                r.needsEvolution = needsEvolution && Evolutions.shared.canEvolve(r.currentPokemonID, gender: r.gender)
                if !r.needsEvolution { r.evolutionTargetID = nil }
            }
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
        .pageTitle("Tags")
        .keyboardDismissable()
    }

    private func add() {
        tags = Tags.normalize(tags + [newTag])
        newTag = ""
    }
}
