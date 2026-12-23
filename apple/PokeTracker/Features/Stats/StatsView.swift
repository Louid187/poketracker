import SwiftData
import SwiftUI

enum StatsRoute: Hashable { case today, calendar, achievements, goals }

/// The pages opened from Stats.
private struct StatsDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content
            .navigationDestination(for: StatsRoute.self) { route in
                switch route {
                case .today: DoneTodayView()
                case .calendar: HuntingCalendarView()
                case .achievements: AchievementsView()
                case .goals: GoalsView()
                }
            }
            .navigationDestination(for: CompletionGoal.self) { GoalView(goal: $0) }
            .navigationDestination(for: PokemonEntry.self) { PokemonPageView(entry: $0) }
            .navigationDestination(for: PokemonRoute.self) { PokemonPageView(entry: $0.entry, profileID: $0.profileID) }
            .factDestinations()
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
    }
}

struct StatsView: View {
    @Query private var records: [CaughtRecord]
    @Query private var hunts: [Hunt]
    @AppStorage(RandomShinyGames.storageKey) private var excludedRaw = ""
    @AppStorage(CompletionGoal.pinsKey) private var pinsRaw = ""
    @State private var showingRecap = false
    @State private var path = NavigationPath()

    var body: some View {
        let s = ShinyStats(records: records.filter(\.isShiny), hunts: hunts,
                           randomShinyExcluded: RandomShinyGames.excluded(from: excludedRaw))
        let normal = Set(records.filter { !$0.isShiny }.map(\.currentPokemonID)).count
        PaneStack(tab: .stats, path: $path, destinations: StatsDestinations()) {
            List {
                Section {
                    PaneLink(value: StatsRoute.today)  { Label("Done Today", systemImage: "checkmark.seal") }
                    PaneLink(value: StatsRoute.calendar)  { Label("Hunting Calendar", systemImage: "calendar") }
                    PaneLink(value: StatsRoute.achievements)  { Label("Achievements", systemImage: "medal") }
                    PaneLink(value: StatsRoute.goals)  { Label("Goals", systemImage: "target") }
                }
                let pinned = CompletionGoal.pins(pinsRaw).compactMap(CompletionGoal.find)
                if !pinned.isEmpty {
                    Section("Goals") {
                        ForEach(pinned) { goal in PaneLink(value: goal) { GoalRow(goal: goal, records: records, showsKind: true) } }
                    }
                }
                Section {
                    LabeledContent("Shinies", value: Format.number(s.totalShinies))
                    LabeledContent("Phases", value: Format.number(s.phases))
                    LabeledContent("Unique Pokémon", value: Format.number(s.uniquePokemon))
                    LabeledContent("Active Hunts", value: Format.number(s.activeHunts))
                }
                Section("Normal Collection") {
                    LabeledContent("Pokémon Caught", value: "\(Format.number(normal)) / \(Format.number(Pokedex.shared.entries.count))")
                }
                Section("Encounters") {
                    LabeledContent("Total", value: Format.number(s.totalEncounters))
                    if let avg = s.averageEncounters {
                        LabeledContent("Average per Shiny", value: Format.number(avg))
                    }
                    LabeledContent("Time Hunted", value: Format.duration(s.totalSeconds))
                    if let luck = Luck.average(records) {
                        LabeledContent("Luck", value: Luck.label(luck))
                    }
                    if let avg = s.averageSeconds {
                        LabeledContent("Average Hunt Time", value: Format.duration(avg))
                    }
                }
                if let luckiest = s.luckiest, let unluckiest = s.unluckiest {
                    Section("Records") {
                        PaneLink(value: luckiest) { recordRow("Luckiest", luckiest) }
                        PaneLink(value: unluckiest) { recordRow("Longest", unluckiest) }
                    }
                }
                if !s.byGame.isEmpty {
                    Section("By Game") {
                        ForEach(s.byGame, id: \.0) { g in
                            link(g.0.name, ShinyStats.filter(game: g.0)) {
                                LabeledContent { Text(Format.number(g.1)).foregroundStyle(.secondary) } label: {
                                    HStack(spacing: 10) {
                                        GameImage(game: g.0).frame(width: 32, height: 32)
                                        g.0.nameText
                                    }
                                }
                            }
                        }
                    }
                }
                if !s.byLocation.isEmpty {
                    Section("Where They Are Now") {
                        ForEach(s.byLocation, id: \.0) { place in
                            link(place.0, s.filter(location: place.0)) {
                                LabeledContent { Text(Format.number(place.1)).foregroundStyle(.secondary) } label: { Game.coloredName(place.0) }
                            }
                        }
                    }
                }
                if !s.byMethod.isEmpty {
                    Section("By Method") {
                        ForEach(s.byMethod, id: \.0) { m in
                            link(m.0, s.filter(method: m.0)) { LabeledContent(m.0) { Text(Format.number(m.1)).foregroundStyle(.secondary) } }
                        }
                    }
                }
            }
            .themed()
            .pageTitle("Stats")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingRecap = true } label: { Label("Year in Shinies", systemImage: "sparkles.rectangle.stack") }
                }
            }
            .appSheet(isPresented: $showingRecap) { YearRecapView() }
        }
    }

    /// Opens the shiny collection with the filter.
    private func link(_ title: String, _ filter: CollectionFilter, @ViewBuilder label: () -> some View) -> some View {
        Button { AppRouter.shared.visit = AppRouter.Visit(title: title, filter: filter) } label: {
            HStack(spacing: 12) {
                label()
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .rowButton()
        .foregroundStyle(.primary)
    }

    private func recordRow(_ title: String, _ r: CaughtRecord) -> some View {
        HStack(spacing: 12) {
            SpriteView(id: r.pokemonID).frame(width: 44, height: 44)
            VStack(alignment: .leading) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(r.pokemonName)
            }
            Spacer()
            Text(Format.number(r.encounters)).monospacedDigit()
        }
    }
}

/// Shiny statistics, computed from shiny records and hunts.
struct ShinyStats {
    let totalShinies: Int
    let phases: Int
    let uniquePokemon: Int
    let activeHunts: Int
    let totalEncounters: Int
    let averageEncounters: Int?
    let totalSeconds: Double
    /// Average time per shiny, over shinies with a known hunt time.
    let averageSeconds: Double?
    let luckiest: CaughtRecord?
    let unluckiest: CaughtRecord?
    let byGame: [(Game, Int)]
    let byMethod: [(String, Int)]
    /// Shinies per current place; empty while none has been moved.
    let byLocation: [(String, Int)]
    private let records: [CaughtRecord]
    /// The shinies By Method counts.
    private let methodRecords: [CaughtRecord]

    /// `randomShinyExcluded`: games whose chance finds are left out of By Method.
    init(records: [CaughtRecord], hunts: [Hunt], randomShinyExcluded: Set<Game> = []) {
        self.records = records
        totalShinies = records.count
        phases = records.filter(\.isPhase).count
        uniquePokemon = Set(records.map(\.currentPokemonID)).count
        activeHunts = hunts.filter(\.isActive).count

        // Encounters: every hunt's count, plus shinies added by hand or left from a deleted hunt.
        let known = Set(hunts.map(\.id))
        let manual = records.filter { r in !(r.huntID.map(known.contains) ?? false) }
        totalEncounters = hunts.reduce(0) { $0 + $1.encounters } + manual.filter { !$0.isChance }.reduce(0) { $0 + $1.encounters }
        totalSeconds = hunts.reduce(0) { $0 + $1.elapsed() } + manual.reduce(0) { $0 + ($1.knownDuration ?? 0) }

        let counted = records.filter { $0.encounters > 0 && !$0.isChance }
        let timed = records.compactMap(\.knownDuration)
        averageSeconds = timed.isEmpty ? nil : timed.reduce(0, +) / Double(timed.count)
        averageEncounters = counted.isEmpty ? nil : counted.reduce(0) { $0 + $1.encounters } / counted.count
        luckiest = counted.min { $0.encounters < $1.encounters }
        unluckiest = counted.max { $0.encounters < $1.encounters }

        byGame = Dictionary(grouping: records, by: \.game)
            .map { ($0.key, $0.value.count) }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.name < $1.0.name }
        byLocation = !records.contains(where: { $0.currentlyIn != nil }) ? [] :
            Dictionary(grouping: records, by: { $0.location.name })
            .map { ($0.key, $0.value.count) }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
        methodRecords = records.filter { !($0.isChance && randomShinyExcluded.contains($0.game)) }
        byMethod = Dictionary(grouping: methodRecords.compactMap(\.methodName), by: { $0 })
            .map { ($0.key, $0.value.count) }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
    }
    // MARK: The collection filter of a row

    static func filter(game: Game) -> CollectionFilter {
        var f = CollectionFilter()
        f.caughtIn = [game.rawValue]
        return f
    }

    func filter(location name: String) -> CollectionFilter {
        var f = CollectionFilter()
        f.currentlyIn = Set(records.map(\.location).filter { $0.name == name }.map(\.raw))
        return f
    }

    func filter(method name: String) -> CollectionFilter {
        let mine = methodRecords.filter { $0.methodName == name }
        var f = CollectionFilter()
        f.methods = Set(mine.map { $0.methodRaw ?? CollectionFilter.noMethod })
        f.foundBy = mine.allSatisfy(\.isChance) ? .chance : .hunt
        // Some methods have another name in other games, and some games are left out here.
        if records.filter(f.matches).count != mine.count { f.caughtIn = Set(mine.map(\.gameRaw)) }
        return f
    }
}
