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
    @State private var selecting = false
    @FocusState private var searching: Bool
    /// The box on screen, one at a time.
    @State private var box: Int?
    /// The unfolded regions of the grid.
    @AppStorage("collectionRegions") private var openRegions = "1"
    @State private var showingMassEdit = false
    @State private var path = NavigationPath()
    @AppStorage(CollectionScope.key) private var scopeRaw = ""
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @State private var creatingProfile = false
    @AppStorage("boxesByGeneration") private var boxesByGeneration = false
    @AppStorage("boxesFormsApart") private var boxesFormsApart = false
    private let slotSettings = FormSlotSettings()
    private var slots: FormSlots { slotSettings.value }
    @State private var fill = BoxFill()
    @State private var pick = TeamPick()
    /// Marking Pokémon: nothing else can be changed.
    private var busy: Bool { fill.active || selecting || pick.active }
    /// Boxes show shiny and normal catches together, like the Dex in the games.
    @AppStorage("boxesCombined") private var boxesCombined = true
    @State private var adding: AddKind?
    /// Asked for from the tab bar, also in a save file.
    @State private var asked: CatchRequest?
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
            pick = TeamPick()
        }
        .appSheet(item: $asked) { CatchFormView(request: $0) }
        .onChange(of: AppRouter.shared.action, initial: true) {
            switch AppRouter.shared.take(.collection) {
            case .addCatch: asked = CatchRequest(shiny: false, profile: profile)
            case .addShiny: asked = CatchRequest(shiny: true, profile: profile)
            case .fillBoxes:
                AppRouter.shared.visit = nil
                path = NavigationPath()
                pick = TeamPick()
                stopSelecting()
                layoutRaw = CollectionLayout.boxes.rawValue
                withAnimation(.snappy) { fill = BoxFill(active: true) }
            default: break
            }
        }
        .onChange(of: visit?.id) { _, id in
            fill = BoxFill()
            pick = TeamPick()
            stopSelecting()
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
        #if os(iOS)
        let menu: AnyView? = AnyView(ScopeMenu(scopeRaw: scope, profiles: profiles, creating: $creatingProfile, chip: true))
        #else
        let menu: AnyView? = nil
        #endif
        return ProfileDexView(profile: profile, path: $path, scope: menu) { scopeRaw = "" }
            .appSheet(isPresented: $creatingProfile) { NewProfileView { scope.wrappedValue = $0.id.uuidString } }
    }

    // MARK: The whole collection

    private func globalScreen(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]]) -> some View {
        let to = slots.waiting(byPokemon.values.flatMap { $0 })
        return ScrollViewReader { proxy in OpenPage(title: "Collection", types: colors, find: { searching = true }, pullsSearch: !fill.active) {
            if fill.active { BoxFillTop(count: fill.marked.count) } else { top(byPokemon: byPokemon, waiting: to) }
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            controls
            if entries.isEmpty && layout != .boxes {
                ContentUnavailableView("No Pokémon", systemImage: "line.3.horizontal.decrease.circle")
            }
            switch layout {
            case .grid: regions(entries: entries, byPokemon: byPokemon, waiting: to)
            case .list: list(entries: entries, byPokemon: byPokemon, waiting: to)
            case .boxes: boxes(entries: entries, byPokemon: byPokemon, waiting: to, proxy)
            }
        } actions: {
            if selecting {
                Button("Done") { stopSelecting() }
            } else if busy {
                // Only marking now.
            } else if combined {
                Menu {
                    Button("Add Catch", systemImage: "plus") { adding = AddKind(shiny: false) }
                    Button("Add Shiny", systemImage: "sparkles") { adding = AddKind(shiny: true) }
                } label: {
                    Label("Add", systemImage: "plus")
                }
            } else {
                Button("Add", systemImage: "plus") { adding = AddKind(shiny: mode.isShiny) }
            }
        } }
        .toolbar {
            if selecting {
                ToolbarItem(placement: .bottomBar) {
                    Button("Edit \(selection.count) Pokémon") { showingMassEdit = true }.disabled(selection.isEmpty)
                }
            }
        }
        .modifier(BoxFillControls(fill: $fill, isShiny: mode.isShiny) { game, date in
            // Dex order, so the newest-first lists stay readable.
            let ids = slots.entries.map(\.id).filter(fill.marked.contains)
            BoxFill.add(ids, isShiny: mode.isShiny, game: game, date: date, existing: Set(byPokemon.keys), in: context)
        })
        .modifier(TeamPickControls(pick: $pick) {
            // Shiny or normal, whichever there is; the shown kind first.
            TeamPick.members($0) { place in byPokemon[place] ?? allRecords.filter { slots.slot(of: $0) == place } }
        })
        .tabBarHidden(busy, otherwise: .visible)
        .modifier(QuickActionHost())
        .appSheet(item: $adding) {
            CatchFormView(request: CatchRequest(pokemonID: $0.pokemonID, shiny: $0.shiny))
        }
        .appSheet(isPresented: $showingFilter) { 
            FilterSheet(filter: filter, mode: mode, types: colors) { f in
                f.entries(Pokedex.shared.search(search, in: slots.entries), byPokemon: byPokemon, shiny: mode.isShiny).count
            }
        }
        .appSheet(isPresented: $showingMassEdit) {
            MassEditView(pokemonIDs: selection, isShiny: mode.isShiny, both: combined, slots: slots, types: colors) { stopSelecting() }
        }
        .onChange(of: modeRaw) { _, _ in stopSelecting() }
        .onChange(of: layoutRaw) { _, _ in stopSelecting() }
        .appSheet(isPresented: $creatingProfile) { NewProfileView { scope.wrappedValue = $0.id.uuidString } }
    }

    private func stopSelecting() {
        selecting = false
        selection = []
    }

    /// Green for normal, yellow for shiny, as everywhere.
    private var colors: [String] { PageColors.shared.types(.collection, combined ? ["grass", "electric"] : [mode.isShiny ? "electric" : "grass"]) }

    private func top(byPokemon: [Int: [CaughtRecord]], waiting: [Int: [CaughtRecord]]) -> some View {
        let f = filter.wrappedValue
        let (have, total) = f.progress(byPokemon: byPokemon, shiny: mode.isShiny, slots: slots)
        let pool = Set(f.pool(slots).map(\.id))
        let evolve = waiting.keys.filter { pool.contains($0) && (byPokemon[$0] ?? []).isEmpty }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let visit {
                    Button { AppRouter.shared.visit = nil } label: {
                        OpenChip {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles").foregroundStyle(Color.gold)
                                Game.coloredName(visit.title)
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close \(visit.title)")
                } else {
                    #if os(iOS)
                    ScopeMenu(scopeRaw: scope, profiles: profiles, creating: $creatingProfile, chip: true).disabled(busy)
                    #endif
                }
                let only = f.status == .needsEvolution
                if evolve > 0 || only {
                    Button { withAnimation { filter.wrappedValue.status = only ? .all : .needsEvolution } } label: {
                        OpenChip {
                            HStack(spacing: 6) {
                                EvolveMark()
                                Text("\(evolve) to Evolve")
                                if only { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(only ? .isSelected : [])
                }
            }
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: -2) {
                    Text("\(have)").font(.system(size: 76, weight: .heavy, design: .rounded).monospacedDigit())
                    Text("of \(total)").font(.headline).opacity(0.75)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                if combined {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(byPokemon.filter { pool.contains($0.key) && $0.value.contains(where: \.isShiny) }.count)")
                            .font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit())
                        Label("Shiny", systemImage: "sparkles").font(.headline).opacity(0.75)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            if visit == nil {
                FillSegments(options: [(id: "all", name: "All")] + CollectionMode.allCases.map { (id: $0.rawValue, name: $0.name) }, shown: Binding(
                    get: { boxesCombined ? "all" : modeRaw },
                    set: {
                        boxesCombined = $0 == "all"
                        if $0 != "all" { modeRaw = $0 }
                    }))
                    .disabled(busy)
            }
        }
        .padding(.bottom, 34)
    }

    /// Search, filter and layout.
    private var controls: some View {
        let active = filter.wrappedValue.activeCount
        return HStack(spacing: 8) {
            OpenSearch(prompt: "Name or number", text: $search, type: "dark", focus: $searching)
            Button { showingFilter = true } label: { RoundIcon(name: "line.3.horizontal.decrease", on: active > 0) }
                .buttonStyle(.plain)
                .accessibilityLabel(active > 0 ? "Filter (\(active))" : "Filter")
            Menu {
                Picker("Layout", selection: $layoutRaw) {
                    ForEach(CollectionLayout.allCases, id: \.self) {
                        Label($0.name, systemImage: $0.icon).tag($0.rawValue)
                    }
                }
                if layout != .boxes {
                    Button("Select", systemImage: "checkmark.circle") {
                        selection = []
                        selecting = true
                    }
                }
                Button("New Team", systemImage: "person.3") { withAnimation(.snappy) { pick.active = true } }
                FormSlotMenu()
                if layout == .boxes {
                    Section("Boxes") {
                        OneBoxToggle()
                        Toggle("New Box per Generation", systemImage: "square.split.1x2", isOn: $boxesByGeneration)
                        Toggle("Forms in Own Boxes", systemImage: "square.on.square", isOn: $boxesFormsApart)
                    }
                }
            } label: {
                RoundIcon(name: layout.icon)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("View")
            .disabled(busy)
        }
        .padding(.bottom, 10)
    }

    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    private func state(_ e: PokemonEntry, _ byPokemon: [Int: [CaughtRecord]], _ to: [Int: [CaughtRecord]], filled: Bool? = nil) -> DexState {
        let recs = byPokemon[e.id] ?? []
        let waiting = recs.isEmpty ? to[e.id] ?? [] : []
        let caught = filled ?? !recs.isEmpty
        let marked = selecting ? selection.contains(e.id) : pick.active ? pick.places.contains(e.id) : fill.active && recs.isEmpty && fill.marked.contains(e.id)
        return DexState(caught: caught,
                        shiny: caught || marked || !waiting.isEmpty ? mode.isShiny || (recs + waiting).contains(where: \.isShiny) : false,
                        waiting: !waiting.isEmpty, evolves: recs.contains(where: \.isWaitingToEvolve), marked: marked)
    }

    /// Opens a Pokémon, or chooses it while selecting.
    @ViewBuilder private func link(_ e: PokemonEntry, _ byPokemon: [Int: [CaughtRecord]], radius: CGFloat, @ViewBuilder label: () -> some View) -> some View {
        if selecting {
            Button { if selection.remove(e.id) == nil { selection.insert(e.id) } } label: { label() }.buttonStyle(OpenRowStyle())
        } else if pick.active {
            Button { pick.toggle(e.id) } label: { label() }.buttonStyle(OpenRowStyle())
        } else {
            PaneLink(value: e) { label() }.buttonStyle(OpenRowStyle()).roundedPreview(radius).quickMenu(e.id, catches: byPokemon[e.id] ?? [])
        }
    }

    // MARK: Grid

    private func regions(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]], waiting: [Int: [CaughtRecord]]) -> some View {
        let f = filter.wrappedValue
        let regions = DexRegion.regions(f.pool(shiny: mode.isShiny, byPokemon: byPokemon, slots: slots), shown: entries, extrasAfter: slots.on && slots.after) {
            f.isFilled($0, byPokemon: byPokemon)
        }
        // Few enough to look at without unfolding anything.
        let all = isSearching || regions.count == 1 || (!f.isEmpty && entries.count <= 150)
        let open = Set(openRegions.split(separator: ",").compactMap { Int($0) })
        return ForEach(regions) { r in
            let isOpen = all || open.contains(r.id)
            VStack(spacing: 10) {
                Button {
                    withAnimation(.snappy) { openRegions = open.symmetricDifference([r.id]).sorted().map(String.init).joined(separator: ",") }
                } label: {
                    RegionHeader(name: r.name, faces: r.faces, have: r.have, total: r.total, open: isOpen, shiny: mode.isShiny)
                }
                .buttonStyle(OpenRowStyle())
                .disabled(all)
                if isOpen {
                    LazyVGrid(columns: Self.columns, spacing: 6) {
                        ForEach(r.entries) { e in
                            link(e, byPokemon, radius: 14) { CollectionTile(entry: e, state: state(e, byPokemon, waiting)) }
                        }
                    }
                }
            }
            .padding(12)
            .background(Color.box(0.07), in: .rect(cornerRadius: 18))
            .padding(.bottom, 8)
        }
    }

    #if os(macOS)
    static let columns = [GridItem(.adaptive(minimum: 68), spacing: 6)]
    #else
    static let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)
    #endif

    // MARK: List

    private func list(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]], waiting: [Int: [CaughtRecord]]) -> some View {
        ForEach(entries) { e in
            let recs = byPokemon[e.id] ?? []
            let s = state(e, byPokemon, waiting)
            link(e, byPokemon, radius: 16) { CollectionCard(entry: e, state: s, records: recs, waiting: recs.isEmpty ? waiting[e.id] ?? [] : []) }
                .overlay(alignment: .trailing) {
                    Group {
                        if selecting || pick.active {
                            round(s.marked ? "checkmark" : "circle", on: s.marked).allowsHitTesting(false)
                        } else if recs.isEmpty {
                            Button { adding = AddKind(shiny: mode.isShiny, pokemonID: e.id) } label: { round("plus") }
                                .buttonStyle(OpenRowStyle())
                                .accessibilityLabel("Add \(e.displayName)")
                        } else {
                            round(s.shiny ? "sparkles" : "checkmark", gold: s.shiny).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .padding(.trailing, 8)
                }
                .padding(.bottom, 8)
        }
    }

    private func round(_ icon: String, on: Bool = false, gold: Bool = false) -> some View {
        Image(systemName: icon).font(.headline).foregroundStyle(on ? .black : gold ? Color.gold : Color.ink)
            .frame(width: 40, height: 40).background(on ? .yellow : Color.dim(0.35), in: .circle)
    }

    // MARK: Boxes

    private func boxes(entries: [PokemonEntry], byPokemon: [Int: [CaughtRecord]], waiting: [Int: [CaughtRecord]], _ proxy: ScrollViewProxy) -> some View {
        let f = filter.wrappedValue
        let shown = Set(entries.map(\.id))
        let every = DexBox.boxes(f.pool(shiny: mode.isShiny, byPokemon: byPokemon, slots: slots), byGeneration: boxesByGeneration, formsApart: boxesFormsApart,
                                 extrasAfter: slots.on && slots.after) {
            f.isFilled($0, byPokemon: byPokemon)
        }
        let boxes = isSearching ? every.filter { $0.entries.contains { shown.contains($0.id) } } : every
        /// Pokémon that match the search and filter; the others are faded. nil = all.
        let lit = isSearching || f.status != .all || f.hasRecordFilters ? shown : nil
        return OpenBoxes(boxes: boxes.map { BoxInfo(number: $0.number, range: $0.range, have: $0.have, total: $0.entries.count) },
                         box: $box, fill: $fill, shiny: mode.isShiny, markable: { i in
            boxes[i].entries.filter { (byPokemon[$0.id] ?? []).isEmpty && lit?.contains($0.id) ?? true }.map(\.id)
        }, jump: { id in withAnimation { proxy.scrollTo(id, anchor: .top) } }) { i, slot in
            let e = boxes[i].entries[slot]
            let tile = CollectionTile(entry: e, state: state(e, byPokemon, waiting, filled: f.isFilled(e, byPokemon: byPokemon)), number: false, radius: 10)
                .opacity(lit?.contains(e.id) ?? true ? 1 : 0.2)
            if fill.active {
                Button { fill.toggle(e.id) } label: { tile }.buttonStyle(OpenRowStyle()).disabled(!(byPokemon[e.id] ?? []).isEmpty)
            } else {
                link(e, byPokemon, radius: 10) { tile }
            }
        }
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
