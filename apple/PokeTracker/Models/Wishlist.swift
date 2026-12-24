import Foundation
import SwiftData

/// The user's own labels on catches (0.6.0).
enum Tags {
    /// Trimmed, without empties or duplicates (ignoring case), sorted ignoring case.
    static func normalize(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for t in tags {
            let tag = t.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { continue }
            result.append(tag)
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Every tag used on the given records.
    static func all(in records: [CaughtRecord]) -> [String] { normalize(records.flatMap(\.tags)) }
}

/// A shiny the user wants next (0.6.0).
@Model
final class Wish {
    enum Priority: String, CaseIterable, Identifiable, Codable {
        case high, medium, low
        var id: String { rawValue }
        var name: String { rawValue.capitalized }
        var rank: Int { switch self { case .high: 0; case .medium: 1; case .low: 2 } }
    }

    var id: UUID = UUID()
    var pokemonID: Int = 0
    /// Only shinies from this game count, when set.
    var gameRaw: String?
    var priorityRaw: String = Priority.medium.rawValue
    /// Only shinies in this ball count, when set (0.8.5). nil = never chosen, "" = taken out again.
    var ballRaw: String?
    /// Names of the lists it is on. nil = never on one, [] = taken off again.
    var listsRaw: [String]?
    var notes: String = ""
    var createdAt: Date = Date()

    init(pokemonID: Int, game: Game? = nil, priority: Priority = .medium) {
        self.id = UUID()
        self.pokemonID = pokemonID
        self.gameRaw = game?.rawValue
        self.priorityRaw = priority.rawValue
        self.createdAt = Date()
    }

    var game: Game? {
        get { gameRaw.flatMap(Game.init(rawValue:)) }
        set { gameRaw = newValue?.rawValue }
    }

    var ball: String? {
        get { ballRaw.flatMap { $0.isEmpty ? nil : $0 } }
        set { if newValue != ball { ballRaw = newValue ?? "" } }
    }

    /// The user's lists this wish is on. The wish exists once, whichever lists show it.
    var lists: [String] {
        get { listsRaw ?? [] }
        set {
            let new = Tags.normalize(newValue)
            if new != lists { listsRaw = new }
        }
    }

    func isOn(_ list: String) -> Bool { lists.contains { $0.caseInsensitiveCompare(list) == .orderedSame } }

    func set(_ list: String, _ on: Bool) {
        let others = lists.filter { $0.caseInsensitiveCompare(list) != .orderedSame }
        lists = on ? others + [list] : others
    }

    var priority: Priority {
        get { Priority(rawValue: priorityRaw) ?? .medium }
        set { priorityRaw = newValue.rawValue }
    }

    /// The ball wished for a Pokémon that is about to be caught, if an open wish names one.
    static func ball(for pokemonID: Int, in game: Game, wishes: [Wish], records: [CaughtRecord]) -> String? {
        wishes.filter { $0.pokemonID == pokemonID && $0.ball != nil && ($0.game == nil || $0.game == game) && $0.fulfilment(in: records) == nil }
            .min { ($0.priority.rank, $0.createdAt) < ($1.priority.rank, $1.createdAt) }?.ball
    }

    /// The shiny that fulfilled this wish: caught after the wish was made (and in its game and ball, if set).
    func fulfilment(in records: [CaughtRecord]) -> CaughtRecord? {
        records.filter { r in
            r.isShiny && !r.dateUnknown && r.date > createdAt
                && (r.pokemonID == pokemonID || r.evolvedToPokemonID == pokemonID)
                && (gameRaw == nil || r.gameRaw == gameRaw) && (ball == nil || r.ballRaw == ball)
        }.min { $0.date < $1.date }
    }
}

/// The names of the wishlists. A list lives on its wishes, like a tag; a new one without a wish is kept on this device until it gets one.
enum WishLists {
    static let emptyKey = "emptyWishLists"

    static func parse(_ stored: String) -> [String] { Tags.normalize(stored.components(separatedBy: "\n")) }

    static func names(_ wishes: [Wish], empty stored: String) -> [String] {
        Tags.normalize(wishes.flatMap(\.lists) + parse(stored))
    }

    /// The name as it is written already, or a clean new one; nil when there is nothing in it.
    static func clean(_ name: String, among names: [String]) -> String? {
        guard let new = Tags.normalize([name.replacingOccurrences(of: "\n", with: " ")]).first else { return nil }
        return names.first { $0.caseInsensitiveCompare(new) == .orderedSame } ?? new
    }

    /// The lists of these wishes that no other wish is on.
    static func losing(_ leaving: [Wish], of all: [Wish]) -> [String] {
        let ids = Set(leaving.map(\.id)), rest = all.filter { !ids.contains($0.id) }
        return Tags.normalize(leaving.flatMap(\.lists)).filter { list in !rest.contains { $0.isOn(list) } }
    }

    static func rename(_ old: String, to new: String, wishes: [Wish]) {
        for w in wishes where w.isOn(old) {
            w.set(old, false)
            w.set(new, true)
        }
    }
}

/// A bingo card of shinies to catch (0.6.0). Cells are Pokédex ids row by row; 0 = free.
@Model
final class BingoCard {
    var id: UUID = UUID()
    var name: String = ""
    var size: Int = 5
    var cells: [Int] = []
    /// Only shinies from this game count, when set.
    var gameRaw: String?
    /// Only shinies dated on or after this day count, when set.
    var countFrom: Date?
    var createdAt: Date = Date()

    init(name: String, size: Int, cells: [Int], game: Game? = nil, countFrom: Date? = nil) {
        self.id = UUID()
        self.name = name
        self.size = size
        self.cells = cells
        self.gameRaw = game?.rawValue
        self.countFrom = countFrom
        self.createdAt = Date()
    }

    var game: Game? {
        get { gameRaw.flatMap(Game.init(rawValue:)) }
        set { gameRaw = newValue?.rawValue }
    }

    var progress: BingoProgress { BingoProgress(size: size, cells: cells) }

    /// Whether a record counts for this card's game and start date.
    func counts(_ r: CaughtRecord) -> Bool {
        guard r.isShiny else { return false }
        if let g = gameRaw, r.gameRaw != g { return false }
        if let from = countFrom {
            if r.dateUnknown || Calendar.current.startOfDay(for: r.date) < Calendar.current.startOfDay(for: from) {
                return false
            }
        }
        return true
    }

    /// Which cells are filled, in cell order.
    func filled(_ records: [CaughtRecord]) -> [Bool] {
        var have = Set<Int>()
        for r in records where counts(r) {
            have.insert(r.pokemonID)
            if let e = r.evolvedToPokemonID { have.insert(e) }
        }
        return cells.map { $0 == 0 || have.contains($0) }
    }
}

/// Line counting for a bingo card.
struct BingoProgress {
    let size: Int
    let cells: [Int]

    /// Every line as cell indexes: rows, columns, then both diagonals.
    var lines: [[Int]] {
        guard size > 0 else { return [] }
        let r = 0..<size
        var result = r.map { row in r.map { row * size + $0 } }
        result += r.map { col in r.map { $0 * size + col } }
        result.append(r.map { $0 * size + $0 })
        result.append(r.map { $0 * size + (size - 1 - $0) })
        return result
    }

    func completedLines(_ filled: [Bool]) -> Int {
        guard filled.count == size * size else { return 0 }
        return lines.filter { $0.allSatisfy { filled[$0] } }.count
    }

    /// Indexes of the cells in finished lines, for highlighting.
    func winningCells(_ filled: [Bool]) -> Set<Int> {
        guard filled.count == size * size else { return [] }
        return Set(lines.filter { $0.allSatisfy { filled[$0] } }.flatMap { $0 })
    }

    /// The centre of an odd-sized card.
    var centre: Int? { size % 2 == 1 ? (size * size) / 2 : nil }
}

/// Where a random bingo card draws its Pokémon from.
enum BingoPool: Hashable, Identifiable {
    case wishlist, all, generation(Int), game(Game)
    var id: String {
        switch self {
        case .wishlist: "wishlist"
        case .all: "all"
        case .generation(let g): "gen\(g)"
        case .game(let g): "game-\(g.rawValue)"
        }
    }
    var name: String {
        switch self {
        case .wishlist: "Wishlist"
        case .all: "All Pokémon"
        case .generation(let g): "Generation \(g)"
        case .game(let g): "In \(g.name)"
        }
    }

    /// Candidate Pokédex ids: default forms only, never-shiny ones left out (wishlist kept as is).
    func candidates(wishes: [Wish]) -> [Int] {
        let dex = Pokedex.shared.entries.filter { $0.form == nil && !ShinyLocks.shared.neverShiny($0.id) }
        switch self {
        case .wishlist: return Array(Set(wishes.map(\.pokemonID))).sorted()
        case .all: return dex.map(\.id)
        case .generation(let g): return dex.filter { $0.generation == g }.map(\.id)
        case .game(let g):
            let have = Availability.shared.pokemon(in: g)
            return dex.filter { have.contains($0.id) }.map(\.id)
        }
    }
}

enum BingoMaker {
    /// A random card: `size`² cells from `pool` (fewer if the pool is small, padded with free cells),
    /// optionally a free centre, optionally without Pokémon in `exclude`.
    static func random<G: RandomNumberGenerator>(size: Int, pool: [Int], freeCentre: Bool,
                                                 exclude: Set<Int> = [], using rng: inout G) -> [Int] {
        let count = size * size
        let centre = freeCentre ? BingoProgress(size: size, cells: []).centre : nil
        let needed = count - (centre == nil ? 0 : 1)
        var picks = Array(pool.filter { !exclude.contains($0) }.shuffled(using: &rng).prefix(needed))
        picks += Array(repeating: 0, count: needed - picks.count)
        if let c = centre { picks.insert(0, at: c) }
        return picks
    }

    static func random(size: Int, pool: [Int], freeCentre: Bool, exclude: Set<Int> = []) -> [Int] {
        var rng = SystemRandomNumberGenerator()
        return random(size: size, pool: pool, freeCentre: freeCentre, exclude: exclude, using: &rng)
    }
}

/// What each game can get on its own (bundled `availability.json`), for exclusive hints and bingo pools.
final class Availability {
    static let shared = Availability()
    private struct File: Decodable { let games: [String: [Int]]; let exclusives: [String: [Int]]?; let counterparts: [[Int]]? }
    private let games: [String: Set<Int>]
    private let only: [String: [Int]]
    /// First stages of lines that face each other in two versions, such as Zangoose and Seviper. The first pair that fits wins.
    let counterparts: [[Int]]

    init(data: Data? = DataFiles.url("availability")
            .flatMap { try? Data(contentsOf: $0) }) {
        let file = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        games = (file?.games ?? [:]).mapValues(Set.init)
        only = file?.exclusives ?? [:]
        counterparts = file?.counterparts?.filter { $0.count == 2 } ?? []
    }

    func hasData(_ game: Game) -> Bool { games[game.rawValue] != nil }

    func pokemon(in game: Game) -> Set<Int> { games[game.rawValue] ?? [] }

    /// What the game has and the other version of its pair doesn't.
    func exclusives(of game: Game) -> [Int] { only[game.rawValue] ?? [] }

    private lazy var species: [String: Set<Int>] = games.mapValues { ids in
        Set(ids.compactMap { Pokedex.shared.entry($0)?.dex })
    }

    /// Whether any form of the species can be got in the game.
    func hasSpecies(_ dex: Int, in game: Game) -> Bool { species[game.rawValue]?.contains(dex) ?? false }

    /// The game to suggest for a catch: the last one used if it has the Pokémon (in this form), else a save file's
    /// that does, else the newest that does.
    func catchGame(for pokemonID: Int?, last: Game, saveFiles: [Game]) -> Game {
        guard let pokemonID, hasData(last), !pokemon(in: last).contains(pokemonID) else { return last }
        let newest = Array(Game.byGeneration.sorted { $0.generation > $1.generation }.flatMap(\.games))
        if let g = (saveFiles + newest).first(where: { pokemon(in: $0).contains(pokemonID) }) { return g }
        // Forms the data doesn't list on their own.
        guard let dex = Pokedex.shared.entry(pokemonID)?.dex, !hasSpecies(dex, in: last) else { return last }
        return (saveFiles + newest).first { hasSpecies(dex, in: $0) } ?? last
    }

    /// For a hunt of a Pokémon that isn't in the game. Eggs are left out: a parent can be brought in from elsewhere.
    func huntWarning(_ pokemonID: Int, in game: Game, method: HuntMethod) -> String? {
        guard method != .breeding, method != .masuda, hasData(game),
              let dex = Pokedex.shared.entry(pokemonID)?.dex, !hasSpecies(dex, in: game) else { return nil }
        return "\(Pokedex.shared.name(pokemonID)) isn't found in \(game.name)."
    }

    /// For a species the game can't get: the counterpart games that can. Empty when the game can
    /// get it, or there's no data.
    func exclusiveTo(species: Int, missingFrom game: Game) -> [Game] {
        guard hasData(game), !hasSpecies(species, in: game) else { return [] }
        return game.counterparts.filter { hasData($0) && hasSpecies(species, in: $0) }
    }
}
