import Foundation

/// Scarlet/Violet sandwiches with Sparkling, Title and Encounter Power Lv. 3 (shared/data/sandwiches.json).
struct SandwichBook: Decodable {
    struct Filling: Decodable, Hashable {
        let name: String
        let servings: Int
        /// Pieces of each serving that stay on the bread.
        let pieces: Int
    }
    struct Recipe: Decodable, Hashable {
        let fillings: [Filling]
        let seasonings: [String]

        /// "2× Salty Herba Mystica", in order of appearance.
        var seasoningLines: [String] {
            var order: [String] = [], count: [String: Int] = [:]
            for s in seasonings {
                if count[s] == nil { order.append(s) }
                count[s, default: 0] += 1
            }
            return order.map { "\(count[$0]!)× \($0)" }
        }
    }

    let minutes: Int
    /// Type → recipes, easiest first.
    let recipes: [String: [Recipe]]

    static let shared: SandwichBook = {
        let url = Bundle.main.url(forResource: "sandwiches", withExtension: "json")
        let data = url.flatMap { try? Data(contentsOf: $0) } ?? Data()
        return (try? JSONDecoder().decode(SandwichBook.self, from: data)) ?? SandwichBook(minutes: 30, recipes: [:])
    }()

    static let endKey = "sandwichEndsAt"
    static let typeKey = "sandwichType"

    static func isFor(_ game: Game) -> Bool { game == .scarlet || game == .violet }

    /// Whether the sandwich helps in this hunt: wild Pokémon in Scarlet/Violet, not eggs or raids.
    static func helps(game: Game, method: HuntMethod) -> Bool {
        isFor(game) && OddsCalculator.options(game: game, method: method).contains(.sparklingPower)
    }
}
