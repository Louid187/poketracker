import Foundation

/// Pokémon given away at events (shared/data/events.json, built by tools/build_events.py).
final class EventList {
    static let shared = EventList()

    struct Event: Identifiable, Hashable {
        let id: String
        let pokemon: Int
        let games: [Game]
        let name: String
        let shiny: Bool
        let egg: Bool
        /// By language, "all" when it's the same everywhere. Empty: your own name.
        let trainers: [String: String]
        let trainerIDs: [String]
        let levels: [Int]
        let ball: String?
        /// Languages it was given away in; empty = every one.
        let languages: [String]

        static func == (a: Event, b: Event) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }

        var title: String { name.isEmpty ? (egg ? "Egg" : "Event") : name }

        func trainer(in language: String?) -> String? {
            trainers["all"] ?? language.flatMap { trainers[$0] } ?? trainers["en"] ?? trainers.keys.sorted().first.flatMap { trainers[$0] }
        }

        func matches(_ query: String) -> Bool {
            let words = query.split(separator: " ").map(String.init)
            let texts = [name, Pokedex.shared.name(pokemon), id] + trainers.values + trainerIDs + games.map(\.name)
                + languages.map(TrainerInfo.languageName) + (shiny ? ["Shiny"] : []) + (egg ? ["Egg"] : [])
            return words.allSatisfy { w in texts.contains { $0.localizedStandardContains(w) } }
        }
    }

    /// Stands for an event that isn't in the list.
    static let other = "other"

    private struct File: Decodable {
        struct Raw: Decodable {
            let id: String, p: Int, g: [Int], n: String
            let s: Int?, e: Int?, o: [String: String]?, i: [String]?, v: [Int]?, b: String?, l: [String]?
        }
        let games: [String]
        let events: [Raw]
    }

    /// The newest games first, then in Dex order.
    let all: [Event]
    private let byID: [String: Event]
    private let bySpecies: [Int: [Event]]

    init(data: Data? = DataFiles.url("events").flatMap { try? Data(contentsOf: $0) }) {
        let f = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        let games = (f?.games ?? []).map(Game.init(rawValue:))
        all = (f?.events ?? []).map { r in
            Event(id: r.id, pokemon: r.p, games: r.g.compactMap { games.indices.contains($0) ? games[$0] : nil }, name: r.n, shiny: r.s == 1,
                  egg: r.e == 1, trainers: r.o ?? [:], trainerIDs: r.i ?? [], levels: r.v ?? [], ball: r.b, languages: r.l ?? [])
        }
        byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        bySpecies = Dictionary(grouping: all) { Pokedex.shared.entry($0.pokemon)?.dex ?? 0 }
    }

    func event(_ id: String?) -> Event? { id.flatMap { byID[$0] } }
    func events(species dex: Int) -> [Event] { bySpecies[dex] ?? [] }

    /// What a catch shows: the event's name, or that it is one.
    func title(_ id: String) -> String { id == Self.other ? "Not in the List" : event(id)?.title ?? id }

    /// For a catch: of its species, its game's first, then those of the same color.
    func suggestions(pokemonID: Int?, game: Game, shiny: Bool) -> [Event] {
        guard let dex = pokemonID.flatMap(Pokedex.shared.entry)?.dex else { return [] }
        return events(species: dex).enumerated().sorted { a, b in
            func rank(_ e: Event) -> Int { (e.games.contains(game) ? 0 : 2) + (e.shiny == shiny ? 0 : 1) }
            let x = rank(a.element), y = rank(b.element)
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
    }
}

extension CaughtRecord {
    /// An id from the event list, `EventList.other`, or nil. "" is kept once it was taken out, so other devices take it out too.
    var event: String? {
        get { eventRaw.flatMap { $0.isEmpty ? nil : $0 } }
        set { if newValue != event { eventRaw = newValue ?? "" } }
    }
}

extension CatchDraft {
    /// Links an event and fills in what's still empty: Pokémon, ball, level, trainer and ID No. where there is only one.
    mutating func change(event new: String?) {
        event = new
        guard let e = EventList.shared.event(new) else { return }
        if pokemonID == nil {
            change(pokemonID: e.pokemon)
            shiny = e.shiny
        }
        if !e.games.contains(game), profileID == nil, let g = e.games.last { change(game: g, linked: false) }
        if ball == nil { ball = e.ball }
        if details.level == nil, e.levels.count == 1, !e.egg { details.level = e.levels[0] }
        if collector.trainer == nil { collector.trainer = e.trainer(in: collector.language) }
        if collector.trainerID == nil, e.trainerIDs.count == 1 { collector.trainerID = e.trainerIDs[0] }
    }
}
