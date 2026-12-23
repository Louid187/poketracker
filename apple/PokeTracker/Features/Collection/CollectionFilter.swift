import Foundation
import SwiftData
import SwiftUI

/// Everything the collection can be filtered by. Within one section, any chosen value matches;
/// across sections, all must match. Record sections (game, method, flags…) match a Pokémon when at
/// least one of its records matches.
struct CollectionFilter: Codable, Equatable {
    enum Status: String, Codable, CaseIterable, Identifiable {
        case all, caught, missing, needsEvolution, evolved
        var id: String { rawValue }
        var name: String {
            switch self {
            case .all: "All"
            case .caught: "Caught"
            case .missing: "Missing"
            case .needsEvolution: "Needs Evolution"
            case .evolved: "Evolved"
            }
        }
    }

    enum FoundBy: String, Codable, CaseIterable, Identifiable {
        case any, hunt, chance
        var id: String { rawValue }
        var name: String {
            switch self {
            case .any: "Any"
            case .hunt: "Hunt"
            case .chance: CaughtRecord.chanceName
            }
        }
    }

    enum Flag: String, Codable, CaseIterable, Identifiable {
        case phase, shinyCharm, nickname, noDate, noDuration
        var id: String { rawValue }
        var name: String {
            switch self {
            case .phase: "Phase"
            case .shinyCharm: "Shiny Charm"
            case .nickname: "Has Nickname"
            case .noDate: "No Date"
            case .noDuration: "No Duration"
            }
        }
        func matches(_ r: CaughtRecord) -> Bool {
            switch self {
            case .phase: r.isPhase
            case .shinyCharm: r.shinyCharm
            case .nickname: !r.nickname.isEmpty
            case .noDate: r.dateUnknown
            case .noDuration: r.durationUnknown
            }
        }
    }

    /// Stands for "no method" in `methods`.
    static let noMethod = "none"

    var status: Status = .all
    var generations: Set<Int> = []
    var includeForms = true
    var types: Set<String> = []
    var caughtIn: Set<String> = []
    var currentlyIn: Set<String> = []
    var foundBy: FoundBy = .any
    var methods: Set<String> = []
    var flags: Set<Flag> = []
    var dateFrom: Date?
    var dateTo: Date?
    var minEncounters: Int?
    var maxEncounters: Int?
    /// Ball ids; "none" = no ball set (0.5.0).
    var balls: Set<String> = []
    /// Gender raw values; "none" = not known (0.5.0).
    var genders: Set<String> = []

    /// The user's tags; "none" = no tags (0.6.0).
    var tags: Set<String> = []

    // Since 0.8.4. Sets with "none" stand for "not set" there.
    var eggGroups: Set<Int> = []
    /// Save file ids; "none" = in no save file.
    var profiles: Set<String> = []
    var natures: Set<String> = []
    /// Ability, item and move ids as text.
    var abilities: Set<String> = []
    var heldItems: Set<String> = []
    var moves: Set<String> = []
    var minLevel: Int?
    var maxLevel: Int?
    /// At least this many IVs at the highest value.
    var perfectIVs: Int?
    var minMinutes: Int?
    var maxMinutes: Int?
    /// Not a `Flag`: apps before 0.8.4 can't read a saved filter with a flag they don't know.
    var hasNotes = false
    // Since 0.8.5, the collector details.
    var marks: Set<String> = []
    var ribbons: Set<String> = []
    var teraTypes: Set<String> = []
    var sizes: Set<String> = []
    var isAlpha = false
    /// From an event (0.8.7).
    var isEvent = false

    /// Stands for "not set" in `balls` and `genders`, and "no tags" in `tags`.
    static let notSet = "none"

    init() {}

    private enum CodingKeys: String, CodingKey {
        case status, generations, includeForms, types, caughtIn, currentlyIn, foundBy, methods, flags
        case dateFrom, dateTo, minEncounters, maxEncounters, balls, genders, tags
        case eggGroups, profiles, natures, abilities, heldItems, moves, minLevel, maxLevel, perfectIVs, minMinutes, maxMinutes, hasNotes
        case marks, ribbons, teraTypes, sizes, isAlpha, isEvent
    }

    // Set iteration order differs between installations. Keep saved filters stable for sync.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(status, forKey: .status)
        try c.encode(includeForms, forKey: .includeForms)
        try c.encode(foundBy, forKey: .foundBy)
        try c.encode(generations.sorted(), forKey: .generations)
        try c.encode(types.sorted(), forKey: .types)
        try c.encode(caughtIn.sorted(), forKey: .caughtIn)
        try c.encode(currentlyIn.sorted(), forKey: .currentlyIn)
        try c.encode(methods.sorted(), forKey: .methods)
        try c.encode(flags.sorted { $0.rawValue < $1.rawValue }, forKey: .flags)
        try c.encodeIfPresent(dateFrom, forKey: .dateFrom)
        try c.encodeIfPresent(dateTo, forKey: .dateTo)
        try c.encodeIfPresent(minEncounters, forKey: .minEncounters)
        try c.encodeIfPresent(maxEncounters, forKey: .maxEncounters)
        if !balls.isEmpty { try c.encode(balls.sorted(), forKey: .balls) }
        if !genders.isEmpty { try c.encode(genders.sorted(), forKey: .genders) }
        if !tags.isEmpty { try c.encode(tags.sorted(), forKey: .tags) }
        if !eggGroups.isEmpty { try c.encode(eggGroups.sorted(), forKey: .eggGroups) }
        if !profiles.isEmpty { try c.encode(profiles.sorted(), forKey: .profiles) }
        if !natures.isEmpty { try c.encode(natures.sorted(), forKey: .natures) }
        if !abilities.isEmpty { try c.encode(abilities.sorted(), forKey: .abilities) }
        if !heldItems.isEmpty { try c.encode(heldItems.sorted(), forKey: .heldItems) }
        if !moves.isEmpty { try c.encode(moves.sorted(), forKey: .moves) }
        try c.encodeIfPresent(minLevel, forKey: .minLevel)
        try c.encodeIfPresent(maxLevel, forKey: .maxLevel)
        try c.encodeIfPresent(perfectIVs, forKey: .perfectIVs)
        try c.encodeIfPresent(minMinutes, forKey: .minMinutes)
        try c.encodeIfPresent(maxMinutes, forKey: .maxMinutes)
        if hasNotes { try c.encode(true, forKey: .hasNotes) }
        if !marks.isEmpty { try c.encode(marks.sorted(), forKey: .marks) }
        if !ribbons.isEmpty { try c.encode(ribbons.sorted(), forKey: .ribbons) }
        if !teraTypes.isEmpty { try c.encode(teraTypes.sorted(), forKey: .teraTypes) }
        if !sizes.isEmpty { try c.encode(sizes.sorted(), forKey: .sizes) }
        if isAlpha { try c.encode(true, forKey: .isAlpha) }
        if isEvent { try c.encode(true, forKey: .isEvent) }
    }

    // Missing keys fall back to defaults, so saved filters survive new sections.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = try c.decodeIfPresent(Status.self, forKey: .status) ?? .all
        generations = try c.decodeIfPresent(Set<Int>.self, forKey: .generations) ?? []
        includeForms = try c.decodeIfPresent(Bool.self, forKey: .includeForms) ?? true
        types = try c.decodeIfPresent(Set<String>.self, forKey: .types) ?? []
        caughtIn = try c.decodeIfPresent(Set<String>.self, forKey: .caughtIn) ?? []
        currentlyIn = try c.decodeIfPresent(Set<String>.self, forKey: .currentlyIn) ?? []
        foundBy = try c.decodeIfPresent(FoundBy.self, forKey: .foundBy) ?? .any
        methods = try c.decodeIfPresent(Set<String>.self, forKey: .methods) ?? []
        flags = try c.decodeIfPresent(Set<Flag>.self, forKey: .flags) ?? []
        dateFrom = try c.decodeIfPresent(Date.self, forKey: .dateFrom)
        dateTo = try c.decodeIfPresent(Date.self, forKey: .dateTo)
        minEncounters = try c.decodeIfPresent(Int.self, forKey: .minEncounters)
        maxEncounters = try c.decodeIfPresent(Int.self, forKey: .maxEncounters)
        balls = try c.decodeIfPresent(Set<String>.self, forKey: .balls) ?? []
        genders = try c.decodeIfPresent(Set<String>.self, forKey: .genders) ?? []
        tags = try c.decodeIfPresent(Set<String>.self, forKey: .tags) ?? []
        eggGroups = try c.decodeIfPresent(Set<Int>.self, forKey: .eggGroups) ?? []
        profiles = try c.decodeIfPresent(Set<String>.self, forKey: .profiles) ?? []
        natures = try c.decodeIfPresent(Set<String>.self, forKey: .natures) ?? []
        abilities = try c.decodeIfPresent(Set<String>.self, forKey: .abilities) ?? []
        heldItems = try c.decodeIfPresent(Set<String>.self, forKey: .heldItems) ?? []
        moves = try c.decodeIfPresent(Set<String>.self, forKey: .moves) ?? []
        minLevel = try c.decodeIfPresent(Int.self, forKey: .minLevel)
        maxLevel = try c.decodeIfPresent(Int.self, forKey: .maxLevel)
        perfectIVs = try c.decodeIfPresent(Int.self, forKey: .perfectIVs)
        minMinutes = try c.decodeIfPresent(Int.self, forKey: .minMinutes)
        maxMinutes = try c.decodeIfPresent(Int.self, forKey: .maxMinutes)
        hasNotes = try c.decodeIfPresent(Bool.self, forKey: .hasNotes) ?? false
        marks = try c.decodeIfPresent(Set<String>.self, forKey: .marks) ?? []
        ribbons = try c.decodeIfPresent(Set<String>.self, forKey: .ribbons) ?? []
        teraTypes = try c.decodeIfPresent(Set<String>.self, forKey: .teraTypes) ?? []
        sizes = try c.decodeIfPresent(Set<String>.self, forKey: .sizes) ?? []
        isAlpha = try c.decodeIfPresent(Bool.self, forKey: .isAlpha) ?? false
        isEvent = try c.decodeIfPresent(Bool.self, forKey: .isEvent) ?? false
    }

    var hasRecordFilters: Bool {
        !caughtIn.isEmpty || !currentlyIn.isEmpty || foundBy != .any || !methods.isEmpty || !flags.isEmpty
            || dateFrom != nil || dateTo != nil || minEncounters != nil || maxEncounters != nil
            || !balls.isEmpty || !genders.isEmpty || !tags.isEmpty || !profiles.isEmpty || hasNotes || isEvent || hasDetailFilters || hasCollectorFilters
            || minMinutes != nil || maxMinutes != nil
    }

    /// The Battle Details of a catch.
    private var hasDetailFilters: Bool {
        !natures.isEmpty || !abilities.isEmpty || !heldItems.isEmpty || !moves.isEmpty || minLevel != nil || maxLevel != nil || perfectIVs != nil
    }

    private var hasCollectorFilters: Bool { !marks.isEmpty || !ribbons.isEmpty || !teraTypes.isEmpty || !sizes.isEmpty || isAlpha }

    /// How many sections are set (for the filter button).
    var activeCount: Int {
        [status != .all, !generations.isEmpty, !includeForms, !types.isEmpty, !caughtIn.isEmpty,
         !currentlyIn.isEmpty, foundBy != .any, !methods.isEmpty, !flags.isEmpty,
         dateFrom != nil || dateTo != nil, minEncounters != nil || maxEncounters != nil,
         !balls.isEmpty, !genders.isEmpty, !tags.isEmpty, !eggGroups.isEmpty, !profiles.isEmpty, !natures.isEmpty,
         !abilities.isEmpty, !heldItems.isEmpty, !moves.isEmpty, minLevel != nil || maxLevel != nil, perfectIVs != nil,
         minMinutes != nil || maxMinutes != nil, hasNotes,
         !marks.isEmpty, !ribbons.isEmpty, !teraTypes.isEmpty, !sizes.isEmpty, isAlpha, isEvent]
            .filter { $0 }.count
    }

    var isEmpty: Bool { activeCount == 0 }

    func matches(_ e: PokemonEntry) -> Bool {
        if !generations.isEmpty && !generations.contains(e.generation) { return false }
        if !includeForms && e.form != nil { return false }
        if !types.isEmpty && types.isDisjoint(with: e.types) { return false }
        if !eggGroups.isEmpty && eggGroups.isDisjoint(with: Facts.shared.details(e.sourceID)?.eggGroups ?? []) { return false }
        return true
    }

    func matches(_ r: CaughtRecord) -> Bool {
        if !caughtIn.isEmpty && !caughtIn.contains(r.gameRaw) { return false }
        if !currentlyIn.isEmpty && !currentlyIn.contains(r.location.raw) { return false }
        if r.isShiny {
            switch foundBy {
            case .any: break
            case .hunt: if r.isChance { return false }
            case .chance: if !r.isChance { return false }
            }
            if !methods.isEmpty && !methods.contains(r.methodRaw ?? Self.noMethod) { return false }
        }
        if !flags.allSatisfy({ $0.matches(r) }) { return false }
        if !balls.isEmpty && !balls.contains(r.ballRaw ?? Self.notSet) { return false }
        if !genders.isEmpty && !genders.contains(r.gender?.rawValue ?? Self.notSet) { return false }
        if !tags.isEmpty {
            let mine = Set(r.tags.map { $0.lowercased() })
            let wanted = Set(tags.map { $0.lowercased() })
            if mine.isEmpty ? !tags.contains(Self.notSet) : mine.isDisjoint(with: wanted) { return false }
        }
        if dateFrom != nil || dateTo != nil {
            if r.dateUnknown { return false }
            let day = Calendar.current.startOfDay(for: r.date)
            if let from = dateFrom, day < Calendar.current.startOfDay(for: from) { return false }
            if let to = dateTo, day > Calendar.current.startOfDay(for: to) { return false }
        }
        if let min = minEncounters, r.encounters < min { return false }
        if let max = maxEncounters, r.encounters > max { return false }
        if minMinutes != nil || maxMinutes != nil {
            guard let seconds = r.knownDuration else { return false }
            if let min = minMinutes, seconds < Double(min) * 60 { return false }
            if let max = maxMinutes, seconds > Double(max) * 60 { return false }
        }
        if !profiles.isEmpty && !profiles.contains(r.profileID?.uuidString ?? Self.notSet) { return false }
        if hasNotes && r.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        if isEvent && r.event == nil { return false }
        return (!hasDetailFilters || matchesDetails(r)) && (!hasCollectorFilters || matchesCollector(r.collector))
    }

    private func matchesCollector(_ c: CollectorDetails) -> Bool {
        func has(_ wanted: Set<String>, _ mine: [String]?) -> Bool {
            wanted.isEmpty || (mine.map { !wanted.isDisjoint(with: $0) } ?? wanted.contains(Self.notSet))
        }
        return has(marks, c.marks) && has(ribbons, c.ribbons) && has(teraTypes, c.teraType.map { [$0] }) && has(sizes, c.size.map { [$0] })
            && (!isAlpha || c.isAlpha)
    }

    private func matchesDetails(_ r: CaughtRecord) -> Bool {
        if !natures.isEmpty && !natures.contains(r.natureRaw ?? Self.notSet) { return false }
        if !abilities.isEmpty && !abilities.contains(r.abilityID.map(String.init) ?? Self.notSet) { return false }
        if !heldItems.isEmpty && !heldItems.contains(r.heldItemID.map(String.init) ?? Self.notSet) { return false }
        if !moves.isEmpty && moves.isDisjoint(with: r.moveIDs.map(String.init)) { return false }
        if minLevel != nil || maxLevel != nil {
            guard let level = r.level else { return false }
            if let min = minLevel, level < min { return false }
            if let max = maxLevel, level > max { return false }
        }
        if let least = perfectIVs {
            let best = CatchDetails.maxIV(r.game)
            if r.ivs.count(where: { $0 >= best }) < least { return false }
        }
        return true
    }

    /// The Pokémon to show. `byPokemon` holds every record of the current collection by listed form.
    func entries(_ candidates: [PokemonEntry], byPokemon: [Int: [CaughtRecord]], shiny: Bool = false) -> [PokemonEntry] {
        candidates.filter { e in
            guard matches(e), !shiny || Self.canBeShiny(e, byPokemon) else { return false }
            let all = byPokemon[e.id] ?? []
            if status == .missing { return all.isEmpty }
            let matched = hasRecordFilters ? all.filter(matches) : all
            switch status {
            case .all: return !hasRecordFilters || !matched.isEmpty
            case .caught: return !matched.isEmpty
            case .needsEvolution: return matched.contains(where: \.isWaitingToEvolve)
            case .evolved: return matched.contains { $0.evolvedToPokemonID != nil }
            case .missing: return false
            }
        }
    }

    /// The same for a species of a save file, where any form counts and only what is still in the save is owned.
    func matches(species pokemonID: Int, state: ProfileProgress.State, records: [CaughtRecord]) -> Bool {
        guard let e = Pokedex.shared.entry(pokemonID) else { return false }
        var f = self
        f.includeForms = true
        switch status {
        case .missing: return f.matches(e) && state == .missing
        case .caught where state != .owned: return false
        default: return !f.entries([e], byPokemon: [e.id: records]).isEmpty
        }
    }

    /// Caught / total among Pokémon that match the Pokémon sections, counting caught ones by the record sections.
    func progress(byPokemon: [Int: [CaughtRecord]], shiny: Bool = false, slots: FormSlots = FormSlots()) -> (have: Int, total: Int) {
        let pool = pool(shiny: shiny, byPokemon: byPokemon, slots: slots)
        return (pool.filter { isFilled($0, byPokemon: byPokemon) }.count, pool.count)
    }

    /// The Pokémon that match the Pokémon sections (generation, type, forms), in Dex order.
    var pool: [PokemonEntry] { pool(FormSlots()) }
    func pool(_ slots: FormSlots) -> [PokemonEntry] { slots.entries.filter(matches) }

    /// For the shiny collection, without the Pokémon that can never be shiny.
    func pool(shiny: Bool, byPokemon: [Int: [CaughtRecord]], slots: FormSlots = FormSlots()) -> [PokemonEntry] {
        let pool = pool(slots)
        return shiny ? pool.filter { Self.canBeShiny($0, byPokemon) } : pool
    }

    /// A shiny that was saved anyway stays.
    private static func canBeShiny(_ e: PokemonEntry, _ byPokemon: [Int: [CaughtRecord]]) -> Bool {
        !ShinyLocks.shared.neverShiny(e.id) || !(byPokemon[e.id] ?? []).isEmpty
    }

    /// Whether a Pokémon counts as caught under the record sections.
    func isFilled(_ e: PokemonEntry, byPokemon: [Int: [CaughtRecord]]) -> Bool {
        let recs = byPokemon[e.id] ?? []
        return hasRecordFilters ? recs.contains(where: matches) : !recs.isEmpty
    }
}

struct SavedFilter: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var filter: CollectionFilter
}

/// Filters kept in UserDefaults: the current one per collection, and named saved ones.
enum FilterStore {
    static func key(_ mode: CollectionMode) -> String { "filter.\(mode.rawValue)" }
    static let savedKey = "savedFilters"

    static func decode<T: Decodable>(_ raw: String, as type: T.Type) -> T? {
        guard let data = raw.data(using: .utf8), !data.isEmpty else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func encode<T: Encodable>(_ value: T) -> String {
        (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}

/// The filter sheet: saved filters, then every section.
struct FilterSheet: View {
    /// The stored filter; the sheet edits its own copy and writes every change back.
    @Binding var stored: CollectionFilter
    let mode: CollectionMode
    let inSaveFile: Bool
    @State private var filter: CollectionFilter

    init(filter: Binding<CollectionFilter>, mode: CollectionMode, inSaveFile: Bool = false) {
        _stored = filter
        self.mode = mode
        self.inSaveFile = inSaveFile
        _filter = State(initialValue: filter.wrappedValue)
    }
    @AppStorage(FilterStore.savedKey) private var savedRaw = ""
    @Query private var allRecords: [CaughtRecord]
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @Environment(\.dismiss) private var dismiss
    @State private var naming = false
    @State private var newName = ""

    private var saved: [SavedFilter] { FilterStore.decode(savedRaw, as: [SavedFilter].self) ?? [] }

    var body: some View {
        content.onChange(of: filter) { _, new in stored = new }
    }

    private var content: some View {
        NavigationStack {
            Form {
                Section("Saved Filters") {
                    ForEach(saved) { s in
                        Button {
                            filter = s.filter
                        } label: {
                            HStack {
                                Text(s.name).foregroundStyle(.primary)
                                Spacer()
                                if s.filter == filter { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                    .onDelete { offsets in
                        var list = saved
                        list.remove(atOffsets: offsets)
                        savedRaw = FilterStore.encode(list)
                    }
                    Button("Save Current Filter", systemImage: "plus") {
                        newName = ""
                        naming = true
                    }
                    .disabled(filter.isEmpty)
                }
                Section {
                    Picker("Show", selection: $filter.status) {
                        ForEach(CollectionFilter.Status.allCases) { Text($0.name).tag($0) }
                    }
                }
                Section("Pokémon") {
                    MultiSelectLink(title: "Generation", selection: Binding(
                        get: { Set(filter.generations.map(String.init)) },
                        set: { filter.generations = Set($0.compactMap(Int.init)) }),
                        groups: [("", Pokedex.generations.map { (String($0), "Generation \($0)") })])
                    MultiSelectLink(title: "Type", selection: $filter.types,
                                    groups: [("", PokemonType.all.map { ($0, PokemonType.name($0)) })])
                    MultiSelectLink(title: "Egg Group", selection: Binding(
                        get: { Set(filter.eggGroups.map(String.init)) },
                        set: { filter.eggGroups = Set($0.compactMap(Int.init)) }),
                        groups: [("", Facts.shared.eggGroups.map { (String($0.id), $0.name) })])
                    if !inSaveFile { Toggle("Include Forms", isOn: $filter.includeForms) }
                }
                Section("Caught") {
                    MultiSelectLink(title: "Caught In", selection: $filter.caughtIn, groups: Self.gameGroups)
                    MultiSelectLink(title: "Currently In", selection: $filter.currentlyIn,
                                    groups: [("", [(Location.homeRaw, Location.home.name)])] + Self.gameGroups)
                    if !inSaveFile && !(profiles.isEmpty && filter.profiles.isEmpty) {
                        MultiSelectLink(title: "Save File", selection: $filter.profiles,
                                        groups: [("", [(CollectionFilter.notSet, "None")] + profiles.map { ($0.id.uuidString, $0.displayName) })])
                    }
                    if mode.isShiny {
                        Picker("Found By", selection: $filter.foundBy) {
                            ForEach(CollectionFilter.FoundBy.allCases) { Text($0.name).tag($0) }
                        }
                        MultiSelectLink(title: "Method", selection: $filter.methods,
                                        groups: [("", [(CollectionFilter.noMethod, "None")]
                                                  + HuntMethod.allCases.map { ($0.rawValue, $0.name) })])
                    }
                    MultiSelectLink(title: "Flags", selection: Binding(
                        get: { Set(filter.flags.map(\.rawValue)) },
                        set: { filter.flags = Set($0.compactMap(CollectionFilter.Flag.init(rawValue:))) }),
                        groups: [("", CollectionFilter.Flag.allCases
                            .filter { mode.isShiny || ($0 != .phase && $0 != .shinyCharm && $0 != .noDuration) }
                            .map { ($0.rawValue, $0.name) })],
                        matchAll: true)
                    MultiSelectLink(title: "Ball", selection: $filter.balls,
                                    groups: [("", [(CollectionFilter.notSet, "None")] + Ball.all.map { ($0.id, $0.name) })])
                    MultiSelectLink(title: "Gender", selection: $filter.genders,
                                    groups: [("", [(CollectionFilter.notSet, "Not Set")] + Gender.allCases.map { ($0.rawValue, $0.name) })])
                    let tags = Tags.normalize(Tags.all(in: allRecords) + filter.tags.filter { $0 != CollectionFilter.notSet })
                    MultiSelectLink(title: "Tags", selection: $filter.tags,
                                    groups: [("", [(CollectionFilter.notSet, "No Tags")] + tags.map { ($0, $0) })])
                    Toggle("Has Notes", isOn: $filter.hasNotes)
                    Toggle("Event", isOn: $filter.isEvent)
                }
                Section("Battle Details") {
                    MultiSelectLink(title: "Nature", selection: $filter.natures,
                                    groups: [("", [(CollectionFilter.notSet, "Not Set")] + Nature.all.map { ($0.id, $0.name) })])
                    MultiSelectLink(title: "Ability", selection: $filter.abilities,
                                    groups: Self.used(allRecords.compactMap(\.abilityID), filter.abilities, none: "Not Set") { Facts.shared.ability($0)?.n },
                                    searchable: true)
                    MultiSelectLink(title: "Held Item", selection: $filter.heldItems,
                                    groups: Self.used(allRecords.compactMap(\.heldItemID), filter.heldItems, none: "None") { Items.shared.item($0)?.name },
                                    searchable: true)
                    MultiSelectLink(title: "Moves", selection: $filter.moves,
                                    groups: Self.used(allRecords.flatMap(\.moveIDs), filter.moves) { Facts.shared.move($0)?.name },
                                    searchable: true)
                    OptionalNumberRow(title: "Level at Least", value: $filter.minLevel)
                    OptionalNumberRow(title: "Level at Most", value: $filter.maxLevel)
                    Picker("Perfect IVs", selection: $filter.perfectIVs) {
                        Text("Any").tag(Int?.none)
                        ForEach(1..<7) { Text($0 == 6 ? "6" : "\($0) or More").tag(Optional($0)) }
                    }
                }
                Section("Collector Details") {
                    MultiSelectLink(title: "Marks", selection: $filter.marks,
                                    groups: [("", [(CollectionFilter.notSet, "None")] + Ribbons.shared.marks.map { ($0.id, $0.name) })], searchable: true)
                    MultiSelectLink(title: "Ribbons", selection: $filter.ribbons,
                                    groups: [("", [(CollectionFilter.notSet, "None")])]
                                        + Dictionary(grouping: Ribbons.shared.ribbons, by: \.generation).sorted { $0.key > $1.key }
                                        .map { ("Generation \($0.key)", $0.value.map { ($0.id, $0.name) }) }, searchable: true)
                    MultiSelectLink(title: "Tera Type", selection: $filter.teraTypes,
                                    groups: [("", [(CollectionFilter.notSet, "Not Set")] + CollectorDetails.teraTypes.map { ($0, PokemonType.name($0)) })])
                    MultiSelectLink(title: "Size", selection: $filter.sizes,
                                    groups: [("", [(CollectionFilter.notSet, "Not Set")] + CollectorDetails.sizes.map { ($0, $0) })])
                    Toggle("Alpha", isOn: $filter.isAlpha)
                }
                Section("Date") {
                    OptionalDateRow(title: "From", date: $filter.dateFrom)
                    OptionalDateRow(title: "To", date: $filter.dateTo)
                }
                if mode.isShiny {
                    Section("Encounters") {
                        OptionalNumberRow(title: "At Least", value: $filter.minEncounters)
                        OptionalNumberRow(title: "At Most", value: $filter.maxEncounters)
                    }
                    Section("Hunt Time in Minutes") {
                        OptionalNumberRow(title: "At Least", value: $filter.minMinutes)
                        OptionalNumberRow(title: "At Most", value: $filter.maxMinutes)
                    }
                }
            }
            .keyboardDismissable()
            .themed()
            .pageTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset All") { filter = CollectionFilter() }.disabled(filter.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .alert("Save Filter", isPresented: $naming) {
                TextField("Name", text: $newName)
                Button("Save") {
                    let name = newName.trimmingCharacters(in: .whitespaces)
                    guard !name.isEmpty else { return }
                    savedRaw = FilterStore.encode(saved + [SavedFilter(name: name, filter: filter)])
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    /// The abilities, items or moves your catches have, by name, with the chosen ones.
    private static func used(_ ids: [Int], _ chosen: Set<String>, none: String? = nil, name: (Int) -> String?) -> [(String, [(String, String)])] {
        let all = Set(ids).union(chosen.compactMap { Int($0) })
        let rows = all.map { (String($0), name($0) ?? "#\($0)") }.sorted { $0.1 < $1.1 }
        return [("", (none.map { [(CollectionFilter.notSet, $0)] } ?? []) + rows)]
    }

    static var gameGroups: [(String, [(String, String)])] {
        Game.byGeneration.map { ("Generation \($0.generation)", $0.games.map { ($0.rawValue, $0.name) }) }
    }
}

/// The filter button of the collection and of a save file.
struct FilterButton: View {
    let active: Int
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Label(active > 0 ? "Filter (\(active))" : "Filter",
                  systemImage: active > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }
}

/// A row that opens a checklist; shows how many are chosen.
struct MultiSelectLink: View {
    let title: String
    @Binding var selection: Set<String>
    let groups: [(String, [(String, String)])]
    /// Shown as "all of" (flags) rather than "any of".
    var matchAll = false
    /// For long lists.
    var searchable = false
    @State private var search = ""

    var body: some View {
        NavigationLink {
            let list = List {
                Section {
                    Button("Clear") { selection = [] }.disabled(selection.isEmpty)
                }
                ForEach(groups, id: \.0) { group in
                    Section(group.0) {
                        ForEach(group.1.filter { search.isEmpty || $0.1.matchesSearch(search) }, id: \.0) { option in
                            Button {
                                if selection.contains(option.0) { selection.remove(option.0) }
                                else { selection.insert(option.0) }
                            } label: {
                                HStack {
                                    (Game(rawValue: option.0)?.nameText ?? Text(option.1).foregroundStyle(Color.primary))
                                    Spacer()
                                    if title == "Nature" { Nature.named(option.0)?.effectText }
                                    if selection.contains(option.0) {
                                        Image(systemName: "checkmark").foregroundStyle(.tint)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .themed()
            .pageTitle(title)
            if searchable { list.searchable(text: $search, prompt: title) } else { list }
        } label: {
            LabeledContent(title) { Game.coloredName(summary) }
        }
    }

    private var summary: String {
        let names = groups.flatMap(\.1).filter { selection.contains($0.0) }.map(\.1)
        switch names.count {
        case 0: return matchAll ? "None" : "Any"
        case 1: return names[0]
        default: return "\(names.count) chosen"
        }
    }
}

struct OptionalDateRow: View {
    let title: String
    @Binding var date: Date?

    var body: some View {
        Toggle(title, isOn: Binding(get: { date != nil }, set: { date = $0 ? (date ?? Date()) : nil }))
        if let value = date {
            DatePicker(title, selection: Binding(get: { value }, set: { date = $0 }), displayedComponents: .date)
                .labelsHidden()
        }
    }
}

struct OptionalNumberRow: View {
    let title: String
    @Binding var value: Int?

    var body: some View {
        LabeledContent(title) {
            TextField("Any", value: $value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
        }
    }
}

enum PokemonType {
    static let all = ["normal", "fire", "water", "grass", "electric", "ice", "fighting", "poison", "ground",
                      "flying", "psychic", "bug", "rock", "ghost", "dragon", "dark", "steel", "fairy"]
    static func name(_ id: String) -> String { id.prefix(1).uppercased() + id.dropFirst() }
}
