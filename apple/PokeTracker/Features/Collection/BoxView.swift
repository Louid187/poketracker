import SwiftUI

/// One box of the living Dex, like in Pokémon HOME: 30 places, 6 across.
struct DexBox: Identifiable, Equatable {
    static let size = 30
    let number: Int
    /// "Gen 3" or "Forms" when the boxes are split up, else empty.
    var part = ""
    let entries: [PokemonEntry]
    let have: Int

    var id: Int { number }
    var range: String {
        guard let first = entries.first, let last = entries.last else { return "" }
        let numbers = first.dex == last.dex ? first.dexLabel : "\(first.dexLabel) – \(last.dexLabel)"
        return part.isEmpty ? numbers : "\(part) \(numbers)"
    }

    /// Boxes in Dex order. `pool` decides the places, so they never move when something is caught.
    /// Optional: each generation starts a new box; forms get their own boxes after all species.
    static func boxes(_ pool: [PokemonEntry], byGeneration: Bool = false, formsApart: Bool = false, extrasAfter: Bool = false,
                      isFilled: (PokemonEntry) -> Bool) -> [DexBox] {
        let dex = Pokedex.shared
        let isForm = { (e: PokemonEntry) in dex.base(of: e.dex)?.id != e.id }
        let isApart = { (e: PokemonEntry) in formsApart ? isForm(e) : extrasAfter && FormList.isExtra(e.id) }
        let main = pool.filter { !isApart($0) }
        var runs: [(part: String, entries: [PokemonEntry])] = []
        if byGeneration {
            // A form beside its species counts to the species' generation, so Dex order stays whole.
            let groups = Dictionary(grouping: main) { dex.base(of: $0.dex)?.generation ?? $0.generation }
            runs = groups.keys.sorted().map { ("Gen \($0)", groups[$0] ?? []) }
        } else {
            runs = [("", main)]
        }
        if formsApart || extrasAfter { runs.append(("Forms", pool.filter(isApart))) }

        var out: [DexBox] = []
        for run in runs {
            for start in stride(from: 0, to: run.entries.count, by: size) {
                let places = Array(run.entries[start..<min(start + size, run.entries.count)])
                out.append(DexBox(number: out.count + 1, part: run.part, entries: places,
                                  have: places.filter(isFilled).count))
            }
        }
        return out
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
    @Binding var fill: BoxFill
    /// What Mark Box marks in the box at this index.
    let markable: (Int) -> [Int]
    /// Opens at this box, only to look at it.
    var target: Int?
    @ViewBuilder let header: Header
    /// The places of the box at this index.
    @ViewBuilder let slots: (Int) -> Slots

    /// Went to `target` already: coming back from a page keeps the place.
    @State private var arrived = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 6)

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                header
                HStack {
                    if boxes.count > 1 { jumpMenu(proxy) }
                    if !fill.active && !boxes.isEmpty && target == nil {
                        Button("Fill Boxes", systemImage: "checkmark.circle") { fill = BoxFill(active: true) }
                            .buttonStyle(.bordered)
                    }
                }
                LazyVStack(spacing: 14) {
                    ForEach(Array(boxes.enumerated()), id: \.element.id) { index, box in
                        card(box, index).id(box.number)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom)
            }
            .task(id: target) {
                guard let target, !arrived else { return }
                // Twice: boxes further down only get their real height once they are on screen.
                for wait in [50, 250] {
                    try? await Task.sleep(for: .milliseconds(wait))
                    proxy.scrollTo(target, anchor: .center)
                }
                arrived = !Task.isCancelled
            }
        }
    }

    private func jumpMenu(_ proxy: ScrollViewProxy) -> some View {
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
            if fill.active {
                let open = markable(index)
                if !open.isEmpty {
                    let all = fill.marked.isSuperset(of: open)
                    Button(all ? "Clear Box" : "Mark Box", systemImage: all ? "xmark.circle" : "checkmark.circle") {
                        fill.toggleAll(open)
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// The collection as boxes: each Pokémon keeps its place, missing ones leave theirs empty.
struct BoxesView<Header: View>: View {
    let boxes: [DexBox]
    let mode: CollectionMode
    /// Shiny and normal catches together; a shiny one wins.
    var combined = false
    let byPokemon: [Int: [CaughtRecord]]
    /// Catches waiting to become a Pokémon.
    var waiting: [Int: [CaughtRecord]] = [:]
    /// Pokémon that match the search and filter; the others are faded. nil = all.
    let highlighted: Set<Int>?
    let isFilled: (PokemonEntry) -> Bool
    @Binding var fill: BoxFill
    /// The Pokémon whose place is outlined.
    var target: Int?
    @ViewBuilder let header: Header

    private func isCaught(_ e: PokemonEntry) -> Bool { !(byPokemon[e.id] ?? []).isEmpty }

    var body: some View {
        BoxStack(boxes: boxes.map { BoxInfo(number: $0.number, range: $0.range, have: $0.have, total: $0.entries.count) },
                 shiny: mode.isShiny, fill: $fill,
                 markable: { index in
                     boxes[index].entries.filter { !isCaught($0) && highlighted?.contains($0.id) ?? true }.map(\.id)
                 }, target: boxes.first { $0.entries.contains { $0.id == target } }?.number) {
            header
        } slots: { index in
            ForEach(boxes[index].entries) { slot($0).targetBorder($0.id == target) }
        }
    }

    @ViewBuilder
    private func slot(_ entry: PokemonEntry) -> some View {
        if fill.active {
            let caught = isCaught(entry)
            Button { fill.toggle(entry.id) } label: { place(entry, marked: !caught && fill.marked.contains(entry.id)) }
                .buttonStyle(.plain)
                .disabled(caught)
        } else {
            PaneLink(value: entry) { place(entry, marked: false) }
                .buttonStyle(.plain)
                .quickMenu(entry.id)
        }
    }

    private func place(_ entry: PokemonEntry, marked: Bool) -> some View {
        let filled = isFilled(entry) || marked
        let shiny = filled && (mode.isShiny || (byPokemon[entry.id] ?? []).contains(where: \.isShiny))
        let coming = marked || isCaught(entry) ? [] : waiting[entry.id] ?? []
        return SpriteView(id: entry.id, shiny: shiny || coming.contains(where: \.isShiny), dimmed: !filled && coming.isEmpty)
            .opacity(filled || !coming.isEmpty ? 1 : 0.5)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .background(filled ? AnyShapeStyle((shiny ? Color.yellow : .green).opacity(0.15))
                               : AnyShapeStyle(.fill.quaternary),
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if (byPokemon[entry.id] ?? []).contains(where: \.isWaitingToEvolve) {
                    Image(systemName: "arrow.up.circle.fill").font(.caption2).foregroundStyle(.orange).padding(2)
                }
            }
            .waitingBorder(!coming.isEmpty)
            .shinyBorder(shiny && !marked)
            .boxMark(marked)
            .opacity(highlighted?.contains(entry.id) ?? true ? 1 : 0.2)
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(entry.displayName), \(marked ? "marked" : shiny ? "shiny" : filled ? "caught" : coming.isEmpty ? "missing" : "waiting to evolve")")
    }
}

extension View {
    /// The golden border of a place that holds a shiny.
    func shinyBorder(_ on: Bool) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.45),
                                                          Color(red: 0.85, green: 0.6, blue: 0.1)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2.5)
            }
        }
    }
}

/// All, Shiny or Normal above the collection's boxes and the game profiles (grid and boxes).
struct BoxModePicker: View {
    @AppStorage("boxesCombined") private var combined = true
    @AppStorage("collectionMode") private var modeRaw = CollectionMode.shiny.rawValue

    var body: some View {
        Picker("Collection", selection: Binding(
            get: { combined ? "all" : modeRaw },
            set: {
                combined = $0 == "all"
                if $0 != "all" { modeRaw = $0 }
            })) {
                Text("All").tag("all")
                ForEach(CollectionMode.allCases) { Text($0.name).tag($0.rawValue) }
            }
            .segmented()
            .padding(.horizontal)
            .padding(.top, 8)
    }
}
