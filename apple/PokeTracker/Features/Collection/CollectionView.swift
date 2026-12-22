import SwiftData
import SwiftUI

enum CollectionMode: String, CaseIterable, Identifiable {
    case shiny, normal
    var id: String { rawValue }
    var name: String { self == .shiny ? "Shiny" : "Normal" }
    var isShiny: Bool { self == .shiny }
}

enum CollectionLayout: String, CaseIterable {
    case grid, list, boxes

    var name: String {
        switch self {
        case .grid: "Grid"
        case .list: "List"
        case .boxes: "Boxes"
        }
    }
    var icon: String {
        switch self {
        case .grid: "square.grid.3x3"
        case .list: "list.bullet"
        case .boxes: "archivebox"
        }
    }
}

/// Which kind the add form starts with; the sheet gets it with its item, never an earlier value.
struct AddKind: Identifiable {
    let shiny: Bool
    var pokemonID: Int?
    let id = UUID()
}

/// The dex: every Pokémon, caught ones in colour.
struct CollectionView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CaughtRecord.date, order: .reverse) private var allRecords: [CaughtRecord]
    @AppStorage("collectionMode") private var modeRaw = CollectionMode.shiny.rawValue
    @AppStorage("collectionLayout") private var layoutRaw = CollectionLayout.grid.rawValue
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue

    @AppStorage(FilterStore.key(.shiny)) private var shinyFilterRaw = ""
    @AppStorage(FilterStore.key(.normal)) private var normalFilterRaw = ""
    @State private var showingFilter = false
    @State private var search = ""
    @State private var selection = Set<Int>()
    @State private var editMode: EditMode = .inactive
    @State private var showingMassEdit = false
    @State private var path = NavigationPath()
    @AppStorage(CollectionScope.key) private var scopeRaw = ""
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @State private var creatingProfile = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmingDelete = false
    @AppStorage("profileMissingOnly") private var missingOnly = false
    @AppStorage("boxesByGeneration") private var boxesByGeneration = false
    @AppStorage("boxesFormsApart") private var boxesFormsApart = false
    @State private var fill = BoxFill()
    /// Boxes show shiny and normal catches together, like the Dex in the games.
    @AppStorage("boxesCombined") private var boxesCombined = true
    @State private var adding: AddKind?
    @State private var editingProfile = false
    @AppStorage(TestLayout.key) private var testLayout = false

    /// The chosen game profile, or nil for the global collection.
    private var profile: GameProfile? { profiles.first { $0.id.uuidString == scopeRaw } }

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    private var combined: Bool { boxesCombined && (layout == .boxes || testLayout) && profile == nil }
    /// Together, the boxes use the normal collection's filter, and filling adds normal catches.
    private var mode: CollectionMode { combined ? .normal : CollectionMode(rawValue: modeRaw) ?? .shiny }
    private var layout: CollectionLayout { CollectionLayout(rawValue: layoutRaw) ?? .grid }

    /// The current collection's filter, kept per collection.
    private var filter: Binding<CollectionFilter> {
        Binding(
            get: {
                FilterStore.decode(mode.isShiny ? shinyFilterRaw : normalFilterRaw, as: CollectionFilter.self)
                    ?? CollectionFilter()
            },
            set: {
                let raw = $0.isEmpty ? "" : FilterStore.encode($0)
                if mode.isShiny { shinyFilterRaw = raw } else { normalFilterRaw = raw }
            })
    }

    var body: some View {
        let records = combined ? allRecords : allRecords.filter { $0.isShiny == mode.isShiny }
        let byPokemon = Dictionary(grouping: records, by: \.currentPokemonID)
        let entries = filter.wrappedValue.entries(Pokedex.shared.search(search), byPokemon: byPokemon)
        NavigationStack(path: $path) {
            if let profile {
                profileScreen(profile)
            } else {
                globalScreen(entries: entries, byPokemon: byPokemon)
            }
        }
        .onChange(of: scopeRaw) { _, _ in
            path = NavigationPath()
            fill = BoxFill()
        }
    }

    private func profileScreen(_ profile: GameProfile) -> some View {
        ProfileDexView(profile: profile, chosenMode: CollectionMode(rawValue: modeRaw) ?? .shiny, path: $path)
            .themed()
            .navigationTitle(profile.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
            .navigationDestination(for: PokemonEntry.self) { PokemonRecordsView(entry: $0, mode: nil) }
            .navigationDestination(for: PokemonRoute.self) { PokemonPageView(entry: $0.entry, profileID: $0.profileID) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ScopeMenu(scopeRaw: $scopeRaw, profiles: profiles, creating: $creatingProfile)
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Toggle("Missing Only", systemImage: "circle.dashed", isOn: $missingOnly)
                        if testLayout {
                            Button("Edit Profile", systemImage: "slider.horizontal.3") { editingProfile = true }
                        } else {
                        if profile.game.hasNewOnlyDex {
                            NewOnlyToggle(game: profile.game, isOn: Binding(get: { profile.newOnly }, set: {
                                profile.newOnly = $0
                                try? context.save()
                            }))
                        }
                        Button("Rename", systemImage: "pencil") {
                            newName = profile.name
                            renaming = true
                        }
                        Button("Delete Profile", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                        }
                    } label: {
                        Label("Profile", systemImage: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $creatingProfile) { NewProfileView { scopeRaw = $0.id.uuidString } }
            .sheet(isPresented: $editingProfile) {
                ProfileEditView(profile: profile) { scopeRaw = "" }
            }
            .alert("Rename Profile", isPresented: $renaming) {
                TextField(profile.game.name, text: $newName)
                Button("Save") {
                    profile.name = newName.trimmingCharacters(in: .whitespaces)
                    try? context.save()
                }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Delete \(profile.displayName)? Its Pokémon stay in your collection.",
                                isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete Profile", role: .destructive) {
                    scopeRaw = ""
                    ProfileActions.delete(profile, in: context)
                }
            }
    }

    private var modePicker: some View {
        Picker("Collection", selection: $modeRaw) {
            ForEach(CollectionMode.allCases) { Text($0.name).tag($0.rawValue) }
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    private func globalScreen(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]]) -> some View {
            Group {
                switch layout {
                case .list: listView(entries: entries, byPokemon: byPokemon)
                case .grid: gridView(entries: entries, byPokemon: byPokemon)
                case .boxes: boxesView(entries: entries, byPokemon: byPokemon)
                }
            }
            .themed()
            .navigationTitle("Collection")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: PokemonEntry.self) { PokemonRecordsView(entry: $0, mode: combined ? nil : mode) }
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
            .searchable(text: $search, prompt: "Name or number")
            .toolbar { toolbar }
            .toolbar(editMode.isEditing || fill.active ? .hidden : .visible, for: .tabBar)
            .environment(\.editMode, $editMode)
            .modifier(QuickActionHost())
            .sheet(item: $adding) {
                if testLayout { CatchFormView(request: CatchRequest(pokemonID: $0.pokemonID, shiny: $0.shiny)) } else { AddPokemonView(isShiny: $0.shiny) }
            }
            .sheet(isPresented: $showingFilter) { FilterSheet(filter: filter, mode: mode) }
            .sheet(isPresented: $showingMassEdit) {
                MassEditView(pokemonIDs: selection, isShiny: mode.isShiny, both: combined) {
                    selection = []
                    editMode = .inactive
                }
            }
            .onChange(of: modeRaw) { _, _ in
                selection = []
                editMode = .inactive
            }
            .sheet(isPresented: $creatingProfile) { NewProfileView { scopeRaw = $0.id.uuidString } }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            if layout == .boxes || testLayout { Text("Collection").font(.headline) } else { modePicker }
        }
        ToolbarItem(placement: .topBarLeading) {
            ScopeMenu(scopeRaw: $scopeRaw, profiles: profiles, creating: $creatingProfile)
        }
        ToolbarItem(placement: .topBarLeading) { filterMenu }
        if editMode.isEditing {
            ToolbarItem(placement: .primaryAction) {
                Button("Done") {
                    editMode = .inactive
                    selection = []
                }
            }
            ToolbarItem(placement: .bottomBar) {
                Button("Edit \(selection.count) Pokémon") { showingMassEdit = true }
                    .disabled(selection.isEmpty)
            }
        } else {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Layout", selection: $layoutRaw) {
                        ForEach(CollectionLayout.allCases, id: \.self) {
                            Label($0.name, systemImage: $0.icon).tag($0.rawValue)
                        }
                    }
                    if layout == .list {
                        Button("Select", systemImage: "checkmark.circle") {
                            // Opening a Pokémon leaves it selected; start with none.
                            selection = []
                            editMode = .active
                        }
                    }
                    if layout == .boxes {
                        Section("Boxes") {
                            Toggle("New Box per Generation", systemImage: "square.split.1x2", isOn: $boxesByGeneration)
                            Toggle("Forms in Own Boxes", systemImage: "square.on.square", isOn: $boxesFormsApart)
                        }
                    }
                } label: {
                    Label("View", systemImage: layout.icon)
                }
                .disabled(fill.active)
            }
            ToolbarItem(placement: .primaryAction) {
                if combined {
                    Menu {
                        Button(testLayout ? "Add Catch" : "Add Pokémon", systemImage: "plus") { add(shiny: false) }
                        Button("Add Shiny", systemImage: "sparkles") { add(shiny: true) }
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                } else {
                    Button { add(shiny: mode.isShiny) } label: { Label("Add", systemImage: "plus") }
                }
            }
        }
    }

    // MARK: Grid

    private func gridView(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]]) -> some View {
        ScrollView {
            if testLayout { BoxModePicker() }
            progress(byPokemon: byPokemon)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(entries) { entry in
                    let recs = byPokemon[entry.id] ?? []
                    NavigationLink(value: entry) {
                        DexCell(entry: entry, shiny: mode.isShiny || recs.contains(where: \.isShiny), isCaught: !recs.isEmpty,
                                needsEvolution: recs.contains(where: \.needsEvolution))
                    }
                    .buttonStyle(.plain)
                    .quickMenu(testLayout, entry.id)
                }
            }
            .padding(.horizontal)
        }
        // Back to the top when the list changes: scrolled past a shorter list, the grid stayed blank.
        .id([combined ? "all" : mode.rawValue, search, shinyFilterRaw, normalFilterRaw])
    }

    // MARK: Boxes

    private func boxesView(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]]) -> some View {
        let f = filter.wrappedValue
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        let shown = Set(entries.map(\.id))
        let boxes = DexBox.boxes(f.pool, byGeneration: boxesByGeneration, formsApart: boxesFormsApart) {
            f.isFilled($0, byPokemon: byPokemon)
        }
        return BoxesView(
            boxes: searching ? boxes.filter { $0.entries.contains { shown.contains($0.id) } } : boxes,
            mode: mode, combined: combined, byPokemon: byPokemon,
            highlighted: searching || f.status != .all || f.hasRecordFilters ? shown : nil,
            isFilled: { f.isFilled($0, byPokemon: byPokemon) },
            onQuickAdd: { quickAdd($0, shiny: $1) }, fill: $fill) {
                BoxModePicker().disabled(fill.active)
                progress(byPokemon: byPokemon)
            }
            .modifier(BoxFillControls(fill: $fill, isShiny: mode.isShiny) { game, date in
                // Dex order, so the newest-first lists stay readable.
                let ids = Pokedex.shared.entries.map(\.id).filter(fill.marked.contains)
                BoxFill.add(ids, isShiny: mode.isShiny, game: game, date: date,
                            existing: Set(byPokemon.keys), in: context)
            })
    }

    // MARK: List

    private func listView(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]]) -> some View {
        List(selection: $selection) {
            Section {
                VStack(spacing: 0) {
                    if testLayout { BoxModePicker().disabled(editMode.isEditing) }
                    progress(byPokemon: byPokemon)
                }
                    .listRowBackground(Color.clear)
                    .selectionDisabled()
            }
            ForEach(entries) { entry in
                let recs = byPokemon[entry.id] ?? []
                NavigationLink(value: entry) {
                    DexListRow(entry: entry, shiny: mode.isShiny || recs.contains(where: \.isShiny), records: recs) {
                        if testLayout {
                            adding = AddKind(shiny: mode.isShiny, pokemonID: entry.id)
                        } else {
                            quickAdd(entry, shiny: mode.isShiny)
                        }
                    }
                }
                .quickMenu(testLayout && !editMode.isEditing, entry.id)
                .tag(entry.id)
                .themedPlainRow()
            }
        }
        .listStyle(.plain)
    }

    /// Normal: caught in the last game. Shiny: found by chance in the last game.
    private func quickAdd(_ entry: PokemonEntry, shiny: Bool) {
        let record = CaughtRecord(pokemonID: entry.id, isShiny: shiny,
                                  game: Game(rawValue: lastGameRaw) ?? .scarlet, method: nil)
        record.foundByChance = shiny
        context.insert(record)
        try? context.save()
    }

    private func add(shiny: Bool) {
        adding = AddKind(shiny: shiny)
    }

    // MARK: Shared

    private func progress(byPokemon: [Int: [CaughtRecord]]) -> some View {
        let (have, total) = filter.wrappedValue.progress(byPokemon: byPokemon)
        return VStack(spacing: 6) {
            Text("\(have) / \(total)")
                .font(.title2.monospacedDigit().weight(.bold))
            ProgressView(value: Double(have), total: Double(max(total, 1)))
                .tint(mode == .shiny ? .yellow : .green)
            if combined {
                let pool = Set(filter.wrappedValue.pool.map(\.id))
                let shinies = byPokemon.filter { pool.contains($0.key) && $0.value.contains(where: \.isShiny) }.count
                Label("\(shinies) Shiny", systemImage: "sparkles")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.yellow)
            }
        }
        .padding()
    }

    private var filterMenu: some View {
        let active = filter.wrappedValue.activeCount
        return Button { showingFilter = true } label: {
            Label(active > 0 ? "Filter (\(active))" : "Filter",
                  systemImage: active > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }
}

struct DexCell: View {
    let entry: PokemonEntry
    let shiny: Bool
    let isCaught: Bool
    var needsEvolution = false

    var body: some View {
        VStack(spacing: 2) {
            SpriteView(id: entry.id, shiny: shiny && isCaught, dimmed: !isCaught)
                .frame(width: 64, height: 64)
            Text(entry.dexLabel)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(isCaught ? .primary : .secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(isCaught ? AnyShapeStyle((shiny ? Color.yellow : Color.green).opacity(0.15)) : AnyShapeStyle(.fill.quaternary),
                    in: RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .topTrailing) {
            if needsEvolution {
                Image(systemName: "arrow.up.circle.fill")
                    .foregroundStyle(.orange)
                    .padding(4)
            }
        }
    }
}

struct DexListRow: View {
    let entry: PokemonEntry
    var shiny = false
    let records: [CaughtRecord]
    let onQuickAdd: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            SpriteView(id: entry.id, shiny: shiny && !records.isEmpty, dimmed: records.isEmpty)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName)
                HStack(spacing: 6) {
                    Text(entry.dexLabel).monospacedDigit()
                    if let first = records.first {
                        first.gameText
                    }
                    if shiny && records.count > 1 {
                        Text("×\(records.count)")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if records.contains(where: \.needsEvolution) {
                Image(systemName: "arrow.up.circle.fill").foregroundStyle(.orange)
            }
            if records.isEmpty {
                Button(action: onQuickAdd) {
                    Image(systemName: "plus.circle").font(.title2)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Add \(entry.displayName)")
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(shiny ? .yellow : .green)
            }
        }
    }
}
