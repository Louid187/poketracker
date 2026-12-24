import Foundation

/// How Pokémon evolve in each game (shared/data/evolutions.json, built by tools/build_evolutions.py).
final class Evolutions {
    static let shared = Evolutions()

    struct Way: Decodable, Hashable {
        /// Species (national dex number) it becomes.
        let to: Int
        /// Pokémon ids (forms) that evolve this way.
        let from: [Int]
        let how: String
        /// "m" or "f" when only that gender does.
        let gender: String?
        /// nil = every game that has the Pokémon.
        let games: [String]?

        /// Without a known gender it may still be the right one.
        func fits(_ r: CaughtRecord) -> Bool {
            guard let gender, let own = r.gender else { return true }
            return own == (gender == "f" ? .female : .male)
        }
    }
    private struct File: Decodable { let evolutions: [Way] }
    private let byTarget: [Int: [Way]]

    init(data: Data? = DataFiles.url("evolutions").flatMap { try? Data(contentsOf: $0) }) {
        let ways = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }?.evolutions ?? []
        byTarget = Dictionary(grouping: ways, by: \.to)
    }

    /// `game` = nil: in any game.
    func ways(to species: Int, in game: Game?) -> [Way] {
        let all = byTarget[species] ?? []
        guard let game else { return all }
        // Ways without games hold wherever the Pokémon exists.
        let exists = (Pokedex.shared.base(of: species)?.generation ?? 0) <= game.generation
        return all.filter { $0.games?.contains(game.rawValue) ?? exists }
    }

    /// Every step an item is needed for, by its name in "Use Fire Stone" or "Trade holding Metal Coat".
    func steps(with item: String) -> [Step] {
        func plain(_ s: String) -> String { s.replacingOccurrences(of: "’", with: "'") }
        let name = plain(item)
        func needed(_ how: String) -> Bool { plain(how).ranges(of: name).contains { r in
            let how = plain(how)
            return (r.upperBound == how.endIndex || !how[r.upperBound].isLetter) && (r.lowerBound == how.startIndex || !how[how.index(before: r.lowerBound)].isLetter)
        } }
        return byTarget.keys.sorted().filter { byTarget[$0]!.contains { needed($0.how) } }
            .flatMap { steps(in: [$0], game: nil) }.filter { $0.ways.contains { needed($0.how) } }
    }

    /// A missing species you can get by evolving something already in the save.
    struct Gap: Identifiable, Hashable {
        let target: Int
        /// The Pokémon to evolve, and how many of them there are.
        let source: Int
        let count: Int
        let how: String
        var id: Int { target }
    }

    /// Gaps that evolving fills, in the order of `missing`. Only Pokémon of the same kind (normal or shiny) that are still in the save are offered,
    /// and none that is already meant to become something.
    func gaps(missing: [Int], records: [CaughtRecord], game: Game, shiny: Bool = false, pokedex: Pokedex = .shared,
              availability: Availability = .shared) -> [Gap] {
        let owned = Dictionary(grouping: records.filter { $0.isShiny == shiny && $0.currentlyIn == nil && $0.evolvesTo == nil }, by: \.currentPokemonID)
        guard !owned.isEmpty else { return [] }
        return missing.compactMap { target in
            guard !availability.hasData(game) || availability.hasSpecies(target, in: game)
                    || DexGoals.shared.isRegional(target, in: game) else { return nil }
            return gap(target, owned, game, pokedex)
        }
    }

    private func gap(_ target: Int, _ owned: [Int: [CaughtRecord]], _ game: Game, _ pokedex: Pokedex) -> Gap? {
        let last = ways(to: target, in: game)
        if let direct = pick(last, owned) { return Gap(target: target, source: direct.id, count: direct.count, how: direct.how) }
        // Two stages away: the middle one must be of the same region (Galarian Zigzagoon → Obstagoon).
        for middle in Set(last.flatMap(\.from)).sorted() {
            guard let entry = pokedex.entry(middle) else { continue }
            let first = ways(to: entry.dex, in: game).compactMap { w -> Way? in
                let from = w.from.filter { pokedex.entry($0)?.form == entry.form }
                return from.isEmpty ? nil : Way(to: w.to, from: from, how: w.how, gender: w.gender, games: w.games)
            }
            if let start = pick(first, owned) {
                let then = Self.joined(last.filter { $0.from.contains(middle) })
                return Gap(target: target, source: start.id, count: start.count, how: "\(start.how), then \(then)")
            }
        }
        return nil
    }

    /// The owned Pokémon that can take one of the ways, and what it needs.
    private func pick(_ ways: [Way], _ owned: [Int: [CaughtRecord]]) -> (id: Int, count: Int, how: String)? {
        var best: (id: Int, count: Int, how: String)?
        for id in Set(ways.flatMap(\.from)).sorted() {
            let own = owned[id] ?? []
            let fitting = ways.filter { w in
                w.from.contains(id) && own.contains(where: w.fits)
            }
            guard !fitting.isEmpty else { continue }
            let count = own.count { r in fitting.contains { $0.fits(r) } }
            if count > best?.count ?? 0 { best = (id, count, Self.joined(fitting)) }
        }
        return best
    }

    static func joined(_ ways: [Way]) -> String {
        var seen = Set<String>()
        return ways.map { w in
            w.how + (w.gender.map { $0 == "f" ? " (female)" : " (male)" } ?? "")
        }
        .filter { seen.insert($0).inserted }.joined(separator: " or ")
    }
}

extension EncounterFile {
    /// Every location with its species, in the game's order.
    func speciesByLocation(_ pokedex: Pokedex = .shared) -> [(name: String, species: Set<Int>)] {
        locations.map { loc in
            (loc.name, Set(loc.areas.flatMap { $0.tables.flatMap { $0.entries.compactMap { pokedex.entry($0.p)?.dex } } }))
        }
    }
}
