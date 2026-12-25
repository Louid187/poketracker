import SwiftUI

/// What a move, ability or item does: in the language of the names, English until it is there.
struct GameText: View {
    let kind: GameTexts.Kind
    let id: Int
    let english: String
    var body: some View {
        Text(GameTexts.shared.text(kind, id) ?? english)
            .task(id: "\(id)-\(PokemonNames.shared.code)") { await GameTexts.shared.load(kind, id) }
    }
}
