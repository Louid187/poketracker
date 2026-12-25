import Foundation

struct Nature: Decodable, Identifiable, Hashable {
    let id: String
    let english: String
    var name: String { Terms.current?.natures[id] ?? english }
    /// Index of the stat that is 10 % higher or lower; nil for the neutral ones.
    let up: Int?
    let down: Int?

    private enum CodingKeys: String, CodingKey { case id, english = "name", up, down }
    private struct File: Decodable {
        let natures: [Nature]
        /// Since 0.8.11.
        let characteristics: [[String]]?
    }
    private static let file = DataFiles.url("natures").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(File.self, from: $0) }

    static let all: [Nature] = file?.natures ?? []
    /// "Likes to run": per stat, by the highest IV modulo 5.
    static var characteristics: [[String]] { Terms.current?.characteristics ?? englishCharacteristics }
    private static let englishCharacteristics: [[String]] = file?.characteristics ?? []

    static func named(_ id: String?) -> Nature? { id.flatMap { id in all.first { $0.id == id } } }

    /// "+Attack −Speed"
    var effect: String {
        guard let up, let down else { return "" }
        return "+\(Facts.statNames[up]) −\(Facts.statNames[down])"
    }
}

extension Nature {
    /// Two natures that fit the base stats, best first (user, 2026-12-23). A rule of thumb from the stats alone:
    /// - a defense above both attacks: raises the better defense, then the other one; lowers the weaker attack
    /// - attacks about equal: a physical and a special one, raising Speed on a fast Pokémon
    /// - otherwise lowers the weaker attack and raises Speed or the better attack, on a slow Pokémon a defense in place of Speed
    static func suggested(for stats: [Int]) -> [Nature] {
        guard stats.count == 6 else { return [] }
        let attack = stats[1], special = stats[3], speed = stats[5]
        let strong = attack >= special ? 1 : 3, weak = strong == 1 ? 3 : 1
        let wall = stats[2] >= stats[4] ? 2 : 4, otherWall = wall == 2 ? 4 : 2
        let fast = speed >= 80
        let pairs: [(up: Int, down: Int)]
        if stats[wall] > stats[strong] {
            pairs = [(wall, weak), (otherWall, weak)]
        } else if stats[weak] * 10 >= stats[strong] * 9 {
            pairs = fast ? [(5, weak), (5, strong)] : [(strong, weak), (weak, strong)]
        } else if fast {
            pairs = [(5, weak), (strong, weak)]
        } else {
            pairs = [(strong, weak), (speed >= 60 ? 5 : wall, weak)]
        }
        return pairs.compactMap { p in all.first { $0.up == p.up && $0.down == p.down } }
    }
}

/// The battle details of a catch, all optional (0.7.8).
struct CatchDetails: Equatable {
    var level: Int?
    var nature: String?
    /// Ability, move and item ids as in facts.json and items.json.
    var ability: Int?
    var heldItem: Int?
    /// Up to four.
    var moves: [Int] = []
    /// HP, Attack, Defense, Sp. Atk, Sp. Def, Speed; -1 = not known. Empty when none is.
    var ivs: [Int] = []
    /// The same for EVs, optional (0.9.0). In Generation 1 and 2 stat experience.
    var evs: [Int] = []

    static let unknownIV = -1

    var isEmpty: Bool { self == CatchDetails() }

    func iv(_ stat: Int) -> Int? { ivs.indices.contains(stat) && ivs[stat] >= 0 ? ivs[stat] : nil }

    mutating func setIV(_ stat: Int, _ value: Int?, max: Int) {
        var all = (0..<6).map { iv($0) ?? Self.unknownIV }
        all[stat] = value.map { min(Swift.max($0, 0), max) } ?? Self.unknownIV
        ivs = all.allSatisfy { $0 < 0 } ? [] : all
    }

    func ev(_ stat: Int) -> Int? { evs.indices.contains(stat) && evs[stat] >= 0 ? evs[stat] : nil }

    mutating func setEV(_ stat: Int, _ value: Int?, max: Int) {
        var all = (0..<6).map { ev($0) ?? Self.unknownIV }
        all[stat] = value.map { min(Swift.max($0, 0), max) } ?? Self.unknownIV
        evs = all.allSatisfy { $0 < 0 } ? [] : all
    }

    /// Its own stats as the game shows them. Only with level, nature and all IVs, or they would be wrong; EVs left out count as 0.
    func stats(of pokemonID: Int, in game: Game) -> [Int]? {
        let known = (0..<6).compactMap(iv), nature = Nature.named(nature)
        guard let level, known.count == 6, nature != nil || !Self.hasNatures(game),
              let check = StatCheck(pokemonID: pokemonID, game: game, level: level, nature: nature) else { return nil }
        return (0..<6).map { check.value($0, iv: min(known[$0], check.maxIV), ev: ev($0) ?? 0) }
    }

    mutating func setMove(_ slot: Int, _ move: Int?) {
        guard move == nil || !moves.contains(move!) else { return }
        if let move {
            if moves.indices.contains(slot) { moves[slot] = move } else if moves.count < 4 { moves.append(move) }
        } else if moves.indices.contains(slot) {
            moves.remove(at: slot)
        }
    }

    /// "Lv. 50 · Adamant", or what else is known.
    var summary: String {
        let parts = [level.map { "Lv. \($0)" }, Nature.named(nature)?.name, ability.flatMap { Facts.shared.ability($0)?.n },
                     heldItem.flatMap { Items.shared.item($0)?.name }].compactMap { $0 }
        if !parts.isEmpty { return parts.prefix(2).joined(separator: " · ") }
        return !moves.isEmpty ? "Moves" : !ivs.isEmpty ? "IVs" : !evs.isEmpty ? "EVs" : "None"
    }

    static func hasNatures(_ g: Game) -> Bool { g.generation >= 3 }
    static func hasHeldItems(_ g: Game) -> Bool { ![.letsGoPikachu, .letsGoEevee, .legendsArceus].contains(g) }
    /// Let's Go and Legends: Arceus train in their own way.
    static func hasEVs(_ g: Game) -> Bool { ![.letsGoPikachu, .letsGoEevee, .legendsArceus].contains(g) }
    /// Up to 15 in Generation 1 and 2.
    static func maxIV(_ g: Game) -> Int { g.generation < 3 ? 15 : 31 }
}

extension CaughtRecord {
    var details: CatchDetails {
        get { CatchDetails(level: level, nature: natureRaw, ability: abilityID, heldItem: heldItemID, moves: moveIDs, ivs: ivs, evs: evs) }
        set {
            let old = details
            for (key, had, has) in [("level", old.level != nil, newValue.level != nil), ("nature", old.nature != nil, newValue.nature != nil),
                                    ("ability", old.ability != nil, newValue.ability != nil), ("heldItem", old.heldItem != nil, newValue.heldItem != nil),
                                    ("moves", !old.moves.isEmpty, !newValue.moves.isEmpty), ("ivs", !old.ivs.isEmpty, !newValue.ivs.isEmpty),
                                    ("evs", !old.evs.isEmpty, !newValue.evs.isEmpty)] {
                if has { clearedDetails.removeAll { $0 == key } } else if had { clearedDetails = (clearedDetails + [key]).sorted() }
            }
            level = newValue.level
            natureRaw = newValue.nature
            abilityID = newValue.ability
            heldItemID = newValue.heldItem
            moveIDs = newValue.moves
            ivs = newValue.ivs
            evs = newValue.evs
        }
    }
}
