import Foundation

/// Where a game's wild Pokémon give effort values for a stat (0.8.11).
struct Training {
    struct Spot: Identifiable, Hashable {
        let location: String
        let area: String
        let method: String
        /// Time or season it's best at; empty when it makes no difference.
        let when: String
        /// Points for the stat per battle, on average; a horde counts as its five Pokémon.
        let points: Double
        /// The ones that give them, most common first.
        let pokemon: [Int]
        var id: String { "\(location)|\(area)|\(method)" }
        var title: String { area.isEmpty ? Terms.place(location) : "\(Terms.place(location)) · \(area)" }
    }

    var spots: [Spot] = []
    var pokemon: [(entry: PokemonEntry, points: Int)] = []

    /// Generation 1 and 2 count stat experience; Let's Go and the Legends games train differently.
    static let games = EncounterStore.games.filter { $0.generation >= 3 && StatCheck.covers($0) }

    /// Battles you can have again and again.
    private static func repeats(_ method: String) -> Bool {
        ["walk", "surf", "old-rod", "good-rod", "super-rod", "horde", "dark-grass", "seaweed", "rock-smash", "rough-terrain"].contains(method)
            || method.hasPrefix("overworld") || method.hasSuffix("-flowers")
    }
    private static let notWild: Set<String> = ["gift", "gift-egg", "npc-trade", "static", "snag", "snag-rematch", "max-raid", "tera-raid",
                                               "dynamax-adventure", "devon-scope", "pokeflute", "squirt-bottle", "wailmer-pail"]
    private static let hordeSize = 5.0

    init() {}

    init(stat: Int, file: EncounterFile, facts: Facts = .shared, pokedex: Pokedex = .shared) {
        var known: [Int: Int] = [:]
        func points(_ id: Int) -> Int {
            if let p = known[id] { return p }
            let p = facts.details(id)?.effort.first { $0.stat == stat }?.points ?? 0
            known[id] = p
            return p
        }
        var wild: Set<Int> = []
        for loc in file.locations {
            for area in loc.areas {
                for table in area.tables {
                    let ids = Set(table.entries.map(\.p)).filter { points($0) > 0 }
                    guard !ids.isEmpty, !Self.notWild.contains(table.method) else { continue }
                    wild.formUnion(ids)
                    if Self.repeats(table.method), let s = Self.spot(file, loc, area, table, points: points) { spots.append(s) }
                }
            }
        }
        // Each place once, with its best spot: a cave's floors are mostly the same.
        var places: Set<String> = []
        spots = spots.sorted { ($0.points, $1.title) > ($1.points, $0.title) }.filter { places.insert($0.location).inserted }
        pokemon = wild.compactMap { id in pokedex.entry(id).map { (entry: $0, points: points(id)) } }
            .sorted { ($0.points, $1.entry.dex, $1.entry.id) > ($1.points, $0.entry.dex, $0.entry.id) }
    }

    /// The table at its best time and season; everything else as usual.
    private static func spot(_ file: EncounterFile, _ loc: EncounterFile.Location, _ area: EncounterFile.Area, _ table: EncounterFile.Table,
                             points: (Int) -> Int) -> Spot? {
        var ways = [(chosen: file.defaultChoice(for: table), names: [String]())]
        for choice in file.choices(for: table) where ["Time", "Season", EncounterFile.habitat].contains(choice.group) {
            ways = ways.flatMap { way in
                choice.options.map { o in
                    var c = way.chosen
                    c.updateValue(o, forKey: choice.group)
                    return (c, way.names + [o.flatMap { file.conditions[$0]?.name }].compactMap { $0 })
                }
            }
        }
        let size = table.method == "horde" ? hordeSize : 1
        let rated = ways.map { way in
            let rows = file.rows(for: table, chosen: way.chosen).filter { points($0.pokemonID) > 0 && ($0.rate ?? 0) > 0 }
            return (names: way.names, rows: rows, points: rows.reduce(0) { $0 + ($1.rate ?? 0) / 100 * Double(points($1.pokemonID)) } * size)
        }
        guard let best = rated.max(by: { $0.points < $1.points }), best.points > 0 else { return nil }
        let same = rated.allSatisfy { abs($0.points - best.points) < 0.005 }
        return Spot(location: loc.name, area: area.name, method: file.methodName(table.method), when: same ? "" : best.names.joined(separator: " · "),
                    points: best.points, pokemon: best.rows.map(\.pokemonID))
    }
}
