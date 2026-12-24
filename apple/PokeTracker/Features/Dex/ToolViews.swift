import SwiftUI

/// A tool of the Dex that works on one Pokémon.
enum PokemonTool: Hashable {
    case catchChance, eggs

    var title: String { self == .eggs ? "Egg Helper" : "Catch Chance" }
    /// The type whose colors its list has.
    var type: String { self == .eggs ? "grass" : "fire" }
    func works(_ entry: PokemonEntry) -> Bool {
        self == .eggs ? !EggData.shared.games(for: entry).isEmpty : !CatchChance.games(for: entry).isEmpty
    }
    func route(_ entry: PokemonEntry) -> FactRoute { self == .eggs ? .eggs(entry) : .catchChance(entry, nil) }
}

/// Every Pokémon a tool works for; tapping one opens it there.
struct PokemonToolList: View {
    let tool: PokemonTool
    @State private var search = ""
    @State private var fitting: Set<Int>?

    @FocusState private var searching: Bool

    var body: some View {
        let shown = Pokedex.shared.search(search).filter { fitting?.contains($0.id) ?? false }
        OpenPage(title: tool.title, types: [tool.type], find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle(tool.title)
                OpenSearch(prompt: "Name or number", text: $search, type: tool.type, focus: $searching)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if fitting == nil { ProgressView().frame(maxWidth: .infinity) }
            else if shown.isEmpty { ContentUnavailableView("No Pokémon", systemImage: "magnifyingglass") }
            ForEach(shown) { e in
                PaneLink(value: tool.route(e)) {
                    HStack(spacing: 12) {
                        SpriteView(id: e.id, shiny: false).frame(width: 40, height: 40)
                        Text(e.displayName).font(.headline)
                        Spacer(minLength: 4)
                        Text(e.dexLabel).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .openRow(2)
                }
                .buttonStyle(OpenRowStyle())
            }
        } actions: { EmptyView() }
        .task { if fitting == nil { fitting = Set(Pokedex.shared.entries.filter(tool.works).map(\.id)) } }
    }
}
