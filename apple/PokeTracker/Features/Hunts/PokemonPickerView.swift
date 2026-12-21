import SwiftUI

/// Searchable list of every Pokémon and form, or only of `choices` when given.
struct PokemonPickerView: View {
    @Binding var selection: Int?
    var choices: [PokemonEntry]? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var results: [PokemonEntry] {
        let found = Pokedex.shared.search(search)
        guard let choices else { return found }
        let ids = Set(found.map(\.id))
        return choices.filter { ids.contains($0.id) }
    }

    var body: some View {
        List(results) { entry in
            Button {
                selection = entry.id
                dismiss()
            } label: {
                HStack(spacing: 12) {
                    SpriteView(id: entry.id).frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text(entry.displayName).foregroundStyle(.primary)
                        Text(entry.dexLabel).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if selection == entry.id {
                        Image(systemName: "checkmark").foregroundStyle(.tint)
                    }
                }
            }
            .themedPlainRow()
        }
        .listStyle(.plain)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or number")
        .themed()
        .navigationTitle("Pokémon")
        .navigationBarTitleDisplayMode(.inline)
    }
}
