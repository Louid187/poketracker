import Foundation

/// Something to complete across the whole collection (0.8.9). Worked out from the catches; only the pins are stored.
struct CompletionGoal: Identifiable, Hashable {
    enum Kind: Hashable {
        /// Every species in the list, in any form.
        case species([Int])
        /// One catch of each type.
        case types([String])
        /// Every form of one Pokémon (`FormList`).
        case forms(Int)
    }

    /// "shiny.gen1": the collection it counts, then the goal.
    let id: String
    let title: String
    let symbol: String
    let shiny: Bool
    let kind: Kind

    struct Item: Identifiable, Hashable {
        let id: String
        let name: String
        /// The Pokémon (or form slot) to show; for a type, a catch that has it.
        let sprite: Int?
        let type: String?
        let done: Bool
    }

    static let starters = [1, 4, 7, 152, 155, 158, 252, 255, 258, 387, 390, 393, 495, 498, 501, 650, 653, 656, 722, 725, 728, 810, 813, 816, 906, 909, 912]
    static let eeveelutions = [133, 134, 135, 136, 196, 197, 470, 471, 700]
    static let types = ["normal", "fire", "water", "electric", "grass", "ice", "fighting", "poison", "ground", "flying", "psychic", "bug", "rock",
                        "ghost", "dragon", "dark", "steel", "fairy"]

    /// Every goal of the shiny or the normal collection. Pokémon that can never be shiny aren't part of a shiny goal.
    static func all(shiny: Bool, pokedex: Pokedex = .shared, locks: ShinyLocks = .shared) -> [CompletionGoal] {
        let species = Set(pokedex.entries.filter { !shiny || !locks.neverShiny($0.id) }.map(\.dex)).sorted()
        let prefix = shiny ? "shiny" : "normal"
        func goal(_ id: String, _ title: String, _ symbol: String, _ kind: Kind) -> CompletionGoal {
            CompletionGoal(id: "\(prefix).\(id)", title: title, symbol: symbol, shiny: shiny, kind: kind)
        }
        return [goal("starters", "Starters", "leaf", .species(starters.filter(species.contains))),
                goal("eevee", "Eevee's Family", "pawprint", .species(eeveelutions.filter(species.contains))),
                goal("types", "One of Every Type", "circle.hexagongrid", .types(types)),
                goal("unown", "Unown Letters", "textformat", .forms(201)),
                goal("vivillon", "Vivillon Patterns", "paintpalette", .forms(666)),
                goal("dex", "Living Dex", "books.vertical", .species(species))]
            + Pokedex.generations.map { g in
                goal("gen\(g)", "Living Dex, Generation \(g)", "\(g).square", .species(species.filter { pokedex.base(of: $0)?.generation == g }))
            }
    }

    static func find(_ id: String) -> CompletionGoal? { all(shiny: id.hasPrefix("shiny")).first { $0.id == id } }

    func items(_ records: [CaughtRecord], pokedex: Pokedex = .shared) -> [Item] {
        let mine = records.filter { $0.isShiny == shiny }
        switch kind {
        case .species(let list):
            let have = Dictionary(mine.compactMap { r in pokedex.entry(r.currentPokemonID).map { ($0.dex, r.spriteID) } }, uniquingKeysWith: { a, _ in a })
            return list.compactMap { s in
                pokedex.base(of: s).map { Item(id: "\(s)", name: $0.displayName, sprite: have[s] ?? $0.id, type: nil, done: have[s] != nil) }
            }
        case .types(let types):
            return types.map { t in
                let r = mine.first { pokedex.entry($0.spriteID)?.types.contains(t) ?? false }
                return Item(id: t, name: t.capitalized, sprite: r?.spriteID, type: t, done: r != nil)
            }
        case .forms(let id):
            let have = Set(mine.filter { $0.currentPokemonID == id }.compactMap(\.form))
            return FormList.shared.forms(of: id).map {
                Item(id: $0.id, name: $0.name, sprite: FormList.shared.slot(id, form: $0.id, gender: nil), type: nil, done: have.contains($0.id))
            }
        }
    }

    // MARK: Pins, kept per device

    static let pinsKey = "pinnedGoals"
    static func pins(_ raw: String) -> [String] { raw.split(separator: ",").map(String.init) }
    static func toggling(_ id: String, in raw: String) -> String {
        let old = pins(raw)
        return (old.contains(id) ? old.filter { $0 != id } : old + [id]).joined(separator: ",")
    }
}
