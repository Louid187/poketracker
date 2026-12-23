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
    @State private var importingPlan = false
    @State private var showingPaste = false
    @State private var importError: String?
    @State private var path = NavigationPath()
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @Query private var wishes: [Wish]
    @Query(sort: \BingoCard.createdAt) private var bingoCards: [BingoCard]
    @AppStorage("huntsProfileCard") private var cardProfileRaw = ""
    @AppStorage("collectionMode") private var modeRaw = CollectionMode.shiny.rawValue

    private var active: [Hunt] { open.filter { !$0.isOnHold } }

    /// The profile shown on the Playing card: the chosen one, else the newest; none when hidden.
    private var cardProfile: GameProfile? {
        guard cardProfileRaw != "hidden" else { return nil }
        return profiles.first { $0.id.uuidString == cardProfileRaw } ?? profiles.last
    }
    /// Games with a save file, a hunt or a catch: only their events are worth a row.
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
            List {
                if open.isEmpty && completed.isEmpty && plans.isEmpty {
                    ContentUnavailableView {
                        Label("No Hunts", systemImage: "scope")
                    } actions: {
                        Button("Start a Hunt") { showingNew = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .listRowBackground(Color.clear)
                }
                if let p = cardProfile {
                    Section {
                        PaneLink(value: p) { ProfileCard(profile: p) }
                    } header: {
                        HStack {
                            Text("Playing")
                            Spacer()
                            Menu {
                                Picker("Profile", selection: $cardProfileRaw) {
                                    ForEach(profiles) { Text($0.displayName).tag($0.id.uuidString) }
                                }
                                Button("Hide", systemImage: "eye.slash") { cardProfileRaw = "hidden" }
                            } label: {
                                Image(systemName: "chevron.up.chevron.down")
                            }
                            .menuIndicator(.hidden)
                            .fixedSize()
                        }
                    }
                }
                RunningEventSection(records: allRecords, games: playedGames)
                if !wishes.isEmpty || !bingoCards.isEmpty {
                    Section {
                        PaneLink(value: WishlistRoute.list) {
                            WishlistCard(wishes: wishes, cards: bingoCards, records: allRecords)
                        }
                    }
                }
                if !active.isEmpty {
                    Section("Active") {
                        ForEach(active) { hunt in
                            PaneLink(value: hunt) { HuntRow(hunt: hunt) }
                                .swipeActions(edge: .leading) { holdButton(hunt) }
                                .swipeActions(edge: .trailing) { holdButton(hunt) }
                                .contextMenu { huntMenu(hunt) }
                        }
                    }
                }
                if !openPlans.isEmpty {
                    Section("Plans") {
                        ForEach(openPlans) { plan in
                            PaneLink(value: plan) { PlanRow(plan: plan, caught: caught) }
                        }
                    }
                }
                if !completed.isEmpty || !donePlans.isEmpty {
                    Section("Completed") {
                        ForEach(donePlans) { plan in
                            PaneLink(value: plan) { PlanRow(plan: plan, caught: caught) }
                        }
                        ForEach(completed) { hunt in
                            PaneLink(value: hunt) { HuntRow(hunt: hunt) }
                        }
                    }
                }
                if !onHold.isEmpty {
                    Section("On Hold") {
                        ForEach(onHold) { hunt in
                            PaneLink(value: hunt) { HuntRow(hunt: hunt).opacity(0.45) }
                                .swipeActions(edge: .leading) { holdButton(hunt) }
                                .swipeActions(edge: .trailing) { holdButton(hunt) }
                                .contextMenu { huntMenu(hunt) }
                        }
                    }
                }
            }
            .themed()
            .pageTitle("Hunts")
            .sensoryFeedback(.impact(weight: .light), trigger: counted)
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    Button { showingSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                        .badge(conflicts.count)
                    .accessibilityValue(conflicts.isEmpty ? "" : "Sync conflicts")
                }
                #endif
                ToolbarItem(placement: .primaryAction) {
                    Button { show(DayRoute.today) } label: { Label("Done Today", systemImage: "checkmark.seal") }
                }
                ToolbarItem(placement: .primaryAction) {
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
                        Button("Paste Plan", systemImage: "doc.on.clipboard") { showingPaste = true }
                        Button("Import Plan File", systemImage: "square.and.arrow.down") { importingPlan = true }
                        Button("Plan Request", systemImage: "square.and.arrow.up") { showingRequest = true }
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }
            }
            .appSheet(isPresented: $showingSettings) { SettingsView() }
            .appSheet(isPresented: $showingRequest) { PlanRequestView() }
            .appSheet(isPresented: $showingPaste) {
                PlanPasteView { file in
                    let plan = RoutePlan(file: file)
                    context.insert(plan)
                    plan.linkOnlyProfiles(in: context)
                    try? context.save()
                    show(plan)
                }
            }
            .appSheet(isPresented: $showingNew) {
                NewHuntView()
            }
            .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
            .appSheet(isPresented: $editingPresets) {
                NavigationStack {
                    PresetListView()
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { editingPresets = false } } }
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
            .alert("Can't Import", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
        }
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
        withAnimation(.snappy) { HuntCounting.add(to: hunt, pokemonID: pokemonID, in: context) }
        counted += 1
        try? context.save()
        NotificationCenter.default.post(name: Achievements.checkNotification, object: nil)
    }

    private func holdButton(_ hunt: Hunt) -> some View {
        Button {
            hunt.setOnHold(!hunt.isOnHold)
            try? context.save()
        } label: {
            Label(hunt.isOnHold ? "Resume" : "Hold", systemImage: hunt.isOnHold ? "play" : "pause")
        }
        .tint(hunt.isOnHold ? .green : .gray)
    }
}

/// The pages opened from Hunts.
private struct HuntsDestinations: ViewModifier {
    @Binding var path: NavigationPath
    let mode: CollectionMode

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: Hunt.self) { HuntCounterView(hunt: $0) }
            .navigationDestination(for: RoutePlan.self) { PlanView(plan: $0, path: $path) }
            .navigationDestination(for: BoxPlaceRoute.self) { BoxPlaceView(route: $0, path: $path) }
            .navigationDestination(for: DayRoute.self) { _ in DoneTodayView() }
            .factDestinations()
            .missingDestinations()
            .navigationDestination(for: WishlistRoute.self) { _ in WishlistView() }
            .navigationDestination(for: GameProfile.self) { p in
                ProfileDexView(profile: p, chosenMode: mode, path: $path)
                    .themed()
                    .pageTitle(p.displayName)
                    .navigationBarTitleDisplayMode(.inline)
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
                    Image(systemName: "sparkles").foregroundStyle(.yellow)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// A game profile's regional Dex progress, shown on the Hunts screen.
struct ProfileCard: View {
    let profile: GameProfile
    @Query private var allRecords: [CaughtRecord]

    var body: some View {
        let records = allRecords.filter { $0.profileID == profile.id }
        HStack(spacing: 12) {
            GameImage(game: profile.game).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 4) {
                profile.nameText.font(.headline)
                if let dex = profile.dex {
                    let p = ProfileProgress(dex: dex, records: records, manual: profile.registered)
                    ProgressView(value: Double(p.done), total: Double(max(p.total, 1))).tint(.green)
                    Text((profile.goal == .regional ? "" : "\(profile.goal.name(in: profile.game)) · ") + "\(p.done) / \(p.total) · \(p.ownedCount) Owned")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
