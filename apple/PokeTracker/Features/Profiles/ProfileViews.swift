import SwiftData
import SwiftUI

/// The collection scope kept per device: "" = global, otherwise a profile's UUID.
enum CollectionScope {
    static let key = "collectionScope"
}

/// A game profile's regional Dex: owned, registered (in the Dex, not owned) and missing Pokémon.
struct ProfileDexView: View {
    let profile: GameProfile
    /// The collection's Shiny / Normal choice.
    let chosenMode: CollectionMode
    /// The path of the screen's navigation stack, to open Pokémon.
    @Binding var path: NavigationPath
    @AppStorage(TestLayout.key) private var testLayout = true

    @Environment(\.modelContext) private var context
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("profileMissingOnly") private var missingOnly = false
    @AppStorage(ProfileLayout.key) private var layoutRaw = ""
    @AppStorage("collectionLayout") private var collectionLayoutRaw = CollectionLayout.grid.rawValue
    @AppStorage("boxesCombined") private var boxesCombined = true
    @State private var search = ""
    @State private var picked: Int?
    @State private var fill = BoxFill()

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    var body: some View {
        let own = allRecords.filter { $0.profileID == profile.id }
        let records = only.map { mode in own.filter { $0.isShiny == mode.isShiny } } ?? own
        if let dex = profile.dex {
            let progress = ProfileProgress(dex: dex, records: own, manual: profile.registered, only: only)
            content(dex: dex, progress: progress, records: records)
        } else {
            ContentUnavailableView("No Regional Dex", systemImage: "book.closed",
                                   description: profile.game.nameText)
        }
    }

    /// All shows shiny and normal together, and Fill Boxes adds normal catches there.
    private var combined: Bool { boxesCombined }
    private var mode: CollectionMode { combined ? .normal : chosenMode }
    /// The one kind shown, nil for both.
    private var only: CollectionMode? { combined ? nil : chosenMode }

    private var layout: CollectionLayout { ProfileLayout.resolve(layoutRaw, collection: collectionLayoutRaw) }

    private func boxes(dex: RegionalDex, progress: ProfileProgress, bySpecies: [Int: [CaughtRecord]]) -> some View {
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        // Places that already have a catch of this kind (shiny or normal) can't be marked.
        let taken = Set(bySpecies.filter { $0.value.contains { $0.isShiny == mode.isShiny && $0.currentlyIn == nil } }.keys)
        let boxes = ProfileBox.boxes(dex).filter { !searching || $0.species.contains { visible($0, progress) } }
        return BoxStack(boxes: boxes.map {
            let count = $0.count(progress)
            return BoxInfo(number: $0.number, range: $0.range, have: count.have, total: count.total)
        }, shiny: mode.isShiny, fill: $fill,
           markable: { index in
               boxes[index].species.filter {
                   progress.state($0) != .owned && !progress.mythical.contains($0) && !profile.isOutside($0)
                       && visible($0, progress)
               }
           }) {
            BoxModePicker().disabled(fill.active)
            header(progress)
        } slots: { index in
            ForEach(boxes[index].species, id: \.self) { s in
                let state = progress.state(s)
                let marked = fill.active && !taken.contains(s) && fill.marked.contains(s)
                Button {
                    if !fill.active { open(s, dex) } else if !taken.contains(s) { fill.toggle(s) }
                } label: {
                    ProfileBoxSlot(species: s, pokemonID: dex.pokemonID(s), state: marked ? .owned : state,
                                   shiny: marked ? mode.isShiny
                                       // Only a shiny that is still in the save.
                                       : bySpecies[s]?.contains { $0.isShiny && $0.currentlyIn == nil } ?? false,
                                   mythical: progress.mythical.contains(s),
                                   outside: state == .missing && profile.isOutside(s), marked: marked,
                                   exclusiveTo: state == .missing
                                       ? Availability.shared.exclusiveTo(species: s, missingFrom: profile.game) : [])
                        .boxMark(marked)
                }
                .buttonStyle(.plain)
                .accessibilityValue(marked ? "marked" : "")
                .opacity(visible(s, progress) ? 1 : 0.2)
                .modifier(tile(s, dex, progress, bySpecies))
                .modifier(ProfileMenu(classic: !testLayout && !fill.active, quick: testLayout && !fill.active,
                                      pokemonID: dex.pokemonID(s), profile: profile, registered: mark(s, progress)) {
                    actions(species: s, progress: progress, records: bySpecies[s] ?? [])
                })
            }
        }
        .modifier(BoxFillControls(fill: $fill, isShiny: mode.isShiny, game: profile.game) { game, date in
            let ids = dex.species.filter { fill.marked.contains($0) && !taken.contains($0) }
                .map { dex.pokemonID($0) }
            BoxFill.add(ids, isShiny: mode.isShiny, game: game, date: date, profile: profile, existing: [], in: context)
        })
        .toolbar(fill.active ? .hidden : .automatic, for: .tabBar)
        .navigationBarBackButtonHidden(fill.active)
        .onChange(of: profile.id) { _, _ in fill = BoxFill() }
    }

    private func content(dex: RegionalDex, progress: ProfileProgress, records: [CaughtRecord]) -> some View {
        let bySpecies = Dictionary(grouping: records) { Pokedex.shared.entry($0.currentPokemonID)?.dex ?? 0 }
        return Group {
            if layout == .boxes {
                boxes(dex: dex, progress: progress, bySpecies: bySpecies)
            } else {
                grid(dex: dex, progress: progress, bySpecies: bySpecies)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Layout", selection: Binding(get: { layout.rawValue }, set: { layoutRaw = $0 })) {
                        ForEach(ProfileLayout.choices, id: \.self) {
                            Label($0.name, systemImage: $0.icon).tag($0.rawValue)
                        }
                    }
                } label: {
                    Label("View", systemImage: layout.icon)
                }
                .disabled(fill.active)
            }
        }
        .navigationDestination(for: MissingRoute.self) { MissingView(route: $0) }
        .navigationDestination(for: MissingPlaceRoute.self) { MissingPlaceView(route: $0) }
        .searchable(text: $search, prompt: "Name or number")
        .modifier(QuickActionHost())
    }

    /// Today's layout: the actions, from the tapped place.
    private func tile(_ s: Int, _ dex: RegionalDex, _ progress: ProfileProgress, _ bySpecies: [Int: [CaughtRecord]]) -> some ViewModifier {
        TileDialog(on: !testLayout, title: Pokedex.shared.name(dex.pokemonID(s)),
                   isPresented: Binding(get: { picked == s }, set: { if !$0 { picked = nil } })) {
            actions(species: s, progress: progress, records: bySpecies[s] ?? [])
        } message: {
            let games = Availability.shared.exclusiveTo(species: s, missingFrom: profile.game)
            if !games.isEmpty {
                Text("Not in \(profile.game.name). Available in \(ListFormatter.localizedString(byJoining: games.map(\.name))).")
            }
        }
    }

    private func grid(dex: RegionalDex, progress: ProfileProgress, bySpecies: [Int: [CaughtRecord]]) -> some View {
        var placed = Set<Int>()
        let shown = dex.sections.map { section in
            (section, section.species.filter { placed.insert($0).inserted }.filter { visible($0, progress) })
        }
        return ScrollView {
            BoxModePicker()
            header(progress)
            LazyVGrid(columns: columns, spacing: 8, pinnedViews: .sectionHeaders) {
                ForEach(shown, id: \.0.id) { section, species in
                    if !species.isEmpty {
                        Section {
                            ForEach(species, id: \.self) { s in
                                Button { open(s, dex) } label: {
                                    ProfileDexCell(species: s, pokemonID: dex.pokemonID(s), number: section.number(of: s),
                                                   state: progress.state(s),
                                                   shiny: bySpecies[s]?.contains { $0.isShiny && $0.currentlyIn == nil } ?? false,
                                                   mythical: progress.mythical.contains(s),
                                                   outside: progress.state(s) == .missing && profile.isOutside(s),
                                                   exclusiveTo: progress.state(s) == .missing
                                                       ? Availability.shared.exclusiveTo(species: s, missingFrom: profile.game) : [])
                                }
                                .buttonStyle(.plain)
                                .modifier(tile(s, dex, progress, bySpecies))
                                .quickMenu(testLayout, dex.pokemonID(s), profile: profile, registered: mark(s, progress))
                            }
                        } header: {
                            if dex.sections.count > 1 {
                                HStack {
                                    Text(section.name).font(.headline)
                                    Spacer()
                                    Text("\(section.species.filter { progress.state($0) != .missing }.count) / \(section.species.count)")
                                        .monospacedDigit().foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 6)
                                .background(.bar)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal)
        }
        .id("\(profile.id)\(profile.goal.raw)\(missingOnly)\(search)\(only?.rawValue ?? "")")
    }

    private func header(_ p: ProfileProgress) -> some View {
        VStack(spacing: 6) {
            (profile.name.isEmpty || profile.name == profile.game.name
                ? profile.game.nameText : Text("\(profile.name) · \(profile.game.nameText)"))
                .font(.headline)
            if profile.goal != .regional {
                Text(profile.goal.name(in: profile.game)).font(.subheadline.weight(.medium)).foregroundStyle(.tint)
            }
            Text("\(p.done) / \(p.total)")
                .font(.title2.monospacedDigit().weight(.bold))
            ProgressView(value: Double(p.done), total: Double(max(p.total, 1)))
                .tint(.green)
            HStack(spacing: 16) {
                Label("\(p.ownedCount) Owned", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Label("\(p.done - p.ownedCount) Registered", systemImage: "book.closed.fill")
                    .foregroundStyle(.blue)
            }
            .font(.subheadline.monospacedDigit())
            // Missing shinies are for hunts, not for this list.
            if only != .shiny && p.done < p.total {
                Button("What's Missing", systemImage: "map") {
                    path.append(MissingRoute(profileID: profile.id, normalOnly: only == .normal))
                }
                .buttonStyle(.bordered)
                .padding(.top, 4)
                .disabled(fill.active)
            }
        }
        .padding()
    }

    private func visible(_ species: Int, _ progress: ProfileProgress) -> Bool {
        if missingOnly && progress.state(species) != .missing { return false }
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        if let n = Int(q.trimmingCharacters(in: CharacterSet(charactersIn: "#"))) { return species == n }
        return Pokedex.shared.base(of: species)?.matches(q) ?? false
    }

    @ViewBuilder
    private func actions(species: Int, progress: ProfileProgress, records: [CaughtRecord]) -> some View {
        Button(mode.isShiny ? "Add Shiny" : "Add Catch") { add(species, shiny: mode.isShiny) }
        if combined { Button("Add Shiny") { add(species, shiny: true) } }
        if only == .shiny {
            // Registered marks don't show among the shinies.
        } else if profile.registered.contains(species) {
            Button("Unmark Registered") { setRegistered(species, false) }
        } else if progress.state(species) == .missing {
            Button("Mark as Registered") { setRegistered(species, true) }
        }
        if !records.isEmpty, let entry = Pokedex.shared.entry(records[0].currentPokemonID) {
            Button("Show Catches") { path.append(entry) }
        }
    }

    /// The page in the test layout, else the actions.
    private func open(_ species: Int, _ dex: RegionalDex) {
        if testLayout, let entry = Pokedex.shared.entry(dex.pokemonID(species)) {
            path.append(PokemonRoute(entry: entry, profileID: profile.id))
        } else {
            picked = species
        }
    }

    /// The state of the Registered mark; nil where it can't be set.
    private func mark(_ species: Int, _ progress: ProfileProgress) -> Bool? {
        if progress.state(species) == .owned || only == .shiny { return nil }
        if profile.registered.contains(species) { return true }
        return progress.state(species) == .missing ? false : nil
    }

    private func add(_ species: Int, shiny: Bool) {
        guard let dex = profile.dex else { return }
        let record = CaughtRecord(pokemonID: dex.pokemonID(species), isShiny: shiny, game: profile.game, method: nil)
        record.foundByChance = shiny
        record.profileID = profile.id
        context.insert(record)
        if profile.registered.contains(species) { profile.registered.removeAll { $0 == species } }
        try? context.save()
    }

    private func setRegistered(_ species: Int, _ on: Bool) {
        profile.setRegistered(species, on)
        try? context.save()
    }
}

private struct TileDialog<Actions: View, Message: View>: ViewModifier {
    let on: Bool
    let title: String
    @Binding var isPresented: Bool
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let message: () -> Message

    init(on: Bool, title: String, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> Actions,
         @ViewBuilder message: @escaping () -> Message) {
        self.on = on
        self.title = title
        _isPresented = isPresented
        self.actions = actions
        self.message = message
    }

    func body(content: Content) -> some View {
        if on {
            content.confirmationDialog(title, isPresented: $isPresented, titleVisibility: .visible, actions: actions, message: message)
        } else {
            content
        }
    }
}

struct ProfileDexCell: View {
    let species: Int
    let pokemonID: Int
    let number: Int
    let state: ProfileProgress.State
    let shiny: Bool
    var mythical = false
    /// The game doesn't have it at all.
    var outside = false
    /// Counterpart games that have this species when the profile's game can't get it.
    var exclusiveTo: [Game] = []

    var body: some View {
        VStack(spacing: 2) {
            SpriteView(id: pokemonID, shiny: shiny && state == .owned, dimmed: state == .missing)
                .frame(width: 64, height: 64)
                .overlay(alignment: .bottom) {
                    if state == .missing, let first = exclusiveTo.first {
                        Text(first.name + (exclusiveTo.count > 1 ? " +" : ""))
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(first.badgeColor))
                            .foregroundStyle(first.badgeTextColor)
                    }
                }
            Text(String(format: "%03d", number))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(state == .missing ? .secondary : .primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(background, in: RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .topTrailing) {
            if state == .registered {
                Image(systemName: "book.closed.fill").font(.caption).foregroundStyle(.blue).padding(5)
            } else if outside {
                Image(systemName: "nosign").font(.caption).foregroundStyle(.secondary).padding(5)
                    .accessibilityLabel("not in this game")
            } else if mythical {
                Image(systemName: "sparkle").font(.caption).foregroundStyle(.purple).padding(5)
            }
        }
    }

    private var background: AnyShapeStyle {
        switch state {
        case .owned: AnyShapeStyle((shiny ? Color.yellow : Color.green).opacity(0.18))
        case .registered: AnyShapeStyle(Color.blue.opacity(0.12))
        case .missing: AnyShapeStyle(.fill.quaternary)
        }
    }
}

/// Collection scope switcher: Global or one of the game profiles, plus New Profile.
struct ScopeMenu: View {
    @Binding var scopeRaw: String
    let profiles: [GameProfile]
    @Binding var creating: Bool

    var body: some View {
        Menu {
            Picker("Collection", selection: $scopeRaw) {
                Label("Global", systemImage: "globe").tag("")
                ForEach(profiles) { p in
                    Text(p.displayName).tag(p.id.uuidString)
                }
            }
            Button("New Profile", systemImage: "plus") { creating = true }
        } label: {
            Label("Profiles", systemImage: scopeRaw.isEmpty ? "gamecontroller" : "gamecontroller.fill")
        }
    }
}

/// Creates a game profile; then offers to bring in the global catches from that game.
struct NewProfileView: View {
    var onCreated: (GameProfile) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var game: Game = .scarlet
    @State private var name = ""
    @State private var loaded = false
    @State private var goal = DexGoal.regional
    @State private var created: GameProfile?

    var body: some View {
        let importable = allRecords.filter { $0.profileID == nil && $0.game == game }
        NavigationStack {
            Form {
                Picker(selection: $game) {
                    ForEach(RegionalDexes.shared.games) { Text($0.name).tag($0) }
                } label: {
                    Text("Game")
                } currentValueLabel: {
                    game.nameText
                }
                .tint(game.color)
                .id(game) // The closed picker keeps its first color otherwise.
                TextField(game.name, text: $name)
                GoalPicker(game: game, goal: $goal)
            }
            .onChange(of: game) { _, new in
                if !DexGoal.choices(for: new).contains(goal) { goal = .regional }
            }
            .themed()
            .navigationTitle("New Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(TestLayout.done("Create")) {
                        let p = GameProfile(game: game, name: name.trimmingCharacters(in: .whitespaces))
                        p.goal = goal
                        context.insert(p)
                        try? context.save()
                        if importable.isEmpty { finish(p) } else { created = p }
                    }
                }
            }
            .alert("Add your \(importable.count) catches from \(game.name) to this profile?",
                   isPresented: Binding(get: { created != nil }, set: { if !$0 { created = nil } }),
                   presenting: created) { p in
                Button("Add") {
                    importable.forEach { $0.profileID = p.id }
                    try? context.save()
                    finish(p)
                }
                Button("Not Now", role: .cancel) { finish(p) }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                let last = Game(rawValue: lastGameRaw) ?? .scarlet
                game = RegionalDexes.shared.dex(for: last) != nil ? last : .scarlet
            }
        }
    }

    private func finish(_ p: GameProfile) {
        onCreated(p)
        dismiss()
    }
}

/// A box place's long-press menu: the quick one of the test layout, or today's.
private struct ProfileMenu<Actions: View>: ViewModifier {
    let classic: Bool
    let quick: Bool
    let pokemonID: Int
    let profile: GameProfile
    let registered: Bool?
    @ViewBuilder let actions: () -> Actions

    func body(content: Content) -> some View {
        if quick {
            content.quickMenu(true, pokemonID, profile: profile, registered: registered)
        } else {
            content.contextMenu { if classic { actions() } }
        }
    }
}

/// What the save file counts towards, with how many Pokémon that is.
struct GoalPicker: View {
    let game: Game
    @Binding var goal: DexGoal

    var body: some View {
        let choices = DexGoal.choices(for: game)
        if choices.count > 1 {
            Picker("Goal", selection: $goal) {
                ForEach(choices, id: \.self) { g in
                    Text("\(g.name(in: game)) (\(Format.number(DexGoals.shared.dex(for: game, goal: g)?.species.count ?? 0)))").tag(g)
                }
            }
        }
    }
}

/// A profile's name and Dex, and Delete at the bottom.
struct ProfileEditView: View {
    let profile: GameProfile
    let onDelete: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var goal: DexGoal
    @State private var confirming = false

    init(profile: GameProfile, onDelete: @escaping () -> Void) {
        self.profile = profile
        self.onDelete = onDelete
        _name = State(initialValue: profile.name)
        _goal = State(initialValue: profile.goal)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Game") { profile.game.nameText }
                    TextField(profile.game.name, text: $name)
                    GoalPicker(game: profile.game, goal: $goal)
                }
                Section {
                    Button("Delete", role: .destructive) { confirming = true }
                        .confirmationDialog("Delete \(profile.displayName)? Its Pokémon stay in your collection.",
                                            isPresented: $confirming, titleVisibility: .visible) {
                            Button("Delete", role: .destructive) {
                                dismiss()
                                onDelete()
                                ProfileActions.delete(profile, in: context)
                            }
                        }
                }
            }
            .keyboardDismissable()
            .themed()
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        profile.name = name.trimmingCharacters(in: .whitespaces)
                        profile.goal = goal
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
    }
}

enum ProfileActions {
    /// Deletes a profile; its catches stay in the collection without the link.
    @MainActor static func delete(_ profile: GameProfile, in context: ModelContext) {
        let id = profile.id
        let records = (try? context.fetch(FetchDescriptor<CaughtRecord>(predicate: #Predicate { $0.profileID == id }))) ?? []
        let hunts = (try? context.fetch(FetchDescriptor<Hunt>(predicate: #Predicate { $0.profileID == id }))) ?? []
        let kept = Trash.keep(profile, in: context, linkedIDs: records.map(\.id) + hunts.map(\.id))
        records.forEach { $0.profileID = nil }
        hunts.forEach { $0.profileID = nil }
        context.delete(profile)
        try? context.save()
        TrashUndo.shared.offer(kept.map { [$0] } ?? [])
    }
}

/// Picks a profile of the given game, or none. Used for catches and hunts.
struct ProfilePicker: View {
    let game: Game
    @Binding var profileID: UUID?
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]

    var body: some View {
        let choices = profiles.filter { $0.game == game }
        if !choices.isEmpty || profileID != nil {
            Picker("Profile", selection: $profileID) {
                Text("None").tag(UUID?.none)
                ForEach(choices) { Text($0.displayName).tag(Optional($0.id)) }
            }
            // Colored while the save file is just called like its game, as in `nameText`.
            .tint(choices.first { $0.id == profileID && $0.displayName == $0.game.name }?.game.color)
            .id(profileID)
        }
    }
}
