import SwiftData
import SwiftUI

enum StatsRoute: Hashable { case today, calendar, achievements, goals, luck }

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
                case .luck: LuckRankingView()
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
    @AppStorage(StatsLayout.key) private var layoutRaw = ""
    @AppStorage(StatsTop.numberKey) private var topNumber = StatsTop.Number.shinies
    @AppStorage(StatsTop.pokemonKey) private var topFace = StatsTop.Face.latest
    @State private var editing = false
    @State private var drag = StatsDrag()
    @State private var width: CGFloat = 340
    @State private var showingRecap = false
    @State private var path = NavigationPath()

    var body: some View {
        let shinies = records.filter(\.isShiny)
        let s = ShinyStats(records: shinies, hunts: hunts, randomShinyExcluded: RandomShinyGames.excluded(from: excludedRaw))
        let pins = CompletionGoal.pins(pinsRaw)
        let data = StatsData(records: records, shinies: shinies, hunts: hunts, days: days, profiles: profiles, wishes: wishes, cards: cards,
                             stats: s, pinned: pins.lazy.compactMap(CompletionGoal.find).first)
        let layout = StatsLayout(raw: layoutRaw).with(pins: pins)
        PaneStack(tab: .stats, path: $path, destinations: StatsDestinations()) {
            OpenPage(title: "Stats", types: StatsLook.types, pullsSearch: !editing) {
                top(data)
            } content: {
                Color.clear.frame(height: 12)
                StatsGrid(spacing: editing ? 14 : 8) {
                    ForEach(layout.tiles.filter { editing || !data.isEmpty($0.kind) }) { tile in
                        Group {
                            if editing {
                                StatsEditTile(tile: tile, title: title(tile), width: width, layout: saved(layout), drag: drag) { remove(tile, layout) } content: {
                                    StatsTileView(tile: tile, data: data) {}
                                }
                            } else {
                                StatsTileView(tile: tile, data: data) { showingRecap = true }
                            }
                        }
                        .layoutValue(key: StatsGrid.Columns.self, value: tile.size.columns)
                    }
                }
                .overlay(alignment: .topLeading) {
                    StatsFloating(drag: drag) { id in
                        if let tile = layout.tiles.first(where: { $0.id == id }) { StatsTileView(tile: tile, data: data) {} }
                    }
                }
                .coordinateSpace(.named(StatsDrag.space))
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                if editing { more(layout) }
            } actions: {
                Button(editing ? "Done" : "Edit Stats", systemImage: editing ? "checkmark" : "pencil") {
                    withAnimation(.snappy) { editing.toggle(); drag.end() }
                }
            }
            .appSheet(isPresented: $showingRecap) { YearRecapView() }
            .onChange(of: AppRouter.shared.action, initial: true) {
                switch AppRouter.shared.take(.stats) {
                case .goals: path = NavigationPath([StatsRoute.goals])
                case .calendar: path = NavigationPath([StatsRoute.calendar])
                case .year: showingRecap = true
                default: break
                }
            }
        }
    }

    // MARK: Editing

    private func saved(_ layout: StatsLayout) -> Binding<StatsLayout> {
        Binding { layout } set: { layoutRaw = $0.raw }
    }

    private func title(_ tile: StatsLayout.Tile) -> String { tile.kind?.title ?? tile.goalID.flatMap(CompletionGoal.find)?.title ?? "" }

    private func remove(_ tile: StatsLayout.Tile, _ layout: StatsLayout) {
        withAnimation(.snappy) {
            // A goal's own tile is its pin.
            if let id = tile.goalID { pinsRaw = CompletionGoal.toggling(id, in: pinsRaw) }
            layoutRaw = StatsLayout(tiles: layout.tiles.filter { $0.id != tile.id }).raw
        }
    }

    @ViewBuilder private func more(_ layout: StatsLayout) -> some View {
        if !layout.missing.isEmpty {
            DexHeading(title: Text("Add"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                ForEach(layout.missing, id: \.self) { kind in
                    Button { withAnimation(.snappy) { layoutRaw = StatsLayout(tiles: layout.tiles + [.init(kind)]).raw } } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                            Image(systemName: kind.symbol).frame(width: 24)
                            Text(kind.title).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .font(.subheadline.bold()).padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                        .background(Color.box(0.1), in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(OpenRowStyle())
                }
            }
        }
        Button("Reset", role: .destructive) {
            withAnimation(.snappy) { layoutRaw = ""; topNumber = .shinies; topFace = .latest }
        }
        .font(.headline).frame(maxWidth: .infinity, minHeight: 44).padding(.top, 12)
        .disabled(layoutRaw.isEmpty && topNumber == .shinies && topFace == .latest)
    }

    // MARK: Top

    private func number(_ n: StatsTop.Number, _ d: StatsData) -> (value: String, title: String) {
        let s = d.stats
        switch n {
        case .shinies: return (Format.number(s.totalShinies), s.totalShinies == 1 ? "Shiny" : "Shinies")
        case .unique: return (Format.number(s.uniquePokemon), n.rawValue)
        case .encounters: return (Format.number(s.totalEncounters), n.rawValue)
        case .time: return (Format.duration(s.totalSeconds), n.rawValue)
        case .normal: return (Format.number(d.normalSpecies), n.rawValue)
        case .luck: return Luck.average(d.records).map(StatsLook.luck) ?? ("–", n.rawValue)
        }
    }

    private func top(_ d: StatsData) -> some View {
        let s = d.stats, big = number(topNumber, d)
        let face: CaughtRecord? = switch topFace {
        case .latest: d.shinies.filter { !$0.dateUnknown }.max { $0.date < $1.date } ?? d.shinies.last
        case .luckiest: s.luckiest
        case .longest: s.longest
        }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: -8) {
                    Text(big.value).font(.system(size: 104, weight: .black)).lineLimit(1).minimumScaleFactor(0.3)
                    Text(big.title).font(.title2.bold())
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    if let face {
                        PaneLink(value: face) { SpriteView(record: face).frame(width: 150, height: editing ? 104 : 140) }
                            .buttonStyle(OpenRowStyle())
                            .accessibilityLabel("\(topFace.rawValue), \(face.displayName)")
                            .allowsHitTesting(!editing)
                    }
                    if editing { change }
                }
            }
            HStack {
                // What is big doesn't stand here again.
                ForEach([StatsTop.Number.encounters, .time].map { $0 == topNumber ? .shinies : $0 }) { n in
                    TopNumber(value: number(n, d).value, title: number(n, d).title)
                }
                if let avg = s.averageEncounters { TopNumber(value: Format.number(avg), title: "Per Shiny") }
            }
        }
        .padding(.bottom, 34)
    }

    private var change: some View {
        Menu {
            Picker("Number", selection: $topNumber.animation(.snappy)) { ForEach(StatsTop.Number.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.inline)
            Picker("Pokémon", selection: $topFace.animation(.snappy)) { ForEach(StatsTop.Face.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.inline)
        } label: {
            Text("Change").font(.subheadline.bold()).foregroundStyle(.white)
                .padding(.horizontal, 14).frame(height: 36).background(.black.opacity(0.55), in: .capsule)
        }
        .buttonStyle(.plain)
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
    /// By their odds, not by their encounters.
    let luckiest: CaughtRecord?
    let unluckiest: CaughtRecord?
    let ranking: [(record: CaughtRecord, luck: Double)]
    /// The most encounters.
    let longest: CaughtRecord?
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
        ranking = Luck.ranking(counted)
        // Without known odds, fewer encounters are all there is to go by.
        luckiest = ranking.first?.record ?? counted.min { $0.encounters < $1.encounters }
        unluckiest = ranking.last.flatMap { $0.luck < 0.5 ? $0.record : nil }
        longest = counted.max { $0.encounters < $1.encounters }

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
