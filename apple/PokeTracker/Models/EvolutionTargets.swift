import Foundation
import SwiftData

/// What a Pokémon can become, for the target of a catch marked Needs Evolution (0.8.0).
extension Evolutions {
    /// Everything it can evolve into, now or later, nearest stage first. `game` = nil: in any game.
    func targets(of id: Int, gender: Gender? = nil, in game: Game?, pokedex: Pokedex = .shared,
                 availability: Availability = .shared) -> [PokemonEntry] {
        guard let start = pokedex.entry(id), start.evolves != false else { return [] }
        var out: [PokemonEntry] = []
        var stage = [start]
        while !stage.isEmpty {
            var next: [PokemonEntry] = []
            for source in stage {
                for species in pokedex.children(of: source.dex) {
                    // Without data on how, it isn't ruled out.
                    let possible = ways(to: species, in: nil).isEmpty || ways(to: species, in: game).contains { w in
                        w.from.contains(source.id) && (gender == nil || w.gender == nil || (w.gender == "f") == (gender == .female))
                    }
                    guard possible else { continue }
                    for e in forms(of: species, from: source, gender: gender, game: game, pokedex, availability)
                    where !out.contains(e) && !next.contains(e) { next.append(e) }
                }
            }
            out += next
            stage = next
        }
        return out
    }

    /// False for a last stage, and for forms and genders that don't evolve.
    func canEvolve(_ id: Int, gender: Gender? = nil) -> Bool { !targets(of: id, gender: gender, in: nil).isEmpty }

    /// Where the choice is made: what works in the game it is in, and what only does elsewhere.
    func choices(of id: Int, gender: Gender?, at location: Location) -> (here: [PokemonEntry], elsewhere: [PokemonEntry]) {
        let all = targets(of: id, gender: gender, in: nil)
        guard case .game(let g) = location else { return (all, []) }
        let here = targets(of: id, gender: gender, in: g)
        return here.isEmpty ? (all, []) : (here, all.filter { !here.contains($0) })
    }

    /// The chosen target while it still fits, else the only one there is.
    func target(chosen: Int?, of id: Int, gender: Gender?, at location: Location) -> Int? {
        if let chosen, Pokedex.shared.evolutions(of: id).contains(where: { $0.id == chosen }) { return chosen }
        let here = choices(of: id, gender: gender, at: location).here
        return here.count == 1 ? here[0].id : nil
    }

    private static let regions = ["Alolan", "Galarian", "Hisuian", "Paldean"]
    /// Ursaluna's Bloodmoon form isn't evolved from anything.
    private static let neverEvolved: Set<Int> = [10272]

    private func forms(of species: Int, from source: PokemonEntry, gender: Gender?, game: Game?, _ pokedex: Pokedex,
                       _ availability: Availability) -> [PokemonEntry] {
        var list = pokedex.forms(of: species).filter { !Self.neverEvolved.contains($0.id) && $0.evolves != false }
        let own = list.filter { $0.form == source.form }
        if source.form != nil, !own.isEmpty { return own }
        // A form the source has too is only for that form (Alolan Raticate from Alolan Rattata).
        let others = Set(pokedex.forms(of: source.dex).compactMap(\.form))
        list = list.filter { $0.form.map { !others.contains($0) } ?? true }
        if list.contains(where: { $0.form == "Female" }), let gender {
            list = list.filter { ($0.form == "Female") == (gender == .female) }
        }
        // Raichu becomes Alolan only in Alola.
        let regional = list.filter { e in e.form == nil || Self.regions.contains { e.form!.hasPrefix($0) } }
        if let game, availability.hasData(game), regional.count > 1 {
            let there = regional.filter { availability.pokemon(in: game).contains($0.id) }
            if !there.isEmpty { list = list.filter { !regional.contains($0) || there.contains($0) } }
        }
        return list
    }
}

extension CaughtRecord {
    /// Marked, and there is still something it can become. Use this instead of the stored mark, which can be left over from before it evolved.
    var isWaitingToEvolve: Bool { needsEvolution && Evolutions.shared.canEvolve(currentPokemonID, gender: gender) }

    /// The Pokémon it is waiting to become; nil when it isn't marked, or a choice is still open.
    var evolvesTo: Int? {
        guard isWaitingToEvolve else { return nil }
        return Evolutions.shared.target(chosen: evolutionTargetID, of: currentPokemonID, gender: gender, at: location)
    }
}

/// The catches waiting to evolve, by what they will become.
struct WaitingToEvolve {
    let byPokemon: [Int: [CaughtRecord]]
    let bySpecies: [Int: [CaughtRecord]]

    init(_ records: [CaughtRecord], pokedex: Pokedex = .shared) {
        var pokemon: [Int: [CaughtRecord]] = [:], species: [Int: [CaughtRecord]] = [:]
        for r in records where r.needsEvolution {
            guard let to = r.evolvesTo, let dex = pokedex.entry(to)?.dex else { continue }
            pokemon[to, default: []].append(r)
            species[dex, default: []].append(r)
        }
        byPokemon = pokemon
        bySpecies = species
    }
}

/// Targets chosen in a route plan before 0.8.0 are only in the plan.
enum PlanTargets {
    static func parse(_ key: String) -> (target: Int, record: UUID)? {
        guard key.hasPrefix("e"), let dot = key.firstIndex(of: "."), let target = Int(key[key.index(after: key.startIndex)..<dot]),
              let id = UUID(uuidString: String(key[key.index(after: dot)...])) else { return nil }
        return (target, id)
    }

    /// Copies them to the catches that have none yet.
    static func adopt(in context: ModelContext) {
        let plans = (try? context.fetch(FetchDescriptor<RoutePlan>())) ?? []
        let chosen = plans.flatMap { $0.checked.compactMap(parse) }
        guard !chosen.isEmpty else { return }
        let targets = Dictionary(chosen.map { ($0.record, $0.target) }, uniquingKeysWith: min)
        let waiting = (try? context.fetch(FetchDescriptor<CaughtRecord>(predicate: #Predicate { $0.needsEvolution && $0.evolutionTargetID == nil }))) ?? []
        var changed = false
        for r in waiting where r.isWaitingToEvolve { if let t = targets[r.id] { r.evolutionTargetID = t; changed = true } }
        if changed { try? context.save() }
    }
}

// MARK: - How a family evolves, for the Pokémon page

extension Evolutions {
    struct Step: Identifiable, Equatable {
        struct Method: Equatable {
            let how: String
            /// Named only where the games differ, and never for what most of them do.
            let games: [Game]
        }
        let from: Int
        let to: Int
        let ways: [Method]
        var id: String { "\(from)>\(to)" }
    }

    /// The steps of a family. With a game: only what works there, or everything when nothing does.
    func steps(in family: [Int], game: Game?, pokedex: Pokedex = .shared) -> [Step] {
        func list(_ game: Game?) -> [Step] {
            family.flatMap { species -> [Step] in
                let ways = ways(to: species, in: game)
                var seen: [[Step.Method]] = []
                return Set(ways.flatMap(\.from)).sorted().compactMap { from in
                    guard let source = pokedex.entry(from) else { return nil }
                    let methods = Self.methods(ways.filter { $0.from.contains(from) }, one: game != nil)
                    // Sizes and patterns that evolve just the same aren't repeated.
                    let regional = source.form.map { f in ["Alolan", "Galarian", "Hisuian", "Paldean"].contains { f.hasPrefix($0) } } ?? false
                    if seen.contains(methods), !regional { return nil }
                    seen.append(methods)
                    let forms = pokedex.forms(of: species)
                    let to = forms.first { source.form != nil && $0.form == source.form } ?? pokedex.base(of: species)
                    return to.map { Step(from: from, to: $0.id, ways: methods) }
                }
            }
        }
        let here = list(game)
        return here.isEmpty && game != nil ? list(nil) : here
    }

    private static func methods(_ ways: [Way], one: Bool) -> [Step.Method] {
        var order: [String] = [], games: [String: Set<Game>] = [:], everywhere = Set<String>()
        for w in ways {
            let how = joined([w])
            if !order.contains(how) { order.append(how) }
            if let g = w.games { games[how, default: []].formUnion(g.compactMap(Game.init(rawValue:))) } else { everywhere.insert(how) }
        }
        // The same games for every way: nothing to tell apart.
        if one || order.count < 2 || Set(order.map { games[$0] ?? [] }).count < 2 { return order.map { .init(how: $0, games: []) } }
        let most = order.max { (games[$0]?.count ?? 0) < (games[$1]?.count ?? 0) }
        return order.map { how in
            .init(how: how, games: how == most || everywhere.contains(how) ? [] : Game.allCases.filter { games[how]?.contains($0) ?? false })
        }
    }

    /// What it takes, "Level 16, then Level 36" for two stages.
    func how(from: Int, to: Int, at location: Location, pokedex: Pokedex = .shared) -> String? {
        var game: Game?
        if case .game(let g) = location { game = g }
        guard let target = pokedex.entry(to), let source = pokedex.entry(from) else { return nil }
        func direct(_ from: Int, _ species: Int) -> String? {
            for g in game == nil ? [nil] : [game, nil] {
                let ways = ways(to: species, in: g).filter { $0.from.contains(from) }
                if !ways.isEmpty { return Self.joined(ways) }
            }
            return nil
        }
        if let one = direct(from, target.dex) { return one }
        guard let middle = pokedex.parent(of: target.dex), pokedex.parent(of: middle) == source.dex else { return nil }
        for m in pokedex.forms(of: middle).sorted(by: { ($0.form == source.form ? 0 : 1) < ($1.form == source.form ? 0 : 1) }) {
            if let first = direct(from, middle), let then = direct(m.id, target.dex) { return "\(first), then \(then)" }
        }
        return nil
    }
}
