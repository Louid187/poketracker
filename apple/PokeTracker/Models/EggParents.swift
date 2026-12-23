import Foundation

/// Who can pass an egg move on to a Pokémon in one group of games (0.8.8): it has to share an egg group with
/// the mother, and a male has to know the move. From Generation 6 on the mother can pass it too.
enum EggParents {
    struct Parent: Identifiable {
        let entry: PokemonEntry
        /// How it gets the move: "Lv. 12", "TM24", "Tutor", … or "Egg Move" when it has to be bred itself.
        let label: String
        var id: Int { entry.id }
    }

    private static let ditto = 13, undiscovered = 15
    private static let sketch = 166, smeargle = 235
    /// Species that hatch from another line's eggs: Nidoran♂ and Volbeat.
    private static let mothers = [32: 29, 313: 314]

    /// Those that learn it themselves first, in Dex order.
    static func find(move: Int, child: PokemonEntry, in learnset: Learnset, generation: Int) -> [Parent] {
        let dex = Pokedex.shared, facts = Facts.shared
        func root(_ species: Int) -> Int {
            var r = species
            while let p = dex.parent(of: r) { r = p }
            return r
        }
        let ownRoot = root(child.dex)
        let motherRoot = mothers[ownRoot] ?? ownRoot
        let line = dex.base(of: motherRoot).map { [$0] + dex.evolutions(of: $0.id) } ?? []
        let details = line.compactMap { facts.details($0.id) }
        let groups = Set(details.flatMap(\.eggGroups)).subtracting([ditto, undiscovered])
        guard !groups.isEmpty else { return [] }
        let hasMother = details.contains { ($0.female ?? 0) > 0 }

        var known: [Parent] = [], bred: [Parent] = []
        for e in dex.entries {
            guard let d = facts.details(e.id), !groups.isDisjoint(with: d.eggGroups), let female = d.female,
                  let moves = learnset.pokemon[String(e.id)] else { continue }
            let r = root(e.dex), isOwn = r == ownRoot || r == motherRoot
            // A line without females only breeds with Ditto.
            guard isOwn || hasMother, female < 100 || (isOwn && generation >= 6) else { continue }
            if let label = label(move, moves, learnset) {
                known.append(Parent(entry: e, label: label))
            } else if e.dex == smeargle, moves.l?.contains(where: { $0.last == sketch }) == true {
                known.append(Parent(entry: e, label: facts.move(sketch)?.name ?? "Sketch"))
            } else if !isOwn {
                let eggs = moves.e ?? dex.base(of: r).flatMap { learnset.pokemon[String($0.id)]?.e }
                if eggs?.contains(move) == true { bred.append(Parent(entry: e, label: "Egg Move")) }
            }
        }
        return known + bred
    }

    private static func label(_ move: Int, _ m: Learnset.Moves, _ learnset: Learnset) -> String? {
        if let l = m.l?.first(where: { $0.last == move }) { return l[0] == 0 ? "Evo." : "Lv. \(l[0])" }
        if m.m?.contains(move) == true { return learnset.machine(of: move) ?? Learnset.Way.machine.name }
        if m.t?.contains(move) == true { return Learnset.Way.tutor.name }
        if m.r?.contains(move) == true { return "Reminder" }
        return nil
    }
}
