import Foundation

/// A Nuzlocke or Soul Link of a save file (0.9.5). Its catches are normal catches; the run only says where each one came from and what
/// became of it. Kept in the save file as JSON: shared/formats/README.md → Runs.
struct Run: Codable, Equatable {
    enum Kind: String, Codable { case nuzlocke, soulLink }
    enum Result: String, Codable, CaseIterable {
        case caught, missed, none
        var name: String { rawValue.capitalized }
    }
    enum Cause: String, Codable, CaseIterable {
        case trainer, wild, other
        var name: String { rawValue.capitalized }
    }

    struct Loss: Codable, Equatable {
        var to: Cause = .trainer
        var name: String?
        var level: Int?
        var place: String?
        var note: String?
    }

    /// The partner's side of a pair, typed in here.
    struct Side: Codable, Equatable {
        var result: Result = .caught
        var pokemon: Int?
        var nickname: String?
        var level: Int?
    }

    /// The first encounter at a place.
    struct Encounter: Codable, Equatable, Identifiable {
        var id = UUID()
        var place: String
        var result: Result = .caught
        /// As it was met; what it is now is in the catch.
        var pokemon: Int?
        /// Its catch in the save file.
        var record: UUID?
        var lost: Loss?
        var partner: Side?
    }

    struct Partner: Codable, Equatable {
        var name: String = ""
        var game: String
    }

    /// nil = no run: a deleted one stays as an empty one, so other devices delete it too.
    var kind: Kind?
    /// Ids of `Rule`, sorted.
    var rules: [String] = []
    var cap: Int?
    /// Ids of encounters, up to six, in the user's order.
    var team: [UUID] = []
    /// Oldest first.
    var encounters: [Encounter] = []
    /// Only in a Soul Link.
    var partner: Partner?

    static let teamSize = 6
}

extension Run {
    enum Rule: String, CaseIterable, Identifiable {
        case first, faint, nicknames, duplicates, shinies, levelCap, noItems, setMode, types
        var id: String { rawValue }

        var name: String {
            switch self {
            case .first: "First Encounter Only"
            case .faint: "Fainted Is Lost"
            case .nicknames: "Nicknames for All"
            case .duplicates: "No Duplicates"
            case .shinies: "Shinies Always Count"
            case .levelCap: "Level Cap"
            case .noItems: "No Items in Battle"
            case .setMode: "Battle Style Set"
            case .types: "No Shared Types"
            }
        }
        static let usual: [Rule] = [.first, .faint, .nicknames, .duplicates, .shinies]
        /// Two players' teams without a type twice: only with a partner.
        static func all(_ kind: Kind) -> [Rule] { allCases.filter { $0 != .types || kind == .soulLink } }
    }

    static func new(_ kind: Kind) -> Run { Run(kind: kind, rules: Rule.usual.map(\.rawValue).sorted()) }

    var isSoulLink: Bool { kind == .soulLink }
    var name: String { isSoulLink ? "Soul Link" : "Nuzlocke" }
    var partnerName: String { partner.map { $0.name.isEmpty ? "Partner" : $0.name } ?? "Partner" }
    var partnerGame: Game? { partner.flatMap { Game(rawValue: $0.game) } }
    /// Rules that this kind of run has and that are on.
    var rulesOn: Int { Rule.all(kind ?? .nuzlocke).filter { rules.contains($0.rawValue) }.count }
    /// The level nobody may pass, if that rule is on.
    var levelCap: Int? { has(.levelCap) ? cap : nil }

    func has(_ rule: Rule) -> Bool { rules.contains(rule.rawValue) }
    mutating func set(_ rule: Rule, _ on: Bool) {
        rules = (on ? Set(rules).union([rule.rawValue]) : Set(rules).subtracting([rule.rawValue])).sorted()
    }

    /// A pair without one half is no pair. A side not typed in yet still counts.
    func isAlive(_ e: Encounter) -> Bool { e.result == .caught && e.lost == nil && !(isSoulLink && partnerMissed(e)) }
    private func partnerMissed(_ e: Encounter) -> Bool { e.partner.map { $0.result != .caught } ?? false }

    var alive: [Encounter] { encounters.filter(isAlive) }
    /// The last one first.
    var graveyard: [Encounter] { encounters.reversed().filter { $0.lost != nil } }
    var inTeam: [Encounter] { team.compactMap { id in encounters.first { $0.id == id } }.filter(isAlive) }
    var inBox: [Encounter] { let team = Set(inTeam.map(\.id)); return alive.filter { !team.contains($0.id) } }
    var places: Set<String> { Set(encounters.map(\.place)) }

    func encounter(_ id: UUID) -> Encounter? { encounters.first { $0.id == id } }

    /// Adds an encounter, or changes the one with its id. Only the living are in the team.
    mutating func save(_ e: Encounter, inTeam wanted: Bool) {
        if let i = encounters.firstIndex(where: { $0.id == e.id }) { encounters[i] = e } else { encounters.append(e) }
        setTeam(e.id, wanted)
    }

    mutating func setTeam(_ id: UUID, _ on: Bool) {
        // Those who died or are gone make room.
        team = inTeam.map(\.id)
        let fits = on && encounter(id).map(isAlive) ?? false
        if !fits { team.removeAll { $0 == id } } else if !team.contains(id), team.count < Self.teamSize { team.append(id) }
    }

    mutating func lose(_ id: UUID, _ loss: Loss?) {
        guard let i = encounters.firstIndex(where: { $0.id == id }) else { return }
        encounters[i].lost = loss
        team.removeAll { $0 == id }
    }

    mutating func remove(_ id: UUID) {
        encounters.removeAll { $0.id == id }
        team.removeAll { $0 == id }
    }

    /// The route after the last one, if the game has it and nothing was met there. No list says in which order a story goes, so
    /// after anything else the user chooses.
    func nextPlace(in all: [String]) -> String? {
        guard let last = encounters.last(where: { Self.route($0.place) != nil }), let n = Self.route(last.place) else { return nil }
        let done = places
        return all.first { Self.route($0) == n + 1 && !done.contains($0) }
    }

    /// "Route 33" → 33
    private static func route(_ place: String) -> Int? { place.hasPrefix("Route ") ? Int(place.dropFirst(6)) : nil }

    /// Species that would be a duplicate: the whole family of everything caught, also of what was lost.
    static func families(of pokemon: [Int], pokedex: Pokedex = .shared) -> Set<Int> {
        var out = Set<Int>()
        for species in Set(pokemon.compactMap { pokedex.entry($0)?.dex }) where !out.contains(species) {
            var first = species
            while let before = pokedex.base(of: first)?.from { first = before }
            var next = [first]
            while let s = next.popLast() { if out.insert(s).inserted { next += pokedex.children(of: s) } }
        }
        return out
    }
}

extension GameProfile {
    /// As saved, an empty one after deleting it; nil = never had one.
    var savedRun: Run? {
        get { StoredJSON.decode(runData) }
        set { runData = newValue.map(StoredJSON.encode) ?? Data() }
    }
    var run: Run? {
        get { savedRun.flatMap { $0.kind == nil ? nil : $0 } }
        set { if newValue != run { savedRun = newValue ?? Run() } }
    }
    /// "SoulSilver Nuzlocke"
    func title(of run: Run) -> String {
        run.isSoulLink || displayName.localizedCaseInsensitiveContains(run.name) ? (run.isSoulLink ? run.name : displayName) : "\(displayName) \(run.name)"
    }
}

/// The Pokémon of a place by the way they are met.
struct PlaceWay: Identifiable, Equatable {
    struct Mon: Identifiable, Equatable {
        let id: Int
        let rate: Double?
        let level: ClosedRange<Int>
    }
    let id: String
    let name: String
    let pokemon: [Mon]
}

extension EncounterFile {
    /// Walking first, then in the file's order.
    func ways(at place: String) -> [PlaceWay] {
        guard let loc = locations.first(where: { $0.name == place }) else { return [] }
        var order: [String] = [], found: [String: [Int: PlaceWay.Mon]] = [:]
        for table in loc.areas.flatMap(\.tables) {
            if !order.contains(table.method) { order.append(table.method) }
            let random = methods[table.method]?.random == true
            for (id, entries) in Dictionary(grouping: table.entries, by: \.p) {
                let rate = random ? need(of: id, in: table).rate : nil, old = found[table.method]?[id]
                let low = entries.map(\.min).min() ?? 0, high = entries.map(\.max).max() ?? 0
                found[table.method, default: [:]][id] = PlaceWay.Mon(
                    id: id, rate: [rate, old?.rate].compactMap { $0 }.max(),
                    level: min(low, old?.level.lowerBound ?? low)...max(high, low, old?.level.upperBound ?? high))
            }
        }
        if let i = order.firstIndex(of: "walk") { order.insert(order.remove(at: i), at: 0) }
        return order.map { m in
            PlaceWay(id: m, name: shortMethodName(m), pokemon: found[m]!.values.sorted { ($1.rate ?? 101, $0.id) < ($0.rate ?? 101, $1.id) })
        }
    }
}
extension Run.Kind: Identifiable { var id: String { rawValue } }
