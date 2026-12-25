import SwiftUI

/// One move: values, effect, its TM and who learns it, in one game.
struct MoveView: View {
    let id: Int
    let start: Game?
    /// Opened from its egg moves.
    var child: PokemonEntry?
    @AppStorage("movesGroup") private var lastGroup = ""
    @State private var group: Facts.Group?
    @State private var way = Learnset.Way.level

    var body: some View {
        let groups = (Facts.shared.move(id)?.groups ?? []).map { Facts.shared.groups[$0] }
        let move = Facts.shared.move(id, in: group?.list.first) ?? Facts.shared.move(id)
        OpenPage(title: move?.name ?? "", types: [move?.type ?? "normal"]) {
            if let move { top(move) }
        } content: {
            if let move {
                Section {
                    if let group { group.list.namesText().font(.headline).openRow() }
                    bars(move).openRow(6)
                    GameText(kind: .move, id: id, english: move.text).openRow(6)
                    let reach = Facts.shared.reach(of: move, generation: group?.list.first?.generation ?? Facts.newestGeneration)
                    if !reach.isEmpty {
                        DexHeading(title: Text("Effectiveness"))
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(reach, id: \.factor) { FactorLine(factor: $0.factor, types: $0.types) {} }
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            if let group { LearnsetLoader(group: group) { learned($0, group) }.openRow() }
        } actions: {
            GroupMenu(groups: groups, chosen: $group)
        }
        .onAppear {
            guard group == nil else { return }
            group = [start.flatMap(Facts.shared.group), groups.first { $0.id == lastGroup }, groups.last].compactMap { $0 }.first(where: groups.contains)
        }
        .onChange(of: group) { old, new in if old != nil, let new { lastGroup = new.id } }
    }

    // MARK: Values

    private func top(_ m: Facts.Move) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            OpenTitle(m.name)
            HStack(spacing: 8) {
                // It stands on its own color.
                TypeBadge(type: m.type).overlay { Capsule().strokeBorder(.primary.opacity(0.45)) }
                MoveKindBadge(kind: m.kind).accessibilityHidden(true)
                Text(m.kind.name).font(.headline)
            }
        }
        // The colors end in points: room so nothing hangs over them.
        .padding(.bottom, 34)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bars(_ m: Facts.Move) -> some View {
        VStack(spacing: 9) {
            MoveBar(title: "Power", value: m.power.map { "\($0)" }, part: Double(m.power ?? 0) / 150)
            MoveBar(title: "Accuracy", value: m.accuracy.map { "\($0) %" }, part: Double(m.accuracy ?? 0) / 100, place: 1)
            MoveBar(title: "PP", value: m.pp.map { "\($0)" }, part: Double(m.pp ?? 0) / 40, place: 2)
            if let c = m.chance { MoveBar(title: "Effect Chance", value: "\(c) %", part: Double(c) / 100, place: 3) }
            if m.priority != 0 { MoveBar(title: "Priority", value: Self.priority(m), part: nil) }
        }
    }

    static func priority(_ m: Facts.Move) -> String { m.priority > 0 ? "+\(m.priority)" : "−\(-m.priority)" }

    // MARK: Who learns it

    @ViewBuilder private func learned(_ l: Learnset, _ group: Facts.Group) -> some View {
        if let child {
            let parents = EggParents.find(move: id, child: child, in: l, generation: group.generation)
            if !parents.isEmpty {
                heading("Possible Parents", count: parents.count)
                pokemon(parents.map { ($0.entry, $0.label) })
            }
        }
        if let tm = l.machine(of: id) {
            heading(tm)
            if let price = Prices.shared.label(machine: tm, in: group.list[0]) { PriceLine(price: price).padding(.bottom, 4) }
            MachinePlaces(name: tm, games: group.list)
        }
        let all = l.learners(of: id)
        if let shown = all.first(where: { $0.way == way }) ?? all.first {
            heading("Learned By")
            WayPicker(ways: all.map(\.way), shown: shown.way, counts: all.map(\.pokemon.count)) { way = $0 }
            pokemon(shown.pokemon.map { ($0.entry, $0.label) })
        }
    }

    private func heading(_ title: String, count: Int? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.title2.bold())
            if let count { Text("\(count)").font(.headline).foregroundStyle(.secondary) }
        }
        .padding(.top, 18)
        .accessibilityAddTraits(.isHeader)
    }

    /// Tiles in a grid. Its lines are rows of the page, so only those on screen load.
    @ViewBuilder private func pokemon(_ list: [(entry: PokemonEntry, label: String)]) -> some View {
        let lines = stride(from: 0, to: list.count, by: 4).map { Array(list[$0..<min($0 + 4, list.count)]) }
        ForEach(lines, id: \.first?.entry.id) { line in
            HStack(alignment: .top, spacing: 8) {
                ForEach(line, id: \.entry.id) { tile($0.entry, $0.label) }
                ForEach(line.count..<4, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
        }
    }

    private func tile(_ e: PokemonEntry, _ label: String) -> some View {
        PaneLink(value: e) {
            VStack(spacing: 1) {
                SpriteView(id: e.id, shiny: false).frame(width: 64, height: 64)
                Text(e.displayName).font(.caption).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                if !label.isEmpty { MoveTileLabel(text: label) }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
    }
}

private struct MoveTileLabel: View {
    let text: String
    @Environment(\.entryTint) private var tint
    var body: some View { Text(text).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(tint ?? .secondary) }
}

/// A value of a move as a bar, like the stats of a Pokémon.
private struct MoveBar: View {
    let title: String
    let value: String?
    /// How full it is; nil = no bar.
    let part: Double?
    /// The bars grow after each other.
    var place = 0
    @Environment(\.entryTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(tint ?? .secondary)
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: 104, alignment: .leading)
            Text(value ?? "–").fontWeight(.semibold).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(width: 58, alignment: .trailing)
            GeometryReader { g in
                if let part {
                    Capsule().fill(.fill.tertiary).overlay(alignment: .leading) {
                        Capsule().fill(tint ?? .accentColor).frame(width: grown ? g.size.width * min(max(part, 0), 1) : 0)
                    }
                }
            }
            .frame(height: 8)
        }
        .animation(reduceMotion ? nil : StatMotion.change, value: part)
        .onAppear { withAnimation(reduceMotion ? nil : StatMotion.grow(place)) { grown = true } }
        .accessibilityElement(children: .combine)
    }
}
