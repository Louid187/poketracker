import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// A row of a plan with an ID that no other row of the whole list has: the Mac's lists show rows twice without it.
private struct PlanRowID: Identifiable {
    let id: String
    let index: Int

    static func list(_ indices: some Sequence<Int>, id: (Int) -> String) -> [PlanRowID] { indices.map { PlanRowID(id: id($0), index: $0) } }
}

/// One step of a plan, on its own page.
struct PlanStepRoute: Hashable {
    let plan: RoutePlan
    let step: Int
}

/// One route plan: steps, stops, and a checkbox per Pokémon and task. Ticking a Dex Pokémon adds
/// it to the Normal collection; ticks follow the collection, so Pokémon caught elsewhere are ticked too.
/// Two looks (user, 2026-12-24): the whole route as a line, or the next stop with the steps below, each with its own line.
struct PlanView: View {
    @Bindable var plan: RoutePlan
    /// Only this step; nil = the whole plan.
    var step: Int?
    /// Goes back to the plan where the step isn't a page of its own.
    var close: (() -> Void)?
    /// The path of the screen's navigation stack, to open the boxes.
    @Binding var path: NavigationPath
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.planBeside) private var beside
    @Query private var allRecords: [CaughtRecord]
    @State private var removing: Int?
    @State private var choosingGame: PlanCatch?
    /// The row the open question belongs to, so it shows right there.
    @State private var asking: String?
    @State private var otherGameFor: PlanCatch?
    /// A tapped Pokémon whose earlier stage is waiting to evolve.
    @State private var evolving: (item: PlanItem, record: CaughtRecord)?
    @State private var confirmDelete = false
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @State private var linked: GameProfile?
    /// Where each item is found, by its place in the plan.
    @State private var places: [PlanPlaces.Key: [EncounterPlace]] = [:]
    @AppStorage("planLine") private var isLine = false
    /// Stops opened or closed by hand; otherwise the next one is open.
    @State private var opened: [PlanRows.Stop: Bool] = [:]
    /// Steps whose finished stops are unfolded.
    @State private var unfolded: Set<Int> = []
    /// The step shown in place of the plan beside the Collection.
    @State private var inside: Int?
    @State private var editing = false
    /// How to take back what was just ticked here, by Pokémon. After 10 seconds a tap asks first.
    @State private var undos: [Int: (added: TrashUndo.Added?, until: Date)] = [:]
    private let store = EncounterStore.shared

    private var normalRecords: [CaughtRecord] { allRecords.filter { !$0.isShiny } }
    private var progress: PlanProgress {
        PlanProgress(file: plan.file, checked: plan.checked, caught: Set(normalRecords.map(\.currentPokemonID)))
    }

    var body: some View {
        if editing {
            PlanEditor(plan: plan) { withAnimation(.snappy) { editing = false } }
        } else if let inside {
            PlanView(plan: plan, step: inside, close: { self.inside = nil }, path: $path).id(inside)
        } else {
            page
        }
    }

    private var page: some View {
        let file = plan.file
        let progress = progress
        let done = progress.doneKeys
        let rows = PlanRows(progress: progress, done: done)
        return OpenPage(title: step.map { file.steps[$0].name } ?? file.title, types: Self.types(file)) {
            header(file: file, progress: progress)
        } content: {
            Color.clear.frame(height: 14)
            if let step {
                if let note = file.steps[step].note { noteText(note).padding(.bottom, 10) }
                line(step: step, rows: rows)
            } else if let note = file.note {
                noteText(note).padding(.bottom, 12)
            }
            if step != nil {
                EmptyView()
            } else if isLine {
                ForEach(PlanRowID.list(file.steps.indices) { "step-\($0)" }) { row in
                    stepHeading(row.index, rows: rows)
                    line(step: row.index, rows: rows)
                }
            } else {
                nextCard(rows)
                DexHeading(title: Text("Steps"))
                VStack(spacing: 10) {
                    ForEach(PlanRowID.list(file.steps.indices) { "card-\($0)" }) { stepCard($0.index, rows: rows) }
                }
            }
            if step == nil { footer(file) }
        } actions: {
            if let close { Button("Back", systemImage: "chevron.left", action: close) }
            if step == nil {
                Button(isLine ? "Steps" : "Route Line", systemImage: isLine ? "rectangle.grid.1x2" : "point.topleft.down.to.point.bottomright.curvepath") {
                    withAnimation(.snappy) { isLine.toggle() }
                }
                if let beside, beside.plans.count > 1 {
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
                Button("Edit Plan", systemImage: "pencil") { edit() }
                Menu {
                    if let url = markdownFile(file: file, progress: progress) {
                        ShareLink(item: url) { Label("Export for Obsidian", systemImage: "doc.text") }
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        }
        .animation(.snappy, value: done)
        // A new plan without stops starts here.
        .onAppear { if step == nil, file.steps.allSatisfy(\.stops.isEmpty) { edit() } }
        .onChange(of: done) {
            undos = undos.filter { progress.caught.contains($0.key) }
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
        .tabBarHidden()
        .appSheet(isPresented: Binding(get: { otherGameFor != nil }, set: { if !$0 { otherGameFor = nil } })) {
            if let new = otherGameFor {
                OtherGamePage(pokemonID: new.pokemon) { game in
                    if let game { record(new, in: game) }
                    otherGameFor = nil
                }
            }
        }
    }

    private func edit() {
        // Which stops are open goes by their place in the plan.
        opened = [:]
        unfolded = []
        editing = true
    }

    /// What a tap on this row's checkbox can ask.
    private func questions(_ row: some View, key: String) -> some View {
        row
            .confirmationDialog(choosingGame.map { "Where did you catch \(Pokedex.shared.name($0.pokemon))?" } ?? "",
                                isPresented: Binding(get: { choosingGame != nil && asking == key }, set: { if !$0 { choosingGame = nil } }),
                                titleVisibility: .visible) {
                ForEach(plan.file.gameChoices) { g in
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
            .confirmationDialog(evolvingTitle, isPresented: Binding(get: { evolving != nil && asking == key }, set: { if !$0 { evolving = nil } }),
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
            .confirmationDialog(removalTitle, isPresented: Binding(get: { removing != nil && asking == key }, set: { if !$0 { removing = nil } }),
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

    /// One picker per game of the plan that has a save file, and Delete.
    @ViewBuilder private func footer(_ file: PlanFile) -> some View {
        let games = file.gameChoices.filter { g in profiles.contains { $0.game == g } }
        if !games.isEmpty {
            DexHeading(title: Text(games.count == 1 ? "Save File" : "Save Files")).padding(.top, 10)
            VStack(spacing: 0) {
                ForEach(games) { g in
                    HStack {
                        g.nameText.font(.headline)
                        Spacer()
                        ProfilePicker(game: g, profileID: Binding(get: { plan.profile(for: g, in: profiles)?.id }, set: { id in
                            plan.link(id, for: g, in: profiles)
                            try? context.save()
                            if let p = profiles.first(where: { $0.id == id }), !loose(for: g).isEmpty { linked = p }
                        }))
                        .labelsHidden()
                    }
                    .openRow()
                }
            }
        }
        Button { confirmDelete = true } label: {
            OpenFact(title: "Delete") { Image(systemName: "trash") }.foregroundStyle(.red)
        }
        .buttonStyle(OpenRowStyle())
        .padding(.top, 14)
        .confirmationDialog("Delete this plan?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Trash.delete([plan], in: context)
                // Beside the Collection there is nothing to go back to.
                if beside == nil { dismiss() }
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

    /// The colors of the plan's game.
    static func types(_ file: PlanFile) -> [String] {
        file.gameValue?.mascot.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]
    }

    private func header(file: PlanFile, progress: PlanProgress) -> some View {
        let (have, total) = progress.shownCount(inStep: step)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    if let step {
                        Text(file.title).font(.headline).opacity(0.75).lineLimit(1)
                        OpenTitle(file.steps[step].name)
                    } else {
                        Text(["Route Plan", file.scope].compactMap { $0 }.joined(separator: " · ")).font(.headline).opacity(0.75)
                        Text(file.title).font(file.title.count > 20 ? .title.bold() : .largeTitle.bold()).lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    }
                }
                Spacer(minLength: 0)
                if let game = file.gameValue { GameImage(game: game).frame(width: 112, height: 100) }
            }
            if step == nil {
                WrapLayout(spacing: 6) {
                    if file.gameChoices.isEmpty { OpenChip { Text(file.game) } }
                    ForEach(file.gameChoices) { g in OpenChip { g.nameText } }
                }
            }
            HStack(spacing: 12) {
                Text("\(have) / \(total)").font(.title2.weight(.heavy).monospacedDigit()).fixedSize()
                OpenBar(share: Double(have) / Double(max(total, 1)), color: Color.ink, height: 10)
            }
        }
        .padding(.bottom, 34)
    }

    private func noteText(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The next stop and the steps

    @ViewBuilder private func nextCard(_ rows: PlanRows) -> some View {
        if let next = rows.next() {
            let stop = plan.file.steps[next.step].stops[next.stop]
            VStack(alignment: .leading, spacing: 8) {
                Text("Next Stop").font(.caption.bold()).foregroundStyle(Color.gold)
                HStack(spacing: 6) {
                    Text(Terms.place(stop.title)).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    if stop.unverified { UnverifiedBadge() }
                }
                stopContent(next, rows: rows)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.box(0.1), in: .rect(cornerRadius: 22))
        } else if rows.isComplete {
            Label("Plan complete", systemImage: "checkmark.seal.fill").font(.title2.bold()).foregroundStyle(.green)
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.box(0.1), in: .rect(cornerRadius: 22))
        }
    }

    private func stepCard(_ i: Int, rows: PlanRows) -> some View {
        let step = plan.file.steps[i]
        let (have, total) = rows.progress.shownCount(inStep: i)
        let finished = rows.isFinished(step: i)
        return Button {
            if beside != nil { inside = i } else { path.append(PlanStepRoute(plan: plan, step: i)) }
        } label: {
            HStack(spacing: 12) {
                let items = step.stops.flatMap(\.items)
                if let id = (items.last { !$0.isHelper } ?? items.last)?.pokemon {
                    SpriteView(id: id, shiny: false).frame(width: 58, height: 58)
                } else {
                    Image(systemName: "checklist").font(.title2).foregroundStyle(.secondary).frame(width: 58, height: 58).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(step.name).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                    OpenBar(share: Double(have) / Double(max(total, 1)), color: finished ? .green : Color.ink.opacity(0.85), height: 7)
                    Text(step.stops.count == 1 ? "1 stop" : "\(step.stops.count) stops").font(.caption).foregroundStyle(.secondary)
                }
                if total > 0 { Text("\(have) / \(total)").font(.headline.monospacedDigit()).fixedSize() }
                OpenArrow()
            }
            .padding(10)
            .frame(minHeight: 78)
            .background(Color.box(0.08), in: .rect(cornerRadius: 18))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
    }

    // MARK: The line

    @ViewBuilder private func stepHeading(_ i: Int, rows: PlanRows) -> some View {
        let step = plan.file.steps[i]
        let (have, total) = rows.progress.shownCount(inStep: i)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(step.name).font(.title2.bold())
            if rows.isFinished(step: i) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Completed") }
            Spacer(minLength: 0)
            if total > 0 { Text("\(have) / \(total)").font(.headline.monospacedDigit()).foregroundStyle(.secondary).fixedSize() }
        }
        .padding(.top, i == 0 ? 0 : 18).padding(.bottom, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        if let note = step.note { noteText(note).padding(.bottom, 10) }
    }

    @ViewBuilder private func line(step i: Int, rows: PlanRows) -> some View {
        let stops = plan.file.steps[i].stops
        // A finished step on its own page shows everything.
        let foldable = step != nil && rows.isFinished(step: i) ? [] : rows.folded(step: i)
        let isUnfolded = unfolded.contains(i)
        let folded = isUnfolded ? [] : foldable
        let shown = stops.indices.filter { !folded.contains($0) }
        let next = step == nil ? rows.next() : rows.next(in: i)
        if !foldable.isEmpty {
            Button { withAnimation(.snappy) { unfolded.formSymmetricDifference([i]) } } label: {
                HStack {
                    Text("\(foldable.count) Completed").font(.headline).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: isUnfolded ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
                .frame(minHeight: 32)
            }
            .buttonStyle(OpenRowStyle())
            .modifier(OnLine(color: .green, first: true, last: shown.isEmpty))
        }
        ForEach(PlanRowID.list(shown) { "stop-\(i)-\($0)" }) { row in
            let id = PlanRows.Stop(step: i, stop: row.index)
            stopRow(id, rows: rows, isNext: id == next)
                .modifier(OnLine(color: rows.isFinished(id) ? .green : id == next ? .gold : Color(white: 0.45),
                                 first: foldable.isEmpty && row.index == shown.first, last: row.index == shown.last))
        }
    }

    private func stopRow(_ id: PlanRows.Stop, rows: PlanRows, isNext: Bool) -> some View {
        let stop = plan.file.steps[id.step].stops[id.stop]
        let isOpen = opened[id] ?? isNext
        let keys = rows.progress.keys(step: id.step, stop: id.stop)
        let finished = rows.isFinished(id)
        return VStack(alignment: .leading, spacing: 4) {
            Button { withAnimation(.snappy) { opened[id] = !isOpen } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Terms.place(stop.title)).font(isOpen ? .title2.bold() : .headline).multilineTextAlignment(.leading)
                        if stop.unverified { UnverifiedBadge() }
                        if isNext { Text("Next").font(.caption.bold()).foregroundStyle(Color.gold) }
                        Spacer(minLength: 0)
                        if !keys.isEmpty {
                            Text("\(keys.count(where: rows.done.contains)) / \(keys.count)")
                                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).fixedSize()
                        }
                    }
                    .frame(minHeight: 32)
                    if !isOpen, !stop.items.isEmpty {
                        WrapLayout(spacing: 0) {
                            ForEach(stop.items.indices, id: \.self) { k in
                                SpriteView(id: stop.items[k].pokemon, shiny: false,
                                           dimmed: !rows.done.contains(PlanProgress.itemKey(step: id.step, stop: id.stop, item: k)))
                                    .frame(width: 46, height: 46)
                            }
                        }
                    }
                }
                .opacity(finished && !isOpen ? 0.55 : 1)
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityValue(isOpen ? "Open" : finished ? "Completed" : "")
            if isOpen { stopContent(id, rows: rows) }
        }
    }

    // MARK: Stops

    /// A stop's note, sources, Pokémon and tasks.
    @ViewBuilder private func stopContent(_ id: PlanRows.Stop, rows: PlanRows) -> some View {
        let stop = plan.file.steps[id.step].stops[id.stop]
        if let note = stop.note { noteText(note) }
        if !stop.sources.isEmpty {
            WrapLayout(spacing: 12) {
                ForEach(stop.sources.indices, id: \.self) { k in
                    if let url = URL(string: stop.sources[k].url) {
                        Link(stop.sources[k].label, destination: url).font(.caption.weight(.semibold)).tint(Color.gold)
                    }
                }
            }
        }
        VStack(spacing: 2) {
            ForEach(stop.items.indices, id: \.self) { k in
                itemRow(stop.items[k], step: id.step, stop: id.stop, index: k,
                        done: rows.done.contains(PlanProgress.itemKey(step: id.step, stop: id.stop, item: k)))
            }
        }
        VStack(spacing: 2) {
            ForEach(stop.tasks.indices, id: \.self) { k in
                let key = RoutePlan.taskKey(step: id.step, stop: id.stop, task: k)
                let done = rows.done.contains(key)
                CheckRow(done: done) {
                    Text(stop.tasks[k]).font(.headline).multilineTextAlignment(.leading).padding(.vertical, 6)
                } toggle: {
                    plan.toggle(key)
                }
            }
        }
    }

    private func itemRow(_ item: PlanItem, step: Int, stop: Int, index: Int, done: Bool) -> some View {
        let waiting = done || item.isHelper ? nil : plan.evolving(to: item.pokemon, in: normalRecords)
        let stages = done || item.isHelper || waiting != nil ? [] : Pokedex.shared.earlierStages(of: item.pokemon)
        let key = PlanProgress.itemKey(step: step, stop: stop, item: index)
        return questions(itemCheck(item, step: step, stop: stop, index: index, done: done, waiting: waiting, stages: stages), key: key)
    }

    /// Marks an earlier stage as caught for the item.
    @ViewBuilder private func stageMenu(_ item: PlanItem, _ stages: [PokemonEntry], key: String) -> some View {
        if !stages.isEmpty {
            Menu {
                Section("Needs Evolution") {
                    ForEach(stages) { e in
                        Button("Caught \(e.displayName)") {
                            asking = key
                            add(item, as: e.id)
                        }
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
        let key = PlanProgress.itemKey(step: step, stop: stop, item: index)
        return CheckRow(done: done, accessory: stageMenu(item, stages, key: key), open: {
            let route = BoxPlaceRoute(item, plan: plan, profiles: profiles, open: beside?.profile)
            if let beside { beside.show(route) } else { path.append(route) }
        }) {
            let found = waiting == nil ? places[.init(step: step, stop: stop, item: index)] ?? [] : []
            HStack(spacing: 8) {
                SpriteView(id: item.pokemon, shiny: false, dimmed: !done).frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(Pokedex.shared.name(item.pokemon)).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                        if item.unverified == true { UnverifiedBadge() }
                    }
                    if let details = Self.details(item, found: !found.isEmpty) { details.font(.caption).foregroundStyle(.secondary) }
                    if let waiting {
                        Badge(text: "\(Pokedex.shared.name(waiting.currentPokemonID)) · Needs Evolution", color: .orange)
                    }
                    ForEach(found) { PlanPlaceLine(place: $0, stop: plan.file.steps[step].stops[stop].title, alone: found.count == 1) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if found.count == 1, let rate = found[0].rate ?? found[0].best?.rate {
                    Text(PokemonPageView.rateText(rate)).font(.title3.bold().monospacedDigit()).fixedSize()
                }
            }
        } toggle: {
            asking = key
            if item.isHelper {
                plan.toggle(RoutePlan.helperKey(step: step, stop: stop, item: index))
            } else if done {
                if let last = undos.removeValue(forKey: item.pokemon), last.until > Date(), let undo = last.added {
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

    /// What the plan says about a Pokémon. "Catch" is left out where the way to catch it stands below.
    private static func details(_ item: PlanItem, found: Bool) -> Text? {
        var parts: [Text] = []
        if item.isHelper {
            parts.append(Text("Helper"))
        } else if let action = item.action, !(found && action.lowercased() == "catch") {
            parts.append(Text(action.capitalized))
        }
        switch item.target {
        case .planGame: break
        case .game(let g): parts.append(g.nameText)
        case .unknown: parts.append(Text("Other game"))
        }
        if let note = item.note { parts.append(Text(note)) }
        guard let first = parts.first else { return nil }
        return parts.dropFirst().reduce(first) { Text("\($0) · \($1)") }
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
        if new.becoming == nil { undos[new.pokemon] = (TrashUndo.shared.added, Date() + 10) }
    }

    private func evolve(_ record: CaughtRecord, to target: Int) {
        CatchActions.evolve(record, to: target, in: context)
        undos[target] = (TrashUndo.shared.added, Date() + 10)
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

/// A place of a plan's Pokémon. The only one has its rate big beside it.
private struct PlanPlaceLine: View {
    let place: EncounterPlace
    /// The stop's title: the location is named only when it is another one.
    let stop: String
    let alone: Bool

    var body: some View {
        let location = PlanPlaces.StopName(stop).matches(place) ? "" : Terms.place(place.location)
        let here = [location, place.area, place.method, place.levels.replacingOccurrences(of: " ", with: "\u{a0}")] + place.conditions + (place.rate == nil ? place.best?.conditions ?? [] : [])
        VStack(alignment: .leading, spacing: 1) {
            line(here, rate: alone ? nil : place.rate ?? place.best?.rate)
            if let best = place.best, place.rate != nil {
                let text = "Best: " + best.conditions.joined(separator: " · ")
                line(alone ? [text, PokemonPageView.rateText(best.rate)] : [text], rate: alone ? nil : best.rate)
            }
        }
        .font(.caption).foregroundStyle(.secondary)
    }

    private func line(_ parts: [String], rate: Double?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(parts.filter { !$0.isEmpty }.joined(separator: " · "))
            if let rate { Spacer(minLength: 0); Text(PokemonPageView.rateText(rate)).fontWeight(.semibold).monospacedDigit().fixedSize() }
        }
    }
}

/// A row on the route's line, with its dot.
private struct OnLine: ViewModifier {
    let color: Color
    let first: Bool
    let last: Bool

    func body(content: Content) -> some View {
        content
            .padding(.leading, 30).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .topLeading) {
                Rectangle().fill(first && last ? .clear : Color.track(0.25)).frame(width: 3)
                    .frame(maxHeight: last ? 16 : .infinity)
                    .padding(.top, first ? 16 : 0)
                    .padding(.leading, 6.5)
            }
            .overlay(alignment: .topLeading) {
                Circle().fill(color).frame(width: 16, height: 16).padding(.top, 8).allowsHitTesting(false).accessibilityHidden(true)
            }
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
                HStack(spacing: 0) {
                    content.foregroundStyle(.primary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            accessory
            Button(action: toggle) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 26))
                    .foregroundStyle(done ? Color.green : Color.ink.opacity(0.4))
                    .frame(width: 38, height: 40, alignment: .trailing)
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
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(file.title).font(.headline)
                Spacer(minLength: 0)
                Text("\(have) / \(total)").font(.headline.monospacedDigit()).layoutPriority(1)
            }
            OpenBar(share: Double(have) / Double(max(total, 1)), color: AppLook.shared.colored ? .white : .green, height: 7)
            if let next = progress.nextStop {
                let stop = file.steps[next.step].stops[next.stop]
                let open = stop.items.indices.filter { !progress.isDone(stop.items[$0], step: next.step, stop: next.stop, index: $0) }.prefix(3)
                HStack(spacing: 2) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Next").font(.caption.bold()).opacity(0.75)
                        Text(stop.title).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.75)
                    }
                    Spacer(minLength: 4)
                    ForEach(Array(open), id: \.self) { SpriteView(id: stop.items[$0].pokemon, shiny: false).frame(width: 44, height: 44) }
                }
            }
        }
        .lineLimit(1)
        .foregroundStyle(Color.ink)
        .padding(14)
        .background { TypeFill(pokemonID: file.gameValue?.mascot ?? 0) }
        .clipShape(.rect(cornerRadius: 18))
        #if os(iOS)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 18))
        #endif
        .accessibilityElement(children: .combine)
    }
}

/// Every game, for a Pokémon caught in one the plan doesn't use. A tap adds it.
private struct OtherGamePage: View {
    let pokemonID: Int
    /// nil = closed without a choice.
    let choose: (Game?) -> Void

    var body: some View {
        NavigationStack {
            OpenPage(title: Pokedex.shared.name(pokemonID), types: Pokedex.shared.entry(pokemonID)?.types ?? ["normal"]) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Where did you catch").font(.title3.bold())
                        OpenTitle("\(Pokedex.shared.name(pokemonID))?")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SpriteView(id: pokemonID, shiny: false).frame(width: 104, height: 104)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 6)
                ForEach(Game.byGeneration, id: \.generation) { group in
                    DexHeading(title: Text("Generation \(group.generation)"))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(group.games) { g in MascotTile(game: g, on: nil) { choose(g) }.frame(height: 104) }
                    }
                }
            } actions: {
                Button("Cancel", systemImage: "xmark") { choose(nil) }
            }
        }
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
