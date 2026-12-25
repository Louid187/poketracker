import Foundation
import SwiftData

// MARK: - Plan file (the JSON an agent writes)

/// A route plan as written by an agent: steps → stops → Pokémon and plain tasks.
/// Every field but the titles is optional, so hand-written or older plans still load.
struct PlanFile: Codable, Equatable {
    var title: String
    var game: String
    var scope: String?
    /// Other games the player allows the route to use (e.g. Omega Ruby for an Alpha Sapphire plan).
    var allowedGames: [String]?
    var note: String?
    var steps: [PlanStep]

    init(title: String, game: String, scope: String? = nil, allowedGames: [String]? = nil,
         note: String? = nil, steps: [PlanStep]) {
        self.title = title
        self.game = game
        self.scope = scope
        self.allowedGames = allowedGames
        self.note = note
        self.steps = steps
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Plan"
        game = try c.decodeIfPresent(String.self, forKey: .game) ?? ""
        scope = try c.decodeIfPresent(String.self, forKey: .scope)
        allowedGames = try c.decodeIfPresent([String].self, forKey: .allowedGames)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        steps = try c.decodeIfPresent([PlanStep].self, forKey: .steps) ?? []
    }

    var gameValue: Game? { Game.parse(game) }
    /// The plan's game first, then the allowed ones.
    var gameChoices: [Game] {
        var out: [Game] = gameValue.map { [$0] } ?? []
        for g in (allowedGames ?? []).compactMap(Game.parse) where !out.contains(g) { out.append(g) }
        return out
    }
}

struct PlanStep: Codable, Equatable {
    var title: String
    var note: String?
    var stops: [PlanStop]

    init(title: String, note: String? = nil, stops: [PlanStop]) {
        self.title = title
        self.note = note
        self.stops = stops
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Step"
        note = try c.decodeIfPresent(String.self, forKey: .note)
        stops = try c.decodeIfPresent([PlanStop].self, forKey: .stops) ?? []
    }
}

struct PlanStop: Codable, Equatable {
    var title: String
    var note: String?
    var items: [PlanItem]
    var tasks: [String]
    var sources: [PlanSource]
    var unverified: Bool

    init(title: String, note: String? = nil, items: [PlanItem] = [], tasks: [String] = [],
         sources: [PlanSource] = [], unverified: Bool = false) {
        self.title = title
        self.note = note
        self.items = items
        self.tasks = tasks
        self.sources = sources
        self.unverified = unverified
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Stop"
        note = try c.decodeIfPresent(String.self, forKey: .note)
        items = try c.decodeIfPresent([PlanItem].self, forKey: .items) ?? []
        tasks = try c.decodeIfPresent([String].self, forKey: .tasks) ?? []
        sources = try c.decodeIfPresent([PlanSource].self, forKey: .sources) ?? []
        unverified = try c.decodeIfPresent(Bool.self, forKey: .unverified) ?? false
    }
}

struct PlanItem: Codable, Equatable {
    /// PokeAPI Pokémon id (the national dex number for the main form).
    var pokemon: Int
    /// catch, breed, evolve, trade, gift, fossil, legendary, transfer…
    var action: String?
    /// "helper": caught to use (Day Care Ditto, Scyther for Scizor), never added to the collection.
    var role: String?
    var note: String?
    /// Where it's caught if not in the plan's game (e.g. a HeartGold exclusive).
    var game: String?
    var unverified: Bool?

    init(pokemon: Int, action: String? = nil, role: String? = nil, note: String? = nil,
         game: String? = nil, unverified: Bool? = nil) {
        self.pokemon = pokemon
        self.action = action
        self.role = role
        self.note = note
        self.game = game
        self.unverified = unverified
    }

    var isHelper: Bool { role?.lowercased() == "helper" }

    /// The game to record it in: nil game = the plan's game; a game the app knows = that game;
    /// anything else ("other", "Pokémon GO", an event) = unknown, so the app asks.
    enum Target: Equatable { case planGame, game(Game), unknown }
    var target: Target {
        guard let game, !game.isEmpty else { return .planGame }
        return Game.parse(game).map(Target.game) ?? .unknown
    }
}

/// A source link; plans may give it as a plain URL string or as `{ "title", "url" }`.
struct PlanSource: Codable, Equatable {
    var title: String?
    var url: String

    init(title: String? = nil, url: String) {
        self.title = title
        self.url = url
    }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let s = try? single.decode(String.self) {
            url = s
            title = nil
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = try c.decode(String.self, forKey: .url)
        title = try c.decodeIfPresent(String.self, forKey: .title)
    }

    /// The link's label: its title, or the site's host.
    var label: String {
        if let title, !title.isEmpty { return title }
        return URL(string: url)?.host()?.replacingOccurrences(of: "www.", with: "") ?? url
    }
}

extension Game {
    /// The other versions of the same generation pair or trio, offered as allowed games by default.
    var counterparts: [Game] { versionGroup.filter { $0 != self } }

    /// The game with its other versions, in release order; only itself where there are none.
    var versionGroup: [Game] {
        let groups: [[Game]] = [
            [.gold, .silver, .crystal], [.ruby, .sapphire, .emerald], [.fireRed, .leafGreen],
            [.colosseum, .xd], [.diamond, .pearl, .platinum], [.heartGold, .soulSilver],
            [.black, .white], [.black2, .white2], [.x, .y], [.omegaRuby, .alphaSapphire],
            [.sun, .moon], [.ultraSun, .ultraMoon], [.letsGoPikachu, .letsGoEevee], [.sword, .shield],
            [.brilliantDiamond, .shiningPearl], [.scarlet, .violet],
        ]
        return groups.first { $0.contains(self) } ?? [self]
    }

    /// Accepts the app's raw value ("soulSilver"), the name ("SoulSilver", "Pokémon SoulSilver") or
    /// a squashed form ("soulsilver", "soul_silver").
    static func parse(_ text: String) -> Game? {
        if let g = Game(rawValue: text) { return g }
        func squash(_ s: String) -> String {
            s.lowercased()
                .replacingOccurrences(of: "pokémon", with: "")
                .replacingOccurrences(of: "pokemon", with: "")
                .filter { $0.isLetter || $0.isNumber }
        }
        let key = squash(text)
        return allCases.first { squash($0.rawValue) == key || squash($0.englishName) == key || squash($0.name) == key }
    }
}

// MARK: - Stored plan

@Model
final class RoutePlan {
    var id: UUID = UUID()
    var fileData: Data = Data()
    var importedAt: Date = Date()
    /// Keys of ticked tasks and helper Pokémon (Dex Pokémon are ticked by the collection instead).
    var checkedData: Data = Data()
    /// Save files the plan's catches go into, at most one per game (0.7.9); nil = never chosen.
    var profileIDsRaw: [UUID]?

    init(file: PlanFile) {
        self.id = UUID()
        self.fileData = (try? JSONEncoder().encode(file)) ?? Data()
        self.importedAt = Date()
    }

    var file: PlanFile {
        get { (try? JSONDecoder().decode(PlanFile.self, from: fileData)) ?? PlanFile(title: "Plan", game: "", steps: []) }
        set { fileData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var checked: Set<String> {
        get { (try? JSONDecoder().decode(Set<String>.self, from: checkedData)) ?? [] }
        set { checkedData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    /// The catch waiting to become a Pokémon of the plan, wherever it was marked; one in the plan's save files first.
    func evolving(to target: Int, in records: [CaughtRecord]) -> CaughtRecord? {
        let waiting = records.filter { $0.needsEvolution && $0.evolvesTo == target }
        if let own = waiting.first(where: { r in r.profileID.map { profileIDsRaw?.contains($0) == true } ?? false }) ?? waiting.first {
            return own
        }
        let checked = checked
        guard checked.contains(where: { $0.hasPrefix("e\(target).") }) else { return nil }
        let stages = Set(Pokedex.shared.earlierStages(of: target).map(\.id))
        return records.first {
            $0.needsEvolution && $0.evolutionTargetID == nil && stages.contains($0.currentPokemonID) && checked.contains(Self.evolvingKey(target, record: $0.id))
        }
    }

    /// The linked save file of a game.
    func profile(for game: Game, in profiles: [GameProfile]) -> GameProfile? {
        profiles.first { $0.game == game && profileIDsRaw?.contains($0.id) == true }
    }

    func link(_ profileID: UUID?, for game: Game, in profiles: [GameProfile]) {
        let others = (profileIDsRaw ?? []).filter { id in !profiles.contains { $0.id == id && $0.game == game } }
        profileIDsRaw = others + (profileID.map { [$0] } ?? [])
    }

    /// For a new plan: the only save file of each of its games.
    func linkOnlyProfiles(in context: ModelContext) {
        let profiles = (try? context.fetch(FetchDescriptor<GameProfile>())) ?? []
        for g in file.gameChoices { if let id = GameProfile.only(for: g, in: profiles) { link(id, for: g, in: profiles) } }
    }

    func toggle(_ key: String) {
        var c = checked
        if c.contains(key) { c.remove(key) } else { c.insert(key) }
        checked = c
    }

    static func taskKey(step: Int, stop: Int, task: Int) -> String { "\(step).\(stop).t\(task)" }
    /// A caught earlier stage that is meant to become a Pokémon of the plan. Since 0.8.0 the catch itself says so;
    /// the key is still written for older versions.
    static func evolvingKey(_ target: Int, record: UUID) -> String { "e\(target).\(record.uuidString)" }
    static func helperKey(step: Int, stop: Int, item: Int) -> String { "\(step).\(stop).h\(item)" }
}

// MARK: - Progress (Dex Pokémon ticks come from the Normal collection)

struct PlanProgress {
    let file: PlanFile
    let checked: Set<String>
    /// Pokémon listed in the Normal collection (by current form).
    let caught: Set<Int>

    func isDone(_ item: PlanItem, step: Int, stop: Int, index: Int) -> Bool {
        item.isHelper ? checked.contains(RoutePlan.helperKey(step: step, stop: stop, item: index)) : caught.contains(item.pokemon)
    }

    func isDone(step: Int, stop: Int) -> Bool {
        let s = file.steps[step].stops[stop]
        let itemsDone = s.items.indices.allSatisfy { isDone(s.items[$0], step: step, stop: stop, index: $0) }
        let tasksDone = s.tasks.indices.allSatisfy { checked.contains(RoutePlan.taskKey(step: step, stop: stop, task: $0)) }
        return itemsDone && tasksDone
    }

    /// The Pokémon the plan adds to the Dex (helpers left out), each counted once.
    func dexPokemon(inStep step: Int? = nil) -> Set<Int> {
        let steps = step.map { [file.steps[$0]] } ?? file.steps
        return Set(steps.flatMap { $0.stops.flatMap { $0.items.filter { !$0.isHelper }.map(\.pokemon) } })
    }

    func count(inStep step: Int? = nil) -> (have: Int, total: Int) {
        let dex = dexPokemon(inStep: step)
        return (dex.intersection(caught).count, dex.count)
    }

    var isComplete: Bool {
        let (have, total) = count()
        return total > 0 && have == total
    }

    /// The first stop with something left to do.
    var nextStop: (step: Int, stop: Int)? {
        for (i, step) in file.steps.enumerated() {
            for j in step.stops.indices where !isDone(step: i, stop: j) { return (i, j) }
        }
        return nil
    }
}

// MARK: - Plan request (what the app hands the agent)

struct PlanRequest: Codable {
    struct Mon: Codable, Equatable {
        var id: Int
        var name: String
    }

    var kind = "poketracker.plan-request"
    var version = 1
    var game: String
    var gameName: String
    var scope: String
    /// Other games the route may use, by name; anything they can't provide is listed, not planned.
    var allowedGames: [String]
    var missing: [Mon]
    var owned: [Mon]
    var instructions: String
    var planFormat: PlanFile

    private static func pool(includeForms: Bool) -> [PokemonEntry] {
        Pokedex.shared.entries.filter { (includeForms || $0.form == nil) && $0.evolves != false }
    }

    /// How many are missing per generation.
    static func missing(includeForms: Bool, caught: Set<Int>) -> [Int: Int] {
        pool(includeForms: includeForms).reduce(into: [:]) { if !caught.contains($1.id) { $0[$1.generation, default: 0] += 1 } }
    }

    /// Missing = Pokémon in the chosen generations without a Normal record (by current form).
    static func make(game: Game, generations: Set<Int>, includeForms: Bool, caught: Set<Int>,
                     allowed: [Game] = []) -> PlanRequest {
        let pool = pool(includeForms: includeForms).filter { generations.contains($0.generation) }
        let mon = { (e: PokemonEntry) in Mon(id: e.id, name: e.englishName) }
        let gens = generations.sorted()
        let scope = gens.count > 1 && gens == Array(gens.first!...gens.last!)
            ? "Gen \(gens.first!)–\(gens.last!)" : "Gen " + gens.map(String.init).joined(separator: ", ")
        return PlanRequest(game: game.rawValue, gameName: game.englishName, scope: scope,
                           allowedGames: allowed.filter { $0 != game }.map(\.name),
                           missing: pool.filter { !caught.contains($0.id) }.map(mon),
                           owned: pool.filter { caught.contains($0.id) }.map(mon),
                           instructions: PlanInstructions.text, planFormat: PlanInstructions.example)
    }

    func data() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self)
    }
}

enum PlanInstructions {
    static let text = """
    You are planning a living Dex route for the player. This request lists the game, the Pokémon \
    the player is missing (`missing`) and the ones they already own (`owned`, usable for breeding or \
    evolving). It contains no encounter data on purpose: research every location, method, time of day, \
    season, item, gift, trade and evolution yourself.

    Rules:
    1. Accuracy first. Check each fact against a reliable source (Serebii first, then Bulbapedia or \
    other well-known references) and add the links to the stop's `sources`.
    2. If you can't confirm something, keep it but set `"unverified": true` on the stop or item. Never guess silently.
    3. Order the stops as an efficient route through a finished save of the game, grouping nearby \
    catches, and put preparation (Day Care partner, Flame Body, items, stones) in a first step.
    4. Every missing Pokémon the game can provide gets an item: `pokemon` is the id from `missing`, \
    `action` one of catch, breed, evolve, trade, gift, fossil, legendary. Use `note` for level, time, \
    rod or condition.
    5. Pokémon caught only to use (a Day Care Ditto, a Scyther to become Scizor, a parent to breed from) \
    get `"role": "helper"`. If the player also needs one for the Dex, add a second, normal item.
    6. Non-Pokémon jobs (collect a King's Rock, set up Safari Zone areas) go in the stop's `tasks` as plain text.
    7. Plan only with `game` and the games in `allowedGames`. A Pokémon caught in an allowed game \
    (e.g. a version exclusive) gets `game` set to that game's name exactly as written in `allowedGames`; \
    items in the main game leave `game` out.
    8. Pokémon that neither `game` nor any allowed game can provide go in a last step called \
    "Not available", with `"game": "other"` and a `note` saying where they can come from instead. \
    Don't plan a route for them.
    9. Choices where one save gets only one option (starters, fossils, gifts or legendaries that differ \
    per version): put each option in the game where it is actually obtained. One option stays in `game`, \
    one from an allowed game gets that game's name, and an option no allowed game provides goes under \
    Not available with `"game": "other"`. Never put all options in `game`.
    10. Answer with the plan JSON only, in the shape of `planFormat`. Copy `game` and `allowedGames` from this request.
    """

    static let example = PlanFile(
        title: "Gen 1–2 SoulSilver Plan", game: "soulSilver", scope: "Gen 1–2", allowedGames: ["HeartGold"],
        note: "Assumes a finished save.",
        steps: [
            PlanStep(title: "Step 0: Prep", stops: [
                PlanStop(title: "Route 34 Day Care", note: "One Ditto stays in the Day Care, one for the Dex.",
                         items: [PlanItem(pokemon: 132, action: "catch", role: "helper"),
                                 PlanItem(pokemon: 132, action: "catch")],
                         tasks: ["Collect 2 King's Rocks"],
                         sources: [PlanSource(title: "Serebii", url: "https://www.serebii.net/heartgoldsoulsilver/")]),
            ]),
            PlanStep(title: "Step 1: Johto loop", stops: [
                PlanStop(title: "Route 32", note: "Wooper at night",
                         items: [PlanItem(pokemon: 194, action: "catch", note: "Night"),
                                 PlanItem(pokemon: 195, action: "evolve", note: "Lv 20")],
                         unverified: false),
            ]),
            PlanStep(title: "HeartGold exclusives", stops: [
                PlanStop(title: "Route 2 (HeartGold)",
                         items: [PlanItem(pokemon: 167, action: "catch", note: "Night", game: "HeartGold")]),
            ]),
            PlanStep(title: "Not available", stops: [
                PlanStop(title: "Event only",
                         items: [PlanItem(pokemon: 251, action: "gift", note: "Pokémon GO research, then HOME", game: "other")]),
            ]),
        ])
}

// MARK: - Obsidian / Markdown export

enum PlanMarkdown {
    static func make(_ file: PlanFile, progress: PlanProgress) -> String {
        var out = "---\ntags:\n  - pokemon\n  - living-dex\ngame: \(file.gameValue?.name ?? file.game)\n"
        if let scope = file.scope { out += "scope: \(scope)\n" }
        out += "---\n\n# \(file.title)\n\n"
        if let note = file.note { out += "> \(note)\n\n" }
        let (have, total) = progress.count()
        out += "**\(have) / \(total)** caught\n"
        for (i, step) in file.steps.enumerated() {
            out += "\n## \(step.title)\n\n"
            if let note = step.note { out += "\(note)\n\n" }
            for (j, stop) in step.stops.enumerated() {
                let box = progress.isDone(step: i, stop: j) ? "x" : " "
                var line = "- [\(box)] **\(stop.title)**"
                if let note = stop.note { line += " — \(note)" }
                if stop.unverified { line += " ⚠️ unverified" }
                out += line + "\n"
                for (k, item) in stop.items.enumerated() {
                    let b = progress.isDone(item, step: i, stop: j, index: k) ? "x" : " "
                    var l = "    - [\(b)] \(Pokedex.shared.name(item.pokemon))"
                    let gameLabel: String? = switch item.target {
                    case .planGame: nil
                    case .game(let g): g.name
                    case .unknown: "other game"
                    }
                    let extra = [item.isHelper ? "helper" : nil, item.action, gameLabel, item.note].compactMap { $0 }
                    if !extra.isEmpty { l += " (" + extra.joined(separator: ", ") + ")" }
                    if item.unverified == true { l += " ⚠️" }
                    out += l + "\n"
                }
                for (k, task) in stop.tasks.enumerated() {
                    let b = progress.checked.contains(RoutePlan.taskKey(step: i, stop: j, task: k)) ? "x" : " "
                    out += "    - [\(b)] \(task)\n"
                }
                if !stop.sources.isEmpty {
                    out += "    - Sources: " + stop.sources.map { "[\($0.label)](\($0.url))" }.joined(separator: ", ") + "\n"
                }
            }
        }
        return out
    }
}
