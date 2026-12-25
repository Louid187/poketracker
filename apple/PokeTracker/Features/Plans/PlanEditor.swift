import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Changes a plan right on its page: names, stops, Pokémon, tasks and their order (0.9.4, user: idea 1).
struct PlanEditor: View {
    let plan: RoutePlan
    let done: () -> Void
    @Environment(\.modelContext) private var context
    @Query private var allRecords: [CaughtRecord]
    @State private var draft: PlanDraft
    private let start: PlanDraft
    @State private var dragged: Dragged?
    @State private var sheet: Sheet?
    @State private var removingStep: UUID?
    @State private var spots: [PlanSpot]?
    /// Longer plans start with their stops folded, so they are easy to move.
    @State private var open: Set<UUID>
    /// Stops whose note was just added, so it stays while it is empty.
    @State private var noted: Set<UUID> = []
    /// The task or the stop's note being typed.
    @FocusState private var typing: UUID?

    enum Dragged: Equatable { case step(UUID), stop(UUID), item(UUID) }
    private enum Sheet: Identifiable {
        case stop(step: UUID), pokemon(stop: UUID), item(UUID)
        var id: String {
            switch self {
            case .stop(let id): "stop-\(id)"
            case .pokemon(let id): "pokemon-\(id)"
            case .item(let id): "item-\(id)"
            }
        }
    }

    init(plan: RoutePlan, done: @escaping () -> Void) {
        self.plan = plan
        self.done = done
        let draft = PlanDraft(plan.file, checked: plan.checked)
        start = draft
        _draft = State(initialValue: draft)
        let stops = draft.steps.flatMap(\.stops).map(\.id)
        _open = State(initialValue: stops.count > 6 ? [] : Set(stops))
    }

    private var caught: Set<Int> { Set(allRecords.filter { !$0.isShiny }.map(\.currentPokemonID)) }

    var body: some View {
        OpenPage(title: "Edit Plan", types: PlanView.types(plan.file), pullsSearch: false) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Edit Plan").font(.headline).opacity(0.75)
                TextField("Name", text: $draft.title, prompt: Text("Name"), axis: .vertical)
                    .textFieldStyle(.plain).font(.largeTitle.bold()).lineLimit(1...3)
                if let game = draft.game { OpenChip { game.nameText } }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            ForEach($draft.steps) { $step in
                stepHeading($step)
                ForEach($step.stops) { $stop in stopCard($stop).padding(.bottom, 10) }
                chip("Add Stop", "mappin.and.ellipse") { sheet = .stop(step: step.id) }.padding(.bottom, 18)
            }
            chip("Add Step", "square.stack.fill") { withAnimation(.snappy) { draft.steps.append(.init(title: "")) } }
            DexHeading(title: Text("Note")).padding(.top, 8)
            note($draft.note)
            if let game = draft.game {
                DexHeading(title: Text("Also Allowed"))
                AllowedGameTiles(main: game, allowed: $draft.allowed)
            }
        } actions: {
            CancelButton(changed: draft != start, isSymbol: true, dismiss: done)
            Button("Done", systemImage: "checkmark", action: save)
        }
        .navigationBarBackButtonHidden()
        .keyboardDismissable()
        .tabBarHidden()
        .appSheet(item: $sheet) { page($0) }
        .task {
            guard let game = draft.game else { return spots = [] }
            spots = await PlanPlaces.spots(game, caught: caught)
        }
        .confirmationDialog("Remove this step and its stops?", isPresented: Binding(get: { removingStep != nil }, set: { if !$0 { removingStep = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                withAnimation(.snappy) { draft.steps.removeAll { $0.id == removingStep } }
                removingStep = nil
            }
        }
    }

    private func save() {
        if draft != start {
            let checked = draft.checked
            plan.file = draft.file
            plan.checked = checked
            try? context.save()
        }
        done()
    }

    // MARK: Steps and stops

    private func stepHeading(_ step: Binding<PlanDraft.Step>) -> some View {
        let id = step.wrappedValue.id
        return HStack(spacing: 10) {
            minus("Remove Step") {
                if step.wrappedValue.stops.isEmpty { withAnimation(.snappy) { draft.steps.removeAll { $0.id == id } } } else { removingStep = id }
            }
            TextField("Step", text: step.title, prompt: Text("Step")).textFieldStyle(.plain).font(.title2.bold())
            handle(.step(id), step.wrappedValue.title)
        }
        .frame(minHeight: 44).padding(.bottom, 6)
        .contentShape(.rect)
        .onDrop(of: [.text], delegate: PlanDrop(dragged: $dragged) {
            switch $0 {
            case .step(let other): draft.move(step: other, to: id)
            case .stop(let stop): draft.move(stop: stop, toStep: id)
            case .item: break
            }
        })
    }

    private func stopCard(_ stop: Binding<PlanDraft.Stop>) -> some View {
        let value = stop.wrappedValue
        let isOpen = open.contains(value.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                minus("Remove Stop") { remove(stop: value.id) }
                TextField("Stop", text: placeName(stop.title), prompt: Text("Name")).textFieldStyle(.plain).font(.title3.bold())
                Button { withAnimation(.snappy) { open.formSymmetricDifference([value.id]) } } label: {
                    HStack(spacing: 5) {
                        if !isOpen { Text("\(value.items.count + value.tasks.count)").font(.headline.monospacedDigit()) }
                        Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(Color.ink.opacity(0.6)).frame(minWidth: 40, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.borderless).accessibilityLabel(isOpen ? "Fold" : "Open")
                handle(.stop(value.id), Terms.place(value.title))
                    .accessibilityAction(named: "Move Up") { withAnimation(.snappy) { draft.step(stop: value.id, by: -1) } }
                    .accessibilityAction(named: "Move Down") { withAnimation(.snappy) { draft.step(stop: value.id, by: 1) } }
            }
            if isOpen { stopContent(stop) }
        }
        .padding(isOpen ? 14 : 6)
        .background(Color.box(dragged == .stop(value.id) ? 0.2 : 0.08), in: .rect(cornerRadius: 20))
        .onDrop(of: [.text], delegate: PlanDrop(dragged: $dragged) {
            switch $0 {
            case .stop(let other): draft.move(stop: other, to: value.id)
            case .item(let item): draft.move(item: item, toStop: value.id)
            case .step: break
            }
        })
    }

    @ViewBuilder private func stopContent(_ stop: Binding<PlanDraft.Stop>) -> some View {
        let value = stop.wrappedValue
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 10)], alignment: .leading, spacing: 10) {
            ForEach(value.items) { tile($0, in: stop) }
            Button { sheet = .pokemon(stop: value.id) } label: {
                Image(systemName: "plus").font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 74)
                    .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.ink.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [6, 5])) }
                    .contentShape(.rect)
            }
            .buttonStyle(OpenRowStyle()).accessibilityLabel("Add Pokémon")
        }
        ForEach(stop.tasks) { $task in
            HStack(spacing: 10) {
                minus("Remove Task") { withAnimation(.snappy) { stop.wrappedValue.tasks.removeAll { $0.id == task.id } } }
                TextField("Task", text: $task.text, prompt: Text("Task"), axis: .vertical).focused($typing, equals: task.id).textFieldStyle(.plain).font(.headline).lineLimit(1...4)
            }
            .frame(minHeight: 36)
        }
        let hasNote = !value.note.isEmpty || noted.contains(value.id)
        if hasNote {
            TextField("Note", text: stop.note, prompt: Text("Note"), axis: .vertical).focused($typing, equals: value.id).textFieldStyle(.plain).font(.subheadline).foregroundStyle(.secondary)
        }
        HStack(spacing: 8) {
            chip("Task", "checklist") {
                let task = PlanDraft.Task(text: "")
                withAnimation(.snappy) { stop.wrappedValue.tasks.append(task) }
                Task { typing = task.id }
            }
            if !hasNote {
                chip("Note", "note.text") {
                    withAnimation(.snappy) { _ = noted.insert(value.id) }
                    Task { typing = value.id }
                }
            }
        }
    }

    /// Places are kept in English, so they are still found after a change of language.
    private func placeName(_ title: Binding<String>) -> Binding<String> {
        Binding(get: { Terms.place(title.wrappedValue) }, set: { if $0 != Terms.place(title.wrappedValue) { title.wrappedValue = $0 } })
    }

    private func remove(stop id: UUID) {
        withAnimation(.snappy) { for i in draft.steps.indices { draft.steps[i].stops.removeAll { $0.id == id } } }
    }

    private func tile(_ item: PlanDraft.Item, in stop: Binding<PlanDraft.Stop>) -> some View {
        let rate = spots?.first { $0.place == stop.wrappedValue.title && $0.pokemon == item.value.pokemon }?.rate
        return Button { sheet = .item(item.id) } label: {
            VStack(spacing: 0) {
                SpriteView(id: item.value.pokemon, shiny: false).frame(width: 50, height: 50)
                Text(item.value.isHelper ? "Helper" : rate.map(PokemonPageView.rateText) ?? (item.value.action ?? "catch").capitalized)
                    .font(.caption2.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.secondary)
            }
            .padding(4).frame(maxWidth: .infinity, minHeight: 74)
            .background(Color.box(0.1), in: .rect(cornerRadius: 14))
            .contentShape(.rect)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel(Pokedex.shared.name(item.value.pokemon))
        .onDrag { drag(.item(item.id)) }
        .onDrop(of: [.text], delegate: PlanDrop(dragged: $dragged) {
            switch $0 {
            case .item(let other): draft.move(item: other, to: item.id)
            case .stop(let other): draft.move(stop: other, to: stop.wrappedValue.id)
            case .step: break
            }
        })
        .overlay(alignment: .topLeading) {
            minus("Remove \(Pokedex.shared.name(item.value.pokemon))") { withAnimation(.snappy) { stop.wrappedValue.items.removeAll { $0.id == item.id } } }
                .scaleEffect(0.85).offset(x: -10, y: -10)
        }
    }

    // MARK: Parts

    private func drag(_ what: Dragged) -> NSItemProvider {
        dragged = what
        return NSItemProvider(object: "PokeTracker" as NSString)
    }

    private func handle(_ what: Dragged, _ name: String) -> some View {
        Image(systemName: "line.3.horizontal").font(.headline).foregroundStyle(.secondary)
            .frame(width: 44, height: 44).contentShape(.rect)
            .onDrag { drag(what) } preview: {
                Text(name.isEmpty ? "Stop" : name).font(.headline).padding(14).background(Color.page, in: .rect(cornerRadius: 14))
            }
            .accessibilityLabel("Move")
    }

    private func minus(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "minus").font(.caption.weight(.black)).foregroundStyle(.black)
                .frame(width: 24, height: 24).background(.white, in: .circle)
                .shadow(color: .black.opacity(0.3), radius: 2)
                .frame(width: 32, height: 32).contentShape(.circle)
        }
        .buttonStyle(.borderless).accessibilityLabel(title)
    }

    private func chip(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).frame(minHeight: 36).background(Color.box(0.13), in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
    }

    private func note(_ text: Binding<String>) -> some View {
        TextField("Note", text: text, prompt: Text("–"), axis: .vertical).textFieldStyle(.plain).lineLimit(2...)
            .padding(12).background(Color.box(0.09), in: .rect(cornerRadius: 14))
    }

    // MARK: Sheets

    @ViewBuilder private func page(_ which: Sheet) -> some View {
        switch which {
        case .stop(let step):
            PlanStopPicker(types: PlanView.types(plan.file), spots: spots.map { all in all.filter { !draft.pokemon.contains($0.pokemon) } }) { place in
                guard let i = draft.steps.firstIndex(where: { $0.id == step }) else { return }
                let items = (spots ?? []).filter { $0.place == place && !draft.pokemon.contains($0.pokemon) }.map { PlanDraft.Item(value: PlanItem($0)) }
                let stop = PlanDraft.Stop(title: place ?? "", items: items)
                open.insert(stop.id)
                withAnimation(.snappy) { draft.steps[i].stops.append(stop) }
            }
        case .pokemon(let id):
            if let stop = binding(stop: id) {
                PlanPokemonPicker(types: PlanView.types(plan.file), stop: stop, spots: (spots ?? []).filter { $0.place == stop.wrappedValue.title })
            }
        case .item(let id):
            if let item = binding(item: id) { PlanItemEditor(item: item, games: draft.games) }
        }
    }

    private func binding(stop id: UUID) -> Binding<PlanDraft.Stop>? {
        for i in draft.steps.indices {
            if let stop = draft.steps[i].stops.first(where: { $0.id == id }) {
                return Binding(get: { draft.steps.flatMap(\.stops).first { $0.id == id } ?? stop }, set: { new in
                    for i in draft.steps.indices { if let j = draft.steps[i].stops.firstIndex(where: { $0.id == id }) { draft.steps[i].stops[j] = new } }
                })
            }
        }
        return nil
    }

    private func binding(item id: UUID) -> Binding<PlanDraft.Item>? {
        for stop in draft.steps.flatMap(\.stops) {
            if let item = stop.items.first(where: { $0.id == id }), let stop = binding(stop: stop.id) {
                return Binding(get: { stop.wrappedValue.items.first { $0.id == id } ?? item }, set: { new in
                    if let k = stop.wrappedValue.items.firstIndex(where: { $0.id == id }) { stop.wrappedValue.items[k] = new }
                })
            }
        }
        return nil
    }
}

/// Moves what is dragged as soon as it is over something.
private struct PlanDrop: DropDelegate {
    @Binding var dragged: PlanEditor.Dragged?
    let enter: (PlanEditor.Dragged) -> Void

    func validateDrop(info: DropInfo) -> Bool { dragged != nil }
    func dropEntered(info: DropInfo) { if let dragged { withAnimation(.snappy) { enter(dragged) } } }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        dragged = nil
        return true
    }
}

/// A place for a new stop, or one with a name of its own.
private struct PlanStopPicker: View {
    let types: [String]
    let spots: [PlanSpot]?
    let choose: (String?) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            OpenPage(title: "Add Stop", types: types) {
                OpenTitle("Add Stop").padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                OpenButton("Own Stop", systemImage: "pencil") { pick(nil) }
                PlanPlaceRows(spots: spots) { pick($0) }
            } actions: { EmptyView() }
            .sheetButton { CancelButton(changed: false, isSymbol: true) { dismiss() } }
        }
    }

    private func pick(_ place: String?) {
        choose(place)
        dismiss()
    }
}

/// What you're missing at the stop, and every other Pokémon.
private struct PlanPokemonPicker: View {
    let types: [String]
    @Binding var stop: PlanDraft.Stop
    let spots: [PlanSpot]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            if spots.isEmpty {
                PokemonPickerView(selection: any).sheetButton { CancelButton(changed: false, isSymbol: true) { dismiss() } }
            } else {
                OpenPage(title: "Add Pokémon", types: types) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Terms.place(stop.title)).font(.headline).opacity(0.75)
                        OpenTitle("Add Pokémon")
                    }
                    .padding(.bottom, 34)
                } content: {
                    Color.clear.frame(height: 14)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(spots, id: \.self) { tile($0) }
                    }
                    NavigationLink { PokemonPickerView(selection: any) } label: {
                        OpenFact(title: "All Pokémon") { OpenArrow() }
                    }
                    .buttonStyle(OpenRowStyle()).padding(.top, 14)
                } actions: { EmptyView() }
                .bottomButton { Button { dismiss() } label: { ShinyButton("Done", systemImage: "checkmark") } }
            }
        }
    }

    private var any: Binding<Int?> {
        Binding(get: { nil }, set: { if let id = $0 { stop.items.append(.init(value: PlanItem(pokemon: id, action: "catch"))) } })
    }

    private func tile(_ spot: PlanSpot) -> some View {
        let on = stop.items.contains { $0.value.pokemon == spot.pokemon }
        return Button {
            withAnimation(.snappy) {
                if on { stop.items.removeAll { $0.value.pokemon == spot.pokemon } } else { stop.items.append(.init(value: PlanItem(spot))) }
            }
        } label: {
            VStack(spacing: 0) {
                SpriteView(id: spot.pokemon, shiny: false).frame(width: 58, height: 58)
                Text(Pokedex.shared.name(spot.pokemon)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                Text(spot.rate.map(PokemonPageView.rateText) ?? spot.action.capitalized).font(.caption2.bold().monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(6).frame(maxWidth: .infinity)
            .background(Color.box(on ? 0.2 : 0.07), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 2 : 0) }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// How and where one Pokémon of a plan is caught.
private struct PlanItemEditor: View {
    @Binding var item: PlanDraft.Item
    let games: [Game]
    @Environment(\.dismiss) private var dismiss

    private static let actions = ["catch", "breed", "evolve", "trade", "gift", "fossil", "legendary", "transfer"]
    private static let other = "other"

    var body: some View {
        let entry = Pokedex.shared.entry(item.value.pokemon)
        NavigationStack {
            OpenPage(title: Pokedex.shared.name(item.value.pokemon), types: entry?.types ?? ["normal"]) {
                HStack {
                    OpenTitle(Pokedex.shared.name(item.value.pokemon))
                    Spacer(minLength: 0)
                    SpriteView(id: item.value.pokemon, shiny: false).frame(width: 110, height: 110)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                OpenChoice(options: actions.map { (id: $0, name: $0.capitalized, count: nil) }, shown: action, wraps: true) { item.value.action = $0 }
                DexHeading(title: Text("Game"))
                VStack(spacing: 6) {
                    ForEach(games) { g in row(g.nameText, on: game == g.rawValue) { item.value.game = g == games.first ? nil : g.englishName } }
                    row(Text("Other game"), on: game == Self.other) { item.value.game = Self.other }
                }
                Toggle(isOn: Binding(get: { item.value.isHelper }, set: { item.value.role = $0 ? "helper" : nil })) { Text("Helper").font(.headline) }
                    .rowSwitch().openRow().padding(.top, 10)
                DexHeading(title: Text("Note"))
                TextField("Note", text: Binding(get: { item.value.note ?? "" }, set: { item.value.note = $0.isEmpty ? nil : $0 }), prompt: Text("–"), axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(2...).padding(12).background(Color.box(0.09), in: .rect(cornerRadius: 14))
            } actions: { EmptyView() }
            .bottomButton { Button { dismiss() } label: { ShinyButton("Done", systemImage: "checkmark") } }
            .keyboardDismissable()
        }
    }

    private var action: String { item.value.action?.lowercased() ?? "catch" }
    /// One an AI made up stays to choose.
    private var actions: [String] { Self.actions + (Self.actions.contains(action) ? [] : [action]) }
    private var game: String {
        switch item.value.target {
        case .planGame: games.first?.rawValue ?? ""
        case .game(let g): g.rawValue
        case .unknown: Self.other
        }
    }

    private func row(_ title: Text, on: Bool, choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(on ? AnyShapeStyle(Color.gold) : AnyShapeStyle(.secondary)).accessibilityHidden(true)
                title.font(.headline)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(minHeight: 46)
            .background(Color.box(on ? 0.14 : 0.05), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
