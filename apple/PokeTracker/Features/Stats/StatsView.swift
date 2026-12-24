import SwiftData
import SwiftUI

enum StatsRoute: Hashable { case today, calendar, achievements, goals }

/// The pages opened from Stats.
private struct StatsDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content
            .navigationDestination(for: StatsRoute.self) { route in
                switch route {
                case .today: HuntingCalendarView(today: true)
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
    @Query private var days: [HuntDay]
    @Query private var profiles: [GameProfile]
    @Query private var wishes: [Wish]
    @Query private var cards: [BingoCard]
    @AppStorage(RandomShinyGames.storageKey) private var excludedRaw = ""
    @AppStorage(CompletionGoal.pinsKey) private var pinsRaw = ""
    @State private var showingRecap = false
    @State private var path = NavigationPath()

    var body: some View {
        let shinies = records.filter(\.isShiny)
        let s = ShinyStats(records: shinies, hunts: hunts, randomShinyExcluded: RandomShinyGames.excluded(from: excludedRaw))
        let pinned = CompletionGoal.pins(pinsRaw).compactMap(CompletionGoal.find)
        PaneStack(tab: .stats, path: $path, destinations: StatsDestinations()) {
            OpenPage(title: "Stats", types: StatsLook.types) {
                top(s, latest: shinies.filter { !$0.dateUnknown }.max { $0.date < $1.date } ?? shinies.last)
            } content: {
                Color.clear.frame(height: 12)
                VStack(spacing: 8) {
                    tiles(pinned.first, shinies)
                    ForEach(pinned.dropFirst()) { GoalCard(goal: $0, records: records, showsKind: true) }
                    blocks(s)
                }
                .padding(.bottom, 8)
                if let luckiest = s.luckiest, let longest = s.unluckiest {
                    DexHeading(title: Text("Records"))
                    VStack(spacing: 8) { recordCard("Luckiest", luckiest); recordCard("Longest", longest) }.padding(.bottom, 8)
                }
                if !s.byGame.isEmpty {
                    DexHeading(title: Text("By Game"))
                    VStack(spacing: 0) {
                        ForEach(s.byGame, id: \.0) { g in
                            link(g.0.name, ShinyStats.filter(game: g.0)) {
                                HStack(spacing: 10) {
                                    GameImage(game: g.0).frame(width: 40, height: 40)
                                    bar(g.0.nameText, g.1, of: s.byGame[0].1, color: g.0.color)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 8)
                }
                if !s.byLocation.isEmpty {
                    DexHeading(title: Text("Where They Are Now"))
                    VStack(spacing: 0) {
                        ForEach(s.byLocation, id: \.0) { place in
                            link(place.0, s.filter(location: place.0)) {
                                bar(Game.coloredName(place.0), place.1, of: s.byLocation[0].1,
                                    color: Game.allCases.first { $0.name == place.0 }?.color ?? .ink)
                            }
                        }
                    }
                    .padding(.bottom, 8)
                }
                if !s.byMethod.isEmpty {
                    DexHeading(title: Text("By Method"))
                    VStack(spacing: 0) {
                        ForEach(s.byMethod, id: \.0) { m in
                            link(m.0, s.filter(method: m.0)) { bar(Text(m.0), m.1, of: s.byMethod[0].1, color: .yellow) }
                        }
                    }
                }
            } actions: {}
            .appSheet(isPresented: $showingRecap) { YearRecapView() }
        }
    }

    private func top(_ s: ShinyStats, latest: CaughtRecord?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: -8) {
                    Text(Format.number(s.totalShinies)).font(.system(size: 104, weight: .black)).lineLimit(1).minimumScaleFactor(0.4)
                    Text(s.totalShinies == 1 ? "Shiny" : "Shinies").font(.title2.bold())
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if let latest {
                    PaneLink(value: latest) { SpriteView(record: latest).frame(width: 150, height: 140) }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityLabel("Latest Shiny, \(latest.displayName)")
                }
            }
            HStack {
                TopNumber(value: Format.number(s.totalEncounters), title: "Encounters")
                TopNumber(value: Format.duration(s.totalSeconds), title: "Time Hunted")
                if let avg = s.averageEncounters { TopNumber(value: Format.number(avg), title: "Per Shiny") }
            }
        }
        .padding(.bottom, 34)
    }

    // MARK: Tiles

    @ViewBuilder private func tiles(_ goal: CompletionGoal?, _ shinies: [CaughtRecord]) -> some View {
        HStack(spacing: 8) {
            PaneLink(value: StatsRoute.today) {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    let day = DaySummary(day: timeline.date, days: days, hunts: hunts, records: records, now: timeline.date)
                    LiveTile(title: "Done Today", color: StatsLook.green) {
                        Text(Format.number(day.encounters)).font(.system(size: 38, weight: .black)).contentTransition(.numericText())
                        Text([day.encounters == 1 ? "Encounter" : "Encounters", day.seconds >= 60 ? Format.duration(day.seconds) : nil].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption.bold()).opacity(0.8)
                    }
                }
            }
            PaneLink(value: StatsRoute.achievements) {
                let list = Achievements.all(records: records, hunts: hunts, profiles: profiles, wishes: wishes, cards: cards)
                LiveTile(title: "Achievements", color: StatsLook.gold) {
                    HStack(spacing: -8) {
                        ForEach(list.sorted { $0.tier > $1.tier }.prefix(4)) { MedalView(achievement: $0, size: 44, showsProgress: false) }
                    }
                    Text("\(list.reduce(0) { $0 + $1.tier }) / \(list.reduce(0) { $0 + $1.goals.count })").font(.headline.monospacedDigit())
                }
            }
        }
        .buttonStyle(OpenRowStyle())
        PaneLink(value: StatsRoute.calendar) {
            LiveTile(title: "Hunting Calendar", color: StatsLook.gray, height: 138) { RecentDays(days: days, records: shinies) }
        }
        .buttonStyle(OpenRowStyle())
        HStack(spacing: 8) {
            PaneLink(value: StatsRoute.goals) {
                LiveTile(title: goal?.title ?? "Goals", color: StatsLook.purple) {
                    if let goal {
                        let items = goal.items(records), done = items.count(where: \.done)
                        Text("\(Format.number(done)) / \(Format.number(items.count))").font(.title.weight(.black).monospacedDigit())
                        OpenBar(share: Double(done) / Double(max(items.count, 1)), color: goal.shiny ? Color.gold : .green)
                    } else {
                        Image(systemName: "target").font(.system(size: 40, weight: .bold))
                    }
                }
            }
            let year = YearRecap.years(records).first
            Button { showingRecap = true } label: {
                LiveTile(title: "Year in Shinies", color: StatsLook.blue) {
                    if let year {
                        let found = YearRecap(year: year, records: records).shinies
                        HStack(spacing: -10) { ForEach(found.suffix(4).reversed()) { SpriteView(record: $0).frame(width: 46, height: 46) } }
                        Text("\(Format.number(found.count)) in \(String(year))").font(.headline)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 40, weight: .bold))
                    }
                }
            }
        }
        .buttonStyle(OpenRowStyle())
    }

    private func blocks(_ s: ShinyStats) -> some View {
        let normal = Set(records.filter { !$0.isShiny }.map(\.currentPokemonID)).count
        var list = [("Unique Shinies", Format.number(s.uniquePokemon)), (s.phases == 1 ? "Phase" : "Phases", Format.number(s.phases)),
                    (s.activeHunts == 1 ? "Active Hunt" : "Active Hunts", Format.number(s.activeHunts))]
        if let luck = Luck.average(records).map(StatsLook.luck) { list.append((luck.title, luck.value)) }
        if let avg = s.averageSeconds { list.append(("Average Hunt", Format.duration(avg))) }
        list.append(("Normal", "\(Format.number(normal)) / \(Format.number(Pokedex.shared.entries.count))"))
        // Without some of them the rest still fills its rows.
        let columns = list.count == 4 ? 2 : 3
        return VStack(spacing: 8) {
            ForEach(Array(stride(from: 0, to: list.count, by: columns)), id: \.self) { i in
                HStack(spacing: 8) { ForEach(list[i..<min(i + columns, list.count)], id: \.0) { OpenBlock(value: $0.1, title: $0.0) } }
            }
        }
    }

    // MARK: Rows

    private func bar(_ name: Text, _ count: Int, of most: Int, color: Color) -> some View {
        VStack(spacing: 5) {
            HStack {
                name.font(.headline).lineLimit(1)
                Spacer(minLength: 8)
                Text(Format.number(count)).font(.headline.monospacedDigit())
            }
            OpenBar(share: Double(count) / Double(max(most, 1)), color: color)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    /// Opens the shiny collection with the filter.
    private func link(_ title: String, _ filter: CollectionFilter, @ViewBuilder label: () -> some View) -> some View {
        Button { AppRouter.shared.visit = AppRouter.Visit(title: title, filter: filter) } label: { label() }
            .buttonStyle(OpenRowStyle())
    }

    private func recordCard(_ title: String, _ r: CaughtRecord) -> some View {
        PaneLink(value: r) {
            PokemonFactCard(title, record: r, value: Format.number(r.encounters), unit: r.encounters == 1 ? "Encounter" : "Encounters")
        }
        .buttonStyle(OpenRowStyle())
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
