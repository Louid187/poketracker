import Foundation
import SwiftData

/// A Pokémon in your collection: a shiny (from a hunt, a phase, or found at random) or a normal one.
@Model
final class CaughtRecord {
    var id: UUID = UUID()
    var pokemonID: Int = 0
    var isShiny: Bool = true
    var gameRaw: String = Game.scarlet.rawValue
    /// The hunt method, or nil for a random shiny / a normal catch.
    var methodRaw: String?
    /// Encounters for this shiny (since the previous phase, for hunts).
    var encounters: Int = 0
    /// The hunt's whole encounter count when this shiny was found.
    var totalHuntEncounters: Int = 0
    var oddsLabel: String = ""
    var date: Date = Date()
    /// The catch date isn't known; `date` is then only used for sorting.
    var dateUnknown: Bool = false
    var elapsedSeconds: Double = 0
    /// The hunt time isn't known: left out of time stats.
    var durationUnknown: Bool = false
    var huntID: UUID?
    var isPhase: Bool = false
    /// For a phase: the Pokémon that was being hunted (optional).
    var phaseOfPokemonID: Int?
    /// Reminder: this one still needs to be evolved.
    var needsEvolution: Bool = false
    /// What it is meant to become, once chosen (0.8.0); see `evolvesTo`.
    var evolutionTargetID: Int?
    /// Found with the Shiny Charm.
    var shinyCharm: Bool = false
    /// The Pokémon this one has evolved into since it was caught. `pokemonID` stays the caught form.
    var evolvedToPokemonID: Int?
    /// Where it is now, if not in the game it was caught in: a game's raw value or "home".
    var currentlyInRaw: String?
    /// Found by chance rather than in a hunt (method optional). Replaces "Random Shiny" (0.2.0).
    var foundByChance: Bool = false
    /// Area Hunt: encounters with this Pokémon itself in the hunt.
    var speciesEncounters: Int = 0
    var nickname: String = ""
    var notes: String = ""
    /// The game profile this catch belongs to (0.5.0).
    var profileID: UUID?
    /// Ball id from shared/data/balls.json (0.5.0).
    var ballRaw: String?
    /// male, female or genderless (0.5.0).
    var genderRaw: String?
    /// Its encounters by odds, when those changed during the hunt: JSON of `[OddsStretch]` (0.7.2).
    var stretchesData: Data = Data()
    /// The user's own labels, normalized with `Tags.normalize` (0.6.0).
    var tags: [String] = []
    /// Battle details (0.7.8), see `CatchDetails`.
    var level: Int?
    var natureRaw: String?
    var abilityID: Int?
    var heldItemID: Int?
    var moveIDs: [Int] = []
    var ivs: [Int] = []
    var evs: [Int] = []
    /// Battle details that were taken out again (payload keys), so other devices take them out too (0.8.5).
    var clearedDetails: [String] = []
    /// JSON of `CollectorDetails` (0.8.5); read it through `collector`.
    var collectorData: Data = Data()
    /// The event it was given away at (0.8.7); read it through `event`.
    var eventRaw: String?
    /// How it looks, for Pokémon with forms that share an id (0.8.9); read it through `form`.
    var formRaw: String?
    /// The spots of a Spinda, eight hex digits (0.8.10); read them through `spots`.
    var spotsRaw: String?

    init(pokemonID: Int, isShiny: Bool = true, game: Game, method: HuntMethod?, encounters: Int = 0,
         totalHuntEncounters: Int = 0, oddsLabel: String = "", date: Date = Date(), elapsedSeconds: Double = 0,
         huntID: UUID? = nil, isPhase: Bool = false, needsEvolution: Bool = false,
         nickname: String = "", notes: String = "") {
        self.id = UUID()
        self.pokemonID = pokemonID
        self.isShiny = isShiny
        self.gameRaw = game.rawValue
        self.methodRaw = method?.rawValue
        self.encounters = encounters
        self.totalHuntEncounters = totalHuntEncounters
        self.oddsLabel = oddsLabel
        self.date = date
        self.elapsedSeconds = elapsedSeconds
        self.huntID = huntID
        self.isPhase = isPhase
        self.needsEvolution = needsEvolution
        self.nickname = nickname
        self.notes = notes
    }

    var oddsSoFar: [OddsStretch]? {
        get { stretchesData.isEmpty ? nil : try? JSONDecoder().decode([OddsStretch].self, from: stretchesData) }
        set {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            stretchesData = newValue.flatMap { $0.isEmpty ? nil : try? encoder.encode($0) } ?? Data()
        }
    }

    /// `oddsSoFar` while it still adds up; after a corrected count only the odds label is left.
    var countedOdds: [OddsStretch]? {
        oddsSoFar.flatMap { $0.reduce(0) { $0 + $1.encounters } == encounters ? $0 : nil }
    }

    /// "1/4096", or "1/4096 – 1/683" when the odds changed during the hunt.
    var oddsText: String {
        guard let list = countedOdds, let low = list.min(by: { $0.odds < $1.odds }), let high = list.max(by: { $0.odds < $1.odds }),
              low.label != high.label else { return oddsLabel }
        return "\(low.label) – \(high.label)"
    }

    var game: Game {
        get { Game(rawValue: gameRaw) ?? .scarlet }
        set { gameRaw = newValue.rawValue }
    }

    var method: HuntMethod? {
        get { methodRaw.flatMap(HuntMethod.init(rawValue:)) }
        set { methodRaw = newValue?.rawValue }
    }

    /// "Masuda Method", "Overworld (No Hunt)", "No Hunt", or nil for normal catches.
    var methodName: String? {
        guard isShiny else { return nil }
        if isChance {
            return method.map { "\($0.name(in: game)) (\(CaughtRecord.chanceName))" } ?? CaughtRecord.chanceName
        }
        return method?.name(in: game) ?? CaughtRecord.chanceName
    }

    static let chanceName = "No Hunt"

    var pokemonName: String { Pokedex.shared.name(pokemonID) }

    var dateLabel: String { dateUnknown ? "No Date" : Format.date(date) }

    /// A shiny found by chance, not in a hunt. Shinies added by hand without a method (the old
    /// "Random Shiny") count as chance too.
    var isChance: Bool { isShiny && huntID == nil && (foundByChance || method == nil) }

    /// Hunt time that counts for stats, or nil if unknown / not recorded / found by chance.
    var knownDuration: Double? { durationUnknown || isChance || elapsedSeconds <= 0 ? nil : elapsedSeconds }

    /// Where it is now, or nil when it's still in the game it was caught in.
    var currentlyIn: Location? {
        get { currentlyInRaw.flatMap(Location.init(raw:)) }
        set { currentlyInRaw = newValue == .game(game) ? nil : newValue?.raw }
    }

    /// Where it is now (the caught game unless moved).
    var location: Location { currentlyIn ?? .game(game) }

    /// "Scarlet" or "Scarlet → Pokémon HOME".
    var gameLabel: String {
        guard let moved = currentlyIn else { return game.name }
        return "\(game.name) → \(moved.name)"
    }

    /// Where it's listed in the collection: the evolved form if set, otherwise the caught form.
    var currentPokemonID: Int { evolvedToPokemonID ?? pokemonID }

    var displayName: String { nickname.isEmpty ? pokemonName : nickname }

    /// The chosen gender, or the only one the caught Pokémon can have.
    var gender: Gender? {
        if let g = genderRaw.flatMap(Gender.init(rawValue:)) { return g }
        let options = Pokedex.shared.entry(pokemonID)?.genders ?? []
        return options.count == 1 ? options[0] : nil
    }
}

/// Where a caught Pokémon is kept: a game, or Pokémon HOME.
enum Location: Hashable, Identifiable {
    case game(Game)
    case home

    static let homeRaw = "home"

    init?(raw: String) {
        if raw == Location.homeRaw { self = .home }
        else if let g = Game(rawValue: raw) { self = .game(g) }
        else { return nil }
    }

    var raw: String {
        switch self {
        case .home: return Location.homeRaw
        case .game(let g): return g.rawValue
        }
    }

    var id: String { raw }

    var name: String {
        switch self {
        case .home: return "Pokémon HOME"
        case .game(let g): return g.name
        }
    }
}
