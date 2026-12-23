import Foundation

struct Nature: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    /// Index of the stat that is 10 % higher or lower; nil for the neutral ones.
    let up: Int?
    let down: Int?

    private struct File: Decodable {
        let natures: [Nature]
        /// Since 0.8.11.
        let characteristics: [[String]]?
    }
    private static let file = DataFiles.url("natures").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(File.self, from: $0) }

    static let all: [Nature] = file?.natures ?? []
    /// "Likes to run": per stat, by the highest IV modulo 5.
    static let characteristics: [[String]] = file?.characteristics ?? []

    static func named(_ id: String?) -> Nature? { id.flatMap { id in all.first { $0.id == id } } }

    /// "+Attack −Speed"
    var effect: String {
        guard let up, let down else { return "" }
        return "+\(Facts.statNames[up]) −\(Facts.statNames[down])"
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

    static let unknownIV = -1

    var isEmpty: Bool { self == CatchDetails() }

    func iv(_ stat: Int) -> Int? { ivs.indices.contains(stat) && ivs[stat] >= 0 ? ivs[stat] : nil }

    mutating func setIV(_ stat: Int, _ value: Int?, max: Int) {
        var all = (0..<6).map { iv($0) ?? Self.unknownIV }
        all[stat] = value.map { min(Swift.max($0, 0), max) } ?? Self.unknownIV
        ivs = all.allSatisfy { $0 < 0 } ? [] : all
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
        return !moves.isEmpty ? "Moves" : !ivs.isEmpty ? "IVs" : "None"
    }

    static func hasNatures(_ g: Game) -> Bool { g.generation >= 3 }
    static func hasHeldItems(_ g: Game) -> Bool { ![.letsGoPikachu, .letsGoEevee, .legendsArceus].contains(g) }
    /// Up to 15 in Generation 1 and 2.
    static func maxIV(_ g: Game) -> Int { g.generation < 3 ? 15 : 31 }
}

extension CaughtRecord {
    var details: CatchDetails {
        get { CatchDetails(level: level, nature: natureRaw, ability: abilityID, heldItem: heldItemID, moves: moveIDs, ivs: ivs) }
        set {
            let old = details
            for (key, had, has) in [("level", old.level != nil, newValue.level != nil), ("nature", old.nature != nil, newValue.nature != nil),
                                    ("ability", old.ability != nil, newValue.ability != nil), ("heldItem", old.heldItem != nil, newValue.heldItem != nil),
                                    ("moves", !old.moves.isEmpty, !newValue.moves.isEmpty), ("ivs", !old.ivs.isEmpty, !newValue.ivs.isEmpty)] {
                if has { clearedDetails.removeAll { $0 == key } } else if had { clearedDetails = (clearedDetails + [key]).sorted() }
            }
            level = newValue.level
            natureRaw = newValue.nature
            abilityID = newValue.ability
            heldItemID = newValue.heldItem
            moveIDs = newValue.moves
            ivs = newValue.ivs
        }
    }
}
