import SwiftUI

/// One box of the living Dex, like in Pokémon HOME: 30 places, 6 across.
struct DexBox: Identifiable, Equatable {
    static let size = 30
    let number: Int
    let entries: [PokemonEntry]
    let have: Int

    var id: Int { number }
    var range: String {
        guard let first = entries.first, let last = entries.last else { return "" }
        return first.dex == last.dex ? first.dexLabel : "\(first.dexLabel) – \(last.dexLabel)"
    }

    /// Boxes in Dex order. `pool` decides the places, so they never move when something is caught.
    static func boxes(_ pool: [PokemonEntry], isFilled: (PokemonEntry) -> Bool) -> [DexBox] {
        stride(from: 0, to: pool.count, by: size).map { start in
            let part = Array(pool[start..<min(start + size, pool.count)])
            return DexBox(number: start / size + 1, entries: part, have: part.filter(isFilled).count)
        }
    }
}

/// What a box's title line and the Go to Box menu show.
struct BoxInfo: Identifiable {
    let number: Int
    let range: String
    let have: Int
    let total: Int
    var id: Int { number }
}

/// Boxes below each other, each a card with its places 6 across, plus Go to Box.
struct BoxStack<Header: View, Slots: View>: View {
    let boxes: [BoxInfo]
    let shiny: Bool
    @ViewBuilder let header: Header
    /// The places of the box at this index.
    @ViewBuilder let slots: (Int) -> Slots

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 6)

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                header
                if boxes.count > 1 {
                    Menu {
                        ForEach(boxes) { box in
                            Button {
                                withAnimation { proxy.scrollTo(box.number, anchor: .top) }
                            } label: {
                                Text("Box \(box.number) · \(box.have) / \(box.total)")
                                Text(box.range)
                            }
                        }
                    } label: {
                        Label("Go to Box", systemImage: "arrow.down.to.line")
                    }
                    .menuOrder(.fixed)
                    .buttonStyle(.bordered)
                }
                LazyVStack(spacing: 14) {
                    ForEach(Array(boxes.enumerated()), id: \.element.id) { index, box in
                        card(box, index).id(box.number)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom)
            }
        }
    }

    private func card(_ box: BoxInfo, _ index: Int) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Box \(box.number)").font(.headline)
                Text(box.range).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if box.total > 0 && box.have == box.total {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(shiny ? .yellow : .green)
                }
                Text("\(box.have) / \(box.total)").font(.subheadline.monospacedDigit())
            }
            LazyVGrid(columns: columns, spacing: 4) { slots(index) }
        }
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// The collection as boxes: each Pokémon keeps its place, missing ones leave theirs empty.
struct BoxesView<Header: View>: View {
    let boxes: [DexBox]
    let mode: CollectionMode
    let byPokemon: [Int: [CaughtRecord]]
    /// Pokémon that match the search and filter; the others are faded. nil = all.
    let highlighted: Set<Int>?
    let isFilled: (PokemonEntry) -> Bool
    let onQuickAdd: (PokemonEntry) -> Void
    @ViewBuilder let header: Header

    var body: some View {
        BoxStack(boxes: boxes.map { BoxInfo(number: $0.number, range: $0.range, have: $0.have, total: $0.entries.count) },
                 shiny: mode.isShiny) {
            header
        } slots: { index in
            ForEach(boxes[index].entries) { slot($0) }
        }
    }

    private func slot(_ entry: PokemonEntry) -> some View {
        let filled = isFilled(entry)
        return NavigationLink(value: entry) {
            SpriteView(id: entry.id, shiny: mode.isShiny && filled, dimmed: !filled)
                .opacity(filled ? 1 : 0.5)
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .background(filled ? AnyShapeStyle((mode.isShiny ? Color.yellow : .green).opacity(0.15))
                                   : AnyShapeStyle(.fill.quaternary),
                            in: RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topTrailing) {
                    if (byPokemon[entry.id] ?? []).contains(where: \.needsEvolution) {
                        Image(systemName: "arrow.up.circle.fill").font(.caption2).foregroundStyle(.orange).padding(2)
                    }
                }
                .opacity(highlighted?.contains(entry.id) ?? true ? 1 : 0.2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.displayName), \(filled ? "caught" : "missing")")
        .contextMenu {
            Section("\(entry.displayName) \(entry.dexLabel)") {
                Button(mode.isShiny ? "Add Shiny" : "Add Catch", systemImage: "plus") { onQuickAdd(entry) }
            }
        }
    }
}
