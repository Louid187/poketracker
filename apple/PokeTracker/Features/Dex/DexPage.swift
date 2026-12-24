import SwiftUI

/// What the Dex tab shows, each in its own color.
enum DexMode: String, CaseIterable, Identifiable {
    case pokemon, places, moves, items
    static let storageKey = "dexMode"
    var id: String { rawValue }
    var name: String {
        switch self {
        case .pokemon: "Pokémon"
        case .places: "Places"
        case .moves: "Moves"
        case .items: "Items"
        }
    }
    /// The type whose color it has.
    var type: String {
        switch self {
        case .pokemon: "fire"
        case .places: "grass"
        case .moves: "psychic"
        case .items: "water"
        }
    }
}

/// The tools in the Dex's menu.
enum DexTool { case effectiveness, natures, calculator, page(FactRoute) }
extension EnvironmentValues { @Entry var openDexTool: (DexTool) -> Void = { _ in } }

private struct DexToolsMenu: View {
    @Environment(\.openDexTool) private var open

    var body: some View {
        Menu {
            Section {
                Button("Effectiveness", systemImage: "tablecells") { open(.effectiveness) }
                Button("Natures", systemImage: "leaf") { open(.natures) }
                Button("Abilities", systemImage: "sparkles") { open(.page(.abilities)) }
                Button("IV Calculator", systemImage: "chart.bar.xaxis") { open(.page(.statCheck(nil, nil))) }
                Button("EV Training", systemImage: "dumbbell") { open(.page(.training)) }
            }
            Section {
                Button("Version Exclusives", systemImage: "square.split.2x1") { open(.page(.exclusives)) }
                Button("Catch Chance", systemImage: "circle.circle") { open(.page(.choose(.catchChance))) }
                Button("Egg Helper", systemImage: "oval.portrait") { open(.page(.choose(.eggs))) }
            }
            Section {
                Button("Odds Calculator", systemImage: "plus.forwardslash.minus") { open(.calculator) }
                Button("Sandwich", systemImage: "fork.knife") { open(.page(.sandwich)) }
                Button("Donuts", systemImage: "circle.circle.fill") { open(.page(.donuts)) }
                Button("Events", systemImage: "gift") { open(.page(.events(nil))) }
            }
        } label: {
            Label("Tools", systemImage: "wrench.and.screwdriver")
        }
    }
}

/// The frame of the Dex's four lists: name, tabs and search on the tab's color (user, 2026-12-23: idea 1, "Colored Top").
struct DexPage<Content: View, Beside: View, Actions: View>: View {
    let mode: DexMode
    @Binding var search: String
    let prompt: String
    @ViewBuilder let content: Content
    /// Beside the search.
    @ViewBuilder let beside: Beside
    /// The filter in the bar.
    @ViewBuilder let actions: Actions
    @AppStorage(DexMode.storageKey) private var modeRaw = DexMode.pokemon.rawValue
    @FocusState private var searching: Bool

    var body: some View {
        OpenPage(title: "Dex", types: [mode.type], barTitle: mode.name, bigTitle: "Dex", find: { searching = true }) {
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(DexMode.allCases) { m in
                        Button { modeRaw = m.rawValue } label: {
                            Text(m.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 36)
                                .foregroundStyle(m == mode ? chosenText : text)
                                .background(m == mode ? (AppLook.shared.colored ? text : .chosen) : text.opacity(0.12), in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(m == mode ? .isSelected : [])
                    }
                }
                HStack(spacing: 8) {
                    OpenSearch(prompt: prompt, text: $search, type: mode.type, focus: $searching)
                    beside
                }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            content
        } actions: {
            DexToolsMenu()
            actions
        }
    }

    /// Black text on the bright colors.
    private var ink: Bool { PokemonType.isBright(mode.type) }
    private var text: Color { AppLook.shared.colored ? Color(white: ink ? 0 : 1) : .primary }
    private var chosenText: Color { AppLook.shared.colored ? Color(white: ink ? 1 : 0) : .black }
}

/// The search on the colors of an open page.
struct OpenSearch: View {
    let prompt: String
    @Binding var text: String
    /// The type whose color is behind it.
    let type: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        let ink = AppLook.shared.colored ? Color(white: PokemonType.isBright(type) ? 0 : 1) : Color.primary
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(ink.opacity(0.65)))
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(focus)
                // Dark for the keyboard; the text goes by the color behind it.
                .foregroundStyle(ink)
                .tint(ink)
                .look(.dark)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }.labelStyle(.iconOnly).buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(.primary.opacity(0.12), in: .capsule)
        .contentShape(.capsule)
        .onTapGesture { focus.wrappedValue = true }
    }
}

/// Switches between a list and tiles, beside the search.
struct TilesButton: View {
    @Binding var tiles: Bool
    var body: some View {
        Button { tiles.toggle() } label: {
            Image(systemName: tiles ? "list.bullet" : "square.grid.3x3.fill").font(.body.weight(.semibold))
                .frame(width: 40, height: 40)
                .background(.primary.opacity(0.12), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tiles ? "List" : "Tiles")
    }
}

extension DexPage where Beside == EmptyView {
    init(mode: DexMode, search: Binding<String>, prompt: String, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.init(mode: mode, search: search, prompt: prompt, content: content, beside: { EmptyView() }, actions: actions)
    }
}

/// A heading between the rows of a Dex list.
struct DexHeading: View {
    let title: Text
    var count: Int?
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            title.font(.title2.bold())
            if let count { Text("\(count)").font(.headline).foregroundStyle(.secondary) }
        }
        .padding(.top, 14)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The arrow of a row that opens something.
struct OpenArrow: View {
    var body: some View { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true) }
}

extension View {
    /// The hold menu lifts the tile with its round corners.
    @ViewBuilder func roundedPreview(_ radius: CGFloat = 16) -> some View {
        #if os(iOS)
        contentShape(.contextMenuPreview, .rect(cornerRadius: radius))
        #else
        self
        #endif
    }
}

// MARK: - Pokémon

/// The Dex's Pokémon, as a list or as tiles.
struct PokemonListView: View {
    let rows: [DexRow]
    let filters: Int
    @Binding var search: String
    let openFilter: () -> Void
    @AppStorage("dexTiles") private var tiles = false

    var body: some View {
        DexPage(mode: .pokemon, search: $search, prompt: "Name or number") {
            if rows.isEmpty { ContentUnavailableView("No Pokémon", systemImage: "line.3.horizontal.decrease.circle") }
            if tiles {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(rows) { row in
                        link(row) { DexTile(row: row) }.roundedPreview().quickMenu(row.entry.of ?? row.entry.id)
                    }
                }
            } else {
                ForEach(rows) { row in
                    link(row) { DexLine(row: row) }.quickMenu(row.entry.of ?? row.entry.id)
                }
            }
        } beside: {
            TilesButton(tiles: $tiles)
        } actions: {
            FilterButton(active: filters, open: openFilter)
        }
        .modifier(QuickActionHost())
    }

    private func link(_ row: DexRow, @ViewBuilder label: () -> some View) -> some View {
        PaneLink(value: row.entry, label: label).buttonStyle(OpenRowStyle())
    }
}

private struct DexLine: View {
    let row: DexRow
    var body: some View {
        let e = row.entry
        HStack(spacing: 12) {
            SpriteView(id: e.id, shiny: false).frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 0) {
                Text(e.displayName).fontWeight(.medium)
                if row.forms > 1 { Text("\(row.forms) Forms").font(.caption).foregroundStyle(.secondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            HStack(spacing: 6) { ForEach(e.types, id: \.self) { TypeBadge(type: $0) } }.fixedSize()
            Text(e.dexLabel).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).fixedSize()
        }
        .frame(minHeight: 53)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A Pokémon on its types' colors.
private struct DexTile: View {
    let row: DexRow
    var body: some View {
        let e = row.entry
        VStack(spacing: 2) {
            SpriteView(id: e.id, shiny: false).frame(width: 76, height: 76)
            Text(e.displayName).font(.subheadline.bold())
            Text(row.forms > 1 ? "\(e.dexLabel) · \(row.forms) Forms" : e.dexLabel).font(.caption2.monospacedDigit()).opacity(0.85)
        }
        .foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 132)
        .background {
            // Dark enough for white text.
            let colors = e.types.map { TypeShade.tile($0) }
            colors.first ?? .gray
            CornerFill(colors.count > 1 ? colors[1] : .black.opacity(0.16))
        }
        .clipShape(.rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// The darker or second color in the corner of a tile.
struct TileCorner: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.addLines([CGPoint(x: r.maxX, y: r.height * 0.25), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.width * 0.3, y: r.maxY)])
            p.closeSubpath()
        }
    }
}
