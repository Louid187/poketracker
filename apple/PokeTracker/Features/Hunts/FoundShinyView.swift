import SwiftData
import SwiftUI

/// Records a shiny found during a hunt: the target (ends the hunt) or a phase (another shiny; the hunt goes on).
struct FoundShinyView: View {
    let hunt: Hunt
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var isTarget = true
    @State private var phasePokemonID: Int?
    @State private var nickname = ""
    @State private var notes = ""
    @State private var ballID: String?
    @State private var genderRaw: String?
    @State private var form: String?
    @State private var spots: SpindaSpots?
    @State private var details = CatchDetails()
    @State private var collector = CollectorDetails()
    @Query private var wishes: [Wish]
    @Query private var records: [CaughtRecord]
    /// The ball of a wish, filled in until another one is chosen.
    @State private var wished: String?

    private var changed: Bool {
        !nickname.isEmpty || !notes.isEmpty || ballID != wished || genderRaw != nil || form != nil || spots != nil || !details.isEmpty || !collector.isEmpty || phasePokemonID != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Shiny", selection: $isTarget) {
                        Text(hunt.pokemonName).tag(true)
                        Text("Phase").tag(false)
                    }
                    .segmented()
                    if !isTarget {
                        NavigationLink {
                            PokemonPickerView(selection: $phasePokemonID)
                        } label: {
                            if let id = phasePokemonID {
                                HStack {
                                    SpriteView(id: id).frame(width: 44, height: 44)
                                    Text(Pokedex.shared.name(id))
                                }
                            } else {
                                Label("Choose Pokémon", systemImage: "magnifyingglass")
                            }
                        }
                    }
                }
                Section {
                    HStack {
                        Spacer()
                        SpriteView(id: FormList.shared.slot(shownID, form: form, gender: genderRaw.flatMap(Gender.init(rawValue:))), spots: spots).frame(width: 140, height: 140)
                        Spacer()
                    }
                    LabeledContent("Encounters", value: Format.number(hunt.phaseEncounters))
                    LabeledContent("Odds", value: hunt.odds.label)
                }
                Section {
                    BallPicker(ballID: $ballID)
                    FormPicker(pokemonID: shownID, form: $form)
                    SpotsPicker(pokemonID: shownID, spots: $spots, game: hunt.game)
                    GenderPicker(pokemonID: shownID, genderRaw: $genderRaw)
                    CatchDetailsLink(details: $details, pokemonID: shownID, game: hunt.game)
                    CollectorLink(details: $collector, scope: CollectorScope(game: hunt.game, location: .game(hunt.game)), profileID: hunt.profileID)
                    TextField("Nickname", text: $nickname)
                    TextField("Notes", text: $notes, axis: .vertical)
                }
            }
            .keyboardDismissable()
            .themed()
            .pageTitle("Found a Shiny!")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(changed)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton(changed: changed) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { save() }.disabled(!isTarget && phasePokemonID == nil)
                }
            }
            .sensoryFeedback(.success, trigger: isTarget)
            .onChange(of: shownID, initial: true) { old, id in
                fillBall(id)
                if old != id { form = nil; spots = nil }
            }
        }
    }

    private var shownID: Int { isTarget ? hunt.pokemonID : (phasePokemonID ?? hunt.pokemonID) }

    private func fillBall(_ id: Int) {
        guard ballID == wished else { return }
        wished = Wish.ball(for: id, in: hunt.game, wishes: wishes, records: records)
        ballID = wished
    }

    private func save() {
        let undo = hunt.shinyUndo(for: shownID)
        let record = hunt.recordShiny(pokemonID: shownID, isTarget: isTarget,
                                      nickname: nickname.trimmingCharacters(in: .whitespaces),
                                      notes: notes.trimmingCharacters(in: .whitespacesAndNewlines))
        record.ballRaw = ballID
        record.genderRaw = genderRaw
        record.form = form
        record.spots = spots
        record.details = details
        record.collector = collector
        context.insert(record)
        try? context.save()
        CatchActions.offerUndo([record], in: context, also: undo)
        dismiss()
    }
}

/// Area Hunt: pick which Pokémon is shiny, then keep hunting (phase) or complete the hunt.
struct AreaFoundShinyView: View {
    let hunt: Hunt
    /// Chosen when the form opens: the Pokémon counted last.
    var preselected: Int?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var pokemonID: Int?
    @State private var complete = false
    @State private var nickname = ""
    @State private var notes = ""
    @State private var ballID: String?
    @State private var genderRaw: String?
    @State private var form: String?
    @State private var spots: SpindaSpots?
    @State private var details = CatchDetails()
    @State private var collector = CollectorDetails()
    @Query private var wishes: [Wish]
    @Query private var records: [CaughtRecord]
    /// The ball of a wish, filled in until another one is chosen.
    @State private var wished: String?
    @State private var picking: Int?

    private var changed: Bool {
        !nickname.isEmpty || !notes.isEmpty || ballID != wished || genderRaw != nil || form != nil || spots != nil || !details.isEmpty || !collector.isEmpty
    }

    var body: some View {
        let slots = hunt.slots
        let ordered = slots.filter(\.isTarget) + slots.filter { !$0.isTarget }
        NavigationStack {
            Form {
                Section("Which one is shiny?") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                        ForEach(ordered) { slot in
                            Button { select(slot.pokemonID) } label: {
                                SpriteView(id: slot.pokemonID, shiny: true)
                                    .frame(width: 60, height: 60)
                                    .frame(maxWidth: .infinity)
                                    .padding(4)
                                    .background(pokemonID == slot.pokemonID ? Color.yellow.opacity(0.3) : .clear,
                                                in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Pokedex.shared.name(slot.pokemonID))
                        }
                    }
                    NavigationLink {
                        PokemonPickerView(selection: $picking)
                    } label: {
                        Label("Another Pokémon", systemImage: "magnifyingglass")
                    }
                }
                if let pokemonID {
                    Section {
                        LabeledContent("Pokémon", value: Pokedex.shared.name(pokemonID))
                        LabeledContent("Encounters", value: Format.number(hunt.phaseEncounters))
                        LabeledContent("Odds", value: hunt.odds.label)
                        Picker("Then", selection: $complete) {
                            Text(isTarget(pokemonID) || !hunt.hasTargets ? "Keep Hunting" : "Phase").tag(false)
                            Text("Complete Hunt").tag(true)
                        }
                        .segmented()
                    }
                    Section {
                        BallPicker(ballID: $ballID)
                        FormPicker(pokemonID: pokemonID, form: $form)
                        SpotsPicker(pokemonID: pokemonID, spots: $spots, game: hunt.game)
                        GenderPicker(pokemonID: pokemonID, genderRaw: $genderRaw)
                        CatchDetailsLink(details: $details, pokemonID: pokemonID, game: hunt.game)
                        CollectorLink(details: $collector, scope: CollectorScope(game: hunt.game, location: .game(hunt.game)), profileID: hunt.profileID)
                        TextField("Nickname", text: $nickname)
                        TextField("Notes", text: $notes, axis: .vertical)
                    }
                }
            }
            .keyboardDismissable()
            .themed()
            .pageTitle("Found a Shiny!")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(changed)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton(changed: changed) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { save() }.disabled(pokemonID == nil)
                }
            }
            .onAppear { if pokemonID == nil, let preselected { select(preselected) } }
            .onChange(of: picking) { _, id in if let id { select(id) } }
            .onChange(of: pokemonID, initial: true) { old, id in
                if let id { fillBall(id) }
                if old != id { form = nil; spots = nil }
            }
        }
    }

    private func isTarget(_ id: Int) -> Bool {
        hunt.slots.first(where: { $0.pokemonID == id })?.isTarget ?? false
    }

    /// The last open target suggests completing; anything else suggests keeping on.
    private func select(_ id: Int) {
        pokemonID = id
        let open = hunt.slots.filter { $0.isTarget && !$0.found }
        complete = isTarget(id) && open.count <= 1 && open.contains(where: { $0.pokemonID == id })
    }

    private func fillBall(_ id: Int) {
        guard ballID == wished else { return }
        wished = Wish.ball(for: id, in: hunt.game, wishes: wishes, records: records)
        ballID = wished
    }

    private func save() {
        guard let pokemonID else { return }
        let undo = hunt.shinyUndo(for: pokemonID)
        if !hunt.slots.contains(where: { $0.pokemonID == pokemonID }) { hunt.addSlot(pokemonID) }
        let record = hunt.recordShiny(pokemonID: pokemonID, isTarget: isTarget(pokemonID), complete: complete,
                                      nickname: nickname.trimmingCharacters(in: .whitespaces),
                                      notes: notes.trimmingCharacters(in: .whitespacesAndNewlines))
        record.ballRaw = ballID
        record.genderRaw = genderRaw
        record.form = form
        record.spots = spots
        record.details = details
        record.collector = collector
        context.insert(record)
        try? context.save()
        CatchActions.offerUndo([record], in: context, also: undo)
        dismiss()
    }
}
