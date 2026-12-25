import SwiftData
import SwiftUI

/// Add Catch, Add Shiny and Edit Catch: the usual fields on one page, the others as buttons under Add More (user, 2026-12-24: idea 6).
struct CatchFormView: View {
    private let request: CatchRequest
    /// The catch being edited; nil when adding.
    private let record: CaughtRecord?
    /// Its hunt's method, which can't be changed. Kept, since the catch may be deleted while the form closes.
    private let linked: Bool
    private let linkedMethod: String?
    private let onDelete: ([any PersistentModel]) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CatchDraft
    @State private var initial: CatchDraft
    /// Fields under Add More that are in sight. Filled ones and those asked for, so a field never vanishes while typing.
    @State private var kept: Set<CatchDraft.Field>
    @State private var loaded = false
    @State private var gameWarning: String?
    @State private var balls: [Ball] = []
    @State private var confirmingDelete = false
    @State private var linkedHunt: Hunt?
    @FocusState private var typing: CatchDraft.Field?
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @Query private var records: [CaughtRecord]

    init(request: CatchRequest) {
        let last = AppData.defaults.string(forKey: "lastGame").flatMap(Game.init(rawValue:)) ?? .scarlet
        var draft = CatchDraft(pokemonID: request.pokemonID, shiny: request.shiny,
                               game: request.profile?.game ?? request.game ?? last, profileID: request.profile?.id)
        if let event = request.event { draft.change(event: event) }
        if let ball = request.ball { draft.ball = ball }
        self.init(request: request, record: nil, draft: draft, onDelete: { _ in })
    }

    init(record: CaughtRecord, onDelete: @escaping ([any PersistentModel]) -> Void) {
        self.init(request: CatchRequest(pokemonID: record.pokemonID, shiny: record.isShiny), record: record, draft: CatchDraft(record), onDelete: onDelete)
    }

    private init(request: CatchRequest, record: CaughtRecord?, draft: CatchDraft, onDelete: @escaping ([any PersistentModel]) -> Void) {
        self.request = request
        self.record = record
        self.onDelete = onDelete
        linked = record?.huntID != nil
        linkedMethod = record?.methodName
        _draft = State(initialValue: draft)
        _initial = State(initialValue: draft)
        _kept = State(initialValue: draft.filled)
    }

    /// Something was entered beyond the game and save file.
    private var changed: Bool {
        guard record == nil else { return draft != initial }
        var other = draft
        other.game = initial.game
        other.profileID = initial.profileID
        return other != initial
    }

    private var title: String { record != nil ? "Edit Catch" : draft.shiny ? "Add Shiny" : "Add Catch" }

    var body: some View {
        NavigationStack {
            OpenPage(title: title, types: Pokedex.shared.entry(draft.current)?.types ?? ["normal"]) {
                top
            } content: {
                Color.clear.frame(height: 10)
                MascotGameTiles(game: Binding(get: { draft.game }, set: { change(game: $0) }), all: Game.byGeneration.flatMap(\.games))
                    .padding(.bottom, 8)
                OpenProfile(game: draft.game, profileID: $draft.profileID)
                look
                found
                ballRow.padding(.vertical, 8)
                gender
                let shown = CatchDraft.Field.more.filter { draft.applies($0) && (kept.contains($0) || draft.isFilled($0)) }
                ForEach(shown, id: \.self) { row($0) }
                let rest = CatchDraft.Field.more.filter { draft.applies($0) && !shown.contains($0) }
                if !rest.isEmpty {
                    DexHeading(title: Text("Add More"))
                    WrapLayout(spacing: 8) { ForEach(rest, id: \.self) { add($0) } }
                }
                if record != nil { delete }
            } actions: {
                if record != nil { Button("Done") { save() } }
            }
            .modifier(AddButton(shown: record == nil, enabled: draft.pokemonID != nil) { check() })
            .keyboardDismissable()
            .sheetButton { CancelButton(changed: changed, isSymbol: true) { dismiss() } }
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
                fillBalls()
            }
            .onChange(of: draft.pokemonID) { suggestGame() }
            .onChange(of: draft.game) { fillBalls() }
        }
        .interactiveDismissDisabled(changed)
    }

    // MARK: Top

    private var top: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.headline).opacity(0.75)
                    if draft.pokemonID != nil { OpenTitle(Pokedex.shared.name(draft.current)) }
                    NavigationLink {
                        PokemonPickerView(selection: Binding(get: { draft.pokemonID }, set: { draft.change(pokemonID: $0) }))
                    } label: {
                        OpenChip { Label(draft.pokemonID == nil ? "Choose Pokémon" : "Change", systemImage: "magnifyingglass") }
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 8)
                if let id = draft.look { SpriteView(id: id, shiny: draft.shiny, spots: draft.spots).frame(width: 136, height: 118) }
            }
            .frame(minHeight: 118)
            FillSegments(options: [(false, "Normal"), (true, "Shiny")], shown: $draft.shiny)
        }
        .padding(.bottom, 34)
    }

    // MARK: Always there

    @ViewBuilder private var look: some View {
        if !FormList.shared.forms(of: draft.current).isEmpty {
            NavigationLink { FormGrid(pokemonID: draft.current, form: $draft.form, shiny: draft.shiny) } label: {
                link("Form", FormList.shared.form(draft.form, of: draft.current)?.name)
            }
            .buttonStyle(OpenRowStyle())
        }
        if draft.pokemonID == SpindaSpots.pokemonID {
            NavigationLink { SpotsEditor(spots: $draft.spots, shiny: draft.shiny, game: draft.game) } label: { link("Spots", draft.spots == nil ? nil : "Entered") }
                .buttonStyle(OpenRowStyle())
        }
    }

    @ViewBuilder private var found: some View {
        if draft.shiny {
            if linked {
                if let linkedMethod { OpenFact("Method", linkedMethod) }
            } else {
                OpenSegments(options: [(false, "Hunt"), (true, CaughtRecord.chanceName)],
                             shown: Binding(get: { draft.chance }, set: { new in withAnimation(.snappy) { draft.change(chance: new) } }))
                    .padding(.bottom, 4)
                OpenFact(title: "Method") { MethodPicker(game: draft.game, method: $draft.method, allowNone: draft.chance).labelsHidden().fixedSize() }
            }
            if !draft.chance { OpenCount("Encounters", value: $draft.encounters) }
        }
        if !draft.noDate {
            // Not an OpenFact: a date picker has no baseline to line up with.
            HStack {
                Text("Date").font(.headline)
                Spacer(minLength: 0)
                DatePicker("Date", selection: $draft.date, displayedComponents: .date).labelsHidden()
            }
            .openRow()
        }
    }

    private var ballRow: some View {
        // One chosen from the whole list takes the last place.
        let chosen = Ball.named(draft.ball)
        let row = chosen.map { c in balls.contains(c) ? balls : balls.dropLast() + [c] } ?? balls
        return HStack(spacing: 7) {
            ForEach(row) { b in
                let on = draft.ball == b.id
                Button { withAnimation(.snappy) { draft.ball = on ? nil : b.id } } label: { tile(on: on) { BallImage(ball: b).frame(width: 34, height: 34) } }
                    .accessibilityLabel(b.name)
                    .accessibilityAddTraits(on ? .isSelected : [])
            }
            NavigationLink { BallGrid(ballID: $draft.ball, game: draft.game, types: Pokedex.shared.entry(draft.current)?.types ?? ["normal"]) } label: { tile(on: false) { Image(systemName: "ellipsis").font(.headline) } }
                .accessibilityLabel("All Balls")
        }
        .buttonStyle(OpenRowStyle())
    }

    private func tile(on: Bool, @ViewBuilder _ content: () -> some View) -> some View {
        content().frame(maxWidth: .infinity).frame(height: 48)
            .background(on ? Color.box(0.3) : .box(0.1), in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.mark, lineWidth: on ? 2 : 0) }
            .contentShape(.rect)
    }

    @ViewBuilder private var gender: some View {
        let options = draft.pokemonID.flatMap { Pokedex.shared.entry($0)?.genders } ?? [.male, .female]
        if options.count > 1 {
            OpenSegments(options: options.map { (Optional($0.rawValue), "\($0.symbol) \($0.name)") } + [(nil, "None")], shown: $draft.gender)
                .padding(.bottom, 6)
        }
    }

    // MARK: Add More

    @ViewBuilder private func add(_ field: CatchDraft.Field) -> some View {
        if field.opensPage {
            NavigationLink { page(field) } label: { chip(field) }.buttonStyle(OpenRowStyle())
        } else {
            Button {
                withAnimation(.snappy) {
                    kept.insert(field)
                    switch field {
                    case .event: draft.change(event: EventList.other)
                    case .noDate: draft.noDate = true
                    case .phase: draft.isPhase = true
                    case .needsEvolution: draft.change(needsEvolution: true)
                    case .charm: draft.charm = true
                    default: break
                    }
                }
                if field == .nickname || field == .notes { typing = field }
            } label: { chip(field) }
            .buttonStyle(OpenRowStyle())
        }
    }

    private func chip(_ field: CatchDraft.Field) -> some View {
        Label(field.name, systemImage: "plus").font(.subheadline.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 12).frame(minHeight: 38).background(Color.box(0.12), in: .capsule).contentShape(.capsule)
    }

    @ViewBuilder private func page(_ field: CatchDraft.Field) -> some View {
        switch field {
        case .details: CatchDetailsView(details: $draft.details, pokemonID: draft.evolvedTo ?? draft.pokemonID, game: draft.game, shiny: draft.shiny)
        case .collector: CollectorView(details: $draft.collector, scope: CollectorScope(game: draft.game, location: draft.location), profileID: draft.profileID,
                                          pokemonID: draft.evolvedTo ?? draft.pokemonID, shiny: draft.shiny)
        case .evolvedTo:
            PokemonPickerView(selection: Binding(get: { draft.evolvedTo }, set: { draft.change(evolvedTo: $0) }),
                              choices: Pokedex.shared.evolutions(of: draft.pokemonID ?? 0))
        case .tags: TagEditor(types: Pokedex.shared.entry(draft.current)?.types ?? ["normal"], tags: $draft.tags)
        default: EmptyView()
        }
    }

    @ViewBuilder private func row(_ field: CatchDraft.Field) -> some View {
        switch field {
        case .details: open(field, draft.details.isEmpty ? nil : draft.details.summary)
        case .collector: open(field, draft.collector.isEmpty ? nil : draft.collector.summary)
        case .tags: open(field, draft.tags.isEmpty ? nil : draft.tags.joined(separator: ", "))
        case .evolvedTo:
            HStack(spacing: 8) {
                open(field, draft.evolvedTo.map { Pokedex.shared.name($0) })
                if draft.evolvedTo != nil { remove(field) { draft.change(evolvedTo: nil) } }
            }
        case .currentlyIn: OpenFact(title: field.name) { LocationPicker(raw: $draft.currentlyIn).labelsHidden() }
        case .time:
            if linked {
                if draft.seconds > 0 && !draft.noDuration { OpenFact("Time", Format.duration(draft.seconds)) }
            } else if !draft.noDuration {
                OpenDuration(title: "Time", seconds: $draft.seconds)
            }
            OpenToggle("No Duration", isOn: $draft.noDuration).padding(.vertical, 4)
        case .event:
            HStack(spacing: 8) {
                NavigationLink {
                    EventPicker(pokemonID: draft.pokemonID, game: draft.game, shiny: draft.shiny,
                                selection: Binding(get: { draft.event }, set: { draft.change(event: $0) }))
                } label: { link(field.name, draft.event.map(EventList.shared.title)) }
                .buttonStyle(OpenRowStyle())
                remove(field) { draft.change(event: nil) }
            }
        case .nickname:
            OpenFact(title: field.name) { TextField(field.name, text: $draft.nickname, prompt: Text("–")).focused($typing, equals: field).openField(width: 190) }
        case .notes:
            VStack(alignment: .leading, spacing: 6) {
                Text(field.name).font(.headline)
                TextField(field.name, text: $draft.notes, prompt: Text("–"), axis: .vertical).textFieldStyle(.plain).labelsHidden().lineLimit(2...)
                    .focused($typing, equals: field)
                    .padding(12).background(Color.box(0.13), in: .rect(cornerRadius: 10))
            }
            .openRow()
        case .noDate: flag(field) { draft.noDate = false }
        case .charm: flag(field) { draft.charm = false }
        case .phase:
            flag(field) { draft.isPhase = false; draft.phaseOf = nil }
            if draft.isPhase {
                HStack(spacing: 8) {
                    NavigationLink { PokemonPickerView(selection: $draft.phaseOf) } label: { link("Phase Of", draft.phaseOf.map { Pokedex.shared.name($0) }) }
                        .buttonStyle(OpenRowStyle())
                    if draft.phaseOf != nil { cross("Clear Phase Of") { draft.phaseOf = nil } }
                }
            }
        case .needsEvolution:
            flag(field) { draft.change(needsEvolution: false) }
            if draft.needsEvolution { target }
        case .profile, .ball, .gender: EmptyView()
        }
    }

    /// Only when there is something to choose.
    @ViewBuilder private var target: some View {
        let (here, elsewhere) = draft.targetChoices
        if here.count + elsewhere.count > 1 {
            OpenFact(title: "Evolves To") {
                Picker("Evolves To", selection: Binding(get: { draft.target }, set: { draft.evolvesTo = $0 })) {
                    if draft.target == nil { Text("Choose").tag(Int?.none) }
                    ForEach(here) { Text($0.displayName).tag(Optional($0.id)) }
                    if !elsewhere.isEmpty {
                        Section("Other Games") { ForEach(elsewhere) { Text($0.displayName).tag(Optional($0.id)) } }
                    }
                }
                .labelsHidden()
            }
        }
    }

    private func link(_ title: String, _ value: String?) -> some View {
        OpenFact(title: title) { HStack(spacing: 8) { Text(value ?? "None").lineLimit(1); OpenArrow() } }
    }

    private func open(_ field: CatchDraft.Field, _ value: String?) -> some View {
        NavigationLink { page(field) } label: { link(field.name, value) }.buttonStyle(OpenRowStyle())
    }

    /// Something that is only on or off: there while it is on.
    private func flag(_ field: CatchDraft.Field, off: @escaping () -> Void) -> some View {
        OpenFact(title: field.name) { remove(field, off: off) }
    }

    private func remove(_ field: CatchDraft.Field, off: @escaping () -> Void) -> some View {
        cross("Remove \(field.name)") { off(); kept.remove(field) }
    }

    private func cross(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Image(systemName: "xmark").font(.footnote.bold()).foregroundStyle(.secondary).frame(width: 34, height: 34).background(Color.box(0.12), in: .circle)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel(label)
    }

    // MARK: Delete

    private var delete: some View {
        Button {
            linkedHunt = findHunt()
            confirmingDelete = true
        } label: {
            OpenFact(title: "Delete") { Image(systemName: "trash") }.foregroundStyle(.red)
        }
        .buttonStyle(OpenRowStyle())
        .padding(.top, 14)
        .confirmationDialog(linkedHunt == nil ? "Delete this Pokémon from your collection?" : "This shiny came from a hunt. Delete the hunt too?",
                            isPresented: $confirmingDelete, titleVisibility: .visible) {
            if let record {
                if let hunt = linkedHunt {
                    Button("Delete Pokémon Only", role: .destructive) { finish(deleting: [record]) }
                    Button("Delete Pokémon and Hunt", role: .destructive) { finish(deleting: [record, hunt]) }
                } else {
                    Button("Delete", role: .destructive) { finish(deleting: [record]) }
                }
            }
        }
    }

    private func findHunt() -> Hunt? {
        guard let id = record?.huntID else { return nil }
        return try? context.fetch(FetchDescriptor<Hunt>(predicate: #Predicate { $0.id == id })).first
    }

    private func finish(deleting models: [any PersistentModel]) {
        dismiss()
        onDelete(models)
    }

    // MARK: Changes and saving

    private func change(game: Game) {
        draft.change(game: game, linked: linked)
        if record == nil { draft.profileID = GameProfile.only(for: game, in: profiles) }
    }

    private func fillBalls() { balls = FoundShinyView.quickBalls(draft.game, wished: nil, records: records) }

    /// Outside a save file: a game that has the Pokémon, with its save file. Leaves a game chosen by hand alone.
    private func suggestGame() {
        guard record == nil, request.profile == nil, draft.game == initial.game else { return }
        guard request.event == nil && request.game == nil else {
            if draft.profileID == nil { draft.profileID = GameProfile.only(for: draft.game, in: profiles) }
            return
        }
        let game = Availability.shared.catchGame(for: draft.pokemonID, last: initial.game, saveFiles: profiles.map(\.game))
        draft.change(game: game, linked: false)
        draft.profileID = GameProfile.only(for: game, in: profiles)
        initial.game = game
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
        if let record {
            draft.apply(to: record, since: initial)
            try? context.save()
        } else {
            guard let new = draft.record() else { return }
            AppData.defaults.set(draft.game.rawValue, forKey: "lastGame")
            CatchActions.add([new], in: context)
        }
        dismiss()
    }
}

private struct AddButton: ViewModifier {
    let shown: Bool
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if shown {
            content.bottomButton { Button(action: action) { ShinyButton("Done", systemImage: "checkmark") }.disabled(!enabled).opacity(enabled ? 1 : 0.5) }
        } else {
            content
        }
    }
}

extension CatchDraft.Field {
    /// What the form doesn't always show, in order.
    static let more: [Self] = [.nickname, .details, .collector, .time, .evolvedTo, .needsEvolution, .currentlyIn, .event, .phase, .charm, .tags, .noDate, .notes]

    var name: String {
        switch self {
        case .profile: "Save File"
        case .currentlyIn: "Currently In"
        case .time: "Time"
        case .ball: "Ball"
        case .gender: "Gender"
        case .event: "Event"
        case .details: "Battle Details"
        case .collector: "Collector Details"
        case .evolvedTo: "Evolved To"
        case .tags: "Tags"
        case .nickname: "Nickname"
        case .notes: "Notes"
        case .noDate: "No Date"
        case .phase: "Phase"
        case .needsEvolution: "Needs Evolution"
        case .charm: "Shiny Charm"
        }
    }

    var opensPage: Bool { [.details, .collector, .evolvedTo, .tags].contains(self) }
}
