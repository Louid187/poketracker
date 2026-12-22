import Foundation

/// A game's regional Pokédex (shared/data/regional-dexes.json). Species are national dex numbers.
struct RegionalDex: Decodable {
    struct Section: Decodable, Identifiable {
        let id: String
        let name: String
        let species: [Int]
        /// National dex number → Pokémon id, where the game means a regional form (Paldean Wooper).
        var forms: [String: Int]?
    }
    let name: String
    let sections: [Section]

    /// The form this Dex means: the section a species first appears in decides.
    func pokemonID(_ species: Int) -> Int {
        sections.first { $0.species.contains(species) }?.forms?[String(species)]
            ?? Pokedex.shared.base(of: species)?.id ?? species
    }

    /// Every species once, in regional order (first section wins).
    var species: [Int] {
        var seen = Set<Int>()
        return sections.flatMap(\.species).filter { seen.insert($0).inserted }
    }
}

final class RegionalDexes {
    static let shared = RegionalDexes()

    private struct File: Decodable {
        let games: [String: RegionalDex]
        let mythical: [Int]
    }

    private let byGame: [String: RegionalDex]
    let mythical: Set<Int>

    init(data: Data) {
        let file = try? JSONDecoder().decode(File.self, from: data)
        byGame = file?.games ?? [:]
        mythical = Set(file?.mythical ?? [])
    }

    private convenience init() {
        let url = Bundle.main.url(forResource: "regional-dexes", withExtension: "json")
        self.init(data: url.flatMap { try? Data(contentsOf: $0) } ?? Data())
    }

    func dex(for game: Game) -> RegionalDex? { byGame[game.rawValue] }

    /// Games that have a regional Dex, in the app's game order.
    var games: [Game] { Game.allCases.filter { byGame[$0.rawValue] != nil } }
}

/// Where each species of a profile's Dex stands. Rules: shared/formats/README.md → Game profiles.
struct ProfileProgress {
    enum State { case owned, registered, missing }

    let dex: RegionalDex
    let owned: Set<Int>
    let registered: Set<Int>
    let mythical: Set<Int>

    init(dex: RegionalDex, records: [CaughtRecord], manual: [Int], pokedex: Pokedex = .shared,
         mythical: Set<Int> = RegionalDexes.shared.mythical) {
        self.dex = dex
        self.mythical = mythical
        var owned = Set<Int>(), seen = Set(manual)
        for r in records {
            let caught = pokedex.entry(r.pokemonID)?.dex
            let current = pokedex.entry(r.currentPokemonID)?.dex
            if r.currentlyIn == nil, let current { owned.insert(current) }
            if let caught { seen.insert(caught) }
            if let current {
                seen.insert(current)
                // The stages between the caught form and the current one were registered on the way.
                if let caught, caught != current {
                    var d = pokedex.parent(of: current)
                    while let p = d, p != caught { seen.insert(p); d = pokedex.parent(of: p) }
                }
            }
        }
        self.owned = owned
        self.registered = seen.subtracting(owned)
    }

    /// Only the shiny or the normal catches. Registered marks aren't shiny, so they only count for the others.
    init(dex: RegionalDex, records: [CaughtRecord], manual: [Int], only mode: CollectionMode?) {
        guard let mode else {
            self.init(dex: dex, records: records, manual: manual)
            return
        }
        self.init(dex: dex, records: records.filter { $0.isShiny == mode.isShiny }, manual: mode.isShiny ? [] : manual)
    }

    func state(_ species: Int) -> State {
        owned.contains(species) ? .owned : registered.contains(species) ? .registered : .missing
    }

    /// Species that count for completion: Mythicals are left out.
    var countable: [Int] { dex.species.filter { !mythical.contains($0) } }
    var total: Int { countable.count }
    var done: Int { countable.filter { state($0) != .missing }.count }
    var ownedCount: Int { countable.filter(owned.contains).count }
}
