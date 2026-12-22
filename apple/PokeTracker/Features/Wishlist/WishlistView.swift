import SwiftData
import SwiftUI

/// Route to the wishlist screen from the Hunts list.
enum WishlistRoute: Hashable { case list }

/// Shinies you want next, and bingo cards of them (0.6.0).
struct WishlistView: View {
    enum Mode: String { case list, bingo }
    @AppStorage("wishlistMode") private var modeRaw = Mode.list.rawValue
    @Query(sort: \Wish.createdAt) private var wishes: [Wish]
    @Query(sort: \BingoCard.createdAt) private var cards: [BingoCard]
    @Query private var records: [CaughtRecord]
    @Environment(\.modelContext) private var context
    @AppStorage("bingoCard") private var cardRaw = ""
    @State private var picking: Int?
    @State private var showingPicker = false
    @State private var editing: Wish?
    @State private var prefill: HuntPrefill?
    @State private var showingNewCard = false
    @State private var opened: PokemonEntry?
    @AppStorage(TestLayout.key) private var testLayout = false

    private var mode: Mode { Mode(rawValue: modeRaw) ?? .list }
    private var card: BingoCard? { cards.first { $0.id.uuidString == cardRaw } ?? cards.last }

    var body: some View {
        Group {
            if mode == .list { list } else { bingo }
        }
        .themed()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Wishlist", selection: $modeRaw) {
                    Text("List").tag(Mode.list.rawValue)
                    Text("Bingo").tag(Mode.bingo.rawValue)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                if mode == .list {
                    Button { showingPicker = true } label: { Label("Add", systemImage: "plus") }
                } else {
                    cardMenu
                }
            }
        }
        .sheet(isPresented: $showingPicker) {
            NavigationStack { PokemonPickerView(selection: $picking) }
        }
        .onChange(of: picking) { _, id in
            guard let id else { return }
            picking = nil
            showingPicker = false
            let wish = Wish(pokemonID: id)
            context.insert(wish)
            try? context.save()
        }
        .modifier(QuickActionHost())
        .navigationDestination(item: $opened) { PokemonPageView(entry: $0) }
        .sheet(item: $editing) { WishEditView(wish: $0) }
        .sheet(item: $prefill) { NewHuntView(prefill: $0) }
        .sheet(isPresented: $showingNewCard) {
            NewBingoCardView(wishes: wishes, records: records) { cardRaw = $0.id.uuidString }
        }
    }

    // MARK: List

    private var list: some View {
        let done = wishes.compactMap { w in w.fulfilment(in: records).map { (w, $0) } }
        let doneIDs = Set(done.map(\.0.id))
        let open = wishes.filter { !doneIDs.contains($0.id) }
        return List {
            if wishes.isEmpty {
                ContentUnavailableView {
                    Label("No Wishes", systemImage: "star")
                } actions: {
                    Button("Add a Pokémon") { showingPicker = true }.buttonStyle(.borderedProminent)
                }
                .listRowBackground(Color.clear)
            }
            ForEach(Wish.Priority.allCases) { p in
                let group = open.filter { $0.priority == p }
                if !group.isEmpty {
                    Section(p.name) {
                        ForEach(group) { w in row(w, caught: nil) }
                            .onDelete { delete(group, $0) }
                    }
                }
            }
            if !done.isEmpty {
                Section("Caught") {
                    ForEach(done, id: \.0.id) { w, r in row(w, caught: r) }
                        .onDelete { delete(done.map(\.0), $0) }
                }
            }
        }
    }

    private func row(_ w: Wish, caught: CaughtRecord?) -> some View {
        HStack(spacing: 12) {
            SpriteView(id: w.pokemonID).frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(Pokedex.shared.name(w.pokemonID)).font(.headline)
                let detail = [w.game?.name, caught.map { "Caught \(Format.date($0.date))" },
                              w.notes.isEmpty ? nil : w.notes].compactMap { $0 }
                if !detail.isEmpty {
                    Text(detail.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer()
            if caught == nil {
                Button {
                    prefill = HuntPrefill(pokemonID: w.pokemonID, game: w.game)
                } label: {
                    Image(systemName: "scope").font(.title3)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Start Hunt")
            } else {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if testLayout { opened = Pokedex.shared.entry(w.pokemonID) } else { editing = w }
        }
        .quickMenu(testLayout, w.pokemonID) {
            Button("Edit Wish", systemImage: "slider.horizontal.3") { editing = w }
        }
        .swipeActions(edge: .leading) {
            if testLayout { Button("Edit", systemImage: "slider.horizontal.3") { editing = w }.tint(.blue) }
        }
    }

    private func delete(_ list: [Wish], _ offsets: IndexSet) {
        Trash.delete(offsets.map { list[$0] }, in: context)
    }

    // MARK: Bingo

    @ViewBuilder private var bingo: some View {
        if let card {
            BingoCardView(card: card, records: records, wishes: wishes, open: { opened = $0 }) { prefill = $0 }
        } else {
            ContentUnavailableView {
                Label("No Bingo Card", systemImage: "square.grid.3x3")
            } actions: {
                Button("New Card") { showingNewCard = true }.buttonStyle(.borderedProminent)
            }
        }
    }

    private var cardMenu: some View {
        Menu {
            Button("New Card", systemImage: "plus") { showingNewCard = true }
            if cards.count > 1 {
                Picker("Card", selection: Binding(get: { card?.id.uuidString ?? "" }, set: { cardRaw = $0 })) {
                    ForEach(cards) { Text($0.name).tag($0.id.uuidString) }
                }
            }
            if let card, !testLayout {
                Divider()
                Button("Delete Card", systemImage: "trash", role: .destructive) {
                    Trash.delete([card], in: context)
                    cardRaw = ""
                }
            }
        } label: {
            Label("Cards", systemImage: "ellipsis.circle")
        }
    }
}

/// Priority, game and notes of one wish.
struct WishEditView: View {
    @Bindable var wish: Wish
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        SpriteView(id: wish.pokemonID).frame(width: 64, height: 64)
                        Text(Pokedex.shared.name(wish.pokemonID)).font(.title3.bold())
                    }
                }
                Section {
                    Picker("Priority", selection: $wish.priorityRaw) {
                        ForEach(Wish.Priority.allCases) { Text($0.name).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Game", selection: $wish.gameRaw) {
                        Text("Any").tag(String?.none)
                        ForEach(Game.allCases) { Text($0.name).tag(Optional($0.rawValue)) }
                    }
                    TextField("Notes", text: $wish.notes, axis: .vertical)
                }
                Section {
                    Button("Delete", role: .destructive) {
                        Trash.delete([wish], in: context)
                        dismiss()
                    }
                }
            }
            .keyboardDismissable()
            .themed()
            .navigationTitle("Wish")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
    }
}

/// One bingo card: the grid, lines and what each cell can do.
struct BingoCardView: View {
    @Bindable var card: BingoCard
    let records: [CaughtRecord]
    let wishes: [Wish]
    var open: (PokemonEntry) -> Void = { _ in }
    var startHunt: (HuntPrefill) -> Void
    @Environment(\.modelContext) private var context
    @State private var changing: Int?
    @State private var picked: Int?
    @AppStorage(TestLayout.key) private var testLayout = false
    @State private var showingSettings = false

    var body: some View {
        let filled = card.filled(records)
        let progress = card.progress
        let lines = progress.completedLines(filled)
        let winners = progress.winningCells(filled)
        let done = filled.filter { $0 }.count
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text(card.name).font(.title2.bold())
                    HStack(spacing: 16) {
                        Label("\(done) / \(card.cells.count)", systemImage: "checkmark.square")
                        Label(lines == 1 ? "1 Line" : "\(lines) Lines", systemImage: "line.diagonal")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    if done == card.cells.count {
                        Text("Bingo! Card complete").font(.headline).foregroundStyle(.tint)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: card.size), spacing: 6) {
                    ForEach(card.cells.indices, id: \.self) { i in
                        cell(i, filled: filled[i], winning: winners.contains(i))
                    }
                }
                Button("Card Settings", systemImage: "slider.horizontal.3") { showingSettings = true }
                    .buttonStyle(.bordered)
            }
            .padding()
        }
        .sensoryFeedback(.success, trigger: lines)
        .sheet(isPresented: Binding(get: { changing != nil }, set: { if !$0 { changing = nil } })) {
            NavigationStack { PokemonPickerView(selection: $picked) }
        }
        .onChange(of: picked) { _, id in
            guard let id, let i = changing else { return }
            var cells = card.cells
            cells[i] = id
            card.cells = cells
            try? context.save()
            picked = nil
            changing = nil
        }
        .sheet(isPresented: $showingSettings) { BingoSettingsView(card: card) }
    }

    @ViewBuilder
    private func cell(_ i: Int, filled: Bool, winning: Bool) -> some View {
        let id = card.cells[i]
        if testLayout, let entry = Pokedex.shared.entry(id) {
            Button { open(entry) } label: { face(id, filled: filled, winning: winning) }
                .buttonStyle(.plain)
                .quickMenu(true, id) { changeButtons(i) }
        } else {
            classicCell(i, filled: filled, winning: winning)
        }
    }

    @ViewBuilder
    private func changeButtons(_ i: Int) -> some View {
        Button("Change Pokémon", systemImage: "arrow.triangle.2.circlepath") { changing = i }
        Button("Make Free", systemImage: "star.circle") {
            var cells = card.cells
            cells[i] = 0
            card.cells = cells
            try? context.save()
        }
    }

    private func classicCell(_ i: Int, filled: Bool, winning: Bool) -> some View {
        let id = card.cells[i]
        return Menu {
            if id != 0 {
                Text(Pokedex.shared.name(id))
                Button("Start Hunt", systemImage: "scope") { startHunt(HuntPrefill(pokemonID: id, game: card.game)) }
                if !wishes.contains(where: { $0.pokemonID == id }) {
                    Button("Add to Wishlist", systemImage: "star") {
                        context.insert(Wish(pokemonID: id, game: card.game))
                        try? context.save()
                    }
                }
            }
            Button(id == 0 ? "Choose Pokémon" : "Change Pokémon", systemImage: "arrow.triangle.2.circlepath") { changing = i }
            if id != 0 {
                Button("Make Free", systemImage: "star.circle") {
                    var cells = card.cells
                    cells[i] = 0
                    card.cells = cells
                    try? context.save()
                }
            }
        } label: {
            face(id, filled: filled, winning: winning)
        }
    }

    private func face(_ id: Int, filled: Bool, winning: Bool) -> some View {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(winning ? AnyShapeStyle(.tint.opacity(0.35))
                          : filled ? AnyShapeStyle(.green.opacity(0.22)) : AnyShapeStyle(.fill.tertiary))
                if id == 0 {
                    Image(systemName: "star.fill").font(.title2).foregroundStyle(.tint)
                } else {
                    SpriteView(id: id, shiny: true).padding(4).opacity(filled ? 1 : 0.4)
                }
            }
            .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel(id == 0 ? "Free" : "\(Pokedex.shared.name(id)), \(filled ? "caught" : "not caught")")
    }
}

/// Name, game and start date of a card.
struct BingoSettingsView: View {
    @Bindable var card: BingoCard
    @AppStorage(TestLayout.key) private var testLayout = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $card.name)
                Picker("Game", selection: $card.gameRaw) {
                    Text("Any").tag(String?.none)
                    ForEach(Game.allCases) { Text($0.name).tag(Optional($0.rawValue)) }
                }
                Toggle("All Shinies", isOn: Binding(get: { card.countFrom == nil },
                                                    set: { card.countFrom = $0 ? nil : Date() }))
                if let from = card.countFrom {
                    DatePicker("Count From", selection: Binding(get: { from }, set: { card.countFrom = $0 }),
                               displayedComponents: .date)
                }
                if testLayout {
                    Section {
                        Button("Delete", role: .destructive) {
                            dismiss()
                            Trash.delete([card], in: context)
                        }
                    }
                }
            }
            .keyboardDismissable()
            .themed()
            .navigationTitle("Card Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
    }
}

/// Create a card: size, random or empty, pool and what counts.
struct NewBingoCardView: View {
    let wishes: [Wish]
    let records: [CaughtRecord]
    var created: (BingoCard) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = "Shiny Bingo"
    @State private var size = 5
    @State private var random = true
    @State private var pool: BingoPool = .all
    @State private var onlyMissing = true
    @State private var freeCentre = true
    @State private var gameRaw: String?
    @State private var allShinies = false

    private var pools: [BingoPool] {
        [.wishlist, .all] + Pokedex.generations.map { .generation($0) }
            + Game.allCases.filter { Availability.shared.hasData($0) }.map { .game($0) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    Picker("Size", selection: $size) {
                        Text("3 × 3").tag(3)
                        Text("4 × 4").tag(4)
                        Text("5 × 5").tag(5)
                    }
                    .pickerStyle(.segmented)
                    if size % 2 == 1 { Toggle("Free Centre", isOn: $freeCentre) }
                }
                Section {
                    Picker("Fill", selection: $random) {
                        Text("Random").tag(true)
                        Text("Choose Myself").tag(false)
                    }
                    .pickerStyle(.segmented)
                    if random {
                        Picker("From", selection: $pool) {
                            ForEach(pools) { Text($0.name).tag($0) }
                        }
                        Toggle("Only Missing Shinies", isOn: $onlyMissing)
                    }
                }
                Section {
                    Picker("Game", selection: $gameRaw) {
                        Text("Any").tag(String?.none)
                        ForEach(Game.allCases) { Text($0.name).tag(Optional($0.rawValue)) }
                    }
                    Toggle("Count Earlier Shinies", isOn: $allShinies)
                }
            }
            .keyboardDismissable()
            .themed()
            .navigationTitle("New Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(TestLayout.done("Create"), action: create) }
            }
        }
    }

    private func create() {
        let cells: [Int]
        if random {
            let have = Set(records.filter(\.isShiny).flatMap { [$0.pokemonID] + ($0.evolvedToPokemonID.map { [$0] } ?? []) })
            cells = BingoMaker.random(size: size, pool: pool.candidates(wishes: wishes),
                                      freeCentre: freeCentre && size % 2 == 1,
                                      exclude: onlyMissing ? have : [])
        } else {
            cells = Array(repeating: 0, count: size * size)
        }
        let card = BingoCard(name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Shiny Bingo" : name,
                             size: size, cells: cells, game: gameRaw.flatMap(Game.init(rawValue:)),
                             countFrom: allShinies ? nil : Calendar.current.startOfDay(for: Date()))
        context.insert(card)
        try? context.save()
        created(card)
        dismiss()
    }
}

/// The Wishlist card on the Hunts screen.
struct WishlistCard: View {
    let wishes: [Wish]
    let cards: [BingoCard]
    let records: [CaughtRecord]
    @AppStorage("bingoCard") private var cardRaw = ""

    private func summary(open: Int) -> String {
        var p = ["\(open) wanted"]
        if let c = cards.first(where: { $0.id.uuidString == cardRaw }) ?? cards.last {
            let lines = c.progress.completedLines(c.filled(records))
            p.append("Bingo: \(lines == 1 ? "1 line" : "\(lines) lines")")
        }
        return p.joined(separator: " · ")
    }

    var body: some View {
        let open = wishes.filter { $0.fulfilment(in: records) == nil }
        let top = open.sorted { ($0.priority.rank, $0.createdAt) < ($1.priority.rank, $1.createdAt) }
        HStack(spacing: 12) {
            HStack(spacing: -14) {
                ForEach(top.prefix(3)) { SpriteView(id: $0.pokemonID).frame(width: 44, height: 44) }
                if top.isEmpty { Image(systemName: "star.fill").font(.title2).foregroundStyle(.yellow).frame(width: 44) }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Wishlist").font(.headline)
                Text(summary(open: open.count)).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
