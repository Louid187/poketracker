import SwiftUI

/// What you own, for the Pokémon of a place: in a save file only its own catches, in any form.
struct PlaceOwned {
    struct Mark: Equatable {
        var caught = false
        var shiny = false
        /// In the save file's Dex, but not owned.
        var registered = false
    }
    private var byPokemon: [Int: Mark] = [:]
    private var progress: ProfileProgress?
    private let bySpecies: Bool

    init(records: [CaughtRecord], profile: GameProfile?) {
        bySpecies = profile != nil
        let mine = profile.map { p in records.filter { $0.profileID == p.id } } ?? records
        for r in mine where profile == nil || r.currentlyIn == nil {
            let key = profile == nil ? r.currentPokemonID : Pokedex.shared.entry(r.currentPokemonID)?.dex ?? 0
            byPokemon[key, default: Mark()].caught = true
            if r.isShiny { byPokemon[key]?.shiny = true }
        }
        if let profile, let dex = profile.dex {
            progress = ProfileProgress(dex: dex, records: mine, manual: profile.registered)
        }
    }

    func mark(_ pokemonID: Int) -> Mark {
        guard bySpecies else { return byPokemon[pokemonID] ?? Mark() }
        guard let species = Pokedex.shared.entry(pokemonID)?.dex else { return Mark() }
        var mark = byPokemon[species] ?? Mark()
        mark.registered = !mark.caught && progress?.state(species) == .registered
        return mark
    }
}

struct OwnedMarks: View {
    let mark: PlaceOwned.Mark

    var body: some View {
        HStack(spacing: 4) {
            if mark.shiny {
                Image(systemName: "sparkles").foregroundStyle(Color.gold).accessibilityLabel("Shiny caught")
            }
            if mark.caught {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Caught")
            } else if mark.registered {
                Image(systemName: "book.closed.fill").foregroundStyle(.blue).accessibilityLabel("Registered")
            }
        }
    }
}
