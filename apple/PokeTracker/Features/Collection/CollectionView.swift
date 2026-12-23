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
    @AppStorage("profileMissingOnly") private var missingOnly = false
    @AppStorage("boxesByGeneration") private var boxesByGeneration = false
    @AppStorage("boxesFormsApart") private var boxesFormsApart = false
    private let slotSettings = FormSlotSettings()
    private var slots: FormSlots { slotSettings.value }
    @State private var fill = BoxFill()
    /// Boxes show shiny and normal catches together, like the Dex in the games.
    @AppStorage("boxesCombined") private var boxesCombined = true
    @State private var adding: AddKind?
    @State private var editingProfile = false
    #if os(macOS)
    @Query(sort: \RoutePlan.importedAt, order: .reverse) private var plans: [RoutePlan]
    @AppStorage(CurrentPlan.key) private var chosenPlan = ""
    #endif

    /// The chosen game profile, or nil for the global collection.
    private var profile: GameProfile? { visit == nil ? profiles.first { $0.id.uuidString == scopeRaw } : nil }
    private var visit: AppRouter.Visit? { AppRouter.shared.visit }
    /// Choosing a save file or the collection leaves the visit.
    private var scope: Binding<String> {
        Binding(get: { visit == nil ? scopeRaw : "" }, set: {
            AppRouter.shared.visit = nil
            scopeRaw = $0
        })
    }

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    private var combined: Bool { boxesCombined && profile == nil && visit == nil }
    /// Together, the boxes use the normal collection's filter, and filling adds normal catches.
    private var mode: CollectionMode { visit != nil ? .shiny : combined ? .normal : CollectionMode(rawValue: modeRaw) ?? .shiny }
    private var layout: CollectionLayout { CollectionLayout(rawValue: layoutRaw) ?? .grid }

    /// The current collection's filter, kept per collection.
    private var filter: Binding<CollectionFilter> {
        Binding(
            get: {
                visit?.filter ?? FilterStore.decode(mode.isShiny ? shinyFilterRaw : normalFilterRaw, as: CollectionFilter.self)
                    ?? CollectionFilter()
            },
            set: {
                if visit != nil {
                    AppRouter.shared.visit?.filter = $0
                    return
                }
                let raw = $0.isEmpty ? "" : FilterStore.encode($0)
                if mode.isShiny { shinyFilterRaw = raw } else { normalFilterRaw = raw }
            })
    }

    var body: some View {
        let records = combined ? allRecords : allRecords.filter { $0.isShiny == mode.isShiny }
        let byPokemon = slots.group(records)
        let entries = filter.wrappedValue.entries(Pokedex.shared.search(search, in: slots.entries), byPokemon: byPokemon, shiny: mode.isShiny)
        PaneStack(tab: .collection, path: $path,
                  destinations: CollectionDestinations(mode: profile != nil || combined ? nil : mode), home: planBeside) {
            if let place = AppRouter.shared.place {
                placeScreen(place)
            } else if let profile {
                profileScreen(profile)
            } else {
                globalScreen(entries: entries, byPokemon: byPokemon)
            }
        }
        .onChange(of: scopeRaw) { _, _ in
            AppRouter.shared.place = nil
            path = NavigationPath()
            fill = BoxFill()
        }
        .onChange(of: visit?.id) { _, id in
            fill = BoxFill()
            selection = []
            editMode = .inactive
            guard id != nil else { return }
            AppRouter.shared.place = nil
            path = NavigationPath()
            search = ""
        }
    }

    /// The current plan, beside the Collection on the Mac.
    private var planBeside: AnyView? {
        #if os(macOS)
        let fitting = CurrentPlan.fitting(plans, profile: profile, profiles: profiles)
        let caught = Set(allRecords.filter { !$0.isShiny }.map(\.currentPokemonID))
        return CurrentPlan.pick(fitting, chosen: chosenPlan, caught: caught).map { plan in
            AnyView(PlanView(plan: plan, path: $path)
                .id(plan.id)
                .environment(\.planBeside, PlanBeside(plans: fitting, profile: profile, chosen: $chosenPlan) { route in
                    AppRouter.shared.place = AppRouter.Place(route: route)
                }))
        }
        #else
        return nil
        #endif
    }

    /// The box of a plan's Pokémon, with a way back to your own view.
    private func placeScreen(_ place: AppRouter.Place) -> some View {
        let name = Pokedex.shared.name(place.route.pokemonID)
        return BoxPlaceView(route: place.route, path: $path)
            // Starts over for every Pokémon, so it always goes to its box.
            .id(place.id)
            .safeAreaInset(edge: .top) {
                Button { AppRouter.shared.place = nil } label: {
                    HStack(spacing: 8) {
                        Text(name)
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .font(.headline)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .accessibilityLabel("Close \(name)")
                .padding(.vertical, 8)
            }
    }

    private func profileScreen(_ profile: GameProfile) -> some View {
        ProfileDexView(profile: profile, chosenMode: CollectionMode(rawValue: modeRaw) ?? .shiny, path: $path)
            .themed()
            .pageTitle(profile.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    ScopeMenu(scopeRaw: scope, profiles: profiles, creating: $creatingProfile)
                }
                #endif
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Toggle("Missing Only", systemImage: "circle.dashed", isOn: $missingOnly)
                        Button("Edit Profile", systemImage: "slider.horizontal.3") { editingProfile = true }
                    } label: {
                        Label("Profile", systemImage: "ellipsis.circle")
                    }
                }
            }
            .appSheet(isPresented: $creatingProfile) { NewProfileView { scope.wrappedValue = $0.id.uuidString } }
            .appSheet(isPresented: $editingProfile) {
                ProfileEditView(profile: profile) { scopeRaw = "" }
            }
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
            .pageTitle("Collection")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Name or number")
            .toolbar { toolbar }
            .tabBarHidden(editMode.isEditing || fill.active, otherwise: .visible)
            .environment(\.editMode, $editMode)
            .modifier(QuickActionHost())
            .appSheet(item: $adding) {
                CatchFormView(request: CatchRequest(pokemonID: $0.pokemonID, shiny: $0.shiny))
            }
            .appSheet(isPresented: $showingFilter) { FilterSheet(filter: filter, mode: mode) }
            .appSheet(isPresented: $showingMassEdit) {
                MassEditView(pokemonIDs: selection, isShiny: mode.isShiny, both: combined, slots: slots) {
                    selection = []
                    editMode = .inactive
                }
            }
            .onChange(of: modeRaw) { _, _ in
                selection = []
                editMode = .inactive
            }
            .appSheet(isPresented: $creatingProfile) { NewProfileView { scope.wrappedValue = $0.id.uuidString } }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .principal) {
            Text("Collection").font(.headline)
        }
        ToolbarItem(placement: .topBarLeading) {
            ScopeMenu(scopeRaw: scope, profiles: profiles, creating: $creatingProfile)
        }
        #endif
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
                    FormSlotMenu()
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
                        Button("Add Catch", systemImage: "plus") { add(shiny: false) }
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
        let to = slots.waiting(byPokemon.values.flatMap { $0 })
        return ScrollView {
            modeHeader
            progress(byPokemon: byPokemon)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(entries) { entry in
                    let recs = byPokemon[entry.id] ?? []
                    PaneLink(value: entry) {
                        let waiting = recs.isEmpty ? to[entry.id] ?? [] : []
                        DexCell(entry: entry, shiny: mode.isShiny || (recs + waiting).contains(where: \.isShiny), isCaught: !recs.isEmpty,
                                needsEvolution: recs.contains(where: \.isWaitingToEvolve), waiting: !waiting.isEmpty)
                    }
                    .buttonStyle(.plain)
                    .quickMenu(entry.id)
                }
            }
            .padding(.horizontal)
        }
        // Back to the top when the list changes: scrolled past a shorter list, the grid stayed blank.
        .id([combined ? "all" : mode.rawValue, search, "\(slots)", shinyFilterRaw, normalFilterRaw, visit.map { FilterStore.encode($0.filter) } ?? ""])
    }

    // MARK: Boxes

    private func boxesView(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]]) -> some View {
        let f = filter.wrappedValue
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        let shown = Set(entries.map(\.id))
        let boxes = DexBox.boxes(f.pool(shiny: mode.isShiny, byPokemon: byPokemon, slots: slots), byGeneration: boxesByGeneration, formsApart: boxesFormsApart,
                                 extrasAfter: slots.on && slots.after) {
            f.isFilled($0, byPokemon: byPokemon)
        }
        return BoxesView(
            boxes: searching ? boxes.filter { $0.entries.contains { shown.contains($0.id) } } : boxes,
            mode: mode, combined: combined, byPokemon: byPokemon,
            waiting: slots.waiting(byPokemon.values.flatMap { $0 }),
            highlighted: searching || f.status != .all || f.hasRecordFilters ? shown : nil,
            isFilled: { f.isFilled($0, byPokemon: byPokemon) },
            fill: $fill) {
                modeHeader.disabled(fill.active)
                progress(byPokemon: byPokemon)
            }
            .modifier(BoxFillControls(fill: $fill, isShiny: mode.isShiny) { game, date in
                // Dex order, so the newest-first lists stay readable.
                let ids = slots.entries.map(\.id).filter(fill.marked.contains)
                BoxFill.add(ids, isShiny: mode.isShiny, game: game, date: date,
                            existing: Set(byPokemon.keys), in: context)
            })
    }

    // MARK: List

    private func listView(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]]) -> some View {
        let to = slots.waiting(byPokemon.values.flatMap { $0 })
        return List(selection: listSelection) {
            Section {
                VStack(spacing: 0) {
                    modeHeader.disabled(editMode.isEditing)
                    progress(byPokemon: byPokemon)
                }
                    .listRowBackground(Color.clear)
                    .selectionDisabled()
            }
            ForEach(entries) { entry in
                let recs = byPokemon[entry.id] ?? []
                let waiting = recs.isEmpty ? to[entry.id] ?? [] : []
                let row = DexListRow(entry: entry, shiny: mode.isShiny || (recs + waiting).contains(where: \.isShiny), records: recs,
                                     waiting: waiting) {
                    adding = AddKind(shiny: mode.isShiny, pokemonID: entry.id)
                }
                Group {
                    #if os(macOS)
                    if editMode.isEditing {
                        selectable(entry.id, row)
                    } else {
                        PaneLink(value: entry) { row }
                    }
                    #else
                    PaneLink(value: entry) { row }
                    #endif
                }
                .quickMenu(entry.id, on: !editMode.isEditing)
                .tag(entry.id)
                .themedPlainRow()
            }
        }
        .listStyle(.plain)
    }

    #if os(macOS)
    /// The Mac's own selection replaces the row before; here every click adds or removes one.
    private var listSelection: Binding<Set<Int>> { .constant([]) }

    private func selectable(_ id: Int, _ row: some View) -> some View {
        let on = selection.contains(id)
        return Button {
            if on { selection.remove(id) } else { selection.insert(id) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                row.allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    #else
    private var listSelection: Binding<Set<Int>> { $selection }
    #endif

    private func add(shiny: Bool) {
        adding = AddKind(shiny: shiny)
    }

    // MARK: Shared

    /// All / Shiny / Normal, or what Stats opened, with a way back to your own view.
    @ViewBuilder private var modeHeader: some View {
        if let visit {
            Button { AppRouter.shared.visit = nil } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(.yellow)
                    Game.coloredName(visit.title)
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .font(.headline)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityLabel("Close \(visit.title)")
            .padding(.top, 8)
        } else {
            BoxModePicker()
        }
    }

    private func progress(byPokemon: [Int: [CaughtRecord]]) -> some View {
        let (have, total) = filter.wrappedValue.progress(byPokemon: byPokemon, shiny: mode.isShiny, slots: slots)
        return VStack(spacing: 6) {
            Text("\(have) / \(total)")
                .font(.title2.monospacedDigit().weight(.bold))
            ProgressView(value: Double(have), total: Double(max(total, 1)))
                .tint(mode == .shiny ? .yellow : .green)
            let pool = filter.wrappedValue.pool(slots).filter { (byPokemon[$0.id] ?? []).isEmpty }.map(\.id)
            ToEvolveLabel(count: Set(slots.waiting(byPokemon.values.flatMap { $0 }).keys).intersection(pool).count)
            if combined {
                let pool = Set(filter.wrappedValue.pool(slots).map(\.id))
                let shinies = byPokemon.filter { pool.contains($0.key) && $0.value.contains(where: \.isShiny) }.count
                Label("\(shinies) Shiny", systemImage: "sparkles")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.yellow)
            }
        }
        .padding()
    }

    private var filterMenu: some View {
        FilterButton(active: filter.wrappedValue.activeCount) { showingFilter = true }
    }
}

/// The pages opened from the Collection and its save files.
private struct CollectionDestinations: ViewModifier {
    /// Shiny or normal catches only; nil = both.
    let mode: CollectionMode?

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: PokemonEntry.self) { PokemonRecordsView(entry: $0, mode: mode) }
            .navigationDestination(for: PokemonRoute.self) { PokemonPageView(entry: $0.entry, profileID: $0.profileID) }
            .factDestinations()
            .missingDestinations()
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
    }
}

struct DexCell: View {
    let entry: PokemonEntry
    let shiny: Bool
    let isCaught: Bool
    var needsEvolution = false
    /// Not caught, but something is waiting to become it.
    var waiting = false

    var body: some View {
        VStack(spacing: 2) {
            SpriteView(id: entry.id, shiny: shiny && (isCaught || waiting), dimmed: !isCaught && !waiting)
                .frame(width: 64, height: 64)
            Text(entry.dexLabel)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(isCaught || waiting ? .primary : .secondary)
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
        .waitingBorder(waiting, radius: 12)
        .accessibilityValue(waiting ? "waiting to evolve" : "")
    }
}

struct DexListRow: View {
    let entry: PokemonEntry
    var shiny = false
    let records: [CaughtRecord]
    /// Not caught: what is waiting to become it.
    var waiting: [CaughtRecord] = []
    let onQuickAdd: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            SpriteView(id: entry.id, shiny: shiny && !(records.isEmpty && waiting.isEmpty), dimmed: records.isEmpty && waiting.isEmpty)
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
                if let first = waiting.first {
                    Badge(text: "\(Pokedex.shared.name(first.currentPokemonID)) · Needs Evolution", color: .orange)
                }
            }
            Spacer()
            if records.contains(where: \.isWaitingToEvolve) {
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
