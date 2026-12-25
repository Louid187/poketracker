import SwiftUI

/// Level, nature, ability, held item, moves, IVs and EVs of a catch. Its stats show as soon as they are known.
struct CatchDetailsView: View {
    @Binding var details: CatchDetails
    let pokemonID: Int?
    let game: Game
    var shiny = false

    private var types: [String] { pokemonID.flatMap(Pokedex.shared.entry)?.types ?? ["normal"] }

    var body: some View {
        let facts = Facts.shared
        OpenPage(title: "Battle Details", types: types) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    if let pokemonID { Text(Pokedex.shared.name(pokemonID)).font(.headline).opacity(0.75) }
                    OpenTitle("Battle Details")
                    OpenChip { game.nameText }
                }
                Spacer(minLength: 8)
                if let pokemonID { SpriteView(id: pokemonID, shiny: shiny).frame(width: 118, height: 104) }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 10)
            OpenFact(title: "Level") {
                OpenNumber(title: "Level", value: Binding(get: { details.level }, set: { details.level = $0.map { min(max($0, 1), 100) } }), width: 72)
            }
            if CatchDetails.hasNatures(game) || details.nature != nil {
                NavigationLink { NatureList(types: types, selection: $details.nature) } label: {
                    OpenFact(title: "Nature") {
                        HStack(spacing: 8) {
                            let nature = Nature.named(details.nature)
                            if let nature, let effect = nature.effectText { Text("\(nature.name) \(effect)") } else { Text(nature?.name ?? "None") }
                            OpenArrow()
                        }
                    }
                }
                .buttonStyle(OpenRowStyle())
            }
            let abilities = Facts.hasAbilities(game) ? pokemonID.map { facts.abilities($0, generation: game.generation) } ?? [] : []
            if !abilities.isEmpty || details.ability != nil {
                OpenFact(title: "Ability") {
                    Picker("Ability", selection: $details.ability) {
                        Text("None").tag(Int?.none)
                        // One from before it evolved or changed games stays visible.
                        if let a = details.ability, !abilities.contains(where: { $0.id == a }) {
                            Text(facts.ability(a)?.n ?? "#\(a)").tag(Optional(a))
                        }
                        ForEach(abilities) { a in
                            Text((facts.ability(a.id)?.n ?? "") + (a.hidden ? " (Hidden)" : "")).tag(Optional(a.id))
                        }
                    }
                    .labelsHidden()
                }
            }
            if CatchDetails.hasHeldItems(game) || details.heldItem != nil {
                NavigationLink { HeldItemPicker(game: game, types: types, selection: $details.heldItem) } label: {
                    OpenFact(title: "Held Item") {
                        HStack(spacing: 8) { Text(details.heldItem.map { Items.shared.item($0)?.name ?? "#\($0)" } ?? "None"); OpenArrow() }
                    }
                }
                .buttonStyle(OpenRowStyle())
            }
            DexHeading(title: Text("Moves"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                ForEach(0..<min(details.moves.count + 1, 4), id: \.self) { move($0) }
            }
            numbers
            // At the end, so it doesn't push away the field you type in.
            if let pokemonID, let level = details.level, let stats = details.stats(of: pokemonID, in: game) {
                StatHexagon(stats: stats, full: StatHexagon.full(level: level), label: "Stats")
            }
        } actions: { EmptyView() }
        .keyboardDismissable()
    }

    private func move(_ slot: Int) -> some View {
        let id = details.moves.indices.contains(slot) ? details.moves[slot] : nil
        let m = id.flatMap { Facts.shared.move($0, in: game) }
        return NavigationLink {
            CatchMovePicker(pokemonID: pokemonID, game: game, taken: Set(details.moves),
                            selection: Binding(get: { id }, set: { details.setMove(slot, $0) }))
        } label: {
            Group { if let id { Text(m?.name ?? "#\(id)") } else { Label("Add Move", systemImage: "plus") } }
                .font(.headline).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 50)
                .background(id == nil ? Color.box(0.1) : TypeShade.tile(m?.type ?? "normal"), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(OpenRowStyle())
    }

    /// IVs and EVs side by side.
    @ViewBuilder private var numbers: some View {
        let most = CatchDetails.maxIV(game), hasEVs = CatchDetails.hasEVs(game) || !details.evs.isEmpty
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            DexHeading(title: Text(hasEVs ? "IVs and EVs" : "IVs"))
            Text("IV").frame(width: 64)
            if hasEVs { Text("EV").frame(width: 78) }
        }
        .font(.headline).foregroundStyle(.primary)
        ForEach(Facts.statNames.indices, id: \.self) { s in
            HStack(spacing: 8) {
                StatColor.name(s).font(.headline)
                Spacer(minLength: 0)
                OpenNumber(title: "\(Facts.statNames[s]) IV", value: Binding(get: { details.iv(s) }, set: { details.setIV(s, $0, max: most) }), width: 64)
                if hasEVs {
                    OpenNumber(title: "\(Facts.statNames[s]) EV", value: Binding(get: { details.ev(s) }, set: { details.setEV(s, $0, max: StatCheck.maxEV(game)) }), width: 78)
                }
            }
            .openRow(2)
        }
        WrapLayout(spacing: 8) {
            if let pokemonID, StatCheck.covers(game) {
                NavigationLink { StatCheckView(pokemonID: pokemonID, game: game, details: $details) } label: { chip("IV Calculator") }
            }
            if details.ivs.isEmpty {
                Button { details.ivs = Array(repeating: most, count: 6) } label: { chip("All IVs \(most)") }
            } else {
                Button { details.ivs = [] } label: { chip("Clear IVs") }
            }
            if !details.evs.isEmpty { Button { details.evs = [] } label: { chip("Clear EVs") } }
        }
        .buttonStyle(OpenRowStyle())
        .padding(.top, 10)
    }

    private func chip(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 38).background(Color.box(0.12), in: .capsule)
    }
}

/// The items of a game, balls and TMs left out.
struct HeldItemPicker: View {
    let game: Game
    let types: [String]
    @Binding var selection: Int?
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        let here = Items.shared.all.filter { $0.games.contains(game) && $0.kind != .balls }
        let shown = here.filter { search.isEmpty || $0.name.matchesSearch(search) }
        ChoicePage(title: "Held Item", types: types, prompt: "Item", search: $search) {
            ForEach([.held] + Items.Kind.allCases.filter { $0 != .held }, id: \.self) { kind in
                let items = shown.filter { $0.kind == kind }
                if !items.isEmpty {
                    DexHeading(title: Text(kind.name))
                    ForEach(items) { i in
                        ChoiceRow(on: selection == i.id) { selection = i.id; dismiss() } label: {
                            ItemImage(item: i).frame(width: 34, height: 34)
                            Text(i.name).font(.headline)
                        }
                    }
                }
            }
        } actions: {
            Button("Clear") { selection = nil; dismiss() }.disabled(selection == nil)
        }
    }
}

/// The moves of a game: first what the Pokémon learns there.
struct CatchMovePicker: View {
    let pokemonID: Int?
    let game: Game
    let taken: Set<Int>
    /// Without what it can't learn there, as far as that is known.
    var onlyOwn = false
    @Binding var selection: Int?
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    private let store = GameDataStore.shared

    var body: some View {
        let facts = Facts.shared
        let index = facts.groupIndex(game), group = facts.group(game)
        let own = own(group)
        let shown = facts.moves.filter { m in
            index.map(m.groups.contains) ?? true && (selection == m.id || !taken.contains(m.id))
                && (search.isEmpty || m.name.matchesSearch(search))
        }
        ChoicePage(title: "Move", types: pokemonID.flatMap(Pokedex.shared.entry)?.types ?? ["normal"], prompt: "Move", search: $search) {
            section(pokemonID.map { Pokedex.shared.name($0) } ?? "", shown.filter { own.contains($0.id) })
            // Smeargle can sketch any move.
            if !onlyOwn || own.isEmpty || pokemonID == 235 { section(own.isEmpty ? "Moves" : "Other Moves", shown.filter { !own.contains($0.id) }) }
        } actions: {
            Button("Clear") { selection = nil; dismiss() }.disabled(selection == nil)
        }
        .task { if let group { await store.load(group) } }
    }

    /// Also what its earlier stages learn: those moves stay when it evolves.
    private func own(_ group: Facts.Group?) -> Set<Int> {
        guard let group, let learnset = store.learnset(group), let entry = pokemonID.flatMap(Pokedex.shared.entry) else { return [] }
        var ids = Set(learnset.rows(entry).flatMap { $0.rows.map(\.move) })
        var parent = Pokedex.shared.parent(of: entry.dex)
        while let p = parent {
            if let e = Pokedex.shared.base(of: p) { ids.formUnion(learnset.rows(e).flatMap { $0.rows.map(\.move) }) }
            parent = Pokedex.shared.parent(of: p)
        }
        return ids
    }

    @ViewBuilder private func section(_ title: String, _ moves: [Facts.Move]) -> some View {
        if !moves.isEmpty {
            DexHeading(title: Text(title))
            ForEach(moves) { m in
                ChoiceRow(on: selection == m.id) { selection = m.id; dismiss() } label: { MoveRow(move: Facts.shared.move(m.id, in: game) ?? m) }
            }
        }
    }
}
