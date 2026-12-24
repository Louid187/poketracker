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
    @AppStorage("wishTiles") private var tiles = false
    /// The best way to hunt each open wish.
    @State private var best: [UUID: BestOdds.Row] = [:]
    /// The list on screen; "" = all of them.
    @AppStorage("wishList") private var listRaw = ""
    @AppStorage(WishLists.emptyKey) private var empty = ""
    @State private var renaming: String?
    @State private var newName = ""
    @State private var picking: Int?
    @State private var showingPicker = false
    /// Picked, but can never be shiny: asked about once the picker is closed.
    @State private var unsure: Int?
    @State private var wishing: WishAsk?
    @State private var editing: Wish?
    @State private var prefill: HuntPrefill?
    @State private var showingNewCard = false
    @State private var opened: PokemonEntry?

    private var mode: Mode { Mode(rawValue: modeRaw) ?? .list }
    private var lists: [String] { WishLists.names(wishes, empty: empty) }
    private var selected: String? { lists.first { $0.caseInsensitiveCompare(listRaw) == .orderedSame } }
    private var card: BingoCard? { cards.first { $0.id.uuidString == cardRaw } ?? cards.last }

    /// Without the caught ones, the most wanted first.
    private var open: [Wish] {
        shown.filter { $0.fulfilment(in: records) == nil }.sorted { ($0.priority.rank, $0.createdAt) < ($1.priority.rank, $1.createdAt) }
    }
    private var shown: [Wish] { selected.map { list in wishes.filter { $0.isOn(list) } } ?? wishes }

    private func types(_ top: Wish?) -> [String] {
        if mode == .bingo { return ["electric", "fire"] }
        return top.flatMap { Pokedex.shared.entry($0.pokemonID)?.types } ?? ["fairy", "psychic"]
    }

    var body: some View {
        let open = open, top = open.first
        OpenPage(title: mode == .list ? "Wishlist" : "Bingo", types: types(top)) {
            VStack(alignment: .leading, spacing: 12) {
                if mode == .bingo {
                    BingoTop(card: card, records: records)
                } else if let top {
                    mostWanted(top)
                } else {
                    OpenTitle(selected ?? "Wishlist")
                }
                FillSegments(options: [(id: Mode.list.rawValue, name: "List"), (id: Mode.bingo.rawValue, name: "Bingo")], shown: $modeRaw)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            if mode == .list { list(open) } else { bingo }
        } actions: {
            if mode == .list {
                Button("Add", systemImage: "plus") { showingPicker = true }
            } else {
                cardMenu
            }
        }
        .task(id: wishes.map { "\($0.pokemonID) \($0.gameRaw ?? "")" }) { await findOdds() }
        .appSheet(isPresented: $showingPicker, onDismiss: {
            // An alert can't open while the sheet is closing.
            wishing = unsure.map { WishAsk(pokemonID: $0, list: selected) }
            unsure = nil
        }) {
            NavigationStack { PokemonPickerView(selection: $picking) }
        }
        .onChange(of: picking) { _, id in
            guard let id else { return }
            picking = nil
            showingPicker = false
            if let selected, wishes.contains(where: { $0.pokemonID == id && $0.fulfilment(in: records) == nil }) {
                WishActions.set(id, on: selected, true, in: context) { _ in }
            } else if ShinyLocks.shared.neverShiny(id) {
                unsure = id
            } else {
                WishActions.add(id, list: selected, in: context)
            }
        }
        .modifier(QuickActionHost())
        .modifier(WishCheck(ask: $wishing) { listRaw = $0 })
        .alert("Rename List", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { old in
            TextField("Name", text: $newName)
            Button("Rename") { rename(old) }
            Button("Cancel", role: .cancel) {}
        }
        .navigationDestination(item: $opened) { PokemonPageView(entry: $0, startShiny: true) }
        .appSheet(item: $editing) { WishEditView(wish: $0) }
        .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
        .appSheet(isPresented: $showingNewCard) {
            NewBingoCardView(wishes: wishes, records: records) { cardRaw = $0.id.uuidString }
        }
    }

    // MARK: List

    @ViewBuilder private func list(_ open: [Wish]) -> some View {
        let done = shown.compactMap { w in w.fulfilment(in: records).map { (w, $0) } }
        if !wishes.isEmpty || !lists.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                chips.frame(maxWidth: .infinity, alignment: .leading)
                if open.count > 1 { TilesButton(tiles: $tiles.animation(.snappy)).padding(.top, -4) }
            }
        }
        if shown.isEmpty {
            ContentUnavailableView("No Wishes", systemImage: "star").padding(.top, 30)
            OpenButton("Add a Pokémon", systemImage: "plus") { showingPicker = true }.padding(.top, 14)
        }
        ForEach(Wish.Priority.allCases) { p in
            // The first one is at the top already.
            let group = open.dropFirst().filter { $0.priority == p }
            if !group.isEmpty {
                DexHeading(title: Text(p.name))
                if tiles {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(group) { w in
                            Button { opened = Pokedex.shared.entry(w.pokemonID) } label: { WishTile(wish: w) }
                                .buttonStyle(OpenRowStyle())
                                .modifier(menu(w))
                        }
                    }
                } else {
                    VStack(spacing: 8) { ForEach(group) { w in card(w) } }
                }
            }
        }
        if !done.isEmpty {
            DexHeading(title: Text("Caught"), count: done.count)
            VStack(spacing: 0) { ForEach(done, id: \.0.id) { w, r in caught(w, r) } }
        }
    }

    private func mostWanted(_ w: Wish) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { opened = Pokedex.shared.entry(w.pokemonID) } label: {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Most Wanted").font(.headline).opacity(0.75)
                        OpenTitle(Pokedex.shared.name(w.pokemonID))
                        OpenChip {
                            HStack(spacing: 6) {
                                w.game?.nameText ?? Text("Any Game")
                                if let b = Ball.named(w.ball) { BallImage(ball: b).frame(width: 20, height: 20).accessibilityLabel(b.name) }
                            }
                        }
                        if let r = best[w.id] {
                            Text("\(r.method.name(in: r.game)) · \(r.odds.label)").font(.headline.monospacedDigit())
                            if w.game == nil { OpenChip { r.game.nameText } }
                        }
                        if !w.notes.isEmpty { Text(w.notes).font(.subheadline).opacity(0.8).lineLimit(2) }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SpriteView(id: w.pokemonID).frame(width: 150, height: 140)
                }
            }
            .buttonStyle(OpenRowStyle())
            .modifier(menu(w))
            Button { hunt(w) } label: { ShinyButton("Start Hunt", systemImage: "scope") }.buttonStyle(OpenRowStyle())
        }
    }

    private func card(_ w: Wish) -> some View {
        HStack(spacing: 0) {
            Button { opened = Pokedex.shared.entry(w.pokemonID) } label: {
                HStack(spacing: 12) {
                    SpriteView(id: w.pokemonID).frame(width: 66, height: 66)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(Pokedex.shared.name(w.pokemonID)).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
                            if let b = Ball.named(w.ball) { BallImage(ball: b).frame(width: 20, height: 20).accessibilityLabel(b.name) }
                        }
                        Text([w.game?.name ?? "Any Game", best[w.id]?.odds.label].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline.monospacedDigit()).opacity(0.85).lineLimit(1)
                        let more = (selected == nil ? w.lists : []) + (w.notes.isEmpty ? [] : [w.notes])
                        if !more.isEmpty { Text(more.joined(separator: " · ")).font(.caption).opacity(0.8).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                }
                .padding([.vertical, .leading], 10)
            }
            .buttonStyle(OpenRowStyle())
            Button { hunt(w) } label: {
                Image(systemName: "scope").font(.title3.bold()).frame(width: 44, height: 44).background(Color.dim(0.35), in: .circle)
                    .padding(10).contentShape(.rect)
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel("Start Hunt")
        }
        .foregroundStyle(Color.ink)
        .typeCard(w.pokemonID)
        .modifier(menu(w))
    }

    private func caught(_ w: Wish, _ r: CaughtRecord) -> some View {
        Button { opened = Pokedex.shared.entry(w.pokemonID) } label: {
            HStack(spacing: 12) {
                SpriteView(id: w.pokemonID).frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Pokedex.shared.name(w.pokemonID)).font(.headline)
                    Text("\(r.game.nameText) · \(Text(Format.date(r.date)))").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.green).accessibilityLabel("Caught")
            }
            .openRow()
        }
        .buttonStyle(OpenRowStyle())
        .modifier(menu(w))
    }

    private func menu(_ w: Wish) -> some ViewModifier {
        QuickMenu(on: true, pokemonID: w.pokemonID) {
            Button("Edit Wish", systemImage: "slider.horizontal.3") { editing = w }
            if let selected { Button("Remove from \(selected)", systemImage: "minus.circle") { WishActions.set(w.pokemonID, on: selected, false, in: context) { _ in } } }
            // Without lists the menu can take an open wish off already.
            if !lists.isEmpty || w.fulfilment(in: records) != nil {
                Button("Delete Wish", systemImage: "trash", role: .destructive) { withAnimation { WishActions.delete([w], in: context) } }
            }
        }
    }

    /// With the game and method whose odds the wish shows.
    private func hunt(_ w: Wish) {
        prefill = HuntPrefill(pokemonID: w.pokemonID, game: w.game ?? best[w.id]?.game, method: best[w.id]?.method)
    }

    private func findOdds() async {
        var found: [UUID: BestOdds.Row] = [:]
        for w in wishes where w.fulfilment(in: records) == nil {
            guard !Task.isCancelled else { return }
            found[w.id] = Self.odds(w)
            await Task.yield()
        }
        best = found
    }

    /// The best odds of a wish, in its game if it has one.
    static func odds(_ w: Wish) -> BestOdds.Row? {
        guard let entry = Pokedex.shared.entry(w.pokemonID) else { return nil }
        if let g = w.game { return BestOdds.best(entry, in: g).map { .init(games: [g], method: $0.method, odds: $0.odds) } }
        return BestOdds.rows(entry).first { !BestOdds.isLocked($0, entry) }
    }

    /// All, every list and a new one.
    private var chips: some View {
        WrapLayout(spacing: 8) {
            chip("All", wishes, isOn: selected == nil) { listRaw = "" }
            ForEach(lists, id: \.self) { list in
                chip(list, wishes.filter { $0.isOn(list) }, isOn: selected == list) { listRaw = list }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") {
                            newName = list
                            renaming = list
                        }
                        Button("Delete List", systemImage: "trash", role: .destructive) { deleteList(list) }
                    }
            }
            Button { wishing = WishAsk(isNewList: true) } label: {
                Image(systemName: "plus").font(.subheadline.bold()).frame(width: 34, height: 32).background(Color.box(0.12), in: .capsule)
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel("New List")
        }
        .padding(.bottom, 4)
    }

    private func chip(_ name: String, _ on: [Wish], isOn: Bool, _ run: @escaping () -> Void) -> some View {
        WishChip(name: name, count: on.filter { $0.fulfilment(in: records) == nil }.count, isOn: isOn) { withAnimation(.snappy, run) }
    }

    private func rename(_ old: String) {
        guard let new = WishLists.clean(newName, among: lists.filter { $0 != old }) else { return }
        let wasSelected = selected == old
        WishLists.rename(old, to: new, wishes: wishes)
        let left = WishLists.parse(empty)
        if left.contains(old) { empty = Tags.normalize(left.map { $0 == old ? new : $0 }).joined(separator: "\n") }
        try? context.save()
        if wasSelected { listRaw = new }
    }

    /// Only the list goes: its wishes stay under All.
    private func deleteList(_ list: String) {
        let on = wishes.filter { $0.isOn(list) }, before = empty
        for w in on { w.set(list, false) }
        WishActions.filled(list)
        try? context.save()
        TrashUndo.shared.offerAdded("\(list) deleted") {
            for w in on where !w.isDeleted { w.set(list, true) }
            AppData.defaults.set(before, forKey: WishLists.emptyKey)
            try? context.save()
        }
    }

    // MARK: Bingo

    @ViewBuilder private var bingo: some View {
        if let card {
            BingoCardView(card: card, records: records, open: { opened = $0 }).id(card.id)
        } else {
            ContentUnavailableView("No Bingo Card", systemImage: "square.grid.3x3").padding(.top, 30)
            OpenButton("New Card", systemImage: "plus") { showingNewCard = true }.padding(.top, 14)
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
        } label: {
            Label("Cards", systemImage: "ellipsis")
        }
    }
}

private struct WishChip: View {
    let name: String
    let count: Int
    let isOn: Bool
    let run: () -> Void
    @Environment(\.entryTint) private var tint

    var body: some View {
        Button(action: run) {
            HStack(spacing: 5) {
                Text(name).lineLimit(1)
                Text("\(count)").monospacedDigit().opacity(0.65)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 13).frame(minHeight: 32)
            .foregroundStyle(isOn ? Color.black : .primary)
            .background(isOn ? tint ?? .accentColor : .box(0.12), in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct WishTile: View {
    let wish: Wish

    var body: some View {
        VStack(spacing: 2) {
            SpriteView(id: wish.pokemonID).frame(width: 72, height: 62)
            Text(Pokedex.shared.name(wish.pokemonID)).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
            Text(wish.game?.name ?? "Any Game").font(.caption2.weight(.semibold)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(Color.ink)
        .padding(8).frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) {
            if let b = Ball.named(wish.ball) { BallImage(ball: b).frame(width: 22, height: 22).padding(6).accessibilityLabel(b.name) }
        }
        .typeCard(wish.pokemonID)
        .accessibilityElement(children: .combine)
    }
}

/// A Pokémon's colors behind white text, the second type in the corner.
struct TypeFill: View {
    let pokemonID: Int
    /// In color without the switch too, for pictures to share.
    var always = false
    var body: some View {
        // Dark enough for white text.
        let colors = (Pokedex.shared.entry(pokemonID)?.types ?? ["normal"]).map { always ? TypeShade.color($0, .dark, luminance: 0.03...0.16) : TypeShade.tile($0) }
        ZStack {
            colors[0]
            if always { TileCorner().fill(colors.count > 1 ? colors[1] : .black.opacity(0.18)) } else { CornerFill(colors.count > 1 ? colors[1] : .black.opacity(0.18)) }
        }
    }
}

private extension View {
    /// On both of its types' colors.
    func typeCard(_ pokemonID: Int) -> some View {
        background { TypeFill(pokemonID: pokemonID) }
            .clipShape(.rect(cornerRadius: 18))
            #if os(iOS)
            .contentShape(.contextMenuPreview, .rect(cornerRadius: 18))
            #endif
    }

    /// The box of a text to type in.
    func openText() -> some View {
        textFieldStyle(.plain).labelsHidden().padding(12).background(Color.box(0.09), in: .rect(cornerRadius: 14))
    }
}

/// A game or none, as buttons: the chosen one, those hunted in last and a menu with all of them.
struct OptionalGameTiles: View {
    @Binding var raw: String?
    @Query(sort: \Hunt.startedAt, order: .reverse) private var hunts: [Hunt]
    /// Stays while the form is open, so nothing moves when one is chosen.
    @State private var shown: [Game] = []

    private var game: Game? { raw.flatMap(Game.init(rawValue:)) }

    var body: some View {
        HStack(spacing: 8) {
            tile(Text("Any Game"), lines: 2, isOn: raw == nil) { raw = nil }
            ForEach(shown) { g in tile(g.nameText, lines: g.name.contains(" ") ? 2 : 1, isOn: g == game) { raw = g.rawValue } }
            Menu {
                Picker("Game", selection: $raw) {
                    ForEach(Game.byGeneration, id: \.generation) { group in
                        Section("Generation \(group.generation)") { ForEach(group.games) { Text($0.name).tag(Optional($0.rawValue)) } }
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.ink).frame(width: 48, height: 48)
                    .background(Color.box(0.07), in: .rect(cornerRadius: 14)).contentShape(.rect)
            }
            .buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("All Games")
        }
        .onChange(of: raw, initial: true) {
            if shown.isEmpty || game.map({ !shown.contains($0) }) == true {
                let last = shown.isEmpty ? hunts.map(\.game) : shown
                shown = Array(GameTiles.quick(game ?? last.first ?? .scarlet, last: last).prefix(2))
            }
        }
    }

    private func tile(_ name: Text, lines: Int, isOn: Bool, _ choose: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy, choose) } label: {
            name.font(.headline).multilineTextAlignment(.center).lineLimit(lines).minimumScaleFactor(0.6)
                .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 48)
                .background(isOn ? Color.box(0.2) : .box(0.07), in: .rect(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: isOn ? 2 : 0) }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Priority, game, ball, lists and notes of one wish.
struct WishEditView: View {
    @Bindable var wish: Wish
    @Query private var wishes: [Wish]
    @Query private var records: [CaughtRecord]
    @AppStorage(WishLists.emptyKey) private var empty = ""
    @State private var naming = false
    @State private var newName = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            OpenPage(title: "Edit Wish", types: Pokedex.shared.entry(wish.pokemonID)?.types ?? ["normal"]) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Edit Wish").font(.headline).opacity(0.75)
                        OpenTitle(Pokedex.shared.name(wish.pokemonID))
                    }
                    Spacer(minLength: 0)
                    SpriteView(id: wish.pokemonID).frame(width: 118, height: 104)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                DexHeading(title: Text("Priority"))
                OpenSegments(options: Wish.Priority.allCases.map { ($0.rawValue, $0.name) }, shown: $wish.priorityRaw)
                DexHeading(title: Text("Game"))
                OptionalGameTiles(raw: $wish.gameRaw)
                DexHeading(title: Text("Ball"))
                balls
                DexHeading(title: Text("Lists"))
                lists
                DexHeading(title: Text("Notes"))
                TextField("Notes", text: $wish.notes, prompt: Text("None"), axis: .vertical).lineLimit(1...8).openText()
                Button {
                    WishActions.delete([wish], in: context)
                    dismiss()
                } label: {
                    OpenFact(title: "Delete") { Image(systemName: "trash") }.foregroundStyle(.red)
                }
                .buttonStyle(OpenRowStyle())
                .padding(.top, 14)
            } actions: {
                Button("Done") {
                    try? context.save()
                    dismiss()
                }
            }
            .keyboardDismissable()
            .alert("New List", isPresented: $naming) {
                TextField("Name", text: $newName)
                Button("Create") {
                    if let list = WishLists.clean(newName, among: WishLists.names(wishes, empty: empty)) {
                        wish.set(list, true)
                        WishActions.filled(list)
                    }
                    newName = ""
                }
                Button("Cancel", role: .cancel) { newName = "" }
            }
        }
    }

    private var balls: some View {
        let quick = wish.game.map { FoundShinyView.quickBalls($0, wished: nil, records: records) }
            ?? ["poke", "great", "ultra", "luxury", "premier"].compactMap(Ball.named)
        // One chosen from the whole list takes the last place.
        let chosen = Ball.named(wish.ball)
        let row = chosen.map { c in quick.contains(c) ? quick : quick.dropLast() + [c] } ?? quick
        return HStack(spacing: 7) {
            ForEach(row) { b in
                let on = wish.ball == b.id
                Button { withAnimation(.snappy) { wish.ball = on ? nil : b.id } } label: {
                    BallImage(ball: b).frame(width: 34, height: 34).frame(maxWidth: .infinity).frame(height: 48)
                        .background(on ? Color.box(0.2) : .box(0.07), in: .rect(cornerRadius: 14))
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 2 : 0) }
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(b.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            NavigationLink { BallGrid(ballID: $wish.ball, game: wish.game, types: Pokedex.shared.entry(wish.pokemonID)?.types ?? ["normal"]) } label: {
                Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.ink).frame(maxWidth: .infinity).frame(height: 48)
                    .background(Color.box(0.07), in: .rect(cornerRadius: 14))
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel("All Balls")
        }
    }

    private var lists: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
            ForEach(WishLists.names(wishes, empty: empty), id: \.self) { list in
                OpenToggle(list, isOn: Binding(get: { wish.isOn(list) }, set: {
                    if !$0, WishLists.losing([wish], of: wishes).contains(list) { WishActions.keep([list]) }
                    wish.set(list, $0)
                    if $0 { WishActions.filled(list) }
                }))
            }
            Button { naming = true } label: {
                Label("New List", systemImage: "plus").font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 36).background(Color.box(0.12), in: .capsule)
            }
            .buttonStyle(OpenRowStyle())
        }
    }
}

/// Name, count and lines of the card, on the colors.
private struct BingoTop: View {
    let card: BingoCard?
    let records: [CaughtRecord]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OpenTitle(card?.name ?? "Bingo")
            if let card {
                let filled = card.filled(records), lines = card.progress.completedLines(filled), done = filled.filter { $0 }.count
                HStack(spacing: 8) {
                    OpenChip { Text("\(done) / \(card.cells.count)").monospacedDigit().contentTransition(.numericText()) }
                        .accessibilityLabel("\(done) of \(card.cells.count)")
                    OpenChip { Text(lines == 1 ? "1 Line" : "\(lines) Lines") }
                    if let game = card.game { OpenChip { game.nameText } }
                }
                // A new card without Pokémon is all free squares.
                if done == card.cells.count, card.cells.contains(where: { $0 != 0 }) { Text("Bingo! Card complete").font(.headline) }
            }
        }
    }
}

/// One bingo card: the grid and what each cell can do.
struct BingoCardView: View {
    @Bindable var card: BingoCard
    let records: [CaughtRecord]
    var open: (PokemonEntry) -> Void = { _ in }
    @Environment(\.modelContext) private var context
    @State private var changing: Square?
    @State private var showingSettings = false

    private struct Square: Identifiable { let id: Int }

    var body: some View {
        let filled = card.filled(records)
        let winners = card.progress.winningCells(filled)
        VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: card.size), spacing: 6) {
                ForEach(card.cells.indices, id: \.self) { i in
                    cell(i, filled: filled[i], winning: winners.contains(i))
                }
            }
            Button { showingSettings = true } label: {
                HStack {
                    Label("Card Settings", systemImage: "slider.horizontal.3").font(.headline)
                    Spacer(minLength: 0)
                    OpenArrow()
                }
                .openRow()
            }
            .buttonStyle(OpenRowStyle())
        }
        .sensoryFeedback(.success, trigger: card.progress.completedLines(filled))
        .appSheet(item: $changing) { square in
            // Set right away: the picker closes itself, and then the square would be forgotten.
            NavigationStack { PokemonPickerView(selection: Binding(get: { nil }, set: { if let id = $0 { set(square.id, id) } })) }
        }
        .appSheet(isPresented: $showingSettings) { BingoSettingsView(card: card) }
    }

    @ViewBuilder
    private func cell(_ i: Int, filled: Bool, winning: Bool) -> some View {
        let id = card.cells[i]
        if let entry = Pokedex.shared.entry(id) {
            Button { open(entry) } label: { face(id, filled: filled, winning: winning) }
                .buttonStyle(OpenRowStyle())
                #if os(iOS)
                .contentShape(.contextMenuPreview, .rect(cornerRadius: 14))
                #endif
                .quickMenu(id) {
                    Button("Change Pokémon", systemImage: "arrow.triangle.2.circlepath") { changing = Square(id: i) }
                    Button("Make Free", systemImage: "star.circle") { set(i, 0) }
                }
        } else {
            Button { changing = Square(id: i) } label: { face(id, filled: filled, winning: winning) }
                .buttonStyle(OpenRowStyle())
        }
    }

    private func set(_ i: Int, _ id: Int) {
        var cells = card.cells
        cells[i] = id
        card.cells = cells
        try? context.save()
    }

    private func face(_ id: Int, filled: Bool, winning: Bool) -> some View {
        ZStack {
            if id == 0 {
                Color.yellow
                Image(systemName: "star.fill").font(.title).foregroundStyle(.black)
            } else {
                TypeFill(pokemonID: id).opacity(filled ? 1 : 0.35)
                SpriteView(id: id, shiny: true).padding(4).opacity(filled ? 1 : 0.55)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 14))
        .overlay { if winning { RoundedRectangle(cornerRadius: 14).strokeBorder(.yellow, lineWidth: 3) } }
        .overlay(alignment: .bottomTrailing) {
            if filled, id != 0 { Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(Color.ink, .green).padding(4) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(id == 0 ? "Free" : "\(Pokedex.shared.name(id)), \(filled ? "caught" : "not caught")")
    }
}

/// The top of New Card and Card Settings: the name to type over, and a small picture of the card.
private struct BingoFormTop: View {
    let title: String
    @Binding var name: String
    let size: Int
    /// Yellow squares.
    let free: Set<Int>

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline).opacity(0.75)
                TextField("Name", text: $name, prompt: Text(verbatim: ""), axis: .vertical)
                    .textFieldStyle(.plain).labelsHidden().font(.largeTitle.bold()).lineLimit(1...2).minimumScaleFactor(0.6)
                    // The system's own is too faint on the colors.
                    .overlay(alignment: .leading) {
                        if name.isEmpty { Text("Name").font(.largeTitle.bold()).opacity(0.55).allowsHitTesting(false).accessibilityHidden(true) }
                    }
            }
            Spacer(minLength: 0)
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(0..<size, id: \.self) { row in
                    GridRow {
                        ForEach(0..<size, id: \.self) { col in
                            RoundedRectangle(cornerRadius: 24 / CGFloat(size)).fill(free.contains(row * size + col) ? Color.yellow : Color.dim(0.45))
                        }
                    }
                }
            }
            .frame(width: 112, height: 112)
            .accessibilityHidden(true)
        }
        .padding(.bottom, 34)
    }
}

/// Name, game and start date of a card.
struct BingoSettingsView: View {
    @Bindable var card: BingoCard
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            OpenPage(title: "Card Settings", types: ["electric", "fire"]) {
                BingoFormTop(title: "Card Settings", name: $card.name, size: card.size, free: Set(card.cells.indices.filter { card.cells[$0] == 0 }))
            } content: {
                Color.clear.frame(height: 14)
                DexHeading(title: Text("Game"))
                OptionalGameTiles(raw: $card.gameRaw)
                DexHeading(title: Text("What Counts"))
                OpenSegments(options: [(true, "All Shinies"), (false, "From a Date")],
                             shown: Binding(get: { card.countFrom == nil }, set: { card.countFrom = $0 ? nil : card.countFrom ?? Date() }))
                if let from = card.countFrom {
                    DatePicker(selection: Binding(get: { from }, set: { card.countFrom = $0 }), displayedComponents: .date) {
                        Text("Count From").font(.headline)
                    }
                    .padding(.top, 8)
                }
                Button {
                    dismiss()
                    Trash.delete([card], in: context)
                } label: {
                    OpenFact(title: "Delete") { Image(systemName: "trash") }.foregroundStyle(.red)
                }
                .buttonStyle(OpenRowStyle())
                .padding(.top, 14)
            } actions: {
                Button("Done") {
                    // The name can hold several lines while typing.
                    card.name = card.name.split(whereSeparator: \.isNewline).joined(separator: " ")
                    try? context.save()
                    dismiss()
                }
            }
            .keyboardDismissable()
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

    private var centre: Int? { freeCentre ? BingoProgress(size: size, cells: []).centre : nil }

    var body: some View {
        NavigationStack {
            OpenPage(title: "New Card", types: ["electric", "fire"]) {
                BingoFormTop(title: "New Card", name: $name, size: size, free: random ? Set([centre].compactMap { $0 }) : Set(0..<size * size))
            } content: {
                Color.clear.frame(height: 14)
                DexHeading(title: Text("Size"))
                OpenSegments(options: [(3, "3 × 3"), (4, "4 × 4"), (5, "5 × 5")], shown: $size.animation(.snappy))
                DexHeading(title: Text("Fill"))
                OpenSegments(options: [(true, "Random"), (false, "Choose Myself")], shown: $random.animation(.snappy))
                if random {
                    // An empty card is all free squares anyway.
                    if size % 2 == 1 { OpenToggle("Free Centre", isOn: $freeCentre).padding(.top, 8) }
                    OpenToggle("Only Missing Shinies", isOn: $onlyMissing).padding(.top, 8)
                    DexHeading(title: Text("From"))
                    pools
                }
                DexHeading(title: Text("What Counts"))
                OptionalGameTiles(raw: $gameRaw)
                OpenToggle("Count Earlier Shinies", isOn: $allShinies).padding(.top, 8)
            } actions: { EmptyView() }
            .bottomButton {
                Button(action: create) { ShinyButton("Create Card", systemImage: "square.grid.3x3.fill") }
            }
            .keyboardDismissable()
            .sheetButton { CancelButton(changed: false, isSymbol: true) { dismiss() } }
        }
    }

    private var pools: some View {
        WrapLayout(spacing: 8) {
            ForEach([BingoPool.all, .wishlist]) { p in
                Button { pool = p } label: { label(p.name, isOn: pool == p) }.buttonStyle(OpenRowStyle())
                    .accessibilityAddTraits(pool == p ? .isSelected : [])
            }
            menu("Generation", Pokedex.generations.map { .generation($0) })
            menu("Game", Game.allCases.filter { Availability.shared.hasData($0) }.map { .game($0) })
        }
    }

    private func menu(_ title: String, _ options: [BingoPool]) -> some View {
        let on = options.contains(pool)
        return Menu {
            Picker(title, selection: $pool) { ForEach(options) { Text($0.name).tag($0) } }.pickerStyle(.inline)
        } label: {
            label(on ? pool.name : title, isOn: on, menu: true)
        }
        .buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func label(_ name: String, isOn: Bool, menu: Bool = false) -> some View {
        HStack(spacing: 5) {
            Text(name).lineLimit(1)
            if menu { Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).opacity(0.65) }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 14).frame(minHeight: 36)
        .foregroundStyle(isOn ? Color.black : Color.ink)
        .background(isOn ? Color.chosen : .box(0.12), in: .capsule)
        .contentShape(.capsule)
    }

    private func create() {
        let cells: [Int]
        if random {
            let have = Set(records.filter(\.isShiny).flatMap { [$0.pokemonID] + ($0.evolvedToPokemonID.map { [$0] } ?? []) })
            cells = BingoMaker.random(size: size, pool: pool.candidates(wishes: wishes),
                                      freeCentre: centre != nil,
                                      exclude: onlyMissing ? have : [])
        } else {
            cells = Array(repeating: 0, count: size * size)
        }
        let name = name.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        let card = BingoCard(name: name.isEmpty ? "Shiny Bingo" : name,
                             size: size, cells: cells, game: gameRaw.flatMap(Game.init(rawValue:)),
                             countFrom: allShinies ? nil : Calendar.current.startOfDay(for: Date()))
        context.insert(card)
        try? context.save()
        created(card)
        dismiss()
    }
}
