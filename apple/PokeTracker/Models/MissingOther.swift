import Foundation

/// What's missing in a save file and can't simply be caught again and again (0.7.8).
struct MissingOther {
    /// There is one, or a few, in a whole playthrough: with the first place.
    var once: [(species: Int, detail: String)] = []
    /// Only from an egg: "From Pikachu".
    var breed: [(species: Int, detail: String)] = []
    /// Only by evolving something that isn't there yet.
    var evolve: [(species: Int, detail: String)] = []
    /// Only in the other version.
    var trade: [(species: Int, detail: [Game])] = []
    /// From events or other games.
    var elsewhere: [Int] = []

    var isEmpty: Bool { once.isEmpty && breed.isEmpty && evolve.isEmpty && trade.isEmpty && elsewhere.isEmpty }

    /// Ways to meet a Pokémon that are gone after the first time.
    static let oneTime: Set<String> = ["static", "gift", "gift-egg", "npc-trade", "devon-scope", "roaming-grass", "roaming-water", "snag",
                                       "snag-rematch", "pokeflute", "squirt-bottle", "wailmer-pail"]

    /// `ready` = species the Evolve list already shows.
    init(missing: [Int], file: EncounterFile, game: Game, ready: Set<Int> = [], pokedex: Pokedex = .shared,
         evolutions: Evolutions = .shared, availability: Availability = .shared) {
        let sources = file.sources(pokedex)
        for s in missing {
            if let source = sources[s] {
                if source.once { once.append((s, source.place)) }
            } else if ready.contains(s) {
                continue
            } else if availability.hasSpecies(s, in: game) {
                if let parent = pokedex.parent(of: s), let from = pokedex.base(of: parent) {
                    let how = evolutions.ways(to: s, in: game).first?.how
                    evolve.append((s, "From \(pokedex.name(from.id))" + (how.map { " · \($0)" } ?? "")))
                } else {
                    // The nearest stage that can be found.
                    let family = pokedex.base(of: s).map { pokedex.evolutions(of: $0.id) } ?? []
                    let from = family.first { sources[$0.dex] != nil } ?? family.first
                    breed.append((s, from.map { "From \(pokedex.name(pokedex.base(of: $0.dex)?.id ?? $0.id))" } ?? "From an egg"))
                }
            } else {
                let games = availability.exclusiveTo(species: s, missingFrom: game)
                if games.isEmpty { elsewhere.append(s) } else { trade.append((s, games)) }
            }
        }
    }
}

extension EncounterFile {
    struct Source {
        /// Every way to get it is gone after the first time.
        var once: Bool
        /// "Route 101 · Receive as a gift"
        let place: String
    }

    /// Species found in the game, with their first place.
    func sources(_ pokedex: Pokedex = .shared) -> [Int: Source] {
        var out: [Int: Source] = [:]
        for l in locations {
            for a in l.areas {
                for t in a.tables {
                    let single = MissingOther.oneTime.contains(t.method)
                    for e in t.entries {
                        guard let dex = pokedex.entry(e.p)?.dex else { continue }
                        // Prizes and fossils can be had again.
                        let again = (e.c ?? []).contains { c in
                            c.contains("fossil") || c.contains("amber") || conditions[c]?.group == "Coins"
                        }
                        let once = single && !again
                        if out[dex] == nil { out[dex] = Source(once: once, place: "\(l.name) · \(methodName(t.method))") }
                        else if !once { out[dex]?.once = false }
                    }
                }
            }
        }
        return out
    }
}
