import Foundation

/// A game's regional Pokédex (shared/data/regional-dexes.json). Species are national dex numbers.
struct RegionalDex: Decodable {
    struct Section: Decodable, Identifiable {
        let id: String
        let name: String
        let species: [Int]
        /// National dex number → Pokémon id, where the game means a regional form (Paldean Wooper).
        var forms: [String: Int]?
        /// The regional number of each species, where some of the Dex is left out.
        var numbers: [Int: Int]? = nil

        init(id: String, name: String, species: [Int], forms: [String: Int]? = nil, numbers: [Int: Int]? = nil) {
            self.id = id; self.name = name; self.species = species; self.forms = forms; self.numbers = numbers
        }

        private enum CodingKeys: String, CodingKey { case id, name, species, forms }

        /// The species' number in this section, as in the game (1-based).
        func number(of dex: Int) -> Int { numbers?[dex] ?? (species.firstIndex(of: dex) ?? 0) + 1 }
    }
    let name: String
    let sections: [Section]

    /// The form this Dex means: the section a species first appears in decides.
    func pokemonID(_ species: Int) -> Int {
        FormList.isExtra(species) ? species : sections.first { $0.species.contains(species) }?.forms?[String(species)]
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
        let url = DataFiles.url("regional-dexes")
        self.init(data: url.flatMap { try? Data(contentsOf: $0) } ?? Data())
    }

    func dex(for game: Game) -> RegionalDex? { byGame[game.rawValue] }

    /// Games that have a regional Dex, in the app's game order.
    var games: [Game] { Game.allCases.filter { byGame[$0.rawValue] != nil } }
}

extension RegionalDex {
    /// Only the species of one generation, in the same order and with their regional numbers.
    func only(generation: Int, pokedex: Pokedex = .shared) -> RegionalDex {
        filtered { pokedex.base(of: $0)?.generation == generation }
    }

    /// The species that pass, in the same order and with their numbers.
    func filtered(_ keep: (Int) -> Bool) -> RegionalDex {
        RegionalDex(name: name, sections: sections.compactMap { s in
            let kept = s.species.enumerated().filter { keep($0.element) }
            guard !kept.isEmpty else { return nil }
            return Section(id: s.id, name: s.name, species: kept.map(\.element), forms: s.forms,
                           numbers: Dictionary(kept.map { ($0.element, s.numbers?[$0.element] ?? $0.offset + 1) }, uniquingKeysWith: min))
        })
    }

    /// The species that can be shiny in any form, and the ones in `keeping`.
    func shinyOnly(keeping: Set<Int>, pokedex: Pokedex = .shared, locks: ShinyLocks = .shared) -> RegionalDex {
        let can = Set(pokedex.entries.filter { !locks.neverShiny($0.id) }.map(\.dex)).union(keeping)
        return filtered(can.contains)
    }

    /// With a place for every form and gender (`FormSlots`), as far as the game's generation has them. A place's number is its slot id.
    func adding(_ slots: FormSlots, generation: Int, pokedex: Pokedex = .shared) -> RegionalDex {
        guard slots.on else { return self }
        var seen = Set<Int>(), later = Section(id: "forms", name: "Forms", species: [], numbers: [:])
        var out = sections.map { s in
            var places: [Int] = [], numbers: [Int: Int] = [:]
            for (i, species) in s.species.enumerated() {
                let number = s.numbers?[species] ?? i + 1
                places.append(species)
                numbers[species] = number
                guard seen.insert(species).inserted, let e = pokedex.entry(pokemonID(species)) else { continue }
                let extras = slots.extras(of: e, generation: generation).map(\.id)
                if slots.after {
                    later = Section(id: later.id, name: later.name, species: later.species + extras,
                                    numbers: later.numbers!.merging(extras.map { ($0, number) }) { a, _ in a })
                } else {
                    places += extras
                    extras.forEach { numbers[$0] = number }
                }
            }
            return Section(id: s.id, name: s.name, species: places, forms: s.forms, numbers: numbers)
        }
        if !later.species.isEmpty { out.append(later) }
        return RegionalDex(name: name, sections: out)
    }

    /// One section on its own.
    func part(_ id: String) -> RegionalDex? {
        sections.first { $0.id == id }.map { RegionalDex(name: $0.name, sections: [$0]) }
    }
}

extension Game {
    /// Whether "only the new Pokémon" shows less than the whole Dex, and something at all.
    var hasNewOnlyDex: Bool {
        guard let dex = RegionalDexes.shared.dex(for: self) else { return false }
        let new = dex.only(generation: dexGeneration).species.count
        return new > 0 && new < dex.species.count
    }
}

/// Where each species of a profile's Dex stands. Rules: shared/formats/README.md → Game profiles.
struct ProfileProgress {
    enum State { case owned, registered, missing }

    let dex: RegionalDex
    let owned: Set<Int>
    let registered: Set<Int>
    /// Only marked in the views, and left out of Mark Box.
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

    /// The same for a Dex with form places: each stands for itself. A species owned only in another form is registered at its own place.
    init(_ base: ProfileProgress, dex: RegionalDex, slots: FormSlots, records: [CaughtRecord], pokedex: Pokedex = .shared) {
        let extras = dex.species.filter(FormList.isExtra), places = Set(extras)
        let here = records.filter { $0.currentlyIn == nil }
        let filled = Set(here.map(slots.slot))
        // At the species' own place: every catch without a place of its own.
        let own = Set(here.filter { !places.contains(slots.slot(of: $0)) }.compactMap { pokedex.entry($0.currentPokemonID)?.dex })
        var owned = base.owned, registered = base.registered, mythical = base.mythical
        for (species, list) in Dictionary(grouping: extras, by: { pokedex.entry($0)?.dex ?? 0 }) {
            if owned.contains(species), !own.contains(species) {
                owned.remove(species)
                registered.insert(species)
            }
            owned.formUnion(list.filter(filled.contains))
            if mythical.contains(species) { mythical.formUnion(list) }
        }
        self.dex = dex
        self.owned = owned
        self.registered = registered
        self.mythical = mythical
    }

    func state(_ species: Int) -> State {
        owned.contains(species) ? .owned : registered.contains(species) ? .registered : .missing
    }

    /// Every species counts, Mythicals too (since 0.7.3).
    var total: Int { dex.species.count }
    var done: Int { dex.species.filter { state($0) != .missing }.count }
    var ownedCount: Int { dex.species.filter(owned.contains).count }
}
