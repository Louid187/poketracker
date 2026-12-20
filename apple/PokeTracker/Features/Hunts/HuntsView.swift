import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct HuntsView: View {
    @Query(filter: #Predicate<Hunt> { $0.completedAt == nil }, sort: \Hunt.startedAt, order: .reverse)
    private var open: [Hunt]
    @Query(filter: #Predicate<Hunt> { $0.completedAt != nil }, sort: \Hunt.completedAt, order: .reverse)
    private var completed: [Hunt]
    @Query(sort: \RoutePlan.importedAt, order: .reverse) private var plans: [RoutePlan]
    @Query private var allRecords: [CaughtRecord]
    @Environment(\.modelContext) private var context
    @State private var showingNew = false
    @State private var showingSettings = false
    @State private var showingRequest = false
    @State private var importingPlan = false
    @State private var showingPaste = false
    @State private var importError: String?
    @State private var path = NavigationPath()

    private var active: [Hunt] { open.filter { !$0.isOnHold } }
    private var onHold: [Hunt] { open.filter(\.isOnHold) }
    private var caught: Set<Int> { Set(allRecords.filter { !$0.isShiny }.map(\.currentPokemonID)) }

    var body: some View {
        let caught = caught
        let planState = plans.map { ($0, PlanProgress(file: $0.file, checked: $0.checked, caught: caught).isComplete) }
        let openPlans = planState.filter { !$0.1 }.map(\.0)
        let donePlans = planState.filter { $0.1 }.map(\.0)
        NavigationStack(path: $path) {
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
                if !active.isEmpty {
                    Section("Active") {
                        ForEach(active) { hunt in
                            NavigationLink(value: hunt) { HuntRow(hunt: hunt) }
                                .swipeActions(edge: .leading) { holdButton(hunt) }
                        }
                    }
                }
                if !openPlans.isEmpty {
                    Section("Plans") {
                        ForEach(openPlans) { plan in
                            NavigationLink(value: plan) { PlanRow(plan: plan, caught: caught) }
                        }
                    }
                }
                if !completed.isEmpty || !donePlans.isEmpty {
                    Section("Completed") {
                        ForEach(donePlans) { plan in
                            NavigationLink(value: plan) { PlanRow(plan: plan, caught: caught) }
                        }
                        ForEach(completed) { hunt in
                            NavigationLink(value: hunt) { HuntRow(hunt: hunt) }
                        }
                    }
                }
                if !onHold.isEmpty {
                    Section("On Hold") {
                        ForEach(onHold) { hunt in
                            NavigationLink(value: hunt) { HuntRow(hunt: hunt).opacity(0.45) }
                                .swipeActions(edge: .leading) { holdButton(hunt) }
                        }
                    }
                }
            }
            .navigationTitle("Hunts")
            .navigationDestination(for: Hunt.self) { HuntCounterView(hunt: $0) }
            .navigationDestination(for: RoutePlan.self) { PlanView(plan: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showingSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("New Hunt", systemImage: "scope") { showingNew = true }
                        Divider()
                        Button("Paste Plan", systemImage: "doc.on.clipboard") { showingPaste = true }
                        Button("Import Plan File", systemImage: "square.and.arrow.down") { importingPlan = true }
                        Button("Plan Request", systemImage: "square.and.arrow.up") { showingRequest = true }
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .sheet(isPresented: $showingRequest) { PlanRequestView() }
            .sheet(isPresented: $showingPaste) {
                PlanPasteView { file in
                    let plan = RoutePlan(file: file)
                    context.insert(plan)
                    try? context.save()
                    path.append(plan)
                }
            }
            .sheet(isPresented: $showingNew) {
                NewHuntView { hunt in path.append(hunt) }
            }
            .fileImporter(isPresented: $importingPlan, allowedContentTypes: [.json, .plainText]) { result in
                do {
                    let plan = RoutePlan(file: try PlanImport.load(url: try result.get()))
                    context.insert(plan)
                    try? context.save()
                    path.append(plan)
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

struct HuntRow: View {
    let hunt: Hunt

    var body: some View {
        HStack(spacing: 12) {
            SpriteView(id: hunt.pokemonID)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(hunt.title).font(.headline).lineLimit(1)
                Text((hunt.isArea ? "Area · \(hunt.slots.count) Pokémon · " : "")
                     + "\(hunt.game.name) · \(hunt.method.name(in: hunt.game))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Format.number(hunt.encounters))
                    .font(.title3.monospacedDigit().weight(.semibold))
                if hunt.isActive {
                    Text(hunt.odds.label)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: "sparkles").foregroundStyle(.yellow)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
