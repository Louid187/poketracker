import Foundation
import SwiftData

/// A team of up to six, planned or caught (user, 2026-12-25). It can belong to a save file; planned Pokémon never count as caught.
@Model
final class Team {
    static let size = 6

    var id: UUID = UUID()
    var name: String = ""
    var gameRaw: String = Game.scarlet.rawValue
    /// The save file it is played in.
    var profileID: UUID?
    /// When it became its save file's team; the latest one is the current team.
    var currentSince: Date?
    /// JSON of `[TeamMember]`; read it through `members`.
    var membersData: Data = Data()
    var createdAt: Date = Date()

    init(name: String, game: Game, members: [TeamMember] = []) {
        self.id = UUID()
        self.name = name
        self.gameRaw = game.rawValue
        self.createdAt = Date()
        self.members = members
    }

    var game: Game {
        get { Game(rawValue: gameRaw) ?? .scarlet }
        set { gameRaw = newValue.rawValue }
    }

    var members: [TeamMember] {
        get { (try? Backup.decoder.decode([TeamMember].self, from: membersData)) ?? [] }
        set { membersData = (try? Backup.encoder.encode(Array(newValue.prefix(Self.size)))) ?? Data() }
    }

    var displayName: String { name.isEmpty ? "Team" : name }

    /// The team a save file is played with now.
    static func current(of profile: UUID, in teams: [Team]) -> Team? {
        teams.filter { $0.profileID == profile }
            .max { ($0.currentSince ?? .distantPast, $0.createdAt, $0.id.uuidString) < ($1.currentSince ?? .distantPast, $1.createdAt, $1.id.uuidString) }
    }

    func isCurrent(in teams: [Team]) -> Bool { profileID.flatMap { Self.current(of: $0, in: teams) }?.id == id }

    /// Links it to a save file, or none. The first team of a save file is its current one.
    func link(_ profile: GameProfile?, in teams: [Team], now: Date = Date()) {
        guard profile?.id != profileID else { return }
        profileID = profile?.id
        currentSince = nil
        guard let profile else { return }
        game = profile.game
        if Self.current(of: profile.id, in: teams.filter { $0.id != id }) == nil { currentSince = now }
    }
}

/// One of a team, with the same details as a catch.
struct TeamMember: Codable, Equatable, Identifiable {
    var id = UUID()
    var pokemon: Int
    var nickname: String?
    var shiny: Bool?
    var gender: String?
    var level: Int?
    var nature: String?
    var ability: Int?
    var item: Int?
    var moves: [Int]?
    var ivs: [Int]?
    var evs: [Int]?
    var tera: String?
    /// The catch it was filled in from.
    var record: UUID?

    init(pokemon: Int) { self.pokemon = pokemon }

    init(_ r: CaughtRecord) {
        pokemon = r.currentPokemonID
        fill(from: r)
    }

    /// Takes what is known of a catch and keeps the rest.
    mutating func fill(from r: CaughtRecord) {
        let old = details, new = r.details
        details = CatchDetails(level: new.level ?? old.level, nature: new.nature ?? old.nature, ability: new.ability ?? old.ability,
                               heldItem: new.heldItem ?? old.heldItem, moves: new.moves.isEmpty ? old.moves : new.moves,
                               ivs: new.ivs.isEmpty ? old.ivs : new.ivs, evs: new.evs.isEmpty ? old.evs : new.evs)
        if !r.nickname.isEmpty { nickname = r.nickname }
        gender = r.genderRaw ?? gender
        isShiny = r.isShiny
        tera = r.collector.teraType ?? tera
        record = r.id
    }

    var details: CatchDetails {
        get { CatchDetails(level: level, nature: nature, ability: ability, heldItem: item, moves: moves ?? [], ivs: ivs ?? [], evs: evs ?? []) }
        set {
            level = newValue.level; nature = newValue.nature; ability = newValue.ability; item = newValue.heldItem
            moves = newValue.moves.isEmpty ? nil : newValue.moves
            ivs = newValue.ivs.isEmpty ? nil : newValue.ivs
            evs = newValue.evs.isEmpty ? nil : newValue.evs
        }
    }

    var isShiny: Bool {
        get { shiny ?? false }
        set { shiny = newValue ? true : nil }
    }
    var entry: PokemonEntry? { Pokedex.shared.entry(pokemon) }
    var name: String { nickname.flatMap { $0.isEmpty ? nil : $0 } ?? Pokedex.shared.name(pokemon) }
}

/// What a team is weak to and what it hits hard.
struct TeamTypes {
    let members: [TeamMember]
    let game: Game
    private let facts = Facts.shared
    var types: [String] { facts.types(generation: game.generation) }

    /// How much damage a type does to one of them, its ability included.
    func defense(_ m: TeamMember, against type: String) -> Double {
        guard let entry = m.entry else { return 1 }
        if let a = m.ability, Facts.immunity(ability: a, generation: game.generation) == type { return 0 }
        return facts.damage(type, on: facts.types(entry, generation: game.generation), generation: game.generation)
    }

    /// The most its moves do to a type; nil without a move that does damage.
    func attack(_ m: TeamMember, on type: String) -> Double? {
        (m.moves ?? []).compactMap { id -> Double? in
            guard let move = facts.move(id, in: game), move.kind != .status else { return nil }
            return facts.reach(of: move, generation: game.generation).first { $0.types.contains(type) }?.factor ?? 1
        }.max()
    }

    /// Types at least one of them hits for double damage.
    var hitHard: Int { types.count { t in members.contains { (attack($0, on: t) ?? 0) > 1 } } }
    /// Types that at least two of them are weak to.
    var shared: [String] { types.filter { t in members.count { defense($0, against: t) > 1 } > 1 } }
}

/// What is still to do for a team: who is missing, and which moves.
struct TeamProgress {
    struct Get: Identifiable {
        let member: TeamMember
        let text: String
        let symbol: String
        /// A place of the game, to open.
        var place: String?
        var id: UUID { member.id }
    }
    struct Learn: Identifiable {
        let member: TeamMember
        let record: CaughtRecord
        let move: Int
        let how: String
        var id: String { "\(member.id)-\(move)" }
    }

    /// The catch of each member that is there. Without a save file the whole collection counts.
    static func owners(_ team: Team, _ records: [CaughtRecord]) -> [UUID: CaughtRecord] {
        let pool = records.filter { $0.currentlyIn == nil && (team.profileID == nil || $0.profileID == team.profileID) }
        let members = team.members
        var out: [UUID: CaughtRecord] = [:], used = Set<UUID>()
        func take(_ m: TeamMember, _ fits: (CaughtRecord) -> Bool) {
            guard out[m.id] == nil, let r = pool.first(where: { !used.contains($0.id) && $0.currentPokemonID == m.pokemon && fits($0) }) else { return }
            out[m.id] = r
            used.insert(r.id)
        }
        for m in members { take(m) { $0.id == m.record } }
        for m in members { take(m) { $0.isShiny || !m.isShiny } }
        return out
    }

    /// How to get one that is missing: evolve what is there, or the earliest place for it or an earlier stage.
    static func way(to m: TeamMember, game: Game, records: [CaughtRecord], places file: EncounterFile?) -> Get {
        if let dex = m.entry?.dex, let gap = Evolutions.shared.gaps(missing: [dex], records: records, game: game, shiny: m.isShiny).first {
            return Get(member: m, text: "Evolve \(Pokedex.shared.name(gap.source))", symbol: "arrow.up.circle.fill")
        }
        func rate(_ p: EncounterPlace) -> Double { p.certain ? 101 : p.best?.rate ?? p.rate ?? 0 }
        // A team is for a playthrough: the lowest level comes first in it. One nobody meets (under 5 %) only when nothing else is there.
        var stages: [PokemonEntry] = m.entry.map { [$0] } ?? []
        while let parent = stages.last.flatMap({ Pokedex.shared.parent(of: $0.dex) }).flatMap({ Pokedex.shared.base(of: $0) }) { stages.append(parent) }
        let all = stages.flatMap { s in (file?.places(of: s.id) ?? []).map { (stage: s, place: $0) } }
        let often = all.filter { rate($0.place) >= 5 }
        func order(_ p: EncounterPlace) -> (Int, Double) { (p.maxLevel == 0 ? 100 : p.minLevel, -rate(p)) }
        if let first = (often.isEmpty ? all : often).min(by: { order($0.place) < order($1.place) }) {
            let text = "\(first.place.method) · \(Terms.place(first.place.location))"
            return Get(member: m, text: first.stage.id == m.pokemon ? text : "\(first.stage.displayName): \(text)", symbol: "mappin.and.ellipse", place: first.place.location)
        }
        return Get(member: m, text: file == nil ? "Not Caught" : "No Known Place", symbol: "questionmark.circle")
    }

    /// The team's moves the caught ones don't have yet.
    static func learning(_ team: Team, _ owners: [UUID: CaughtRecord], learnset: Learnset?, items: ItemPlaces?) -> [Learn] {
        team.members.flatMap { m -> [Learn] in
            guard let r = owners[m.id] else { return [] }
            return (m.moves ?? []).filter { !r.moveIDs.contains($0) }
                .map { Learn(member: m, record: r, move: $0, how: how($0, m, learnset, items)) }
        }
    }

    /// "Level 34", "TM24 · Goldenrod City"; earlier stages count too.
    private static func how(_ move: Int, _ m: TeamMember, _ learnset: Learnset?, _ items: ItemPlaces?) -> String {
        guard let learnset, var entry = m.entry else { return "" }
        while true {
            for (way, rows) in learnset.rows(entry) {
                guard let row = rows.first(where: { $0.move == move }) else { continue }
                switch way {
                case .level:
                    let level = row.label == "Evo." ? "When It Evolves" : "Level \(row.label)"
                    return entry.dex == m.entry?.dex ? level : "\(entry.displayName): \(level)"
                case .machine:
                    let place = items?.machines[row.label]?.places.first.map { " · \(Terms.place($0))" } ?? ""
                    return row.label + place
                default: return way.name
                }
            }
            guard let next = Pokedex.shared.parent(of: entry.dex).flatMap({ Pokedex.shared.base(of: $0) }) else { return "" }
            entry = next
        }
    }

    /// Marks a move as learned on the catch; a move the team doesn't use makes room.
    static func learn(_ l: Learn) {
        var moves = l.record.moveIDs
        if moves.count >= 4 {
            guard let i = moves.firstIndex(where: { !(l.member.moves ?? []).contains($0) }) else { return }
            moves.remove(at: i)
        }
        var d = l.record.details
        d.moves = moves + [l.move]
        l.record.details = d
    }
}
