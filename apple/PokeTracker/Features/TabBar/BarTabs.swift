#if os(iOS)
import SwiftData
import SwiftUI

/// The iPhone's tabs in Apple's own bar, as set under Customize (user, 2026-12-25).
struct BarTabs: View {
    @Binding var tab: BarTab
    @AppStorage(TabBarLayout.key) private var raw = ""
    @AppStorage(HuntMilestone.enabledKey) private var milestonesOn = true
    @Query(filter: #Predicate<Hunt> { $0.completedAt == nil && $0.onHoldSince == nil }) private var active: [Hunt]
    @Query(sort: \RoutePlan.importedAt, order: .reverse) private var plans: [RoutePlan]
    @Query private var profiles: [GameProfile]
    @AppStorage(ShortcutSettings.key) private var shortcutsRaw = ""
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @State private var gate = TabGate()
    @State private var counted = 0
    @State private var milestone: HuntMilestone?
    @State private var milestoneCount = 0
    @AppStorage(StripChoice.key) private var stripRaw = ""

    var body: some View {
        let names = ShortcutNames(plans: plans, profiles: profiles)
        let layout = TabBarLayout(raw: raw), dark = scheme == .dark || AppLook.shared.colored
        let hunt = StripChoice(raw: stripRaw).hunt(in: active)
        let showsStrip = TabBarState.shared.hiding.isEmpty && (layout.strip == .plan ? !plans.isEmpty : layout.strip != .off && hunt != nil)
        TabView(selection: Binding(get: { tab }, set: { new in
            // The round button does something, it never opens a page.
            guard new == .side else { return tab = new }
            gate.goBack(to: layout.tabs.firstIndex(of: tab) ?? 0)
            layout.button.map { perform($0, layout, hunt) }
        })) {
            ForEach(layout.tabs) { t in
                Tab(value: t) { page(t) } label: {
                    Label { Text(layout.names ? t.name : "") } icon: { Image(uiImage: layout.icon(t, chosen: false, dark: dark)) }.accessibilityLabel(t.name)
                }
                .badge(badge(t, layout))
            }
            if layout.side != .off {
                Tab(value: BarTab.side, role: sideRole) { Color.clear } label: {
                    switch layout.side {
                    case .plus: Label { Text("Count +1") } icon: { Image(uiImage: TabBarLayout.plusOne) }
                    case .hunt: Label { Text("New Hunt") } icon: { Image(uiImage: TabSymbol.ball.image(.color, size: 34)) }
                    case .own: Label(names[layout.button ?? .search] ?? "Search", systemImage: layout.button?.symbol ?? "magnifyingglass")
                    default: Label("Search", systemImage: "magnifyingglass")
                    }
                }
            }
        }
        .modifier(BarBehavior(shrink: layout.shrink, showsStrip: showsStrip) {
            if layout.strip == .plan { PlanStrip(plans: plans, open: ask) } else if let hunt {
                HuntStrip(hunt: hunt, others: active, kind: layout.strip, count: { count(hunt, $0) }) { stripRaw = StripChoice(id: $0.id, at: Date()).raw }
            }
        })
        .background {
            TabMenus(gate: gate(layout, hunt), tabs: layout.tabs, icons: layout.tabs.map { t in [false, true].map { layout.icon(t, chosen: $0, dark: dark) } },
                     tint: layout.uiColor(tab, dark: dark),
                     menu: layout.hold && TabBarSupport.holds ? { menu($0, layout, hunt) } : nil).accessibilityHidden(true)
        }
        .overlay(alignment: .top) { if let milestone { MilestoneBanner(milestone: milestone).id(milestoneCount) } }
        .task(id: milestoneCount) {
            guard milestone != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { withAnimation { milestone = nil } }
        }
        .sensoryFeedback(.success, trigger: milestoneCount)
        .countFeedback(counted)
        .onChange(of: AppRouter.shared.shortcut, initial: true) {
            guard let s = AppRouter.shared.takeShortcut() else { return }
            // What was counted from the app's icon is to be seen.
            if s == .count { tab = .hunts }
            perform(s, layout, hunt)
        }
        .onChange(of: homeItems(names), initial: true) { _, items in HomeShortcuts.set(items) }
        .onChange(of: layout.tabs) { _, tabs in if !tabs.contains(tab) { tab = .hunts } }
        .onChange(of: showsStrip && TabBarSupport.strip, initial: true) { _, on in TabBarState.shared.showsStrip = on }
    }

    @ViewBuilder private func page(_ t: BarTab) -> some View {
        switch t {
        case .hunts, .side: HuntsView()
        case .collection: CollectionView()
        case .dex: DexView()
        case .stats: StatsView()
        case .teams: TeamsTab()
        }
    }

    private var sideRole: TabRole? { if #available(iOS 27.0, *) { .prominent } else { .search } }

    private func badge(_ t: BarTab, _ layout: TabBarLayout) -> Text? {
        guard t == .hunts, layout.badge != .off, !active.isEmpty else { return nil }
        return Text(layout.badge == .dot ? " " : "\(active.count)")
    }

    private func homeItems(_ names: ShortcutNames) -> [HomeShortcuts.Item] {
        ShortcutSettings(raw: shortcutsRaw).atHome.compactMap { s in names[s].map { HomeShortcuts.Item(shortcut: s, name: $0) } }
    }

    // MARK: What it does

    private func gate(_ layout: TabBarLayout, _ hunt: Hunt?) -> TabGate {
        gate.pages = layout.tabs.count
        gate.side = { layout.button.map { perform($0, layout, hunt) } }
        let shortcuts = ShortcutSettings(raw: shortcutsRaw)
        gate.again = { i in
            guard layout.tabs.indices.contains(i), let s = shortcuts[again: layout.tabs[i]] else { return false }
            perform(s, layout, hunt)
            return true
        }
        return gate
    }

    private func ask(_ action: BarAction) {
        tab = action.tab
        AppRouter.shared.ask(action)
    }

    private func perform(_ shortcut: Shortcut, _ layout: TabBarLayout, _ hunt: Hunt?) {
        switch shortcut {
        case .search: SearchState.shared.open()
        case .hunt: if let hunt { AppRouter.shared.open(hunt) } else { ask(.newHunt) }
        case .count:
            guard let hunt else { return ask(.newHunt) }
            // Which Pokémon of an area it was is chosen on its page.
            if hunt.isArea, hunt.slots.count > 1 { AppRouter.shared.open(hunt) } else { count(hunt, hunt.isArea ? hunt.slots.first?.pokemonID : nil) }
        case .newTeam, .importTeam:
            // Without a tab of their own the teams are in the Dex.
            guard !layout.tabs.contains(.teams), let action = shortcut.action else { return shortcut.action.map(ask) ?? () }
            tab = .dex
            AppRouter.shared.ask(.tool(DexTool.teams.rawValue), then: action)
        case .fillBoxes:
            // A save file has its own.
            AppData.defaults.set("", forKey: CollectionScope.key)
            ask(.fillBoxes)
        default: shortcut.action.map(ask)
        }
    }

    private func count(_ hunt: Hunt, _ pokemonID: Int?) {
        let new = withAnimation(.snappy) { HuntCounting.tap(hunt, pokemonID: pokemonID, in: context) }
        counted += 1
        if milestonesOn, let new {
            withAnimation(.bouncy) { milestone = new }
            milestoneCount += 1
        }
    }

    private func menu(_ t: BarTab, _ layout: TabBarLayout, _ hunt: Hunt?) -> UIMenu {
        let names = ShortcutNames(plans: plans, profiles: profiles)
        let items = ShortcutSettings(raw: shortcutsRaw)[hold: t].compactMap { s -> UIAction? in
            // The current hunt goes by its name, and only while there is one.
            guard let name = s == .hunt ? hunt?.title : names[s] else { return nil }
            return UIAction(title: name, image: UIImage(systemName: s.symbol)) { _ in perform(s, layout, hunt) }
        }
        return UIMenu(title: t.name, children: items)
    }
}

/// Names for shortcuts; none for a save file or plan that is gone.
@MainActor struct ShortcutNames {
    let plans: [RoutePlan]
    let profiles: [GameProfile]
    subscript(_ s: Shortcut) -> String? {
        switch s {
        case .save(let id): profiles.first { $0.id == id }?.displayName
        case .plan(let id): plans.first { $0.id == id }?.file.title
        default: s.name
        }
    }
}

/// The Team Builder as a tab.
private struct TeamsTab: View {
    @State private var path = NavigationPath()
    var body: some View { PaneStack(tab: .dex, path: $path, destinations: DexDestinations()) { TeamListView() } }
}

/// Messages at the bottom stand above the strip.
@MainActor @Observable final class TabBarState {
    static let shared = TabBarState()
    var showsStrip = false
    /// The pages on screen that hide the tabs.
    var hiding: Set<ObjectIdentifier> = []
}

private struct BarBehavior<Strip: View>: ViewModifier {
    let shrink: TabBarLayout.Shrink
    let showsStrip: Bool
    @ViewBuilder let strip: Strip

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabBarMinimizeBehavior(behavior).tabViewBottomAccessory(isEnabled: showsStrip) { strip }
        } else if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(behavior)
        } else {
            content
        }
    }

    @available(iOS 26.0, *) private var behavior: TabBarMinimizeBehavior {
        switch shrink {
        case .never: .never
        case .down: .onScrollDown
        case .up: .onScrollUp
        }
    }
}

// MARK: - The strip above the bar

/// The hunt chosen for the strip. It stays until another one is counted.
struct StripChoice: Equatable {
    static let key = "tabBarHunt"
    var id: UUID?
    var at = Date.distantPast

    init(id: UUID, at: Date) { self.id = id; self.at = at }
    init(raw: String) {
        let parts = raw.split(separator: " ")
        guard parts.count == 2, let id = UUID(uuidString: String(parts[0])), let time = TimeInterval(parts[1]) else { return }
        self.id = id
        at = Date(timeIntervalSinceReferenceDate: time)
    }
    var raw: String { id.map { "\($0.uuidString) \(at.timeIntervalSinceReferenceDate)" } ?? "" }

    func hunt(in hunts: [Hunt]) -> Hunt? {
        let open = hunts.filter { $0.isActive && !$0.isOnHold }
        if let chosen = open.first(where: { $0.id == id }), !open.contains(where: { $0.id != id && ($0.lastEncounterAt ?? .distantPast) > at }) { return chosen }
        return open.max { ($0.lastEncounterAt ?? $0.startedAt) < ($1.lastEncounterAt ?? $1.startedAt) }
    }
}

/// In a shrunken bar the strip stands beside the tab and gets short.
private struct StripShort: ViewModifier {
    @Binding var short: Bool
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.modifier(Reader(short: $short)) } else { content }
    }
    @available(iOS 26.0, *) private struct Reader: ViewModifier {
        @Binding var short: Bool
        @Environment(\.tabViewBottomAccessoryPlacement) private var placement
        func body(content: Content) -> some View { content.onChange(of: placement == .inline, initial: true) { _, new in short = new } }
    }
}

struct HuntStrip: View {
    let hunt: Hunt
    /// To choose from when held.
    var others: [Hunt] = []
    let kind: TabBarLayout.Strip
    let count: (Int?) -> Void
    var choose: (Hunt) -> Void = { _ in }
    @Environment(\.modelContext) private var context
    @State private var short = false

    var body: some View {
        HStack(spacing: 8) {
            Button { AppRouter.shared.open(hunt) } label: {
                HuntStripInfo(pokemonID: hunt.pokemonID, name: hunt.title, encounters: hunt.encounters, chance: hunt.chanceNow, kind: kind, short: short) { hunt.elapsed(at: $0) }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .contextMenu {
                if others.count > 1 {
                    Picker("Hunt", selection: Binding(get: { hunt.id }, set: { id in others.first { $0.id == id }.map(choose) })) {
                        ForEach(others.sorted { ($0.lastEncounterAt ?? $0.startedAt) > ($1.lastEncounterAt ?? $1.startedAt) }) { Text($0.title).tag($0.id) }
                    }
                }
                Button(hunt.isTimerRunning ? "Pause Timer" : "Start Timer", systemImage: hunt.isTimerRunning ? "pause" : "play") { toggleTimer() }
                Button("Undo", systemImage: "arrow.uturn.backward") {
                    withAnimation(.snappy) { HuntCounting.takeBack(from: hunt) }
                    try? context.save()
                }
                .disabled(!HuntCounting.canTakeBack(from: hunt))
            }
            if kind == .timer {
                Button { toggleTimer() } label: {
                    Image(systemName: hunt.isTimerRunning ? "pause.fill" : "play.fill").font(.headline).frame(width: 38, height: 36).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(hunt.isTimerRunning ? "Pause Timer" : "Start Timer")
            }
            if hunt.isArea, hunt.slots.count > 1 {
                Menu {
                    ForEach(hunt.slots.filter(\.isTarget) + hunt.slots.filter { !$0.isTarget }) { slot in
                        Button(Pokedex.shared.name(slot.pokemonID)) { count(slot.pokemonID) }
                    }
                } label: { StripPlus(step: hunt.increment) }
            } else {
                Button { count(hunt.isArea ? hunt.slots.first?.pokemonID : nil) } label: { StripPlus(step: hunt.increment) }.buttonStyle(.plain)
            }
        }
        .padding(.leading, 10).padding(.trailing, 6)
        .modifier(StripShort(short: $short))
    }

    private func toggleTimer() {
        if hunt.isTimerRunning { hunt.pauseTimer() } else { hunt.startTimer() }
        try? context.save()
    }
}

struct StripPlus: View {
    let step: Int
    var body: some View {
        Text("+\(step)").font(.headline).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.6)
            .frame(width: 52, height: 36).background(.yellow, in: .capsule).contentShape(.capsule)
    }
}

/// The left part, also for the picture under Customize.
struct HuntStripInfo: View {
    let pokemonID: Int
    let name: String
    let encounters: Int
    let chance: Double
    let kind: TabBarLayout.Strip
    var short = false
    let seconds: (Date) -> Double

    var body: some View {
        HStack(spacing: 8) {
            SpriteView(id: pokemonID).frame(width: 40, height: 40)
            switch kind {
            case .chance where !short:
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(Format.number(encounters)).bold()
                        Spacer(minLength: 0)
                        Text(Format.percent(chance)).foregroundStyle(.secondary)
                    }
                    .font(.subheadline.monospacedDigit())
                    ProgressView(value: min(max(chance, 0), 1)).tint(.yellow)
                }
                .padding(.trailing, 4)
            case .chance: Text(Format.percent(chance)).font(.headline.monospacedDigit())
            default:
                Text(Format.number(encounters)).font(.title3.bold().monospacedDigit()).contentTransition(.numericText(value: Double(encounters))).layoutPriority(1)
                if !short {
                    if kind == .timer {
                        TimelineView(.periodic(from: .now, by: 1)) { Text(Format.duration(seconds($0.date))) }.font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    } else {
                        Text(name).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// The next stop of the plan in use.
private struct PlanStrip: View {
    let plans: [RoutePlan]
    let open: (BarAction) -> Void
    @Query(filter: #Predicate<CaughtRecord> { !$0.isShiny }) private var records: [CaughtRecord]
    @State private var short = false

    var body: some View {
        let caught = Set(records.map(\.currentPokemonID))
        Group {
            if let plan = CurrentPlan.pick(plans, chosen: "", caught: caught) {
                let progress = PlanProgress(file: plan.file, checked: plan.checked, caught: caught), n = progress.count()
                Button { open(.plan(plan.id)) } label: {
                    PlanStripInfo(title: progress.nextStop.map { plan.file.steps[$0.step].stops[$0.stop].title } ?? plan.file.title,
                                  state: "\(n.have) / \(n.total)", short: short)
                }
                .buttonStyle(.plain)
            } else {
                Text("No Open Plan").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .modifier(StripShort(short: $short))
    }
}

struct PlanStripInfo: View {
    let title: String
    let state: String
    var short = false
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "map.fill").foregroundStyle(.green)
            Text(title).font(.subheadline.bold())
            Spacer(minLength: 0)
            if !short { Text(state).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
            OpenArrow()
        }
        .lineLimit(1).minimumScaleFactor(0.75).contentShape(.rect)
    }
}
#endif
