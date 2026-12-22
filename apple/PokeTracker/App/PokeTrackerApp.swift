import SwiftData
import SwiftUI

@main
struct PokeTrackerApp: App {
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

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    private let test: Bool
    @State private var sync: SyncService
    @State private var tab = 0
    @State private var importError: String?

    init(test: Bool) {
        self.test = test
        _sync = State(initialValue: SyncService(defaults: test ? AppData.testDefaults : .standard, test: test))
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Hunts", systemImage: "scope", value: 0) { HuntsView() }
            Tab("Collection", systemImage: "sparkles", value: 1) { CollectionView() }
            Tab("Dex", systemImage: "book.closed", value: 3) { DexView() }
            Tab("Stats", systemImage: "chart.bar", value: 2) { StatsView() }
        }
    }

    var body: some View {
        Group {
            if test {
                VStack(spacing: 0) {
                    TestModeStrip()
                    tabs
                }
            } else {
                tabs
            }
        }
        .environment(sync)
        .onDisappear { sync.setActive(false) }
        .onChange(of: phase, initial: true) { _, value in
            if value == .active {
                DataMigration.runIfNeeded(context, defaults: sync.defaults)
                PlanTargets.adopt(in: context)
                Trash.purge(context)
                SandwichTimer.expire(context)
                sync.configure(context)
                sync.setActive(true)
                Task { await DataUpdater.shared.checkDaily(defaults: sync.defaults) }
            } else if value == .background { sync.setActive(false) }
        }
        .modifier(PairPrompt(sync: sync, settings: false))
        .modifier(UndoBar())
        .onChange(of: AppRouter.shared.requests) { tab = 0 }
        .onChange(of: AppRouter.shared.visit?.id) { _, id in if id != nil { tab = 1 } }
        .achievementPrompts(sync.defaults)
        .updatePrompts()
        .modifier(AppThemeModifier())
        // A plan JSON opened from Files or the share sheet.
        .onOpenURL { url in
            do {
                let plan = RoutePlan(file: try PlanImport.load(url: url))
                context.insert(plan)
                plan.linkOnlyProfiles(in: context)
                try? context.save()
                tab = 0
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
