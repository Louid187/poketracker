import Foundation

/// Stats, abilities, type chart and moves of every game (shared/data/facts.json, built by tools/build_facts.py).
/// Values are today's; `past` says what was different up to a generation or group of games.
final class Facts {
    static let shared = Facts()

    /// Games that share learnsets and move values, oldest first.
    struct Group: Decodable, Hashable {
        let id: String
        let games: [String]
        let generation: Int
        var list: [Game] { games.compactMap(Game.init(rawValue:)) }
    }

    struct Ability: Decodable {
        let n: String
        let d: String
        let g: Int
    }

    struct AbilitySlot: Hashable, Identifiable {
        let id: Int
        let hidden: Bool
    }

    enum MoveClass: String, Decodable {
        case physical, special, status
        var name: String { rawValue.capitalized }
        var symbol: String {
            switch self {
            case .physical: "burst.fill"
            case .special: "circle.circle"
            case .status: "circle.lefthalf.filled"
            }
        }
    }

    /// A move with the values of one game.
    struct Move: Identifiable, Hashable {
        let id: Int
        let name: String
        let english: String
        let type: String
        let kind: MoveClass
        let power: Int?
        let accuracy: Int?
        let pp: Int?
        let priority: Int
        let chance: Int?
        let text: String
        /// Indexes of the groups where a Pokémon learns it.
        let groups: [Int]
        static func == (a: Move, b: Move) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    private struct File: Decodable {
        let groups: [Group]
        let types: [String: Int]
        let chart: [String: [String: Int]]
        let chartPast: [PastFactor]
        let pokemon: [String: RawPokemon]
        let abilities: [String: Ability]
        let moves: [String: RawMove]
        let eggGroups: [String: String]?
        let growthRates: [String: String]?
        let games: [String]?
    }
    private struct PastFactor: Decodable {
        let attack: String, target: String, factor: Int, generation: Int
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            attack = try c.decode(String.self); target = try c.decode(String.self)
            factor = try c.decode(Int.self); generation = try c.decode(Int.self)
        }
    }
    private struct RawPokemon: Decodable {
        struct Past: Decodable {
            let g: Int
            let s: [String: Int]?
            let a: [String: Int]?
            let t: [String]?
        }
        let s: [Int]
        let a: [String: Int]
        let past: [Past]?
        let l: [Int]
        // Since 0.8.0.
        let c: Int?, f: Int?, e: [Int]?, h: Int?, w: Int?
        let y: [String: Int]?
        let i: [Held]?
        // Since 0.8.13.
        let x: Int?, r: Int?, k: String?
    }
    private struct Held: Decodable {
        let item: Int, percent: Double, games: [Int]
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            item = try c.decode(Int.self); percent = try c.decode(Double.self); games = try c.decode([Int].self)
        }
    }
    private struct RawMove: Decodable {
        struct Past: Decodable {
            let u: Int
            let t: String?
            let p: Int?, pp: Int?, a: Int?, e: Int?
        }
        let n: String, t: String, c: MoveClass, g: Int
        let p: Int?, a: Int?, pp: Int?, o: Int?, e: Int?
        let d: String
        let past: [Past]?
        let l: [Int]
    }

    static var statNames: [String] { Terms.current?.stats ?? ["HP", "Attack", "Defense", "Sp. Atk", "Sp. Def", "Speed"] }
    static let newestGeneration = 9
    /// Up to Generation 3 the type decided whether a move was physical.
    private static let oldPhysical: Set<String> = ["normal", "fighting", "flying", "poison", "ground", "rock", "bug", "ghost", "steel"]
    private static let typeOrder = ["normal", "fire", "water", "electric", "grass", "ice", "fighting", "poison", "ground",
                                    "flying", "psychic", "bug", "rock", "ghost", "dragon", "dark", "steel", "fairy"]

    let groups: [Group]
    private let typeGenerations: [String: Int]
    private let chart: [String: [String: Int]]
    private let chartPast: [PastFactor]
    private let pokemon: [Int: RawPokemon]
    private let abilities: [Int: Ability]
    private let rawMoves: [Int: RawMove]
    private let groupOf: [Game: Int]
    private let heldGames: [Game?]
    /// Egg groups by name.
    var eggGroups: [(id: Int, name: String)] {
        guard let own = Terms.current?.eggGroups else { return englishEggGroups }
        return englishEggGroups.map { (id: $0.id, name: own[String($0.id)] ?? $0.name) }.sorted { $0.name < $1.name }
    }
    private let englishEggGroups: [(id: Int, name: String)]
    private let growthRates: [String: String]

    init(data: Data? = DataFiles.url("facts").flatMap { try? Data(contentsOf: $0) }) {
        let f = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        groups = f?.groups ?? []
        typeGenerations = f?.types ?? [:]
        chart = f?.chart ?? [:]
        chartPast = f?.chartPast ?? []
        func byID<T>(_ d: [String: T]?) -> [Int: T] {
            Dictionary((d ?? [:]).compactMap { k, v in Int(k).map { ($0, v) } }, uniquingKeysWith: { a, _ in a })
        }
        pokemon = byID(f?.pokemon)
        abilities = byID(f?.abilities)
        rawMoves = byID(f?.moves)
        heldGames = (f?.games ?? []).map(Game.init(rawValue:))
        growthRates = f?.growthRates ?? [:]
        englishEggGroups = byID(f?.eggGroups).map { (id: $0.key, name: $0.value) }.sorted { $0.name < $1.name }
        groupOf = Dictionary((f?.groups ?? []).enumerated().flatMap { i, g in g.list.map { ($0, i) } }, uniquingKeysWith: { a, _ in a })
    }

    func groupIndex(_ game: Game) -> Int? { groupOf[game] }
    func group(_ game: Game) -> Group? { groupOf[game].map { groups[$0] } }

    // MARK: Pokémon

    /// HP, Attack, Defense, Sp. Atk, Sp. Def, Speed in a generation (nil = today).
    func stats(_ id: Int, generation: Int? = nil) -> [Int] {
        guard let p = raw(id) else { return [] }
        var out = p.s
        for old in past(p, generation) {
            for (i, v) in old.s ?? [:] { if let i = Int(i), out.indices.contains(i) { out[i] = v } }
        }
        return out
    }

    func types(_ entry: PokemonEntry, generation: Int? = nil) -> [String] {
        guard let p = raw(entry.id) else { return entry.types }
        return past(p, generation).compactMap(\.t).last ?? entry.types
    }

    /// Abilities in slot order; none before Generation 3.
    func abilities(_ id: Int, generation: Int? = nil) -> [AbilitySlot] {
        guard let p = raw(id), (generation ?? 9) >= 3 else { return [] }
        var slots = p.a
        for old in past(p, generation) { slots.merge(old.a ?? [:]) { $1 } }
        var out: [AbilitySlot] = []
        for slot in ["1", "2", "3"] {
            guard let a = slots[slot], let info = abilities[a], info.g <= generation ?? 9,
                  !out.contains(where: { $0.id == a }) else { continue }
            out.append(AbilitySlot(id: a, hidden: slot == "3"))
        }
        return out
    }

    func ability(_ id: Int) -> Ability? {
        abilities[id].map { a in Terms.current?.abilities[String(id)].map { Ability(n: $0, d: a.d, g: a.g) } ?? a }
    }

    /// Every ability in name order.
    var abilityNames: [(id: Int, name: String, english: String)] {
        sortedAbilities.list {
            let own = Terms.current?.abilities
            return abilities.map { (id: $0.key, name: own?[String($0.key)] ?? $0.value.n, english: $0.value.n) }.sorted { $0.name < $1.name }
        }
    }
    private let sortedAbilities = SortedNames<(id: Int, name: String, english: String)>()

    // MARK: Catching, breeding and training (0.8.0)

    struct Details {
        let catchRate: Int
        /// Percent that are female; nil = genderless.
        let female: Double?
        let eggGroups: [Int]
        /// Metres and kilograms.
        let height: Double
        let weight: Double
        /// In the order of the stats, only what it gives.
        let effort: [(stat: Int, points: Int)]
        /// In the newest games.
        let experience: Int?
        /// "Medium Slow"
        let growth: String?
        /// "Tiny Leaf Pokémon", in English.
        let category: String?

        /// 1′ 4″
        var feet: String {
            let inches = Int((height / 0.0254).rounded())
            return "\(inches / 12)′ \(inches % 12)″"
        }
        var pounds: Double { (weight / 0.45359237 * 10).rounded() / 10 }
    }

    func details(_ id: Int) -> Details? {
        guard let p = raw(id), let c = p.c, let f = p.f, let h = p.h, let w = p.w else { return nil }
        return Details(catchRate: c, female: f < 0 ? nil : Double(f) * 12.5, eggGroups: p.e ?? [], height: Double(h) / 10, weight: Double(w) / 10,
                       effort: (p.y ?? [:]).compactMap { k, v in Int(k).map { (stat: $0, points: v) } }.sorted { $0.stat < $1.stat },
                       experience: p.x, growth: p.r.flatMap { growthRates[String($0)] }, category: p.k)
    }

    func eggGroupName(_ id: Int) -> String { eggGroups.first { $0.id == id }?.name ?? "" }

    struct HeldItem: Identifiable, Hashable {
        let item: Int
        let percent: Double
        let games: [Game]
        var id: String { "\(item)-\(percent)" }
        var percentLabel: String { "\(percent.formatted(.number.precision(.fractionLength(0...2)))) %" }
    }

    /// Items it can hold in the wild, in one game or in all.
    func heldItems(_ id: Int, in game: Game? = nil) -> [HeldItem] {
        (pokemon[id]?.i ?? []).compactMap { h in
            let games = h.games.compactMap { heldGames.indices.contains($0) ? heldGames[$0] : nil }
            guard game.map(games.contains) ?? !games.isEmpty else { return nil }
            return HeldItem(item: h.item, percent: h.percent, games: games)
        }
    }

    /// Wild Pokémon that can hold the item, with their best chance.
    func holders(of item: Int, in game: Game? = nil) -> [(entry: PokemonEntry, held: HeldItem)] {
        Pokedex.shared.entries.compactMap { e in
            heldItems(e.id, in: game).filter { $0.item == item }.max { $0.percent < $1.percent }.map { (entry: e, held: $0) }
        }
    }

    /// Pokémon that can have the ability.
    func pokemon(withAbility id: Int, generation: Int? = nil) -> [PokemonEntry] {
        (Pokedex.shared.entries + DexForms.shared.all).sorted { $0.dex < $1.dex }.filter { e in
            (e.gen ?? e.generation) <= generation ?? 9 && abilities(e.id, generation: generation).contains { $0.id == id }
        }
    }

    /// Pokémon that can have the ability, and whether it's their hidden one.
    func holders(ofAbility id: Int, generation: Int? = nil) -> [(entry: PokemonEntry, hidden: Bool)] {
        pokemon(withAbility: id, generation: generation).map { e in
            (e, abilities(e.id, generation: generation).first { $0.id == id }?.hidden ?? false)
        }
    }

    /// Up to three Pokémon for a row of the ability list: different species, no forms, those with it as a regular ability first.
    func faces(ofAbility id: Int) -> [Int] { abilityFaces[id] ?? [] }
    private lazy var abilityFaces: [Int: [Int]] = {
        var regular: [Int: [Int]] = [:], hidden: [Int: [Int]] = [:]
        for e in (Pokedex.shared.entries + DexForms.shared.all).sorted(by: { $0.dex < $1.dex }) {
            for a in abilities(e.id) {
                if a.hidden { hidden[a.id, default: []].append(e.id) } else { regular[a.id, default: []].append(e.id) }
            }
        }
        var out: [Int: [Int]] = [:]
        for a in Set(regular.keys).union(hidden.keys) {
            var seen = Set<Int>(), ids: [Int] = []
            for id in (regular[a] ?? []) + (hidden[a] ?? []) where ids.count < 3 {
                if seen.insert(Pokedex.shared.entry(id)?.dex ?? DexForms.shared.entry(id)?.dex ?? id).inserted { ids.append(id) }
            }
            out[a] = ids
        }
        return out
    }()

    /// Sunshine Cherrim and Active Xerneas have what their Pokémon has.
    private func raw(_ id: Int) -> RawPokemon? {
        pokemon[id] ?? DexForms.shared.entry(id)?.of.flatMap { pokemon[$0] }
    }

    /// What was different then, newest change first: the oldest that applies is written last.
    private func past(_ p: RawPokemon, _ generation: Int?) -> [RawPokemon.Past] {
        guard let generation else { return [] }
        return (p.past ?? []).filter { generation <= $0.g }.sorted { $0.g > $1.g }
    }

    /// Games without abilities.
    static func hasAbilities(_ game: Game) -> Bool {
        game.generation >= 3 && ![.letsGoPikachu, .letsGoEevee, .legendsArceus, .legendsZA].contains(game)
    }

    // MARK: Types

    func types(generation: Int = newestGeneration) -> [String] {
        Self.typeOrder.filter { typeGenerations[$0, default: 1] <= generation }
    }

    /// How much damage an attack does: 0, 0.25, 0.5, 1, 2 or 4 times.
    func damage(_ attack: String, on targets: [String], generation: Int = newestGeneration) -> Double {
        targets.reduce(1) { result, target in
            let old = chartPast.first { $0.attack == attack && $0.target == target && generation <= $0.generation }?.factor
            return result * Double(old ?? chart[attack]?[target] ?? 100) / 100
        }
    }

    /// Attack types by the damage they do to these types, strongest first; normal damage left out.
    func matchups(against targets: [String], generation: Int = newestGeneration) -> [(factor: Double, types: [String])] {
        let byFactor = Dictionary(grouping: types(generation: generation)) { damage($0, on: targets, generation: generation) }
        return byFactor.filter { $0.key != 1 }.sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }

    /// Moves with fixed damage and one-hit KOs: only whether they work at all counts. Thunder Wave is the status move that follows the chart.
    private static let fixedDamage: Set<Int> = [12, 32, 90, 329, 49, 69, 82, 101, 68, 243, 149, 162, 283, 515, 86, 368, 717, 877, 894]
    /// Their type changes, or they have none.
    private static let openType: Set<Int> = [165, 237, 363, 686, 117]

    /// The types a move does more, less or no damage to, strongest first; normal damage left out. Empty for status moves.
    func reach(of move: Move, generation: Int = newestGeneration) -> [(factor: Double, types: [String])] {
        guard move.kind != .status || move.id == 86, !Self.openType.contains(move.id) else { return [] }
        let byFactor = Dictionary(grouping: types(generation: generation)) { target -> Double in
            let f = damage(move.type, on: [target], generation: generation)
            switch (move.id, target) {
            case (573, "water"): return 2 // Freeze-Dry
            case (614, "flying"): return 1 // Thousand Arrows
            case (329, "ice"): return generation >= 7 ? 0 : 1 // Sheer Cold
            case (560, _): return f * damage("flying", on: [target], generation: generation) // Flying Press
            default: return Self.fixedDamage.contains(move.id) && f != 0 ? 1 : f
            }
        }
        return byFactor.filter { $0.key != 1 }.sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }

    static func factorLabel(_ f: Double) -> String {
        switch f {
        case 0.5: "½×"
        case 0.25: "¼×"
        default: "\(Int(f))×"
        }
    }

    /// Abilities that stop a type completely, with the generation that starts in.
    private static let immunities: [Int: (type: String, from: Int)] = [
        26: ("ground", 3), 10: ("electric", 3), 11: ("water", 3), 18: ("fire", 3), 87: ("water", 4), 78: ("electric", 4),
        31: ("electric", 5), 114: ("water", 5), 157: ("grass", 5), 297: ("ground", 9), 273: ("fire", 9),
    ]
    static func immunity(ability id: Int, generation: Int = newestGeneration) -> String? {
        immunities[id].flatMap { $0.from <= generation ? $0.type : nil }
    }

    // MARK: Moves

    /// A move with the values it has in the game (nil = today).
    func move(_ id: Int, in game: Game? = nil) -> Move? {
        guard let m = rawMoves[id] else { return nil }
        var type = m.t, power = m.p, accuracy = m.a, pp = m.pp, chance = m.e
        if let game, let index = groupOf[game] {
            for old in (m.past ?? []).filter({ index < $0.u }).sorted(by: { $0.u > $1.u }) {
                type = old.t ?? type; power = old.p ?? power; accuracy = old.a ?? accuracy
                pp = old.pp ?? pp; chance = old.e ?? chance
            }
        }
        var kind = m.c
        if let game, game.generation < 4, kind != .status { kind = Self.oldPhysical.contains(type) ? .physical : .special }
        return Move(id: id, name: Terms.current?.moves[String(id)] ?? m.n, english: m.n, type: type, kind: kind, power: power, accuracy: accuracy, pp: pp, priority: m.o ?? 0,
                    chance: chance == 0 ? nil : chance, text: m.d, groups: m.l)
    }

    /// Every move in name order, with today's values.
    var moves: [Move] { sortedMoves.list { rawMoves.keys.compactMap { move($0) }.sorted { $0.name < $1.name } } }
    private let sortedMoves = SortedNames<Move>()
    var englishMoves: [(id: Int, name: String)] { rawMoves.map { (id: $0.key, name: $0.value.n) } }

    // MARK: Learnsets

    /// The Pokémon whose moves count for this one: forms without their own use the base form's.
    func learnsetID(_ entry: PokemonEntry) -> Int {
        let entry = entry.isPassing ? Pokedex.shared.owned(entry) : entry
        if !(pokemon[entry.id]?.l ?? []).isEmpty { return entry.id }
        return Pokedex.shared.base(of: entry.dex)?.id ?? entry.id
    }

    /// The groups of games with moves for this Pokémon.
    func learnsetGroups(_ entry: PokemonEntry) -> [Group] {
        (pokemon[learnsetID(entry)]?.l ?? []).map { groups[$0] }
    }
}
