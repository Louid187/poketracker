import Foundation

/// Hatching numbers per game (bundled `eggs.json`), for the egg helper (0.6.7).
final class EggData {
    static let shared = EggData()
    static let box = 30
    static let party = 5

    private struct File: Decodable {
        struct Entry: Decodable {
            let stepsPerCycle: Int
            let hatchAbility: Bool
        }
        let games: [String: Entry]
    }
    private let table: [String: File.Entry]

    init(data: Data? = DataFiles.url("eggs").flatMap { try? Data(contentsOf: $0) }) {
        table = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }?.games ?? [:]
    }

    /// Whether Flame Body or Magma Armor speeds up hatching (from Emerald on).
    func hasAbility(_ game: Game) -> Bool { table[game.rawValue]?.hatchAbility ?? false }

    /// Steps until an egg hatches, or nil when the Pokémon or game has no eggs.
    func steps(_ entry: PokemonEntry, in game: Game, ability: Bool) -> Int? {
        guard let cycles = entry.cycles, let info = table[game.rawValue] else { return nil }
        return (ability && info.hatchAbility ? (cycles + 1) / 2 : cycles) * info.stepsPerCycle
    }

    /// Games the Pokémon can be bred in, oldest first.
    func games(for entry: PokemonEntry) -> [Game] {
        guard entry.cycles != nil else { return [] }
        return Game.allCases.filter {
            table[$0.rawValue] != nil && $0.generation >= entry.generation
                && (!Availability.shared.hasData($0) || Availability.shared.hasSpecies(entry.dex, in: $0)
                    || $0.counterparts.contains { Availability.shared.hasSpecies(entry.dex, in: $0) })
        }
    }

    /// The species that hatches: the start of the evolution line.
    static func hatched(_ entry: PokemonEntry, in dex: Pokedex = .shared) -> Int {
        var root = entry.dex, seen: Set<Int> = [entry.dex]
        while let p = dex.parent(of: root), seen.insert(p).inserted { root = p }
        return root
    }

    static func helps(_ hunt: Hunt) -> Bool {
        !hunt.isArea && [.breeding, .masuda].contains(hunt.method)
            && Pokedex.shared.entry(hunt.pokemonID)?.cycles != nil
    }

    /// The box being filled, and how many eggs are in it.
    static func filling(_ eggs: Int) -> (box: Int, eggs: Int) { (max(eggs, 0) / box + 1, max(eggs, 0) % box) }

    /// "3 boxes + 12", "2 boxes", "12 eggs".
    static func boxes(_ eggs: Int) -> String {
        let full = max(eggs, 0) / box, rest = max(eggs, 0) % box
        if full == 0 { return rest == 1 ? "1 egg" : "\(rest) eggs" }
        let label = "\(Format.number(full)) " + (full == 1 ? "box" : "boxes")
        return rest == 0 ? label : "\(label) + \(rest)"
    }
}
