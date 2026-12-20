import SwiftData
import SwiftUI

@main
struct PokeTrackerApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [Hunt.self, CaughtRecord.self, RoutePlan.self, SyncMeta.self])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @State private var tab = 0
    @State private var importError: String?

    var body: some View {
        TabView(selection: $tab) {
            Tab("Hunts", systemImage: "scope", value: 0) { HuntsView() }
            Tab("Collection", systemImage: "sparkles", value: 1) { CollectionView() }
            Tab("Stats", systemImage: "chart.bar", value: 2) { StatsView() }
        }
        .task { DataMigration.runIfNeeded(context) }
        .updatePrompts()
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
