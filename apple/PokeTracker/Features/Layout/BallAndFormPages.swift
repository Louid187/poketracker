import SwiftUI

/// Every ball to choose from; those of the game first (0.9.0).
struct BallGrid: View {
    @Binding var ballID: String?
    let game: Game?
    var types = ["normal"]
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    /// The balls of the game, then the others, as far as they match. Without data for the game all are one group.
    static func groups(_ game: Game?, search: String) -> [(name: String, balls: [Ball])] {
        let here = game.map { CatchChance.balls(in: $0) } ?? []
        let text = search.trimmingCharacters(in: .whitespaces)
        let fits = { (b: Ball) in text.isEmpty || b.name.matchesSearch(text) }
        return [(game.map { "In \($0.name)" } ?? "", here.filter(fits)), (here.isEmpty ? "" : "Other Balls", Ball.all.filter { !here.contains($0) && fits($0) })]
            .filter { !$0.1.isEmpty }
    }

    var body: some View {
        let groups = Self.groups(game, search: search)
        ChoicePage(title: "Ball", types: types, prompt: "Ball", search: $search) {
            if groups.isEmpty { ContentUnavailableView.search(text: search) }
            ForEach(groups, id: \.name) { group in
                if !group.name.isEmpty { DexHeading(title: Text(group.name)) }
                LazyVGrid(columns: PickTile.columns, spacing: 8) {
                    ForEach(group.balls) { b in
                        let on = ballID == b.id
                        Button {
                            ballID = on ? nil : b.id
                            dismiss()
                        } label: {
                            VStack(spacing: 4) {
                                BallImage(ball: b).frame(width: 38, height: 38)
                                Text(b.name.hasSuffix(" Ball") ? String(b.name.dropLast(5)) : b.name).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.65)
                            }
                            .padding(.vertical, 9).padding(.horizontal, 4).frame(maxWidth: .infinity)
                            .foregroundStyle(on ? .black : Color.ink)
                            .background(on ? Color.chosen : .box(0.09), in: .rect(cornerRadius: 13))
                        }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityLabel(b.name)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.bottom, 10)
            }
        } actions: {
            Button("Clear") {
                ballID = nil
                dismiss()
            }
            .disabled(ballID == nil)
        }
    }
}

/// The forms of a Pokémon to choose from, in its colors (0.9.0).
struct FormGrid: View {
    let pokemonID: Int
    @Binding var form: String?
    let shiny: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let forms = FormList.shared.forms(of: pokemonID)
        OpenPage(title: "Form", types: Pokedex.shared.entry(pokemonID)?.types ?? ["normal"]) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Pokedex.shared.name(pokemonID)).font(.headline).opacity(0.75)
                    OpenTitle(FormList.shared.form(form, of: pokemonID)?.name ?? "Form")
                    OpenChip { Text("\(forms.count) Forms") }
                }
                Spacer(minLength: 8)
                SpriteView(id: FormList.shared.slot(pokemonID, form: form, gender: nil), shiny: shiny).frame(width: 116, height: 100).accessibilityHidden(true)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 12)
            LazyVGrid(columns: PickTile.columns, spacing: 8) {
                ForEach(forms) { f in
                    let on = form == f.id
                    Button {
                        form = on ? nil : f.id
                        if !on { dismiss() }
                    } label: {
                        PickTile(slot: FormList.shared.slot(pokemonID, form: f.id, gender: nil), colors: pokemonID, name: f.name, shiny: shiny, on: on)
                    }
                    .buttonStyle(OpenRowStyle())
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        } actions: {
            Button("Clear") { form = nil }.disabled(form == nil)
        }
    }
}

/// A form on its Pokémon's colors.
private struct PickTile: View {
    let slot: Int
    let colors: Int
    let name: String
    let shiny: Bool
    let on: Bool

    #if os(macOS)
    static let columns = [GridItem(.adaptive(minimum: 84), spacing: 8)]
    #else
    static let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
    #endif

    var body: some View {
        VStack(spacing: 0) {
            SpriteView(id: slot, shiny: shiny).frame(height: 56)
            // Two lines for all, so every tile is the same height.
            Text(name).font(.caption.bold()).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).frame(height: 30)
        }
        .padding(5).frame(maxWidth: .infinity)
        .foregroundStyle(Color.ink)
        .background { TypeFill(pokemonID: colors) }
        .clipShape(.rect(cornerRadius: 13))
        .overlay { if on { RoundedRectangle(cornerRadius: 13).strokeBorder(Color.mark, lineWidth: 2.5) } }
    }
}
