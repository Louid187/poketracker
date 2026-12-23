import Foundation

/// The Tera Raids of Scarlet/Violet that can give Herba Mystica (shared/data/herba.json, built by tools/build_raids.py).
struct Herba {
    static let shared = Herba()

    struct Raid: Decodable, Hashable {
        let p: Int, s: Int, a: String, k: [Int], g: String?
        /// Only in one of the games.
        var game: Game? { g.flatMap(Game.init(rawValue:)) }
        var area: String { a == "terarium" ? "Blueberry Academy" : a.capitalized }
    }
    private struct File: Decodable { let kinds: [String]; let chance: [String: Double]; let raids: [Raid] }

    let kinds: [String]
    let raids: [Raid]
    private let chances: [String: Double]

    init(data: Data? = DataFiles.url("herba").flatMap { try? Data(contentsOf: $0) }) {
        let f = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        kinds = f?.kinds ?? []
        raids = f?.raids ?? []
        chances = f?.chance ?? [:]
    }

    /// Percent, for each kind a raid can give.
    func chance(stars: Int) -> Double { chances["\(stars)"] ?? 0 }

    /// Raids for one kind (nil = any), the ones with the best chance for Herba Mystica first.
    func raids(kind: Int?, stars: Int, area: String? = nil, game: Game? = nil) -> [Raid] {
        raids.enumerated().filter { _, r in
            r.s == stars && (kind.map(r.k.contains) ?? true) && (area == nil || r.a == area) && (game == nil || r.game == nil || r.game == game)
        }
        .sorted { a, b in (kind == nil && a.element.k.count != b.element.k.count) ? a.element.k.count > b.element.k.count : a.offset < b.offset }
        .map(\.element)
    }
}
