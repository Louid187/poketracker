import Foundation

/// How Pokémon move between games (shared/data/transfers.json, 0.7.8).
final class Transfers {
    static let shared = Transfers()

    struct Place: Decodable, Hashable {
        let id: String
        /// Set for apps like Pokémon HOME.
        let name: String?
        let games: [String]
        var list: [Game] { games.compactMap(Game.init(rawValue:)) }
    }
    struct Move: Decodable, Hashable {
        let from: String
        let to: String
        let via: String
        /// The last day it works.
        let until: String?
        let note: String?
        /// Only for Pokémon caught in these games.
        let start: [String]?
        /// Species that can't take it.
        let without: [Int]?
    }
    private struct File: Decodable { let places: [Place]; let moves: [Move] }

    let places: [Place]
    let moves: [Move]
    private let byID: [String: Place]

    init(data: Data? = DataFiles.url("transfers").flatMap { try? Data(contentsOf: $0) }) {
        let f = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        places = f?.places ?? []
        moves = f?.moves ?? []
        byID = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    struct Target: Identifiable, Hashable {
        let place: Place
        /// The games it can go to; empty for Pokémon HOME and the like.
        let games: [Game]
        /// What it takes, in order. Empty = a trade.
        let via: [String]
        let notes: [String]
        let canReturn: Bool
        /// The last day of the way there.
        let until: String?
        var id: String { place.id }
    }

    /// Everywhere the Pokémon can go from where it is, nearest first.
    func targets(for pokemonID: Int, caughtIn: Game, at location: Location, today: Date = Date(), facts: Facts = .shared,
                 pokedex: Pokedex = .shared) -> [Target] {
        guard let entry = pokedex.entry(pokemonID), let start = place(caughtIn: caughtIn, at: location) else { return [] }
        let day = SettingsView.fileDay(today)
        let inGames = Set(facts.learnsetGroups(entry).flatMap(\.list))
        func games(_ p: Place) -> [Game] { p.list.filter(inGames.contains) }
        func open(_ p: Place) -> Bool { p.games.isEmpty || !games(p).isEmpty }

        /// Shortest way from a place to every other.
        func reach(_ from: Place, first: Bool) -> [(place: Place, path: [Move])] {
            var seen: Set<String> = [from.id], out: [(Place, [Move])] = [], queue: [(Place, [Move])] = [(from, [])]
            while !queue.isEmpty {
                let (here, path) = queue.removeFirst()
                for m in moves where m.from == here.id && !seen.contains(m.to) {
                    guard let next = byID[m.to], open(next), m.until.map({ day <= $0 }) ?? true,
                          !(m.without ?? []).contains(entry.dex),
                          m.start.map({ first && path.isEmpty && $0.contains(caughtIn.rawValue) }) ?? true else { continue }
                    seen.insert(m.to)
                    out.append((next, path + [m]))
                    queue.append((next, path + [m]))
                }
            }
            return out
        }

        var out: [Target] = []
        let here: Game? = if case .game(let g) = location { g } else { nil }
        let trades = games(start).filter { $0 != here }
        if !trades.isEmpty {
            out.append(Target(place: start, games: trades, via: [], notes: [], canReturn: true, until: nil))
        }
        var shown: Set<String> = [start.name ?? ""]
        for (p, path) in reach(start, first: true) {
            // Pokémon HOME counts once, however the app keeps its Pokémon apart.
            if let name = p.name, !shown.insert(name).inserted { continue }
            var via: [String] = []
            for m in path where via.last != m.via && m.via != p.name { via.append(m.via) }
            out.append(Target(place: p, games: games(p), via: via, notes: path.compactMap(\.note),
                              canReturn: reach(p, first: false).contains { $0.place.id == start.id },
                              until: path.compactMap(\.until).min()))
        }
        return out
    }

    /// In Pokémon HOME it matters where the Pokémon has been: those from Let's Go and Legends: Z-A follow rules of their own.
    private func place(caughtIn: Game, at location: Location) -> Place? {
        switch location {
        case .game(let g): places.first { $0.games.contains(g.rawValue) }
        case .home:
            switch caughtIn {
            case .letsGoPikachu, .letsGoEevee: byID["homeLetsGo"]
            case .legendsZA: byID["homeZA"]
            default: byID["home"]
            }
        }
    }
}
