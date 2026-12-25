import SwiftData
import SwiftUI

/// The columns of a table of moves (user, 2026-12-23: idea 2, "Table"). A column nothing has a value for stays away.
struct MoveColumns: Equatable {
    /// What stands in front of the moves: "Lv.", "TM" or nothing.
    var label: String?
    var accuracy = true
    var pp = true

    init(_ moves: [Facts.Move], label: String? = nil) {
        self.label = label
        accuracy = moves.contains { $0.accuracy != nil }
        pp = moves.contains { $0.pp != nil }
    }

    /// The heading over the labels of a way to learn moves.
    static func label(_ way: Learnset.Way) -> String? {
        switch way {
        case .level: "Lv."
        case .machine: "TM"
        default: nil
        }
    }

    var labelWidth: CGFloat { label == "TM" ? 52 : 36 }
}

/// One move in one line, with its values in columns; a line in the type's color stands before the name.
struct MoveTableRow: View {
    let move: Facts.Move
    var label = ""
    let columns: MoveColumns

    var body: some View {
        HStack(spacing: 8) {
            if columns.label != nil {
                Text(label).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    .frame(width: columns.labelWidth, alignment: .leading)
            }
            RoundedRectangle(cornerRadius: 2).fill(PokemonType.color(move.type)).frame(width: 5, height: 28)
            Text(move.name).fontWeight(.medium)
            MoveKindBadge(kind: move.kind)
            Spacer(minLength: 0)
            value(move.power).font(.headline)
            if columns.accuracy { value(move.accuracy, dimmed: true) }
            if columns.pp { value(move.pp, width: 28, dimmed: true) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .contentShape(.rect)
        .accessibilityElement()
        .accessibilityLabel([label, move.name, Terms.type(move.type), move.kind.name].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityValue([("Power", move.power), ("Accuracy", move.accuracy), ("PP", move.pp)]
            .compactMap { name, v in v.map { "\(name) \($0)" } }.joined(separator: ", "))
    }

    private func value(_ v: Int?, width: CGFloat = 38, dimmed: Bool = false) -> some View {
        Text(v.map { "\($0)" } ?? "–").monospacedDigit()
            .font(dimmed ? .subheadline : nil)
            .foregroundStyle(v == nil ? AnyShapeStyle(.tertiary) : dimmed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            .frame(width: width, alignment: .trailing)
    }
}

/// The headings over the columns.
struct MoveTableHeader: View {
    let columns: MoveColumns
    @Environment(\.entryTint) private var tint

    var body: some View {
        HStack(spacing: 8) {
            if let label = columns.label { Text(label).frame(width: columns.labelWidth, alignment: .leading) }
            Text("Move")
            Spacer(minLength: 0)
            Text("Pow.").frame(width: 38, alignment: .trailing)
            if columns.accuracy { Text("Acc.").frame(width: 38, alignment: .trailing) }
            if columns.pp { Text("PP").frame(width: 28, alignment: .trailing) }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint ?? .secondary)
        .textCase(nil)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityHidden(true)
    }
}

/// What a Pokémon learns in one game: its colors at the top, one way to learn moves at a time.
struct LearnsetView: View {
    let entry: PokemonEntry
    let profileID: UUID?
    @Query private var profiles: [GameProfile]
    @AppStorage("movesGroup") private var lastGroup = ""
    @State private var group: Facts.Group?
    @State private var way = Learnset.Way.level
    @State private var search = ""
    #if os(macOS)
    @FocusState private var searching: Bool
    #endif

    var body: some View {
        let groups = Facts.shared.learnsetGroups(entry)
        OpenPage(title: entry.displayName, types: entry.types) {
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        OpenTitle(entry.displayName)
                        Text("Moves").font(.headline)
                    }
                    Spacer()
                    SpriteView(id: entry.id, shiny: false).frame(width: 96, height: 96)
                }
                // A Mac window's toolbar crashes on a second search field, so there it is on the page.
                #if os(macOS)
                OpenSearch(prompt: "Move", text: $search, type: entry.types.first ?? "normal", focus: $searching).padding(.bottom, 30)
                #endif
            }
        } content: {
            if let group {
                Section {
                    group.list.namesText().font(.headline).openRow()
                    LearnsetLoader(group: group) { table($0.rows(entry), game: group.list.first) }.openRow()
                }
            }
        } actions: {
            GroupMenu(groups: groups, chosen: $group)
        }
        #if os(iOS)
        .searchable(text: $search, prompt: "Move")
        #endif
        .onAppear {
            guard group == nil else { return }
            let own = profiles.first { $0.id == profileID }.flatMap { Facts.shared.group($0.game) }
            group = [own, groups.first { $0.id == lastGroup }, groups.last].compactMap { $0 }.first(where: groups.contains)
        }
        .onChange(of: group) { old, new in if old != nil, let new { lastGroup = new.id } }
    }

    /// The chosen way; a search goes through all of them, each with its name.
    @ViewBuilder private func table(_ sections: [(way: Learnset.Way, rows: [Learnset.Row])], game: Game?) -> some View {
        if search.isEmpty {
            if let shown = sections.first(where: { $0.way == way }) ?? sections.first {
                WayPicker(ways: sections.map(\.way), shown: shown.way) { way = $0 }
                rows(shown.rows, shown.way, game)
            }
        } else {
            let found = sections.map { s in (way: s.way, rows: s.rows.filter { Facts.shared.move($0.move).map { $0.name.matchesSearch(search, or: $0.english) } == true }) }
                .filter { !$0.rows.isEmpty }
            ForEach(found, id: \.way) { s in
                EntryLabel(s.way.name).padding(.top, 8)
                rows(s.rows, s.way, game)
            }
            if found.isEmpty { Text("No Moves").foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private func rows(_ rows: [Learnset.Row], _ way: Learnset.Way, _ game: Game?) -> some View {
        let moves = rows.compactMap { r in Facts.shared.move(r.move, in: game).map { (row: r, move: $0) } }
        let columns = MoveColumns(moves.map(\.move), label: MoveColumns.label(way))
        MoveTableHeader(columns: columns)
        ForEach(moves, id: \.row) { m in
            PaneLink(value: way == .egg ? FactRoute.eggMove(m.move.id, game, entry) : .move(m.move.id, game)) {
                MoveTableRow(move: m.move, label: m.row.label, columns: columns)
            }
            .buttonStyle(OpenRowStyle())
        }
    }
}
