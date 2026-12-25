import SwiftUI

/// The Pokémon of one region in the Collection's grid (0.9.0).
struct DexRegion: Identifiable, Equatable {
    /// The generation; `forms` for the forms after the main Dex.
    let id: Int
    /// What the search and filter show.
    let entries: [PokemonEntry]
    let have: Int
    let total: Int

    static let forms = 100
    private static let names = ["Kanto", "Johto", "Hoenn", "Sinnoh", "Unova", "Kalos", "Alola", "Galar · Hisui", "Paldea"]
    private static let firsts = [1, 152, 252, 387, 495, 650, 722, 810, 906]

    static func name(_ generation: Int) -> String { names.indices.contains(generation - 1) ? names[generation - 1] : "Generation \(generation)" }
    static func faces(_ generation: Int) -> [Int] { firsts.indices.contains(generation - 1) ? [0, 3, 6].map { firsts[generation - 1] + $0 } : [] }

    var name: String { id == Self.forms ? "Forms" : Self.names.indices.contains(id - 1) ? Self.names[id - 1] : "Generation \(id)" }
    /// Its first partners, or its first forms.
    var faces: [Int] {
        Self.firsts.indices.contains(id - 1) ? [0, 3, 6].map { Self.firsts[id - 1] + $0 } : entries.prefix(3).map(\.id)
    }

    /// `pool` is counted, `shown` is listed; regions without anything to list are left out.
    static func regions(_ pool: [PokemonEntry], shown: [PokemonEntry], extrasAfter: Bool = false, isFilled: (PokemonEntry) -> Bool) -> [DexRegion] {
        let dex = Pokedex.shared
        // A form beside its species belongs to the species' region, as in the boxes.
        let region = { (e: PokemonEntry) in extrasAfter && FormList.isExtra(e.id) ? forms : dex.base(of: e.dex)?.generation ?? e.generation }
        let all = Dictionary(grouping: pool, by: region), listed = Dictionary(grouping: shown, by: region)
        return listed.keys.sorted().map { r in
            let part = all[r] ?? []
            return DexRegion(id: r, entries: listed[r] ?? [], have: part.filter(isFilled).count, total: part.count)
        }
    }
}

/// The name, partners and progress of a region; folds its Pokémon.
struct RegionHeader: View {
    let name: String
    let faces: [Int]
    let have: Int
    let total: Int
    let open: Bool
    var shiny = false

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: -10) {
                ForEach(faces, id: \.self) { SpriteView(id: $0, shiny: false).frame(width: 44, height: 40) }
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(name).font(.title3.bold()).minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text("\(have) / \(total)").font(.headline.monospacedDigit())
                }
                .lineLimit(1)
                OpenBar(share: Double(have) / Double(max(total, 1)), color: shiny ? Color.gold : .green, height: 6)
            }
            Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundStyle(.tertiary)
                .rotationEffect(.degrees(open ? 90 : 0))
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(open ? "open" : "folded")
    }
}

/// How a Pokémon of the Collection stands.
struct DexState {
    var caught = false
    var shiny = false
    /// Not caught, but something is waiting to become it.
    var waiting = false
    /// A catch of it still has to evolve.
    var evolves = false
    /// Marked while filling boxes, or chosen for Edit.
    var marked = false
    /// In a save file's Dex, but not in the save.
    var registered = false

    var lit: Bool { caught || waiting || marked }
    var name: String { marked ? "marked" : waiting ? "waiting to evolve" : registered ? "registered" : !caught ? "missing" : shiny ? "shiny" : "caught" }
}

/// A Pokémon on its types' colors: dark until caught, a golden border for a shiny.
struct CollectionTile: View {
    let entry: PokemonEntry
    let state: DexState
    var number = true
    var radius: CGFloat = 14
    /// Another number than the National Dex's.
    var label: String?

    var body: some View {
        ZStack {
            TypeFill(pokemonID: entry.id).opacity(state.lit ? 1 : 0.3)
            SpriteView(id: entry.id, shiny: state.shiny).padding(number ? 5 : 3).padding(.bottom, number ? 8 : 0).opacity(state.lit ? 1 : state.registered ? 0.75 : 0.4)
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(alignment: .bottom) {
            if number {
                Text(label ?? entry.dexLabel).font(.caption2.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(Color.ink.opacity(state.lit ? 0.95 : 0.5)).padding(.bottom, 3)
            }
        }
        .clipShape(.rect(cornerRadius: radius))
        .shinyBorder(state.shiny && state.caught && !state.marked, radius: radius)
        .waitingBorder(state.waiting && !state.marked, radius: radius)
        .overlay(alignment: .topTrailing) { if state.evolves && !state.marked { EvolveMark().font(.caption).padding(3) } }
        // White: the yellow border is for shinies. At the top: the number is at the bottom.
        .boxMark(state.marked, radius: radius, color: .mark, at: .topTrailing)
        .contentShape(.rect(cornerRadius: radius))
        .accessibilityElement()
        .accessibilityAddTraits(state.marked ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel("\(entry.displayName), \(state.name)")
    }
}

/// The orange arrow of a catch that still has to evolve; readable on every type's color.
struct EvolveMark: View {
    var body: some View { Image(systemName: "arrow.up.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.black, .orange) }
}

/// A Pokémon as a card of the list. The round button at its right lies on top, so it isn't part of the link.
struct CollectionCard: View {
    let entry: PokemonEntry
    let state: DexState
    let records: [CaughtRecord]
    let waiting: [CaughtRecord]

    var body: some View {
        HStack(spacing: 12) {
            SpriteView(id: entry.id, shiny: state.shiny).frame(width: 56, height: 52).opacity(state.lit ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName).font(.title3.bold())
                Text(detail).font(.subheadline.monospacedDigit()).opacity(0.85)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if state.evolves || state.waiting { EvolveMark().font(.title3) }
            Color.clear.frame(width: 40, height: 40)
        }
        .foregroundStyle(Color.ink.opacity(state.lit ? 1 : 0.75))
        .padding(8)
        .background { TypeFill(pokemonID: entry.id).opacity(state.lit ? 1 : 0.3) }
        .clipShape(.rect(cornerRadius: 16))
        .shinyBorder(state.shiny && state.caught, radius: 16)
        .overlay { if state.waiting { RoundedRectangle(cornerRadius: 16).strokeBorder(.orange, lineWidth: 2) } }
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityValue(state.name)
    }

    private var detail: String {
        if let first = waiting.first { return "\(entry.dexLabel) · from \(Pokedex.shared.name(first.currentPokemonID))" }
        guard let first = records.first else { return entry.dexLabel }
        let game = first.currentlyIn.map { "\(first.game.name) → \($0.name)" } ?? first.game.name
        return "\(entry.dexLabel) · \(game)" + (records.count > 1 ? " · ×\(records.count)" : "")
    }
}

/// A round button beside the search.
struct RoundIcon: View {
    let name: String
    var on = false
    var body: some View {
        Image(systemName: name).font(.body.weight(.semibold)).frame(width: 40, height: 40)
            .foregroundStyle(on ? .black : .primary)
            .background(on ? AnyShapeStyle(.yellow) : AnyShapeStyle(.primary.opacity(0.12)), in: .circle)
            .contentShape(.circle)
    }
}

/// A box's number, range and progress.
struct BoxTitle: View {
    let info: BoxInfo
    let shiny: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Box \(info.number)").font(.title2.bold())
            Text(info.range).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if info.total > 0 && info.have == info.total { Image(systemName: "checkmark.seal.fill").foregroundStyle(shiny ? Color.gold : .green) }
            Text("\(info.have) / \(info.total)").font(.headline.monospacedDigit())
        }
        .lineLimit(1)
    }
}

/// The places of a box, 6 across.
struct BoxPlaces<Place: View>: View {
    let count: Int
    /// Only as many rows as it needs; otherwise always as high as a full box, so nothing jumps at the last one.
    var fits = false
    @ViewBuilder let place: (Int) -> Place

    var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<(fits ? (count + 5) / 6 : DexBox.size / 6), id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row * 6..<row * 6 + 6, id: \.self) { slot in
                        if slot < count { place(slot) } else { Color.clear.aspectRatio(1, contentMode: .fit) }
                    }
                }
            }
        }
    }
}

/// The boxes of the Collection or a save file: below each other, or one at a time (user, 2026-12-24: both everywhere).
struct OpenBoxes<Place: View>: View {
    let boxes: [BoxInfo]
    /// The number of the box on screen, one at a time.
    @Binding var box: Int?
    @Binding var fill: BoxFill
    let shiny: Bool
    let markable: (Int) -> [Int]
    let jump: (String) -> Void
    @ViewBuilder let place: (_ box: Int, _ slot: Int) -> Place
    @AppStorage("boxesPaged") private var paged = false

    var body: some View {
        if paged {
            BoxPager(boxes: boxes, box: $box, fill: $fill, shiny: shiny, markable: markable, place: place)
        } else {
            BoxScroll(boxes: boxes, fill: $fill, shiny: shiny, markable: markable, jump: jump, place: place)
        }
    }
}

/// In the View menus.
struct OneBoxToggle: View {
    @AppStorage("boxesPaged") private var paged = false
    var body: some View { Toggle("One Box at a Time", systemImage: "rectangle.portrait.on.rectangle.portrait", isOn: $paged) }
}

/// All boxes below each other, to scroll through (user, 2026-12-24). Its boxes are rows of the page, so only those on screen are drawn.
struct BoxScroll<Place: View>: View {
    let boxes: [BoxInfo]
    @Binding var fill: BoxFill
    let shiny: Bool
    /// What Mark Box marks in the box at this index.
    let markable: (Int) -> [Int]
    /// Scrolls to the box with this id.
    let jump: (String) -> Void
    /// Only to look at one place: nothing to fill.
    var looking = false
    @Environment(\.pickingTeam) private var picking
    /// The places of the box at this index.
    @ViewBuilder let place: (_ box: Int, _ slot: Int) -> Place

    var body: some View {
        if boxes.isEmpty {
            ContentUnavailableView("No Pokémon", systemImage: "archivebox")
        } else {
            HStack(spacing: 8) {
                if !fill.active && !looking && !picking {
                    Button { withAnimation(.snappy) { fill = BoxFill(active: true) } } label: { button("Fill Boxes", "checkmark.circle") }.buttonStyle(OpenRowStyle())
                }
                if boxes.count > 1 {
                    Menu {
                        ForEach(boxes) { b in
                            Button { jump(Self.id(b)) } label: {
                                Text("Box \(b.number) · \(b.have) / \(b.total)")
                                Text(b.range)
                            }
                        }
                    } label: { button("Go to Box", "arrow.down.to.line") }
                        .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 10)
            ForEach(Array(boxes.enumerated()), id: \.element.number) { i, info in
                VStack(alignment: .leading, spacing: 10) {
                    BoxTitle(info: info, shiny: shiny)
                    BoxPlaces(count: info.total, fits: true) { place(i, $0) }
                    let open = fill.active ? markable(i) : []
                    if !open.isEmpty {
                        let all = fill.marked.isSuperset(of: open)
                        Button { fill.toggleAll(open) } label: {
                            Label(all ? "Clear Box" : "Mark Box", systemImage: all ? "xmark.circle" : "checkmark.circle").font(.headline).openRow(0)
                        }
                        .buttonStyle(OpenRowStyle())
                    }
                }
                .padding(12)
                .background(Color.box(0.07), in: .rect(cornerRadius: 20))
                .padding(.bottom, 12)
                .id(Self.id(info))
            }
        }
    }

    static func id(_ box: BoxInfo) -> String { "box\(box.number)" }

    private func button(_ title: String, _ icon: String) -> some View {
        Label(title, systemImage: icon).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.box(0.1), in: .rect(cornerRadius: 14))
    }
}

/// One box at a time: its number among the others, then its places, 6 across. Swiping goes to the next box.
struct BoxPager<Place: View>: View {
    let boxes: [BoxInfo]
    /// The number of the box on screen; nil = the first.
    @Binding var box: Int?
    @Binding var fill: BoxFill
    let shiny: Bool
    /// What Mark Box marks in the box at this index.
    let markable: (Int) -> [Int]
    /// The places of the box at this index.
    @ViewBuilder let place: (_ box: Int, _ slot: Int) -> Place
    @State private var showingAll = false

    @Environment(\.pickingTeam) private var picking

    var body: some View {
        let index = boxes.firstIndex { $0.number == box } ?? 0
        if boxes.isEmpty {
            ContentUnavailableView("No Pokémon", systemImage: "archivebox")
        } else {
            let info = boxes[index]
            VStack(alignment: .leading, spacing: 10) {
                numbers(index)
                BoxTitle(info: info, shiny: shiny)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(Array(boxes.enumerated()), id: \.element.number) { i, b in
                            BoxPlaces(count: b.total) { place(i, $0) }.containerRelativeFrame(.horizontal)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $box)
                .padding(8)
                .background(Color.box(0.07), in: .rect(cornerRadius: 20))
                filling(index)
            }
        }
    }

    /// Seven beside each other fit; with more, the ones around this box and a button for all of them.
    private func numbers(_ index: Int) -> some View {
        let few = boxes.count <= 7
        let start = index / 6 * 6
        let shown = few || showingAll ? boxes : Array(boxes[start..<min(start + 6, boxes.count)])
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
            ForEach(shown) { b in
                let on = b.number == boxes[index].number
                Button { go(to: b.number, from: boxes[index].number) } label: {
                    VStack(spacing: 5) {
                        Text("\(b.number)").font(.headline.monospacedDigit())
                        OpenBar(share: Double(b.have) / Double(max(b.total, 1)), color: on ? .black : b.have == b.total ? .green : Color.ink.opacity(0.7), height: 4)
                            .background(on ? Color.dim(0.2) : .clear, in: .capsule)
                    }
                    .foregroundStyle(on ? .black : Color.ink)
                    .padding(6)
                    .background(on ? Color.chosen : .box(0.1), in: .rect(cornerRadius: 12))
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel("Box \(b.number)")
                .accessibilityValue("\(b.have) of \(b.total)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if !few {
                Button { withAnimation(.snappy) { showingAll.toggle() } } label: {
                    Image(systemName: showingAll ? "chevron.up" : "ellipsis").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 43)
                        .background(Color.box(0.1), in: .rect(cornerRadius: 12))
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(showingAll ? "Fewer Boxes" : "All Boxes")
            }
        }
    }

    private func go(to number: Int, from old: Int) {
        withAnimation(abs(number - old) == 1 ? .snappy : nil) { box = number }
        if showingAll { withAnimation(.snappy) { showingAll = false } }
    }

    @ViewBuilder private func filling(_ index: Int) -> some View {
        if picking {
            // Only picking a team now.
        } else if !fill.active {
            row("Fill Boxes", "checkmark.circle", arrow: true) { withAnimation(.snappy) { fill = BoxFill(active: true) } }
        } else {
            let open = markable(index)
            if !open.isEmpty {
                let all = fill.marked.isSuperset(of: open)
                row(all ? "Clear Box" : "Mark Box", all ? "xmark.circle" : "checkmark.circle", arrow: false) { fill.toggleAll(open) }
            }
        }
    }

    private func row(_ title: String, _ icon: String, arrow: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: icon).font(.headline)
                Spacer()
                if arrow { OpenArrow() }
            }
            .openRow()
        }
        .buttonStyle(OpenRowStyle())
    }
}
