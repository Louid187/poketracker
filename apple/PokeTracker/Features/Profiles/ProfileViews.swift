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
    /// Shows the boxes at this species' place, without filters.
    var target: Int?

    @Environment(\.modelContext) private var context
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("profileMissingOnly") private var missingOnly = false
    @AppStorage(ProfileLayout.key) private var layoutRaw = ""
    @AppStorage("collectionLayout") private var collectionLayoutRaw = CollectionLayout.grid.rawValue
    @AppStorage("boxesCombined") private var boxesCombined = true
    @AppStorage("filter.profile") private var filterRaw = ""
    @State private var showingFilter = false
    @State private var search = ""
    @State private var fill = BoxFill()
    @Environment(\.paneOpener) private var opener
    private let slotSettings = FormSlotSettings()
    private var slots: FormSlots { slotSettings.value }

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    var body: some View {
        let own = allRecords.filter { $0.profileID == profile.id }
        let records = only.map { mode in own.filter { $0.isShiny == mode.isShiny } } ?? own
        if let full = profile.dex {
            // Never-shiny Pokémon aren't missing shinies.
            let dex = only == .shiny ? full.shinyOnly(keeping: Set(records.compactMap { Pokedex.shared.entry($0.currentPokemonID)?.dex })) : full
            let progress = ProfileProgress(dex: dex, records: own, manual: profile.registered, only: only)
            let places = dex.adding(slots, generation: profile.game.generation)
            let shown = slots.on ? ProfileProgress(progress, dex: places, slots: slots, records: records) : progress
            content(dex: places, progress: shown, total: progress, records: records)
        } else {
            ContentUnavailableView("No Regional Dex", systemImage: "book.closed",
                                   description: profile.game.nameText)
        }
    }

    /// All shows shiny and normal together, and Fill Boxes adds normal catches there.
    private var combined: Bool { boxesCombined || target != nil }
    private var mode: CollectionMode { combined ? .normal : chosenMode }
    /// The one kind shown, nil for both.
    private var only: CollectionMode? { combined ? nil : chosenMode }

    private var layout: CollectionLayout { target != nil ? .boxes : ProfileLayout.resolve(layoutRaw, collection: collectionLayoutRaw) }

    private func boxes(dex: RegionalDex, progress: ProfileProgress, total: ProfileProgress, bySpecies: [Int: [CaughtRecord]]) -> some View {
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        // Places that already have a catch of this kind (shiny or normal) can't be marked.
        let taken = Set(bySpecies.filter { $0.value.contains { $0.isShiny == mode.isShiny && $0.currentlyIn == nil } }.keys)
        let boxes = ProfileBox.boxes(dex).filter { !searching || $0.species.contains { visible($0, progress, bySpecies, dex) } }
        let to = waiting(bySpecies)
        return BoxStack(boxes: boxes.map {
            let count = $0.count(progress)
            return BoxInfo(number: $0.number, range: $0.range, have: count.have, total: count.total)
        }, shiny: mode.isShiny, fill: $fill,
           markable: { index in
               boxes[index].species.filter {
                   progress.state($0) != .owned && !progress.mythical.contains($0) && !profile.isOutside($0)
                       && visible($0, progress, bySpecies, dex)
               }
           }, target: target.flatMap { t in boxes.first { $0.species.contains(t) }?.number }) {
            if target == nil {
                BoxModePicker().disabled(fill.active)
                header(total, to, forms: progress)
            }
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
                                   waiting: marked ? [] : to[s] ?? [],
                                   exclusiveTo: state == .missing
                                       ? Availability.shared.exclusiveTo(species: Pokedex.shared.species(of: s), missingFrom: profile.game) : [])
                        .boxMark(marked)
                }
                .buttonStyle(.plain)
                .accessibilityValue(marked ? "marked" : "")
                .opacity(visible(s, progress, bySpecies, dex) ? 1 : 0.2)
                .quickMenu(dex.pokemonID(s), on: !fill.active, profile: profile, registered: mark(s, progress))
                .targetBorder(s == target)
                .paneSelected(route(s, dex))
            }
        }
        .modifier(BoxFillControls(fill: $fill, isShiny: mode.isShiny, game: profile.game) { game, date in
            let ids = dex.species.filter { fill.marked.contains($0) && !taken.contains($0) }
                .map { dex.pokemonID($0) }
            BoxFill.add(ids, isShiny: mode.isShiny, game: game, date: date, profile: profile, existing: [], in: context)
        })
        .tabBarHidden(fill.active)
        .navigationBarBackButtonHidden(fill.active)
        .onChange(of: profile.id) { _, _ in fill = BoxFill() }
    }

    private func content(dex: RegionalDex, progress: ProfileProgress, total: ProfileProgress, records: [CaughtRecord]) -> some View {
        let places = Set(dex.species)
        let bySpecies = Dictionary(grouping: records) { r in
            let slot = slots.slot(of: r)
            return places.contains(slot) && FormList.isExtra(slot) ? slot : Pokedex.shared.entry(r.currentPokemonID)?.dex ?? 0
        }
        return Group {
            if layout == .boxes {
                boxes(dex: dex, progress: progress, total: total, bySpecies: bySpecies)
            } else {
                grid(dex: dex, progress: progress, total: total, bySpecies: bySpecies)
            }
        }
        .toolbar {
            if target == nil {
            ToolbarItem(placement: .topBarLeading) {
                FilterButton(active: filter.wrappedValue.activeCount) { showingFilter = true }
                    .disabled(fill.active)
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Layout", selection: Binding(get: { layout.rawValue }, set: { layoutRaw = $0 })) {
                        ForEach(ProfileLayout.choices, id: \.self) {
                            Label($0.name, systemImage: $0.icon).tag($0.rawValue)
                        }
                    }
                    FormSlotMenu()
                } label: {
                    Label("View", systemImage: layout.icon)
                }
                .disabled(fill.active)
            }
            }
        }
        .appSheet(isPresented: $showingFilter) { FilterSheet(filter: filter, mode: mode, inSaveFile: true) }
        .searchable(text: $search, prompt: "Name or number")
        .modifier(QuickActionHost())
    }

    private func grid(dex: RegionalDex, progress: ProfileProgress, total: ProfileProgress, bySpecies: [Int: [CaughtRecord]]) -> some View {
        var placed = Set<Int>()
        let shown = dex.sections.map { section in
            (section, section.species.filter { placed.insert($0).inserted }.filter { visible($0, progress, bySpecies, dex) })
        }
        let to = waiting(bySpecies)
        return ScrollView {
            BoxModePicker()
            header(total, to, forms: progress)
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
                                                       ? Availability.shared.exclusiveTo(species: Pokedex.shared.species(of: s), missingFrom: profile.game) : [],
                                                   waiting: to[s] ?? [])
                                }
                                .buttonStyle(.plain)
                                .quickMenu(dex.pokemonID(s), profile: profile, registered: mark(s, progress))
                                .paneSelected(route(s, dex))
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
        .id("\(profile.id)\(profile.goal.raw)\(missingOnly)\(search)\(slots)\(filterRaw)\(only?.rawValue ?? "")")
    }

    private func header(_ p: ProfileProgress, _ to: [Int: [CaughtRecord]], forms: ProfileProgress) -> some View {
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
            if slots.on {
                let extras = forms.dex.species.filter(FormList.isExtra)
                if !extras.isEmpty {
                    Label("\(extras.filter(forms.owned.contains).count) / \(extras.count) Forms", systemImage: "square.on.square")
                        .font(.subheadline.monospacedDigit())
                }
            }
            ToEvolveLabel(count: p.dex.species.filter { p.state($0) != .owned && to[$0] != nil }.count)
            HStack {
                if p.done < p.total {
                    Button("What's Missing", systemImage: "map") {
                        show(MissingRoute(profileID: profile.id, only: only))
                    }
                }
                if profile.game != .legendsArceus {
                    Button("TMs", systemImage: "opticaldisc") { show(FactRoute.machines(profile.id)) }
                }
            }
            .buttonStyle(.bordered)
            .padding(.top, 4)
            .disabled(fill.active)
        }
        .padding()
    }

    /// What is still in the save and waiting to evolve, by the species it will be.
    private func waiting(_ bySpecies: [Int: [CaughtRecord]]) -> [Int: [CaughtRecord]] {
        let here = bySpecies.values.flatMap { $0 }.filter { $0.currentlyIn == nil }
        let species = WaitingToEvolve(here).bySpecies
        return slots.on ? species.merging(slots.waiting(here).filter { FormList.isExtra($0.key) }) { a, _ in a } : species
    }

    private var filter: Binding<CollectionFilter> {
        Binding(get: { FilterStore.decode(filterRaw, as: CollectionFilter.self) ?? CollectionFilter() },
                set: { filterRaw = $0.isEmpty ? "" : FilterStore.encode($0) })
    }

    private func visible(_ species: Int, _ progress: ProfileProgress, _ bySpecies: [Int: [CaughtRecord]], _ dex: RegionalDex) -> Bool {
        if target == nil && missingOnly && progress.state(species) != .missing { return false }
        if target == nil && !filterRaw.isEmpty && !filter.wrappedValue.matches(species: dex.pokemonID(species), state: progress.state(species),
                                                              records: bySpecies[species] ?? []) { return false }
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        if let n = Int(q.trimmingCharacters(in: CharacterSet(charactersIn: "#"))) { return Pokedex.shared.species(of: species) == n }
        return (FormList.isExtra(species) ? Pokedex.shared.entry(species) : Pokedex.shared.base(of: species))?.matches(q) ?? false
    }

    private func open(_ species: Int, _ dex: RegionalDex) {
        guard let entry = Pokedex.shared.entry(dex.pokemonID(species)) else { return }
        show(PokemonRoute(entry: entry, profileID: profile.id))
    }

    private func show<V: Hashable>(_ value: V) {
        if let opener { opener(value) } else { path.append(value) }
    }

    private func route(_ species: Int, _ dex: RegionalDex) -> PokemonRoute? {
        Pokedex.shared.entry(dex.pokemonID(species)).map { PokemonRoute(entry: $0, profileID: profile.id) }
    }

    /// The state of the Registered mark; nil where it can't be set.
    private func mark(_ species: Int, _ progress: ProfileProgress) -> Bool? {
        if FormList.isExtra(species) || progress.state(species) == .owned || only == .shiny { return nil }
        if profile.registered.contains(species) { return true }
        return progress.state(species) == .missing ? false : nil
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
    /// Catches waiting to become it.
    var waiting: [CaughtRecord] = []
    private var coming: Bool { state != .owned && !waiting.isEmpty }

    var body: some View {
        VStack(spacing: 2) {
            SpriteView(id: pokemonID, shiny: state == .owned ? shiny : waiting.contains(where: \.isShiny), dimmed: state == .missing && !coming)
                .frame(width: 64, height: 64)
                .overlay(alignment: .bottom) {
                    if state == .missing, !coming, let first = exclusiveTo.first {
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
                .foregroundStyle(state == .missing && !coming ? .secondary : .primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(background, in: RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .topTrailing) {
            if coming {
            } else if state == .registered {
                Image(systemName: "book.closed.fill").font(.caption).foregroundStyle(.blue).padding(5)
            } else if outside {
                Image(systemName: "nosign").font(.caption).foregroundStyle(.secondary).padding(5)
                    .accessibilityLabel("not in this game")
            } else if mythical {
                Image(systemName: "sparkle").font(.caption).foregroundStyle(.purple).padding(5)
            }
        }
        .waitingBorder(coming, radius: 12)
        .accessibilityValue(coming ? "waiting to evolve" : "")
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
    @State private var trainer = TrainerInfo()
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
                TrainerSection(trainer: $trainer)
            }
            .keyboardDismissable()
            .onChange(of: game) { _, new in
                if !DexGoal.choices(for: new).contains(goal) { goal = .regional }
            }
            .themed()
            .pageTitle("New Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        let p = GameProfile(game: game, name: name.trimmingCharacters(in: .whitespaces))
                        p.goal = goal
                        p.trainer = trainer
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
    @State private var trainer: TrainerInfo
    @State private var confirming = false

    init(profile: GameProfile, onDelete: @escaping () -> Void) {
        self.profile = profile
        self.onDelete = onDelete
        _name = State(initialValue: profile.name)
        _goal = State(initialValue: profile.goal)
        _trainer = State(initialValue: profile.trainer)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Game") { profile.game.nameText }
                    TextField(profile.game.name, text: $name)
                    GoalPicker(game: profile.game, goal: $goal)
                }
                TrainerSection(trainer: $trainer)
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
            .pageTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        profile.name = name.trimmingCharacters(in: .whitespaces)
                        profile.goal = goal
                        profile.trainer = trainer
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
    var title = Text("Profile")
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]

    var body: some View {
        let choices = profiles.filter { $0.game == game }
        if !choices.isEmpty || profileID != nil {
            Picker(selection: $profileID) {
                Text("None").tag(UUID?.none)
                ForEach(choices) { Text($0.displayName).tag(Optional($0.id)) }
            } label: {
                title
            }
            // Colored while the save file is just called like its game, as in `nameText`.
            .tint(choices.first { $0.id == profileID && $0.displayName == $0.game.name }?.game.color)
            .id(profileID)
        }
    }
}
