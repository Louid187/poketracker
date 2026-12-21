import SwiftData
import SwiftUI

@main
struct PokeTrackerApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if NSClassFromString("XCTestCase") == nil { RootView() }
            #else
            RootView()
            #endif
        }
        .modelContainer(for: [Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, HuntDay.self, TrashItem.self, SyncMeta.self])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @State private var sync = SyncService()
    @State private var tab = 0
    @State private var importError: String?

    var body: some View {
        TabView(selection: $tab) {
            Tab("Hunts", systemImage: "scope", value: 0) { HuntsView() }
            Tab("Collection", systemImage: "sparkles", value: 1) { CollectionView() }
            Tab("Dex", systemImage: "book.closed", value: 3) { DexView() }
            Tab("Stats", systemImage: "chart.bar", value: 2) { StatsView() }
        }
        .environment(sync)
        .onChange(of: phase, initial: true) { _, value in
            if value == .active {
                DataMigration.runIfNeeded(context)
                Trash.purge(context)
                sync.configure(context)
                sync.setActive(true)
            } else if value == .background { sync.setActive(false) }
        }
        .modifier(PairPrompt(sync: sync, settings: false))
        .modifier(UndoBar())
        .achievementPrompts()
        .updatePrompts()
        .modifier(AppThemeModifier())
        // A plan JSON opened from Files or the share sheet.
        .onOpenURL { url in
            do {
                context.insert(RoutePlan(file: try PlanImport.load(url: url)))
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
