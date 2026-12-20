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
    }

    /// 1 up to 0.1.6 (a hunt's shinies stored the whole hunt time), 2 from 0.2.0.
    var version = 2
    var exportedAt = Date()
    var hunts: [HuntDTO]
    var shinies: [ShinyDTO]
    /// Route plans (0.3.0+).
    var plans: [PlanDTO]?

    struct PlanDTO: Codable {
        var id: UUID
        var file: PlanFile
        var importedAt: Date
        var checked: [String]
    }

    init(hunts: [Hunt], shinies: [CaughtRecord], plans: [RoutePlan] = []) {
        self.plans = plans.map { PlanDTO(id: $0.id, file: $0.file, importedAt: $0.importedAt, checked: $0.checked.sorted()) }
        self.hunts = hunts.map {
            HuntDTO(id: $0.id, pokemonID: $0.pokemonID, game: $0.gameRaw, method: $0.methodRaw,
                    settings: $0.settings, encounters: $0.encounters,
                    phaseStartEncounters: $0.phaseStartEncounters, chain: $0.chain,
                    increment: $0.increment, startedAt: $0.startedAt,
                    lastEncounterAt: $0.lastEncounterAt, elapsedSeconds: $0.elapsed(),
                    completedAt: $0.completedAt, notes: $0.notes,
                    lastShinyElapsed: $0.lastShinyElapsed, areaName: $0.areaName,
                    slots: $0.isArea ? $0.slots : nil, onHoldSince: $0.onHoldSince)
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
                     speciesEncounters: $0.speciesEncounters)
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
            hunt.pokemonID = h.pokemonID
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
            r.currentlyInRaw = s.currentlyIn
            r.foundByChance = s.foundByChance ?? (r.isShiny && r.huntID == nil && r.method == nil)
            r.speciesEncounters = s.speciesEncounters ?? 0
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
            context.insert(plan)
            added += 1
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
