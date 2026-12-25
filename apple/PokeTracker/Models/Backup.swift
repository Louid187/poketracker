import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// A JSON backup of every hunt and shiny.
struct Backup: Codable {
    struct HuntDTO: Codable {
        var id: UUID
        var pokemonID: Int
        var game: String
        var method: String
        var settings: HuntSettings
        var encounters: Int
        var phaseStartEncounters: Int
        var chain: Int
        var increment: Int
        var startedAt: Date
        var lastEncounterAt: Date?
        var elapsedSeconds: Double
        var completedAt: Date?
        var notes: String
        /// Added in 0.2.0.
        var lastShinyElapsed: Double?
        var areaName: String?
        var slots: [AreaSlot]?
        var onHoldSince: Date?
        var timerStartedAtMS: Int64? // Only populated for sync, never for backup export.
        /// Added in 0.5.0.
        var profileID: UUID?
        /// Added in 0.7.0: the current phase by odds; omitted when nothing is recorded.
        var oddsSoFar: [OddsStretch]?
    }

    struct ShinyDTO: Codable {
        var id: UUID
        var pokemonID: Int
        var game: String
        var method: String?
        var encounters: Int
        var totalHuntEncounters: Int
        var oddsLabel: String
        var date: Date
        var elapsedSeconds: Double
        var huntID: UUID?
        var isPhase: Bool
        var nickname: String
        var notes: String
        /// Added in 0.1.0; missing in 0.0.1 backups (all shiny).
        var isShiny: Bool?
        var needsEvolution: Bool?
        /// Added in 0.1.1.
        var dateUnknown: Bool?
        /// Added in 0.1.2.
        var durationUnknown: Bool?
        var phaseOfPokemonID: Int?
        /// Added in 0.1.3.
        var shinyCharm: Bool?
        /// Added in 0.1.4.
        var evolvedToPokemonID: Int?
        /// Added in 0.1.6.
        var currentlyIn: String?
        /// Added in 0.2.0.
        var foundByChance: Bool?
        var speciesEncounters: Int?
        /// Added in 0.5.0.
        var profileID: UUID?
        var ball: String?
        var gender: String?
        /// Added in 0.6.0; omitted when empty.
        var tags: [String]?
        /// Added in 0.7.2: the encounters by odds; only when the odds changed during the hunt.
        var oddsSoFar: [OddsStretch]?
        /// Added in 0.7.8; omitted when not known.
        var level: Int?
        var nature: String?
        var ability: Int?
        var heldItem: Int?
        var moves: [Int]?
        var ivs: [Int]?
        /// Added in 0.8.0; omitted when none was chosen.
        var evolvesTo: Int?
        /// Added in 0.8.5; omitted until used. `collector` is `{}` once everything was cleared.
        var cleared: [String]?
        var collector: CollectorDetails?
        /// Added in 0.8.7; omitted until used, "" once taken out.
        var event: String?
        /// Added in 0.8.9: a form id from forms.json.
        var form: String?
        /// Added in 0.8.10: the spots of a Spinda, "" once taken out.
        var spots: String?
        /// Added in 0.9.0; omitted when not known.
        var evs: [Int]?
    }

    /// 1 up to 0.1.6 (a hunt's shinies stored the whole hunt time), 2 from 0.2.0.
    var version = 2
    var exportedAt = Date()
    var hunts: [HuntDTO]
    var shinies: [ShinyDTO]
    /// Route plans (0.3.0+).
    var plans: [PlanDTO]?
    /// Game profiles (0.5.0+).
    var profiles: [ProfileDTO]?
    /// Wishlist and bingo cards (0.6.0+).
    var wishes: [WishDTO]?
    var bingoCards: [BingoDTO]?
    /// Teams of the Team Builder.
    var teams: [TeamDTO]?
    /// Encounters and time per day and hunt (0.6.1+), for Done Today.
    var huntDays: [HuntDayDTO]?

    struct HuntDayDTO: Codable {
        var day: String
        var huntID: UUID
        var pokemonID: Int
        var encounters: Int
        var seconds: Double
    }

    struct TeamDTO: Codable {
        var id: UUID
        var name: String
        var game: String
        /// The save file it belongs to, omitted without one.
        var profile: UUID?
        /// Omitted when it isn't its save file's current team.
        var currentSince: Date?
        var members: [TeamMember]
        var createdAt: Date

        init(_ t: Team) {
            id = t.id; name = t.name; game = t.gameRaw; profile = t.profileID; currentSince = t.currentSince
            members = t.members; createdAt = t.createdAt
        }

        func apply(to t: Team) {
            t.id = id; t.name = name; t.gameRaw = game; t.profileID = profile; t.currentSince = currentSince
            t.members = members; t.createdAt = createdAt
        }
    }

    struct WishDTO: Codable {
        var id: UUID
        var pokemonID: Int
        var game: String?
        var priority: String
        var notes: String
        var createdAt: Date
        /// 0.8.5, omitted until chosen; "" once taken out.
        var ball: String?
        /// 0.8.16, omitted until on a list; [] once off all of them.
        var lists: [String]?

        init(_ w: Wish) {
            id = w.id; pokemonID = w.pokemonID; game = w.gameRaw; priority = w.priorityRaw
            notes = w.notes; createdAt = w.createdAt; ball = w.ballRaw
            lists = w.listsRaw
        }

        func apply(to w: Wish) {
            w.id = id; w.pokemonID = pokemonID; w.gameRaw = game; w.priorityRaw = priority
            w.notes = notes; w.createdAt = createdAt; w.ballRaw = ball ?? w.ballRaw
            w.listsRaw = lists.map(Tags.normalize) ?? w.listsRaw
        }
    }

    struct BingoDTO: Codable {
        var id: UUID
        var name: String
        var size: Int
        var cells: [Int]
        var game: String?
        var countFrom: Date?
        var createdAt: Date

        init(_ c: BingoCard) {
            id = c.id; name = c.name; size = c.size; cells = c.cells; game = c.gameRaw
            countFrom = c.countFrom; createdAt = c.createdAt
        }

        func apply(to c: BingoCard) {
            c.id = id; c.name = name; c.size = size; c.cells = cells; c.gameRaw = game
            c.countFrom = countFrom; c.createdAt = createdAt
        }

        var isValid: Bool { [3, 4, 5].contains(size) && cells.count == size * size && cells.allSatisfy { $0 >= 0 } }
    }

    struct ProfileDTO: Codable {
        var id: UUID
        var game: String
        var name: String
        var createdAt: Date
        var registered: [Int]
        /// 0.7.1, omitted until chosen.
        var newOnly: Bool?
        /// 0.7.4, omitted until chosen.
        var goal: String?
        /// 0.7.5, omitted until the TM checklist is used.
        var machines: [String]?
        /// 0.9.0, omitted until chosen.
        var asRegion: Bool?
        /// 0.9.0, omitted until chosen; 0 = back to the usual one.
        var cover: Int?
        /// 0.8.5, omitted until used; `{}` once cleared.
        var trainer: TrainerInfo?
        /// 0.9.5, omitted until used; without `kind` once deleted.
        var run: Run?

        init(_ p: GameProfile) {
            id = p.id; game = p.gameRaw; name = p.name; createdAt = p.createdAt
            registered = Array(Set(p.registered)).sorted()
            newOnly = p.newOnlyRaw
            goal = p.goalRaw
            machines = p.machinesRaw.map { Array(Set($0)).sorted() }
            asRegion = p.asRegionRaw
            cover = p.coverRaw
            trainer = p.savedTrainer
            run = p.savedRun
        }

        func apply(to p: GameProfile) {
            p.id = id; p.gameRaw = game; p.name = name; p.createdAt = createdAt
            p.registered = Array(Set(registered)).sorted()
            // An older app leaves it out: keep what this device knows.
            p.newOnlyRaw = newOnly ?? p.newOnlyRaw
            p.goalRaw = goal ?? p.goalRaw
            p.machinesRaw = machines.map { Array(Set($0)).sorted() } ?? p.machinesRaw
            p.asRegionRaw = asRegion ?? p.asRegionRaw
            p.coverRaw = cover ?? p.coverRaw
            if let trainer { p.savedTrainer = trainer }
            if let run { p.savedRun = run }
        }
    }

    struct PlanDTO: Codable {
        var id: UUID
        var file: PlanFile
        var importedAt: Date
        var checked: [String]
        /// Added in 0.7.9; omitted until chosen.
        var profileIDs: [UUID]?
    }

    init(hunts: [Hunt], shinies: [CaughtRecord], plans: [RoutePlan] = [], profiles: [GameProfile] = [],
         wishes: [Wish] = [], bingoCards: [BingoCard] = [], huntDays: [HuntDay] = [], teams: [Team] = []) {
        self.teams = teams.isEmpty ? nil : teams.map(TeamDTO.init)
        self.huntDays = huntDays.isEmpty ? nil : huntDays.map {
            HuntDayDTO(day: $0.day, huntID: $0.huntID, pokemonID: $0.pokemonID, encounters: $0.encounters, seconds: $0.seconds)
        }
        self.profiles = profiles.isEmpty ? nil : profiles.map(ProfileDTO.init)
        self.wishes = wishes.isEmpty ? nil : wishes.map(WishDTO.init)
        self.bingoCards = bingoCards.isEmpty ? nil : bingoCards.map(BingoDTO.init)
        self.plans = plans.map { PlanDTO(id: $0.id, file: $0.file, importedAt: $0.importedAt, checked: $0.checked.sorted(),
                                          profileIDs: $0.profileIDsRaw) }
        self.hunts = hunts.map {
            HuntDTO(id: $0.id, pokemonID: $0.pokemonID, game: $0.gameRaw, method: $0.methodRaw,
                    settings: $0.settings, encounters: $0.encounters,
                    phaseStartEncounters: $0.phaseStartEncounters, chain: $0.chain,
                    increment: $0.increment, startedAt: $0.startedAt,
                    lastEncounterAt: $0.lastEncounterAt, elapsedSeconds: $0.elapsed(),
                    completedAt: $0.completedAt, notes: $0.notes,
                    lastShinyElapsed: $0.lastShinyElapsed, areaName: $0.areaName,
                    slots: $0.isArea ? $0.slots : nil, onHoldSince: $0.onHoldSince, profileID: $0.profileID,
                    oddsSoFar: $0.savedStretches)
        }
        self.shinies = shinies.map {
            ShinyDTO(id: $0.id, pokemonID: $0.pokemonID, game: $0.gameRaw, method: $0.methodRaw,
                     encounters: $0.encounters, totalHuntEncounters: $0.totalHuntEncounters,
                     oddsLabel: $0.oddsLabel, date: $0.date, elapsedSeconds: $0.elapsedSeconds,
                     huntID: $0.huntID, isPhase: $0.isPhase, nickname: $0.nickname, notes: $0.notes,
                     isShiny: $0.isShiny, needsEvolution: $0.needsEvolution, dateUnknown: $0.dateUnknown,
                     durationUnknown: $0.durationUnknown, phaseOfPokemonID: $0.phaseOfPokemonID,
                     shinyCharm: $0.shinyCharm, evolvedToPokemonID: $0.evolvedToPokemonID,
                     currentlyIn: $0.currentlyInRaw, foundByChance: $0.foundByChance,
                     speciesEncounters: $0.speciesEncounters, profileID: $0.profileID,
                     ball: $0.ballRaw, gender: $0.genderRaw,
                     tags: $0.tags.isEmpty ? nil : Tags.normalize($0.tags),
                     oddsSoFar: $0.oddsSoFar, level: $0.level, nature: $0.natureRaw, ability: $0.abilityID,
                     heldItem: $0.heldItemID, moves: $0.moveIDs.isEmpty ? nil : $0.moveIDs,
                     ivs: $0.ivs.isEmpty ? nil : $0.ivs, evolvesTo: $0.evolutionTargetID,
                     cleared: $0.clearedDetails.isEmpty ? nil : $0.clearedDetails, collector: $0.savedCollector,
                     event: $0.eventRaw, form: $0.formRaw, spots: $0.spotsRaw, evs: $0.evs.isEmpty ? nil : $0.evs)
        }
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    func data() throws -> Data { try Self.encoder.encode(self) }

    static func load(_ data: Data) throws -> Backup { try decoder.decode(Backup.self, from: data) }

    /// Adds everything in the backup that isn't already in the store (matched by id). Returns how many items were added.
    @discardableResult
    func restore(into context: ModelContext) throws -> Int {
        let existingHunts = Set(try context.fetch(FetchDescriptor<Hunt>()).map(\.id))
        let existingShinies = Set(try context.fetch(FetchDescriptor<CaughtRecord>()).map(\.id))
        var added = 0
        var newHunts: [Hunt] = []
        var newRecords: [CaughtRecord] = []
        for h in hunts where !existingHunts.contains(h.id) {
            let hunt = Hunt(pokemonID: h.pokemonID, game: Game(rawValue: h.game) ?? .scarlet,
                            method: HuntMethod(rawValue: h.method) ?? .randomEncounter, settings: h.settings)
            hunt.id = h.id
            hunt.encounters = h.encounters
            hunt.phaseStartEncounters = h.phaseStartEncounters
            hunt.chain = h.chain
            hunt.increment = h.increment
            hunt.startedAt = h.startedAt
            hunt.lastEncounterAt = h.lastEncounterAt
            hunt.elapsedSeconds = h.elapsedSeconds
            hunt.completedAt = h.completedAt
            hunt.notes = h.notes
            hunt.lastShinyElapsed = h.lastShinyElapsed ?? 0
            hunt.areaName = h.areaName ?? ""
            if let slots = h.slots { hunt.slots = slots }
            hunt.onHoldSince = h.onHoldSince
            hunt.profileID = h.profileID
            hunt.pokemonID = h.pokemonID
            hunt.savedStretches = h.oddsSoFar
            context.insert(hunt)
            newHunts.append(hunt)
            added += 1
        }
        for s in shinies where !existingShinies.contains(s.id) {
            let r = CaughtRecord(pokemonID: s.pokemonID, isShiny: s.isShiny ?? true,
                                 game: Game(rawValue: s.game) ?? .scarlet,
                                 method: s.method.flatMap(HuntMethod.init(rawValue:)),
                                 encounters: s.encounters, totalHuntEncounters: s.totalHuntEncounters,
                                 oddsLabel: s.oddsLabel, date: s.date, elapsedSeconds: s.elapsedSeconds,
                                 huntID: s.huntID, isPhase: s.isPhase, needsEvolution: s.needsEvolution ?? false,
                                 nickname: s.nickname, notes: s.notes)
            r.id = s.id
            r.dateUnknown = s.dateUnknown ?? false
            r.durationUnknown = s.durationUnknown ?? false
            r.phaseOfPokemonID = s.phaseOfPokemonID
            r.shinyCharm = s.shinyCharm ?? false
            r.evolvedToPokemonID = s.evolvedToPokemonID
            r.evolutionTargetID = s.evolvesTo
            r.currentlyInRaw = s.currentlyIn
            r.foundByChance = s.foundByChance ?? (r.isShiny && r.huntID == nil && r.method == nil)
            r.speciesEncounters = s.speciesEncounters ?? 0
            r.profileID = s.profileID
            r.ballRaw = s.ball
            r.genderRaw = s.gender
            r.tags = Tags.normalize(s.tags ?? [])
            r.oddsSoFar = s.oddsSoFar
            r.details = CatchDetails(level: s.level, nature: s.nature, ability: s.ability, heldItem: s.heldItem,
                                     moves: s.moves ?? [], ivs: s.ivs ?? [], evs: s.evs ?? [])
            r.clearedDetails = s.cleared ?? []
            r.savedCollector = s.collector
            r.eventRaw = s.event
            r.formRaw = s.form
            r.spotsRaw = s.spots
            context.insert(r)
            newRecords.append(r)
            added += 1
        }
        let existingPlans = Set(try context.fetch(FetchDescriptor<RoutePlan>()).map(\.id))
        for p in plans ?? [] where !existingPlans.contains(p.id) {
            let plan = RoutePlan(file: p.file)
            plan.id = p.id
            plan.importedAt = p.importedAt
            plan.checked = Set(p.checked)
            plan.profileIDsRaw = p.profileIDs
            context.insert(plan)
            added += 1
        }
        let existingProfiles = Set(try context.fetch(FetchDescriptor<GameProfile>()).map(\.id))
        for p in profiles ?? [] where !existingProfiles.contains(p.id) {
            let profile = GameProfile(game: Game(rawValue: p.game) ?? .scarlet, name: p.name)
            p.apply(to: profile)
            context.insert(profile)
            added += 1
        }
        let existingWishes = Set(try context.fetch(FetchDescriptor<Wish>()).map(\.id))
        for w in wishes ?? [] where !existingWishes.contains(w.id) {
            let wish = Wish(pokemonID: w.pokemonID)
            w.apply(to: wish)
            context.insert(wish)
            added += 1
        }
        let existingCards = Set(try context.fetch(FetchDescriptor<BingoCard>()).map(\.id))
        for c in bingoCards ?? [] where !existingCards.contains(c.id) && c.isValid {
            let card = BingoCard(name: c.name, size: c.size, cells: c.cells)
            c.apply(to: card)
            context.insert(card)
            added += 1
        }
        let existingTeams = Set(try context.fetch(FetchDescriptor<Team>()).map(\.id))
        for t in teams ?? [] where !existingTeams.contains(t.id) {
            let team = Team(name: t.name, game: .scarlet)
            t.apply(to: team)
            context.insert(team)
            added += 1
        }
        // The day log comes along quietly: a day already logged here for that hunt is kept.
        if let huntDays, !huntDays.isEmpty {
            var known = Set(try context.fetch(FetchDescriptor<HuntDay>()).map { "\($0.day)|\($0.huntID)" })
            for d in huntDays where known.insert("\(d.day)|\(d.huntID)").inserted {
                let row = HuntDay(day: d.day, huntID: d.huntID, pokemonID: d.pokemonID)
                row.encounters = max(d.encounters, 0)
                row.seconds = max(d.seconds, 0)
                context.insert(row)
            }
        }
        if version < 2 { DataMigration.splitShinyTimes(hunts: newHunts, records: newRecords) }
        try context.save()
        return added
    }
}

/// Wraps backup data for `fileExporter`.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
