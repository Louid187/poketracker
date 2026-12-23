import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// A row of a plan with an ID that no other row of the whole list has: the Mac's lists show rows twice without it.
private struct PlanRowID: Identifiable {
    let id: String
    let index: Int

    static func list(_ indices: some Sequence<Int>, id: (Int) -> String) -> [PlanRowID] { indices.map { PlanRowID(id: id($0), index: $0) } }
}

/// One route plan: steps, stops, and a checkbox per Pokémon and task. Ticking a Dex Pokémon adds
/// it to the Normal collection; ticks follow the collection, so Pokémon caught elsewhere are ticked too.
struct PlanView: View {
    @Bindable var plan: RoutePlan
    /// The path of the screen's navigation stack, to open the boxes.
    @Binding var path: NavigationPath
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.planBeside) private var beside
    @Query private var allRecords: [CaughtRecord]
    @State private var removing: Int?
    @State private var choosingGame: PlanCatch?
    @State private var otherGameFor: PlanCatch?
    /// A tapped Pokémon whose earlier stage is waiting to evolve.
    @State private var evolving: (item: PlanItem, record: CaughtRecord)?
    @State private var otherGame: Game = .scarlet
    @State private var confirmDelete = false
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @State private var linked: GameProfile?
    /// Where each item is found, by its place in the plan.
    @State private var places: [PlanPlaces.Key: [EncounterPlace]] = [:]
    @State private var ticks = PlanTicks()
    @State private var showsCompleted = false
    /// How to take back what was just ticked here, by Pokémon.
    @State private var undos: [Int: TrashUndo.Added] = [:]
    private let store = EncounterStore.shared

    private var normalRecords: [CaughtRecord] { allRecords.filter { !$0.isShiny } }
    private var progress: PlanProgress {
        PlanProgress(file: plan.file, checked: plan.checked, caught: Set(normalRecords.map(\.currentPokemonID)))
    }

    var body: some View {
        let file = plan.file
        let progress = progress
        let done = progress.doneKeys
        let rows = PlanRows(progress: progress, done: done, ticks: ticks)
        List {
            Section { header(file: file, progress: progress) }
            profileSection(file)
            ForEach(PlanRowID.list(rows.steps) { "step-\($0)" }) { row in
                let i = row.index
                let step = file.steps[i]
                let (have, total) = progress.count(inStep: i)
                Section {
                    if let note = step.note { Text(note).font(.subheadline) }
                    ForEach(PlanRowID.list(rows.stops(step: i)) { "stop-\(i)-\($0)" }) { row in
                        stopRows(step.stops[row.index], step: i, stop: row.index, rows: rows, completed: false)
                    }
                } header: {
                    HStack {
                        Text(step.title)
                        Spacer()
                        if total > 0 { Text("\(have) / \(total)").monospacedDigit() }
                    }
                }
            }
            if !rows.completed.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showsCompleted) {
                        ForEach(rows.completedStops) { s in
                            stopRows(file.steps[s.step].stops[s.stop], step: s.step, stop: s.stop, rows: rows, completed: true)
                        }
                    } label: {
                        LabeledContent("Completed", value: "\(rows.completed.count)")
                    }
                }
            }
            Section {
                Button("Delete", role: .destructive) { confirmDelete = true }
                    .confirmationDialog("Delete this plan?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete", role: .destructive) {
                            Trash.delete([plan], in: context)
                            // Beside the Collection there is nothing to go back to.
                            if beside == nil { dismiss() }
                        }
                    }
            }
        }
        .themed()
        .onChange(of: done, initial: true) { _, done in
            withAnimation { ticks.update(done: done) }
            undos = undos.filter { progress.caught.contains($0.key) }
        }
        .task(id: ticks.next) {
            guard let next = ticks.next else { return }
            try? await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            withAnimation { ticks.settle(now: max(next, Date())) }
        }
        .task(id: plan.fileData) {
            // Shows what is there at once, then the rest as it downloads.
            let games = PlanPlaces.games(file)
            places = PlanPlaces.find(file, in: store.file)
            for g in games where store.file(g) == nil {
                await store.load(g)
                places = PlanPlaces.find(file, in: store.file)
            }
        }
        .alert(linkTitle, isPresented: Binding(get: { linked != nil }, set: { if !$0 { linked = nil } })) {
            Button("Add") {
                if let linked { loose(for: linked.game).forEach { $0.profileID = linked.id } }
                try? context.save()
            }
            Button("Not Now", role: .cancel) {}
        }
        .pageTitle(file.title)
        .navigationBarTitleDisplayMode(.inline)
        .tabBarHidden()
        .toolbar {
            if let beside, beside.plans.count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Plan", selection: Binding(get: { plan.id.uuidString }, set: { beside.chosen = $0 })) {
                            ForEach(beside.plans) { Text($0.file.title).tag($0.id.uuidString) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } label: {
                        Label("Plan", systemImage: "map")
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if let url = markdownFile(file: file, progress: progress) {
                        ShareLink(item: url) { Label("Export for Obsidian", systemImage: "doc.text") }
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog(choosingGame.map { "Where did you catch \(Pokedex.shared.name($0.pokemon))?" } ?? "",
                            isPresented: Binding(get: { choosingGame != nil }, set: { if !$0 { choosingGame = nil } }),
                            titleVisibility: .visible) {
            ForEach(file.gameChoices) { g in
                Button(g.name) {
                    if let c = choosingGame { record(c, in: g) }
                    choosingGame = nil
                }
            }
            Button("Other Game…") {
                otherGameFor = choosingGame
                choosingGame = nil
            }
        }
        .appSheet(isPresented: Binding(get: { otherGameFor != nil }, set: { if !$0 { otherGameFor = nil } })) {
            NavigationStack {
                Form { GamePicker(game: $otherGame) }
                    .themed()
                    .pageTitle(otherGameFor.map { Pokedex.shared.name($0.pokemon) } ?? "")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { otherGameFor = nil } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                if let id = otherGameFor { record(id, in: otherGame) }
                                otherGameFor = nil
                            }
                        }
                    }
            }
            .presentationDetents([.medium])
        }
        .confirmationDialog(evolvingTitle, isPresented: Binding(get: { evolving != nil }, set: { if !$0 { evolving = nil } }),
                            titleVisibility: .visible) {
            Button("Mark as Evolved") {
                if let evolving { evolve(evolving.record, to: evolving.item.pokemon) }
                evolving = nil
            }
            Button("Add New Catch") {
                let item = evolving?.item
                evolving = nil
                if let item { add(item) }
            }
        }
        .confirmationDialog(removalTitle, isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove from Collection", role: .destructive) {
                if let id = removing { remove(id) }
                removing = nil
            }
        }
    }

    private var evolvingTitle: String {
        evolving.map { "\(Pokedex.shared.name($0.record.currentPokemonID)) is waiting to become \(Pokedex.shared.name($0.item.pokemon))" } ?? ""
    }

    private var removalTitle: String {
        guard let id = removing else { return "" }
        return "Remove \(Pokedex.shared.name(id)) from your Normal collection?"
    }

    // MARK: Save files

    /// One picker per game of the plan that has a save file.
    @ViewBuilder private func profileSection(_ file: PlanFile) -> some View {
        let games = file.gameChoices.filter { g in profiles.contains { $0.game == g } }
        if !games.isEmpty {
            Section(games.count == 1 ? "" : "Profiles") {
                ForEach(games) { g in
                    ProfilePicker(game: g, profileID: Binding(get: { plan.profile(for: g, in: profiles)?.id }, set: { id in
                        plan.link(id, for: g, in: profiles)
                        try? context.save()
                        if let p = profiles.first(where: { $0.id == id }), !loose(for: g).isEmpty { linked = p }
                    }), title: games.count == 1 ? Text("Profile") : g.nameText)
                }
            }
        }
    }

    /// The plan's catches from a game that are in no save file yet.
    private func loose(for game: Game) -> [CaughtRecord] {
        let dex = progress.dexPokemon()
        return normalRecords.filter { $0.profileID == nil && $0.game == game && dex.contains($0.currentPokemonID) }
    }

    private var linkTitle: String {
        guard let linked else { return "" }
        let n = loose(for: linked.game).count
        return "Add \(n == 1 ? "1 catch" : "\(n) catches") from this plan to \(linked.displayName)?"
    }

    // MARK: Header

    private func header(file: PlanFile, progress: PlanProgress) -> some View {
        let (have, total) = progress.count()
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                (file.gameValue?.nameText ?? Text(file.game)).font(.headline)
                if let scope = file.scope { Text("· \(scope)").foregroundStyle(.secondary) }
                if file.gameChoices.count > 1 {
                    Text("+ \(file.gameChoices.dropFirst().namesText(separator: ", "))")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text("\(have) / \(total)").font(.title3.monospacedDigit().weight(.bold))
            }
            ProgressView(value: Double(have), total: Double(max(total, 1))).tint(.green)
            if let note = file.note { Text(note).font(.subheadline) }
            if let next = progress.nextStop {
                Label("Next: \(file.steps[next.step].stops[next.stop].title)", systemImage: "arrow.forward.circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            } else if total > 0 {
                Label("Plan complete", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: Stops

    @ViewBuilder
    private func stopRows(_ stop: PlanStop, step: Int, stop j: Int, rows: PlanRows, completed: Bool) -> some View {
        let progress = rows.progress
        let shown = { (key: String) in rows.completed.contains(key) == completed }
        let stopDone = progress.isDone(step: step, stop: j)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: stopDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(stopDone ? .green : .secondary)
                Text(stop.title).font(.headline)
                if stop.unverified { UnverifiedBadge() }
            }
            if let note = stop.note { Text(note).font(.subheadline) }
            if !stop.sources.isEmpty {
                HStack(spacing: 10) {
                    ForEach(stop.sources.indices, id: \.self) { k in
                        if let url = URL(string: stop.sources[k].url) {
                            Link(stop.sources[k].label, destination: url).font(.caption)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .modifier(JustDone(on: !completed && stopDone && !progress.keys(step: step, stop: j).isEmpty))
        let itemKey = { (k: Int) in PlanProgress.itemKey(step: step, stop: j, item: k) }
        ForEach(PlanRowID.list(stop.items.indices.filter { shown(itemKey($0)) }, id: { "item-" + itemKey($0) })) { row in
            let k = row.index
            let done = progress.isDone(stop.items[k], step: step, stop: j, index: k)
            itemRow(stop.items[k], step: step, stop: j, index: k, done: done)
                .modifier(JustDone(on: !completed && done))
        }
        let taskKey = { (k: Int) in RoutePlan.taskKey(step: step, stop: j, task: k) }
        ForEach(PlanRowID.list(stop.tasks.indices.filter { shown(taskKey($0)) }, id: { "task-" + taskKey($0) })) { row in
            let k = row.index, key = taskKey(k)
            let done = progress.checked.contains(key)
            CheckRow(done: done) {
                Text(stop.tasks[k])
            } toggle: {
                plan.toggle(key)
            }
            .modifier(JustDone(on: !completed && done))
        }
    }

    private func itemRow(_ item: PlanItem, step: Int, stop: Int, index: Int, done: Bool) -> some View {
        let waiting = done || item.isHelper ? nil : plan.evolving(to: item.pokemon, in: normalRecords)
        let stages = done || item.isHelper || waiting != nil ? [] : Pokedex.shared.earlierStages(of: item.pokemon)
        return itemCheck(item, step: step, stop: stop, index: index, done: done, waiting: waiting, stages: stages)
            .padding(.leading, 24)
    }

    /// Marks an earlier stage as caught for the item.
    @ViewBuilder private func stageMenu(_ item: PlanItem, _ stages: [PokemonEntry]) -> some View {
        if !stages.isEmpty {
            Menu {
                Section("Needs Evolution") {
                    ForEach(stages) { e in
                        Button("Caught \(e.displayName)") { add(item, as: e.id) }
                    }
                }
            } label: {
                Image(systemName: "arrow.triangle.branch").font(.title3).foregroundStyle(.orange)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Caught an Earlier Stage")
        }
    }

    private func itemCheck(_ item: PlanItem, step: Int, stop: Int, index: Int, done: Bool, waiting: CaughtRecord?,
                           stages: [PokemonEntry]) -> some View {
        CheckRow(done: done, accessory: stageMenu(item, stages), open: {
            let route = BoxPlaceRoute(item, plan: plan, profiles: profiles, open: beside?.profile)
            if let beside { beside.show(route) } else { path.append(route) }
        }) {
            HStack(spacing: 10) {
                SpriteView(id: item.pokemon, shiny: false, dimmed: !done)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(Pokedex.shared.name(item.pokemon))
                        if item.unverified == true { UnverifiedBadge() }
                    }
                    let gameLabel: String? = switch item.target {
                    case .planGame: nil
                    case .game(let g): g.name
                    case .unknown: "Other game"
                    }
                    let details = [item.isHelper ? "Helper" : item.action?.capitalized, gameLabel, item.note].compactMap { $0 }
                    if !details.isEmpty {
                        Text(details.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                    if let waiting {
                        Badge(text: "\(Pokedex.shared.name(waiting.currentPokemonID)) · Needs Evolution", color: .orange)
                    } else if !done || !ticks.isSettled(PlanProgress.itemKey(step: step, stop: stop, item: index)) {
                        ForEach(places[.init(step: step, stop: stop, item: index)] ?? []) { p in
                            EncounterLine(place: p, showsLocation: true)
                        }
                    }
                }
            }
        } toggle: {
            if item.isHelper {
                plan.toggle(RoutePlan.helperKey(step: step, stop: stop, item: index))
            } else if done {
                if ticks.due[PlanProgress.itemKey(step: step, stop: stop, item: index)] != nil,
                   let undo = undos.removeValue(forKey: item.pokemon) {
                    TrashUndo.shared.perform(undo)
                } else {
                    removing = item.pokemon
                }
            } else if let waiting {
                evolving = (item, waiting)
            } else {
                add(item)
            }
        }
    }

    // MARK: Actions

    /// Adds a plan's Pokémon, or the earlier stage that was caught for it.
    private func add(_ item: PlanItem, as stage: Int? = nil) {
        let new = PlanCatch(pokemon: stage ?? item.pokemon, becoming: stage == nil ? nil : item.pokemon)
        switch item.target {
        case .planGame: record(new, in: plan.file.gameValue ?? .scarlet)
        case .game(let g): record(new, in: g)
        case .unknown: choosingGame = new
        }
    }

    private func record(_ new: PlanCatch, in game: Game) {
        new.add(to: plan, game: game, profiles: profiles, in: context)
        if new.becoming == nil { undos[new.pokemon] = TrashUndo.shared.added }
    }

    private func evolve(_ record: CaughtRecord, to target: Int) {
        CatchActions.evolve(record, to: target, in: context)
        undos[target] = TrashUndo.shared.added
    }

    /// Removes the newest Normal record listed as this Pokémon, one from the plan's save files first.
    private func remove(_ id: Int) {
        let here = Set(plan.profileIDsRaw ?? [])
        let all = normalRecords.filter { $0.currentPokemonID == id }
        let mine = all.filter { $0.profileID.map(here.contains) == true }
        let newest = (mine.isEmpty ? all : mine).max { $0.date < $1.date }
        if let newest { Trash.delete([newest], in: context) }
    }

    private func markdownFile(file: PlanFile, progress: PlanProgress) -> URL? {
        let name = file.title.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).md")
        do {
            try PlanMarkdown.make(file, progress: progress).write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch { return nil }
    }
}

/// A Pokémon caught for a plan: the plan's own, or an earlier stage still to evolve.
@MainActor
struct PlanCatch {
    let pokemon: Int
    var becoming: Int?

    @discardableResult
    func add(to plan: RoutePlan, game: Game, profiles: [GameProfile], in context: ModelContext) -> CaughtRecord {
        let record = CaughtRecord(pokemonID: pokemon, isShiny: false, game: game, method: nil, needsEvolution: becoming != nil)
        record.profileID = plan.profile(for: game, in: profiles)?.id
        record.evolutionTargetID = becoming
        if let becoming { plan.checked.insert(RoutePlan.evolvingKey(becoming, record: record.id)) }
        CatchActions.add([record], in: context)
        return record
    }
}

/// A row that was just ticked: grey until it moves to Completed.
private struct JustDone: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content.grayscale(on ? 1 : 0).opacity(on ? 0.4 : 1)
    }
}

/// A row with a checkbox on the right.
struct CheckRow<Content: View, Accessory: View>: View {
    let done: Bool
    /// Sits beside the checkbox with its own tap.
    var accessory: Accessory
    /// What a tap on the content does; nil = checks it too.
    var open: (() -> Void)?
    @ViewBuilder var content: Content
    var toggle: () -> Void

    var body: some View {
        HStack {
            Button(action: open ?? toggle) {
                HStack {
                    content.foregroundStyle(.primary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            accessory
            Button(action: toggle) {
                Image(systemName: done ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(done ? Color.green : Color.secondary)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(done ? "Checked" : "Not Checked")
        }
        .buttonStyle(.plain)
    }
}

extension CheckRow where Accessory == EmptyView {
    init(done: Bool, @ViewBuilder content: () -> Content, toggle: @escaping () -> Void) {
        self.init(done: done, accessory: EmptyView(), content: content, toggle: toggle)
    }
}

struct UnverifiedBadge: View {
    var body: some View {
        Label("Unverified", systemImage: "exclamationmark.triangle.fill")
            .labelStyle(.iconOnly)
            .font(.caption)
            .foregroundStyle(.orange)
            .accessibilityLabel("Unverified")
    }
}

/// A plan in the Hunts list.
struct PlanRow: View {
    let plan: RoutePlan
    let caught: Set<Int>

    var body: some View {
        let file = plan.file
        let progress = PlanProgress(file: file, checked: plan.checked, caught: caught)
        let (have, total) = progress.count()
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "map").foregroundStyle(.tint)
                Text(file.title).font(.headline).lineLimit(1)
                Spacer()
                Text("\(have) / \(total)").font(.subheadline.monospacedDigit().weight(.semibold))
            }
            ProgressView(value: Double(have), total: Double(max(total, 1))).tint(.green)
            if let next = progress.nextStop {
                Text("Next: \(file.steps[next.step].stops[next.stop].title)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Import

enum PlanImport {
    enum Failure: LocalizedError {
        case notAPlan
        var errorDescription: String? { "This file isn't a PokeTracker plan." }
    }

    static func load(_ data: Data) throws -> PlanFile {
        // Agents sometimes wrap JSON in a Markdown code fence.
        var text = String(decoding: data, as: UTF8.self)
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") {
            text = String(text[start...end])
        }
        guard let file = try? JSONDecoder().decode(PlanFile.self, from: Data(text.utf8)),
              !file.steps.isEmpty, file.gameValue != nil
        else { throw Failure.notAPlan }
        return file
    }

    static func load(url: URL) throws -> PlanFile {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        return try load(Data(contentsOf: url))
    }
}

// MARK: - Plan request

struct PlanRequestView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var game: Game = .scarlet
    @State private var generations: Set<Int> = []
    @State private var includeForms = false
    @State private var allowed: Set<Game> = []
    @State private var copied = false

    private var caught: Set<Int> { Set(allRecords.filter { !$0.isShiny }.map(\.currentPokemonID)) }

    private var request: PlanRequest {
        PlanRequest.make(game: game, generations: generations, includeForms: includeForms, caught: caught,
                         allowed: Game.allCases.filter { allowed.contains($0) && $0 != game })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    GamePicker(game: $game)
                    NavigationLink {
                        AllowedGamesView(main: game, allowed: $allowed)
                    } label: {
                        LabeledContent("Also Allowed", value: allowedSummary)
                    }
                }
                Section("Generations") {
                    ForEach(1...9, id: \.self) { gen in
                        Toggle("Generation \(gen)", isOn: Binding(
                            get: { generations.contains(gen) },
                            set: { if $0 { generations.insert(gen) } else { generations.remove(gen) } }))
                    }
                    Toggle("Include Forms", isOn: $includeForms)
                }
                Section {
                    LabeledContent("Missing", value: "\(request.missing.count)")
                    LabeledContent("Owned", value: "\(request.owned.count)")
                }
                Section {
                    if let url = requestFile() {
                        ShareLink(item: url) { Label("Share Request", systemImage: "square.and.arrow.up") }
                    }
                    Button {
                        if let data = try? request.data() { Platform.copy(String(decoding: data, as: UTF8.self)) }
                        copied = true
                    } label: {
                        Label(copied ? "Copied" : "Copy Request", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                }
                .disabled(generations.isEmpty)
            }
            .themed()
            .pageTitle("Plan Request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear {
                game = Game(rawValue: lastGameRaw) ?? .scarlet
                if generations.isEmpty { generations = Set(1...game.generation) }
                if allowed.isEmpty { allowed = Set(game.counterparts) }
            }
            .onChange(of: game) { _, g in
                allowed = Set(g.counterparts)
                copied = false
            }
            .onChange(of: allowed) { copied = false }
            .onChange(of: generations) { copied = false }
        }
    }

    private var allowedSummary: String {
        let names = Game.allCases.filter { allowed.contains($0) && $0 != game }.map(\.name)
        return names.isEmpty ? "None" : names.joined(separator: ", ")
    }

    private func requestFile() -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Plan Request - \(game.name) \(request.scope).json")
        do {
            try request.data().write(to: url)
            return url
        } catch { return nil }
    }
}

// MARK: - Paste

/// Paste a plan copied from a chat: the system Paste button (no permission prompt) or the text box.
struct PlanPasteView: View {
    var onImport: (PlanFile) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PasteButton(payloadType: String.self) { strings in
                        text = strings.joined(separator: "\n")
                        load()
                    }
                }
                Section("Plan JSON") {
                    TextEditor(text: $text)
                        .font(.caption.monospaced())
                        .frame(minHeight: 200)
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            .keyboardDismissable()
            .themed()
            .pageTitle("Paste Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") { load() }.disabled(text.isEmpty)
                }
            }
        }
    }

    private func load() {
        do {
            let file = try PlanImport.load(Data(text.utf8))
            dismiss()
            onImport(file)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Other games a plan may use, grouped by generation.
struct AllowedGamesView: View {
    let main: Game
    @Binding var allowed: Set<Game>

    var body: some View {
        List {
            ForEach(Game.byGeneration, id: \.generation) { group in
                Section("Generation \(group.generation)") {
                    ForEach(group.games.filter { $0 != main }) { g in
                        Button {
                            if allowed.contains(g) { allowed.remove(g) } else { allowed.insert(g) }
                        } label: {
                            HStack {
                                g.nameText
                                Spacer()
                                if allowed.contains(g) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                }
            }
        }
        .themed()
        .pageTitle("Also Allowed")
        .navigationBarTitleDisplayMode(.inline)
    }
}
