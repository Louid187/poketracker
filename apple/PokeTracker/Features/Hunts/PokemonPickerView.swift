import SwiftUI

/// Every Pokémon and form to choose from, or only `choices`: tiles, or a card each (user, 2026-12-24: ideas 6 and 7).
struct PokemonPickerView: View {
    @Binding var selection: Int?
    var choices: [PokemonEntry]? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @FocusState private var searching: Bool
    @AppStorage("pickerCards") private var cards = false
    @AppStorage(LastPicked.key) private var last = ""

    private var results: [PokemonEntry] {
        let found = Pokedex.shared.search(search)
        guard let choices else { return found }
        let ids = Set(found.map(\.id))
        return choices.filter { ids.contains($0.id) }
    }

    var body: some View {
        let color = DexMode.pokemon.type
        let recent = search.isEmpty && choices == nil ? LastPicked.ids(last).compactMap(Pokedex.shared.entry) : []
        OpenPage(title: "Pokémon", types: [color], find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle("Pokémon")
                HStack(spacing: 8) {
                    OpenSearch(prompt: "Name or number", text: $search, type: color, focus: $searching)
                    TilesButton(tiles: Binding(get: { !cards }, set: { cards = !$0 }))
                }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 10)
            if !recent.isEmpty {
                DexHeading(title: Text("Last Used"))
                grid(recent)
                DexHeading(title: Text("All"))
            }
            let results = results
            if results.isEmpty { ContentUnavailableView.search(text: search) }
            if cards {
                ForEach(results) { e in pick(e) { card(e) }.padding(.vertical, 4) }
            } else {
                grid(results)
            }
        } actions: { EmptyView() }
    }

    private func grid(_ entries: [PokemonEntry]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(entries) { e in pick(e) { tile(e) } }
        }
    }

    private func pick(_ e: PokemonEntry, @ViewBuilder label: () -> some View) -> some View {
        Button {
            last = LastPicked.adding(e.id, to: last)
            selection = e.id
            dismiss()
        } label: { label() }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selection == e.id ? .isSelected : [])
    }

    private func tile(_ e: PokemonEntry) -> some View {
        VStack(spacing: 0) {
            SpriteView(id: e.id, shiny: false).frame(height: 50)
            // Two lines for every name, so forms fit and all tiles are the same height.
            Text(e.displayName).font(.caption.bold()).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.75).frame(height: 28)
        }
        .foregroundStyle(Color.ink)
        .padding(5).frame(maxWidth: .infinity)
        .background { TypeFill(pokemonID: e.id) }
        .clipShape(.rect(cornerRadius: 13))
        .overlay { if selection == e.id { RoundedRectangle(cornerRadius: 13).strokeBorder(Color.mark, lineWidth: 2.5) } }
    }

    private func card(_ e: PokemonEntry) -> some View {
        HStack(spacing: 10) {
            SpriteView(id: e.id, shiny: false).frame(width: 54, height: 48)
            Text(e.displayName).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Text(e.dexLabel).font(.subheadline.monospacedDigit()).opacity(0.8)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 12).padding(.vertical, 3)
        .background { TypeFill(pokemonID: e.id) }
        .clipShape(.rect(cornerRadius: 14))
        .overlay { if selection == e.id { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: 2.5) } }
    }
}

/// The Pokémon chosen last, newest first. Per device.
enum LastPicked {
    static let key = "pickerLast"
    static func ids(_ raw: String) -> [Int] { raw.split(separator: ",").compactMap { Int($0) } }
    static func adding(_ id: Int, to raw: String) -> String {
        ([id] + ids(raw).filter { $0 != id }).prefix(4).map(String.init).joined(separator: ",")
    }
}
