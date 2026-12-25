import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct HuntsView: View {
    @Query(filter: #Predicate<SyncMeta> { $0.pending != nil }) private var conflicts: [SyncMeta]
    @Query(filter: #Predicate<Hunt> { $0.completedAt == nil }, sort: \Hunt.startedAt, order: .reverse)
    private var open: [Hunt]
    @Query(filter: #Predicate<Hunt> { $0.completedAt != nil }, sort: \Hunt.completedAt, order: .reverse)
    private var completed: [Hunt]
    @Query(sort: \RoutePlan.importedAt, order: .reverse) private var plans: [RoutePlan]
    @Query private var allRecords: [CaughtRecord]
    @Environment(\.modelContext) private var context
    @State private var showingNew = false
    @State private var prefill: HuntPrefill?
    @State private var editingPresets = false
    @AppStorage(HuntPreset.key) private var presetsRaw = ""
    @AppStorage(WidgetChoice.key) private var widgetHunt = ""
    /// Encounters counted from the hold menu, for the haptics.
    @State private var counted = 0
    @State private var showingSettings = false
    @State private var showingRequest = false
    @State private var showingNewPlan = false
    @State private var importingPlan = false
    @State private var showingPaste = false
    @State private var importError: String?
    @State private var path = NavigationPath()
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @Query private var wishes: [Wish]
    @Query(sort: \BingoCard.createdAt) private var bingoCards: [BingoCard]
    @AppStorage("huntsProfileCard") private var cardProfileRaw = ""
    /// The hunt at the top. Chosen when the screen opens, so nothing moves while counting on the cards.
    @State private var currentID: UUID?
    @AppStorage(HuntMilestone.enabledKey) private var milestonesOn = true
    @State private var milestone: HuntMilestone?
    @State private var milestoneCount = 0
    @AppStorage(HuntsPart.key) private var partsRaw = ""
    @AppStorage(HuntsTile.current) private var showsCurrent = true
    /// Asked for by a swipe.
    @State private var finding: Hunt?
    @State private var changing: Hunt?
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("collectionMode") private var modeRaw = CollectionMode.shiny.rawValue

    private var active: [Hunt] { open.filter { !$0.isOnHold } }

    private var current: Hunt? { active.first { $0.id == currentID } ?? Hunt.current(in: active) }

    /// The profile shown on its tile: the chosen one, else the newest; none when hidden.
    private var cardProfile: GameProfile? {
        guard cardProfileRaw != "hidden" else { return nil }
        return profiles.first { $0.id.uuidString == cardProfileRaw } ?? profiles.last
    }
    /// Games with a save file, a hunt or a catch: only their events are worth a tile.
    private var playedGames: Set<Game> {
        Set(profiles.map(\.game)).union(open.map(\.game)).union(allRecords.map(\.game))
    }
    private var onHold: [Hunt] { open.filter(\.isOnHold) }
    private var caught: Set<Int> { Set(allRecords.filter { !$0.isShiny }.map(\.currentPokemonID)) }

    var body: some View {
        let caught = caught
        let planState = plans.map { ($0, PlanProgress(file: $0.file, checked: $0.checked, caught: caught).isComplete) }
        let openPlans = planState.filter { !$0.1 }.map(\.0)
        let donePlans = planState.filter { $0.1 }.map(\.0)
        PaneStack(tab: .hunts, path: $path, destinations: HuntsDestinations(path: $path, mode: CollectionMode(rawValue: modeRaw) ?? .shiny)) {
            let current = showsCurrent ? current : nil
            let others = active.filter { $0.id != current?.id }
            OpenPage(title: "Hunts", types: PageColors.shared.types(.hunts, current.flatMap { Pokedex.shared.entry($0.pokemonID)?.types } ?? ["psychic"]), leading: settingsButton) {
                if let current {
                    CurrentHuntTop(hunt: current, count: { count(current, $0) }) {
                        if current.isTimerRunning { current.pauseTimer() } else { current.startTimer() }
                        try? context.save()
                    }
                    .contextMenu { huntMenu(current) }
                    .modifier(HuntSwiping { swipe(current, $0) })
                } else {
                    OpenTitle("Hunts").padding(.bottom, 34)
                }
            } content: {
                // Below the lowest point of the colors.
                Color.clear.frame(height: 14)
                ForEach(PartList<HuntsPart>(raw: partsRaw).shown, id: \.self) { part in
                    switch part {
                    case .active: activeHunts(others)
                    case .tiles:
                        HuntTiles(profile: cardProfile, profiles: profiles, records: allRecords, games: playedGames, wishes: wishes, cards: bingoCards)
                    case .plans:
                        if !openPlans.isEmpty {
                            DexHeading(title: Text("Plans"))
                            ForEach(openPlans) { row($0, caught) }
                        }
                    case .completed:
                        if !completed.isEmpty || !donePlans.isEmpty {
                            DexHeading(title: Text("Completed"), count: completed.count + donePlans.count)
                            ForEach(donePlans) { row($0, caught) }
                            ForEach(completed) { row($0) }
                        }
                    case .onHold:
                        if !onHold.isEmpty {
                            DexHeading(title: Text("On Hold"), count: onHold.count)
                            ForEach(onHold) { hunt in row(hunt).opacity(0.45).contextMenu { huntMenu(hunt) } }
                        }
                    }
                }
            } actions: {
                Button { show(DayRoute.today) } label: { Label("Done Today", systemImage: "checkmark.seal") }
                addMenu
            }
            .overlay(alignment: .top) {
                if let milestone { MilestoneBanner(milestone: milestone).id(milestoneCount) }
            }
            .task(id: milestoneCount) {
                guard milestone != nil else { return }
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { withAnimation { milestone = nil } }
            }
            .sensoryFeedback(.success, trigger: milestoneCount)
            .onAppear { chooseCurrent() }
            .onChange(of: path.isEmpty) { if path.isEmpty { chooseCurrent() } }
            .onChange(of: open.count) { chooseCurrent() }
            .onChange(of: scenePhase) { if scenePhase == .active { chooseCurrent() } }
            .countFeedback(counted)
            .appSheet(isPresented: $showingSettings) { SettingsView() }
            .appSheet(isPresented: $showingRequest) { PlanRequestView() }
            .appSheet(isPresented: $showingPaste) {
                PlanPasteView(onImport: add)
            }
            .appSheet(isPresented: $showingNewPlan) { NewPlanView(onMake: add) }
            .appSheet(isPresented: $showingNew) {
                NewHuntView()
            }
            .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
            .appSheet(item: $finding) { FoundShinyView(hunt: $0) }
            .appSheet(item: $changing) { HuntEditView(hunt: $0, onDelete: {}) }
            .appSheet(isPresented: $editingPresets) {
                NavigationStack {
                    PresetListView(done: { editingPresets = false })
                }
            }
            .fileImporter(isPresented: $importingPlan, allowedContentTypes: [.json, .plainText]) { result in
                do {
                    let plan = RoutePlan(file: try PlanImport.load(url: try result.get()))
                    context.insert(plan)
                    plan.linkOnlyProfiles(in: context)
                    try? context.save()
                    show(plan)
                } catch {
                    importError = error.localizedDescription
                }
            }
            .onChange(of: AppRouter.shared.requests, initial: true) {
                guard let hunt = AppRouter.shared.take() else { return }
                show(hunt)
            }
            .onChange(of: AppRouter.shared.action, initial: true) {
                switch AppRouter.shared.take(.hunts) {
                case .newHunt: showingNew = true
                case .newPlan: showingNewPlan = true
                case .today: show(DayRoute.today)
                case .wishlist: show(WishlistRoute.list)
                case .save(let id): if let profile = profiles.first(where: { $0.id == id }) { show(profile) }
                case .plan(let id): if let plan = plans.first(where: { $0.id == id }) { show(plan) }
                default: break
                }
            }
            .alert("Can't Import", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
        }
    }

    @ViewBuilder private func activeHunts(_ others: [Hunt]) -> some View {
        if active.isEmpty { OpenButton("Start a Hunt", systemImage: "scope") { showingNew = true }.padding(.bottom, 14) }
        if !others.isEmpty {
            VStack(spacing: 10) {
                ForEach(others) { hunt in
                    HuntCard(hunt: hunt) { count(hunt, $0) }.contextMenu { huntMenu(hunt) }.modifier(HuntSwiping { swipe(hunt, $0) })
                }
            }
            .padding(.bottom, 14)
        }
    }

    private func swipe(_ hunt: Hunt, _ swipe: HuntSwipe) {
        switch swipe {
        case .none: break
        // Which Pokémon of an area it was is chosen on its page.
        case .count: if hunt.isArea, hunt.slots.count > 1 { show(hunt) } else { count(hunt, hunt.isArea ? hunt.slots.first?.pokemonID : nil) }
        case .undo: if HuntCounting.canTakeBack(from: hunt) { withAnimation(.snappy) { HuntCounting.takeBack(from: hunt) } }
        case .timer: if hunt.isTimerRunning { hunt.pauseTimer() } else { hunt.startTimer() }
        case .hold: withAnimation { hunt.setOnHold(true) }
        case .found: finding = hunt
        case .edit: changing = hunt
        }
        try? context.save()
    }

    private func chooseCurrent() { currentID = Hunt.current(in: active)?.id }

    private var settingsButton: AnyView {
        AnyView(Button { showingSettings = true } label: { Label("Settings", systemImage: "gearshape") }
            .badge(conflicts.count)
            .accessibilityValue(conflicts.isEmpty ? "" : "Sync conflicts"))
    }

    private var addMenu: some View {
        Menu {
            Button("New Hunt", systemImage: "scope") { showingNew = true }
            let presets = HuntPreset.list(presetsRaw)
            if !presets.isEmpty {
                Menu("Presets", systemImage: "square.stack") {
                    ForEach(presets) { p in Button(p.name) { prefill = HuntPrefill(p) } }
                    Divider()
                    Button("Edit Presets", systemImage: "pencil") { editingPresets = true }
                }
            }
            Button("Wishlist & Bingo", systemImage: "star") { show(WishlistRoute.list) }
            Divider()
            Button("New Plan", systemImage: "map") { showingNewPlan = true }
            Button("Paste Plan", systemImage: "doc.on.clipboard") { showingPaste = true }
            Button("Import Plan File", systemImage: "square.and.arrow.down") { importingPlan = true }
            Button("Plan Request", systemImage: "square.and.arrow.up") { showingRequest = true }
        } label: {
            Label("Add", systemImage: "plus")
        }
    }

    private func add(_ file: PlanFile) {
        let plan = RoutePlan(file: file)
        context.insert(plan)
        plan.linkOnlyProfiles(in: context)
        try? context.save()
        show(plan)
    }

    private func row(_ hunt: Hunt) -> some View {
        PaneLink(value: hunt) { HuntRow(hunt: hunt) }.buttonStyle(OpenRowStyle())
    }

    private func row(_ plan: RoutePlan, _ caught: Set<Int>) -> some View {
        PaneLink(value: plan) { PlanRow(plan: plan, caught: caught).openRow() }.buttonStyle(OpenRowStyle())
    }

    /// Opens a page from the list itself, in place of what is open.
    private func show<V: Hashable>(_ value: V) {
        var new = NavigationPath()
        new.append(value)
        path = new
    }

    @ViewBuilder private func huntMenu(_ hunt: Hunt) -> some View {
        Section(hunt.title) {
            if !hunt.isOnHold {
                if hunt.isArea {
                    Menu("+\(hunt.increment)", systemImage: "plus") {
                        ForEach(hunt.slots.filter(\.isTarget) + hunt.slots.filter { !$0.isTarget }) { slot in
                            Button(Pokedex.shared.name(slot.pokemonID)) { count(hunt, slot.pokemonID) }
                        }
                    }
                } else {
                    Button("+\(hunt.increment)", systemImage: "plus") { count(hunt) }
                }
                Button("Undo", systemImage: "arrow.uturn.backward") {
                    withAnimation(.snappy) { HuntCounting.takeBack(from: hunt) }
                    try? context.save()
                }
                .disabled(!HuntCounting.canTakeBack(from: hunt))
                Button(hunt.isTimerRunning ? "Pause Timer" : "Start Timer", systemImage: hunt.isTimerRunning ? "pause" : "play") {
                    if hunt.isTimerRunning { hunt.pauseTimer() } else { hunt.startTimer() }
                    try? context.save()
                }
            }
            Button(hunt.isOnHold ? "Resume" : "Put on Hold", systemImage: hunt.isOnHold ? "play.circle" : "pause.circle") {
                hunt.setOnHold(!hunt.isOnHold)
                try? context.save()
            }
            #if os(iOS)
            Toggle("Show in Widget", systemImage: "widget.small", isOn: widgetBinding(hunt, $widgetHunt, context))
            #endif
        }
    }

    private func count(_ hunt: Hunt, _ pokemonID: Int? = nil) {
        let new = withAnimation(.snappy) { HuntCounting.tap(hunt, pokemonID: pokemonID, in: context) }
        counted += 1
        if milestonesOn, let new {
            withAnimation(.bouncy) { milestone = new }
            milestoneCount += 1
        }
    }
}

/// The pages opened from Hunts and the global search.
struct HuntsDestinations: ViewModifier {
    @Binding var path: NavigationPath
    let mode: CollectionMode

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: Hunt.self) { HuntCounterView(hunt: $0).id($0.id) }
            .navigationDestination(for: RoutePlan.self) { PlanView(plan: $0, path: $path) }
            .navigationDestination(for: PlanStepRoute.self) { PlanView(plan: $0.plan, step: $0.step, path: $path) }
            .navigationDestination(for: BoxPlaceRoute.self) { BoxPlaceView(route: $0, path: $path) }
            .navigationDestination(for: DayRoute.self) { _ in HuntingCalendarView(today: true) }
            .factDestinations()
            .missingDestinations()
            .navigationDestination(for: WishlistRoute.self) { _ in WishlistView() }
            .navigationDestination(for: GameProfile.self) { p in
                ProfileDexView(profile: p, path: $path) { path = NavigationPath() }
            }
            .navigationDestination(for: PokemonRoute.self) { PokemonPageView(entry: $0.entry, profileID: $0.profileID) }
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
            .navigationDestination(for: PokemonEntry.self) {
                PokemonRecordsView(entry: $0, mode: nil)
            }
    }
}

#if os(iOS)
/// Whether a hunt is the one chosen for the Home Screen widget.
@MainActor func widgetBinding(_ hunt: Hunt, _ chosen: Binding<String>, _ context: ModelContext) -> Binding<Bool> {
    Binding(get: { chosen.wrappedValue == hunt.id.uuidString }, set: {
        chosen.wrappedValue = $0 ? hunt.id.uuidString : ""
        WidgetUpdater.refresh(context)
    })
}
#endif

struct HuntRow: View {
    let hunt: Hunt

    var body: some View {
        HStack(spacing: 12) {
            SpriteView(id: hunt.pokemonID)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(hunt.title).font(.headline).lineLimit(1)
                Text("\(hunt.isArea ? "Area · \(hunt.slots.count) Pokémon · " : "")\(hunt.game.nameText) · \(hunt.method.name(in: hunt.game))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Format.number(hunt.encounters))
                    .font(.title3.monospacedDigit().weight(.semibold))
                if hunt.isActive {
                    HStack(spacing: 4) {
                        if hunt.isTimerRunning {
                            Image(systemName: "timer").foregroundStyle(.green).accessibilityLabel("Timer Running")
                        }
                        Text(hunt.odds.label).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .font(.caption)
                } else {
                    Image(systemName: "sparkles").foregroundStyle(Color.gold)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
