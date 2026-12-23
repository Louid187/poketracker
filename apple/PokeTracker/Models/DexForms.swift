import Foundation

/// Forms a Pokémon only takes for a while (Mega, Primal, Gigantamax, Zen Mode, ...), and Cosplay Pikachu
/// (shared/data/dex-forms.json, built by tools/build_dex_forms.py; 0.8.15). They are only shown in the Dex, on the page of
/// their Pokémon: a catch, a slot, a hunt or a total never uses them.
final class DexForms {
    static let shared = DexForms()

    /// By Dex number, then Mega, Primal, Gigantamax and the rest.
    let all: [PokemonEntry]
    private let byID: [Int: PokemonEntry]
    private let bySpecies: [Int: [PokemonEntry]]

    init(data: Data? = DataFiles.url("dex-forms").flatMap { try? Data(contentsOf: $0) }) {
        struct File: Decodable { let forms: [PokemonEntry] }
        all = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }?.forms ?? []
        byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        bySpecies = Dictionary(grouping: all, by: \.dex)
    }

    func entry(_ id: Int) -> PokemonEntry? { byID[id] }
    func forms(of species: Int) -> [PokemonEntry] { bySpecies[species] ?? [] }
}

/// One Pokémon in the Dex list, with its forms grouped under it.
struct DexRow: Identifiable, Equatable {
    /// The usual form, or the first one that fits the search and filter.
    let entry: PokemonEntry
    /// How many forms its page shows.
    let forms: Int
    var id: Int { entry.dex }

    static func rows(_ matches: [PokemonEntry], pokedex: Pokedex = .shared) -> [DexRow] {
        var first: [Int: PokemonEntry] = [:]
        for e in matches where first[e.dex] == nil || e.id == pokedex.base(of: e.dex)?.id { first[e.dex] = e }
        return first.values.sorted { $0.dex < $1.dex }.map { DexRow(entry: $0, forms: count(of: $0.dex, pokedex)) }
    }

    private static func count(of species: Int, _ pokedex: Pokedex) -> Int {
        pokedex.forms(of: species).reduce(DexForms.shared.forms(of: species).count) { $0 + max(FormList.shared.forms(of: $1.id).count, 1) }
    }
}

extension Pokedex {
    /// The Pokémon a catch, hunt or place is about: of a form for a while its Pokémon, of a slot its source.
    func owned(_ e: PokemonEntry) -> PokemonEntry { entry(e.of ?? e.sourceID) ?? e }

    /// Everything one Dex entry shows: every form with its own forms and genders, then those for a while.
    func looks(of species: Int) -> [PokemonEntry] {
        forms(of: species).flatMap { [$0] + FormList.shared.extras(of: $0) } + DexForms.shared.forms(of: species)
    }
}
