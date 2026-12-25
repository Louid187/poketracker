import SwiftData
import SwiftUI

#if os(iOS)
@main
struct PokeTrackerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if NSClassFromString("XCTestCase") == nil { root }
            #else
            root
            #endif
        }
    }

    /// Test mode and the real data each get an app of their own; switching starts over.
    private var root: some View {
        let mode = TestMode.shared
        return RootView(test: mode.isOn)
            .id("\(mode.isOn)-\(mode.generation)")
            .modelContainer(AppData.container(test: mode.isOn))
            .defaultAppStorage(mode.isOn ? AppData.testDefaults : .standard)
    }
}
#endif

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    private let test: Bool
    @State private var sync: SyncService
    #if os(iOS)
    @State private var tab: BarTab
    /// The start page is for opening the app, not for switching to Test Mode and back.
    private static var started = false
    #else
    @Bindable private var sidebar = SidebarState.shared
    #endif
    @State private var importError: String?

    init(test: Bool) {
        self.test = test
        #if os(macOS)
        _sync = State(initialValue: MacSession.sync(test: test))
        #else
        _sync = State(initialValue: SyncService(defaults: test ? AppData.testDefaults : .standard, test: test))
        let start = AppData.defaults.string(forKey: StartPage.key) ?? "", tabs = TabBarLayout(raw: AppData.defaults.string(forKey: TabBarLayout.key) ?? "").tabs
        _tab = State(initialValue: tabs.contains(StartPage.tab(start)) ? StartPage.tab(start) : .hunts)
        #endif
    }

    private func show(_ new: AppTab) {
        #if os(macOS)
        sidebar.tab = new
        #else
        tab = new == .hunts ? .hunts : new == .collection ? .collection : new == .dex ? .dex : .stats
        #endif
    }

    #if os(macOS)
    @ViewBuilder private var tabs: some View {
        switch sidebar.tab {
        case .hunts: HuntsView()
        case .collection: CollectionView()
        case .dex: DexView()
        case .stats: StatsView()
        }
    }
    #else
    private var tabs: some View { BarTabs(tab: $tab) }
    #endif

    var body: some View {
        Group {
            if test {
                VStack(spacing: 0) {
                    #if os(iOS)
                    TestModeStrip()
                    #endif
                    tabs
                    // At the top it would cover the Mac's toolbar.
                    #if os(macOS)
                    TestModeStrip()
                    #endif
                }
            } else {
                tabs
            }
        }
        .environment(sync)
        #if os(iOS)
        .onDisappear { sync.setActive(false) }
        #else
        // The Mac goes on syncing while its window is closed.
        .appSheet(isPresented: $sidebar.showingSettings) { SettingsView().environment(sync) }
        #endif
        .onChange(of: phase, initial: true) { _, value in
            if value == .active {
                DataMigration.runIfNeeded(context, defaults: sync.defaults)
                PlanTargets.adopt(in: context)
                Trash.purge(context)
                SandwichTimer.expire(context)
                sync.configure(context)
                sync.setActive(true)
                Task { await DataUpdater.shared.checkDaily(defaults: sync.defaults) }
            }
            #if os(iOS)
            WidgetUpdater.refresh(context, defaults: sync.defaults)
            if value == .background { sync.setActive(false) }
            #endif
        }
        .modifier(PairPrompt(sync: sync, settings: false))
        .modifier(UndoBar())
        .modifier(SearchHost())
        .onChange(of: AppRouter.shared.requests) { show(.hunts) }
        #if os(iOS)
        .onChange(of: AppRouter.shared.action) { _, action in if let action { tab = action.tab } }
        .onAppear {
            guard !Self.started else { return }
            Self.started = true
            guard AppData.defaults.string(forKey: StartPage.key) == StartPage.hunt, !AppRouter.shared.wasAsked,
                  let hunt = Hunt.current(in: (try? context.fetch(FetchDescriptor<Hunt>(predicate: #Predicate { $0.completedAt == nil }))) ?? []) else { return }
            AppRouter.shared.open(hunt)
        }
        #endif
        .onChange(of: AppRouter.shared.visit?.id) { _, id in if id != nil { show(.collection) } }
        .achievementPrompts(sync.defaults)
        .updatePrompts()
        // A widget, or a plan JSON opened from Files or the share sheet.
        .onOpenURL { url in
            if url.scheme == WidgetFile.scheme {
                let id = WidgetFile.huntID(from: url)
                if let id, let hunt = try? context.fetch(FetchDescriptor<Hunt>(predicate: #Predicate { $0.id == id })).first {
                    #if os(iOS)
                    OpenSheets.close { AppRouter.shared.open(hunt) }
                    #else
                    AppRouter.shared.open(hunt)
                    #endif
                }
                return
            }
            do {
                let plan = RoutePlan(file: try PlanImport.load(url: url))
                context.insert(plan)
                plan.linkOnlyProfiles(in: context)
                try? context.save()
                show(.hunts)
            } catch {
                importError = error.localizedDescription
            }
        }
        .alert("Can't Import", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }
}
