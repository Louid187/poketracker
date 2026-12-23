import SwiftUI

/// The row in the forms that opens the battle details.
struct CatchDetailsLink: View {
    @Binding var details: CatchDetails
    /// As it is now, so after evolving.
    let pokemonID: Int?
    let game: Game

    var body: some View {
        NavigationLink {
            CatchDetailsView(details: $details, pokemonID: pokemonID, game: game)
        } label: {
            LabeledContent("Battle Details", value: details.summary)
        }
    }
}

/// Level, nature, ability, held item, moves and IVs of a catch.
struct CatchDetailsView: View {
    @Binding var details: CatchDetails
    let pokemonID: Int?
    let game: Game

    var body: some View {
        let facts = Facts.shared
        Form {
            Section {
                LabeledContent("Level") {
                    number(Binding(get: { details.level }, set: { details.level = $0.map { min(max($0, 1), 100) } }), "Level")
                }
                if CatchDetails.hasNatures(game) || details.nature != nil {
                    Picker("Nature", selection: $details.nature) {
                        Text("None").tag(String?.none)
                        ForEach(Nature.all) { n in
                            Text(n.effect.isEmpty ? n.name : "\(n.name) (\(n.effect))").tag(Optional(n.id))
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
                let abilities = Facts.hasAbilities(game) ? pokemonID.map { facts.abilities($0, generation: game.generation) } ?? [] : []
                if !abilities.isEmpty || details.ability != nil {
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
                }
                if CatchDetails.hasHeldItems(game) || details.heldItem != nil {
                    NavigationLink {
                        HeldItemPicker(game: game, selection: $details.heldItem)
                    } label: {
                        LabeledContent("Held Item", value: details.heldItem.map { Items.shared.item($0)?.name ?? "#\($0)" } ?? "None")
                    }
                }
            }
            Section("Moves") {
                ForEach(0..<min(details.moves.count + 1, 4), id: \.self) { slot in
                    let move = details.moves.indices.contains(slot) ? details.moves[slot] : nil
                    NavigationLink {
                        CatchMovePicker(pokemonID: pokemonID, game: game, taken: Set(details.moves),
                                        selection: Binding(get: { move }, set: { details.setMove(slot, $0) }))
                    } label: {
                        if let move {
                            if let m = facts.move(move, in: game) { MoveRow(move: m) } else { Text("#\(move)") }
                        } else {
                            Label("Add Move", systemImage: "plus")
                        }
                    }
                }
                .onDelete { offsets in offsets.sorted(by: >).forEach { details.setMove($0, nil) } }
            }
            Section("IVs") {
                let most = CatchDetails.maxIV(game)
                ForEach(Facts.statNames.indices, id: \.self) { stat in
                    LabeledContent(Facts.statNames[stat]) {
                        number(Binding(get: { details.iv(stat) }, set: { details.setIV(stat, $0, max: most) }), Facts.statNames[stat])
                    }
                }
                if let pokemonID, StatCheck.covers(game) {
                    NavigationLink("Stat Check") { StatCheckView(pokemonID: pokemonID, game: game, details: $details) }
                }
                if details.ivs.contains(where: { $0 >= 0 }) {
                    Button("Clear IVs", role: .destructive) { details.ivs = [] }
                } else {
                    Button("All \(most)") { details.ivs = Array(repeating: most, count: 6) }
                }
            }
        }
        .keyboardDismissable()
        .themed()
        .pageTitle("Battle Details")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func number(_ value: Binding<Int?>, _ title: String) -> some View {
        TextField(title, value: value, format: .number, prompt: Text("–"))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
    }
}

/// The items of a game, balls and TMs left out.
private struct HeldItemPicker: View {
    let game: Game
    @Binding var selection: Int?
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        let here = Items.shared.all.filter { $0.games.contains(game) && $0.kind != .balls }
        let shown = here.filter { search.isEmpty || $0.name.matchesSearch(search) }
        List {
            if selection != nil && search.isEmpty {
                Button("None", role: .destructive) { selection = nil; dismiss() }
            }
            ForEach(Items.Kind.allCases, id: \.self) { kind in
                let items = shown.filter { $0.kind == kind }
                if !items.isEmpty {
                    Section(kind.name) {
                        ForEach(items) { i in
                            Button { selection = i.id; dismiss() } label: {
                                HStack {
                                    Text(i.name).foregroundStyle(Color.primary)
                                    Spacer()
                                    if selection == i.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                                }
                            }
                        }
                    }
                }
            }
        }
        .pinnedSearch(text: $search, prompt: "Item")
        .themed()
        .pageTitle("Held Item")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The moves of a game: first what the Pokémon learns there.
private struct CatchMovePicker: View {
    let pokemonID: Int?
    let game: Game
    let taken: Set<Int>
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
        List {
            if selection != nil && search.isEmpty {
                Button("Remove", role: .destructive) { selection = nil; dismiss() }
            }
            section(pokemonID.map { Pokedex.shared.name($0) } ?? "", shown.filter { own.contains($0.id) })
            section(own.isEmpty ? "Moves" : "Other Moves", shown.filter { !own.contains($0.id) })
        }
        .pinnedSearch(text: $search, prompt: "Move")
        .themed()
        .pageTitle("Move")
        .navigationBarTitleDisplayMode(.inline)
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
            Section(title) {
                ForEach(moves) { m in
                    Button { selection = m.id; dismiss() } label: {
                        HStack {
                            MoveRow(move: Facts.shared.move(m.id, in: game) ?? m).foregroundStyle(Color.primary)
                            if selection == m.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                    }
                }
            }
        }
    }
}

/// Where a catch can move from where it is now.
struct TransferView: View {
    let record: CaughtRecord

    var body: some View {
        let targets = Transfers.shared.targets(for: record.currentPokemonID, caughtIn: record.game, at: record.location)
        List {
            Section {
                HStack(spacing: 12) {
                    SpriteView(id: record.currentPokemonID, shiny: record.isShiny).frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Pokedex.shared.name(record.currentPokemonID)).font(.headline)
                        Text("In \(record.location.nameText)")
                    }
                }
            }
            section("There and Back", targets.filter(\.canReturn))
            section("One Way", targets.filter { !$0.canReturn })
        }
        .overlay {
            if targets.isEmpty { ContentUnavailableView("Stays Where It Is", systemImage: "lock") }
        }
        .themed()
        .pageTitle("Where Can It Go?")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func section(_ title: String, _ targets: [Transfers.Target]) -> some View {
        if !targets.isEmpty {
            Section(title) {
                ForEach(targets) { t in
                    VStack(alignment: .leading, spacing: 4) {
                        if let name = t.place.name { Text(name).font(.headline) } else { t.games.namesText().font(.headline) }
                        Text(t.via.isEmpty ? (t.place.name == nil ? "Trade" : "Direct") : "With \(t.via.joined(separator: ", "))")
                            .font(.subheadline).foregroundStyle(.secondary)
                        ForEach(t.notes, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary) }
                        if let until = t.until.flatMap(Self.date) {
                            Label("Until \(until)", systemImage: "calendar.badge.exclamationmark").font(.subheadline).foregroundStyle(.orange)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private static func date(_ day: String) -> String? {
        (try? Date(day, strategy: .iso8601.year().month().day())).map {
            $0.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
        }
    }
}
