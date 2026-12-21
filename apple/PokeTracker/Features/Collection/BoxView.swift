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
                                Text("Box \(box.number) · \(box.have) / \(box.entries.count)")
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
                    ForEach(boxes) { box in
                        boxCard(box).id(box.number)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom)
            }
        }
    }

    private func boxCard(_ box: DexBox) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Box \(box.number)").font(.headline)
                Text(box.range).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if box.have == box.entries.count {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(mode.isShiny ? .yellow : .green)
                }
                Text("\(box.have) / \(box.entries.count)").font(.subheadline.monospacedDigit())
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(box.entries) { slot($0) }
            }
        }
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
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
