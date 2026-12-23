import Foundation

/// What a save file counts towards (0.7.4). Rules: shared/formats/README.md → Game profiles.
enum DexGoal: Hashable {
    case regional
    /// One part of the regional Dex (a section id, e.g. "kitakami").
    case part(String)
    /// What the game asks for before it gives the Shiny Charm.
    case charm
    /// Only the Pokémon new in the game's generation.
    case newOnly
    case national

    var raw: String {
        switch self {
        case .regional: "regional"
        case .part(let id): "part:\(id)"
        case .charm: "charm"
        case .newOnly: "new"
        case .national: "national"
        }
    }

    init?(raw: String) {
        switch raw {
        case "regional": self = .regional
        case "charm": self = .charm
        case "new": self = .newOnly
        case "national": self = .national
        default:
            guard raw.hasPrefix("part:") else { return nil }
            self = .part(String(raw.dropFirst(5)))
        }
    }

    func name(in game: Game) -> String {
        switch self {
        case .regional: "Regional Dex"
        case .part(let id): RegionalDexes.shared.dex(for: game)?.sections.first { $0.id == id }?.name ?? id
        case .charm: "Shiny Charm"
        case .newOnly: "Only Generation \(game.dexGeneration)"
        case .national: "National Dex"
        }
    }

    /// The goals that show something of their own in this game.
    static func choices(for game: Game) -> [DexGoal] {
        DexGoals.shared.choices(for: game)
    }
}

/// The Dex behind each goal (shared/data/dex-goals.json), built once.
final class DexGoals {
    static let shared = DexGoals()

    private struct File: Decodable {
        let national: [String: Int]
        let charm: [String: String]
    }
    private struct Key: Hashable { let game: Game, goal: DexGoal }

    private let file: File?
    private let lock = NSRecursiveLock()
    private var dexes: [Key: RegionalDex] = [:]
    private var choices: [Game: [DexGoal]] = [:]
    private var regional: [Game: Set<Int>] = [:]

    init(data: Data? = DataFiles.url("dex-goals").flatMap { try? Data(contentsOf: $0) }) {
        file = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
    }

    func choices(for game: Game) -> [DexGoal] {
        lock.withLock {
            if let known = choices[game] { return known }
            guard let full = RegionalDexes.shared.dex(for: game) else { return [] }
            let all = full.species.count
            var out: [DexGoal] = [.regional]
            let charm = dex(for: game, goal: .charm)
            if charm != nil { out.append(.charm) }
            if full.sections.count > 1 {
                // A part that is the Shiny Charm's Dex is already there.
                out += full.sections.filter { $0.species != charm?.species }.map { .part($0.id) }
            }
            if game.hasNewOnlyDex { out.append(.newOnly) }
            if let national = dex(for: game, goal: .national), national.species.count > all { out.append(.national) }
            choices[game] = out
            return out
        }
    }

    func dex(for game: Game, goal: DexGoal) -> RegionalDex? {
        lock.withLock {
            let key = Key(game: game, goal: goal)
            if let known = dexes[key] { return known }
            let built = build(game, goal)
            dexes[key] = built
            return built
        }
    }

    func isRegional(_ species: Int, in game: Game) -> Bool {
        lock.withLock {
            if regional[game] == nil { regional[game] = Set(RegionalDexes.shared.dex(for: game)?.species ?? []) }
            return regional[game]!.contains(species)
        }
    }

    private func build(_ game: Game, _ goal: DexGoal) -> RegionalDex? {
        guard let full = RegionalDexes.shared.dex(for: game) else { return nil }
        switch goal {
        case .regional: return full
        case .part(let id): return full.part(id)
        case .newOnly: return full.only(generation: game.dexGeneration)
        case .national: return national(game, full)
        case .charm:
            let base: RegionalDex? = switch file?.charm[game.rawValue] {
            case nil: nil
            case "national": national(game, full)
            case "regional": full
            case let id?: full.part(id)
            }
            let mythical = RegionalDexes.shared.mythical
            return base?.filtered { !mythical.contains($0) }
        }
    }

    /// Every species up to the game's last one, by National Dex number, in the forms the game's own Dex means.
    private func national(_ game: Game, _ full: RegionalDex) -> RegionalDex? {
        guard let last = file?.national[game.rawValue] else { return nil }
        let species = Array(1...last)
        let forms = Dictionary(uniqueKeysWithValues: full.species.map { (String($0), full.pokemonID($0)) })
        return RegionalDex(name: "National", sections: [
            .init(id: "national", name: "National", species: species, forms: forms,
                  numbers: Dictionary(uniqueKeysWithValues: species.map { ($0, $0) })),
        ])
    }
}

extension GameProfile {
    /// The goal chosen for this save file. Older apps only know `newOnly`, so that one wins.
    var goal: DexGoal {
        get {
            let stored: DexGoal = newOnlyRaw == true ? .newOnly : goalRaw.flatMap(DexGoal.init(raw:)) ?? .regional
            if stored == .newOnly && newOnlyRaw != true { return .regional }
            return DexGoal.choices(for: game).contains(stored) ? stored : .regional
        }
        set {
            guard newValue != goal else { return }
            goalRaw = newValue.raw
            if newValue == .newOnly { newOnlyRaw = true } else if newOnlyRaw == true { newOnlyRaw = false }
        }
    }

    var newOnly: Bool {
        get { goal == .newOnly }
        set { if newValue != newOnly { goal = newValue ? .newOnly : .regional } }
    }

    /// The Dex this save file shows and counts.
    var dex: RegionalDex? { DexGoals.shared.dex(for: game, goal: goal) }

    /// A species of the goal that the game doesn't have at all, in no version.
    func isOutside(_ place: Int) -> Bool {
        let species = Pokedex.shared.species(of: place)
        let a = Availability.shared
        return a.hasData(game) && !a.hasSpecies(species, in: game)
            && !DexGoals.shared.isRegional(species, in: game) && a.exclusiveTo(species: species, missingFrom: game).isEmpty
    }
}
