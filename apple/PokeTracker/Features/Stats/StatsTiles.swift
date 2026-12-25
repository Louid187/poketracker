import SwiftData
import SwiftUI

/// Everything the tiles count.
struct StatsData {
    let records: [CaughtRecord]
    let shinies: [CaughtRecord]
    let hunts: [Hunt]
    let days: [HuntDay]
    let profiles: [GameProfile]
    let wishes: [Wish]
    let cards: [BingoCard]
    let stats: ShinyStats
    let pinned: CompletionGoal?

    var normalSpecies: Int { Set(records.filter { !$0.isShiny }.map(\.currentPokemonID)).count }

    /// Nothing to show yet; the tile only stands there while editing.
    func isEmpty(_ kind: StatsLayout.Kind?) -> Bool {
        switch kind {
        case .luck: Luck.average(records) == nil
        case .average: stats.averageSeconds == nil
        case .luckiest, .longest: stats.longest == nil
        case .unluckiest: stats.unluckiest == nil
        case .ranking: stats.ranking.isEmpty
        case .places: stats.byLocation.isEmpty
        case .games, .methods, .balls, .types: rows(kind!).isEmpty
        default: false
        }
    }

    struct Row: Identifiable {
        let id: String
        let name: Text
        let count: Int
        let color: Color
        var game: Game?
        var ball: Ball?
        let title: String
        let filter: CollectionFilter
    }

    func rows(_ kind: StatsLayout.Kind) -> [Row] {
        switch kind {
        case .games:
            return stats.byGame.map { Row(id: $0.0.rawValue, name: $0.0.nameText, count: $0.1, color: $0.0.color, game: $0.0, title: $0.0.name, filter: ShinyStats.filter(game: $0.0)) }
        case .places:
            return stats.byLocation.map { p in
                Row(id: p.0, name: Game.coloredName(p.0), count: p.1, color: Game.allCases.first { $0.name == p.0 }?.color ?? .ink, title: p.0, filter: stats.filter(location: p.0))
            }
        case .methods:
            return stats.byMethod.map { Row(id: $0.0, name: Text($0.0), count: $0.1, color: .yellow, title: $0.0, filter: stats.filter(method: $0.0)) }
        case .balls:
            return ShinyStats.byBall(shinies).map { b in
                var f = CollectionFilter()
                f.balls = [b.0]
                return Row(id: b.0, name: Text(Ball.name(b.0)), count: b.1, color: .red, ball: Ball.named(b.0), title: Ball.name(b.0), filter: f)
            }
        case .types:
            return ShinyStats.byType(shinies).map { t in
                var f = CollectionFilter()
                f.types = [t.0]
                return Row(id: t.0, name: Text(Terms.type(t.0)), count: t.1, color: PokemonType.color(t.0), title: t.0.capitalized, filter: f)
            }
        default: return []
        }
    }
}

extension ShinyStats {
    private static func counted(_ keys: [String]) -> [(String, Int)] {
        Dictionary(grouping: keys, by: { $0 }).map { ($0.key, $0.value.count) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
    }
    /// Shinies per ball, by the ball's id; those without one are left out.
    static func byBall(_ shinies: [CaughtRecord]) -> [(String, Int)] { counted(shinies.compactMap(\.ballRaw)) }
    /// Shinies per type; two types count for both.
    static func byType(_ shinies: [CaughtRecord], pokedex: Pokedex = .shared) -> [(String, Int)] {
        counted(shinies.flatMap { pokedex.entry($0.currentPokemonID)?.types ?? [] })
    }
}

/// Six columns; every tile takes as many as its size says, and a row is as tall as its tallest tile.
struct StatsGrid: Layout {
    struct Columns: LayoutValueKey { static let defaultValue = 6 }
    var spacing: CGFloat = 8

    private func rows(_ subviews: Subviews, _ width: CGFloat) -> [(range: Range<Int>, widths: [CGFloat], height: CGFloat)] {
        let unit = (width - spacing * 5) / 6
        return StatsLayout.rows(subviews.map { $0[Columns.self] }).map { range in
            let widths = range.map { i in let c = CGFloat(subviews[i][Columns.self]); return max(0, unit * c + spacing * (c - 1)) }
            let height = zip(range, widths).map { subviews[$0].sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
            return (range, widths, height)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 340, height: 0)).width
        let all = rows(subviews, width)
        return CGSize(width: width, height: all.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(all.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, bounds.width) {
            var x = bounds.minX
            for (i, w) in zip(row.range, row.widths) {
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: w, height: row.height))
                x += w + spacing
            }
            y += row.height + spacing
        }
    }
}

/// The frame of a tile: its name, then what it shows.
private struct StatsBox<Content: View, Fill: View>: View {
    let title: String
    let minHeight: CGFloat
    @ViewBuilder let content: Content
    @ViewBuilder let fill: Fill

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.bold()).opacity(0.85)
            Spacer(minLength: 0)
            content
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(Color.ink)
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .leading)
        .background { fill }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
    }
}

extension StatsBox where Fill == ColorFill {
    init(_ title: String, _ color: Color, _ minHeight: CGFloat, @ViewBuilder content: () -> Content) {
        self.init(title: title, minHeight: minHeight, content: content) { ColorFill(color: color) }
    }
}

/// One tile of the Stats page in its size.
struct StatsTileView: View {
    let tile: StatsLayout.Tile
    let data: StatsData
    let recap: () -> Void

    private var size: StatsLayout.Size { tile.size }
    private var height: CGFloat { size == .small ? 92 : size == .large ? 210 : 126 }

    var body: some View {
        Group {
            switch tile.kind {
            case .today: PaneLink(value: StatsRoute.today) { today }
            case .achievements: PaneLink(value: StatsRoute.achievements) { achievements }
            case .calendar: PaneLink(value: StatsRoute.calendar) { calendar }
            case .goals: PaneLink(value: StatsRoute.goals) { goal(data.pinned) }
            case .year: Button(action: recap) { year }
            case .luckiest: record("Luckiest", data.stats.luckiest, byLuck: true)
            case .longest: record("Longest", data.stats.longest)
            case .unluckiest: record("Unluckiest", data.stats.unluckiest, byLuck: true)
            case .ranking: PaneLink(value: StatsRoute.luck) { ranking }
            case .games, .places, .methods, .balls, .types: list(tile.kind!)
            case .unique, .phases, .active, .luck, .average, .normal: number(tile.kind!)
            case nil:
                if let g = tile.goalID.flatMap(CompletionGoal.find) {
                    if size == .wide { GoalCard(goal: g, records: data.records, showsKind: true) } else { PaneLink(value: g) { goal(g) } }
                }
            }
        }
        .buttonStyle(OpenRowStyle())
    }

    private func big(_ text: String, _ points: CGFloat = 38) -> some View {
        Text(text).font(.system(size: size == .small ? 28 : points, weight: .black)).monospacedDigit().contentTransition(.numericText())
    }

    // MARK: Pages

    private var today: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let day = DaySummary(day: timeline.date, days: data.days, hunts: data.hunts, records: data.records, now: timeline.date)
            StatsBox("Done Today", StatsLook.green, height) {
                if size < .wide {
                    big(Format.number(day.encounters))
                    Text([day.encounters == 1 ? "Encounter" : "Encounters", size == .half && day.seconds >= 60 ? Format.duration(day.seconds) : nil]
                        .compactMap { $0 }.joined(separator: " · ")).font(.caption.bold()).opacity(0.8)
                } else {
                    HStack {
                        TopNumber(value: Format.number(day.encounters), title: "Encounters")
                        TopNumber(value: Format.duration(day.seconds), title: "Time")
                        TopNumber(value: Format.number(day.shinies.count), title: day.shinies.count == 1 ? "Shiny" : "Shinies")
                        TopNumber(value: Format.number(day.caught.count), title: "Caught")
                    }
                    if size == .large {
                        ForEach(day.rows.sorted { $0.encounters > $1.encounters }.prefix(4)) { r in
                            HStack(spacing: 10) {
                                SpriteView(id: r.pokemonID, shiny: true).frame(width: 40, height: 40)
                                Text(r.title).font(.headline)
                                Spacer(minLength: 8)
                                Text(Format.number(r.encounters)).font(.headline.monospacedDigit())
                            }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var achievements: some View {
        let list = Achievements.all(records: data.records, hunts: data.hunts, profiles: data.profiles, wishes: data.wishes, cards: data.cards)
        let count = "\(list.reduce(0) { $0 + $1.tier }) / \(list.reduce(0) { $0 + $1.goals.count })"
        return StatsBox("Achievements", StatsLook.gold, height) {
            if size == .small {
                Text(count).font(.title3.weight(.black).monospacedDigit())
            } else {
                HStack(spacing: size == .half ? -8 : 0) {
                    ForEach(Array(list.sorted { $0.tier > $1.tier }.prefix(size == .half ? 4 : 7).enumerated()), id: \.element.id) { i, a in
                        if i > 0 && size != .half { Spacer(minLength: 0) }
                        MedalView(achievement: a, size: 44, showsProgress: false)
                    }
                }
                Text(count).font(.headline.monospacedDigit())
            }
            if size == .large {
                ForEach(Achievements.nextUp(list).prefix(3)) { a in
                    HStack(spacing: 10) {
                        MedalView(achievement: a, size: 38, showsProgress: false)
                        VStack(spacing: 4) {
                            HStack { Text(a.title).font(.subheadline.bold()); Spacer(minLength: 8); Text(a.status).font(.caption.bold()).opacity(0.8) }
                            OpenBar(share: a.progress, color: .ink)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var calendar: some View {
        StatsBox("Hunting Calendar", StatsLook.gray, size == .wide ? 138 : height) {
            RecentDays(days: data.days, records: data.shinies, weeks: size == .small ? 6 : size == .half ? 9 : 20)
                .frame(height: size == .small ? 46 : size == .large ? 128 : 84)
            if size == .large {
                let from = HuntDay.key(RecentDays.start()), mine = data.days.filter { $0.day >= from && $0.encounters > 0 }
                HStack {
                    TopNumber(value: Format.number(Set(mine.map(\.day)).count), title: "Days")
                    TopNumber(value: Format.number(mine.reduce(0) { $0 + $1.encounters }), title: "Encounters")
                    TopNumber(value: Format.number(data.shinies.count { !$0.dateUnknown && $0.date >= RecentDays.start() }), title: "Shinies")
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func goal(_ g: CompletionGoal?) -> some View {
        StatsBox(g?.title ?? "Goals", StatsLook.purple, height) {
            if let g {
                let items = g.items(data.records), done = items.count(where: \.done)
                if size >= .wide {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                        ForEach(CompletionGoal.faces(items, size == .large ? 21 : 7)) {
                            SpriteView(id: $0.sprite ?? 0, shiny: g.shiny).frame(height: 40).opacity($0.done ? 1 : 0.4)
                        }
                    }
                }
                Text("\(Format.number(done)) / \(Format.number(items.count))").font((size == .small ? Font.title3 : .title).weight(.black).monospacedDigit())
                OpenBar(share: Double(done) / Double(max(items.count, 1)), color: g.shiny ? Color.gold : .green)
            } else {
                Image(systemName: "target").font(.system(size: size == .small ? 28 : 40, weight: .bold))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var year: some View {
        StatsBox("Year in Shinies", StatsLook.blue, height) {
            if let year = YearRecap.years(data.records).first {
                let recap = YearRecap(year: year, records: data.records), found = recap.shinies
                if size == .small {
                    big(Format.number(found.count))
                    Text(String(year)).font(.caption.bold()).opacity(0.8)
                } else {
                    if size == .large {
                        let months = recap.perMonth(), most = max(months.max() ?? 1, 1)
                        HStack(alignment: .bottom, spacing: 6) {
                            ForEach(0..<12, id: \.self) { m in
                                VStack(spacing: 3) {
                                    RoundedRectangle(cornerRadius: 4).fill(months[m] > 0 ? Color.gold : Color.track(0.15)).frame(height: max(4, 80 * CGFloat(months[m]) / CGFloat(most)))
                                    Text(Calendar.current.veryShortStandaloneMonthSymbols[m]).font(.caption2.bold()).opacity(0.8)
                                }
                            }
                        }
                        .frame(height: 98, alignment: .bottom)
                    }
                    HStack(spacing: size == .half ? -10 : 0) {
                        ForEach(found.suffix(size == .half ? 4 : 7).reversed()) { SpriteView(record: $0).frame(width: 46, height: 46) }
                    }
                    Text("\(Format.number(found.count)) in \(String(year))").font(.headline)
                }
            } else {
                Image(systemName: "sparkles").font(.system(size: size == .small ? 28 : 40, weight: .bold))
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Numbers

    private func number(_ kind: StatsLayout.Kind) -> some View {
        let s = data.stats
        var title = kind.title, value: String
        switch kind {
        case .unique: value = Format.number(s.uniquePokemon)
        case .phases: value = Format.number(s.phases); if s.phases == 1 { title = "Phase" }
        case .active: value = Format.number(s.activeHunts); if s.activeHunts == 1 { title = "Active Hunt" }
        case .luck: if let l = Luck.average(data.records).map(StatsLook.luck) { value = l.value; title = l.title } else { value = "–" }
        case .average: value = s.averageSeconds.map(Format.duration) ?? "–"
        default: value = "\(Format.number(data.normalSpecies)) / \(Format.number(Pokedex.shared.entries.count))"
        }
        return VStack(spacing: 2) {
            Text(value).font(size == .small ? .title3.bold().monospacedDigit() : .system(size: 38, weight: .black)).contentTransition(.numericText())
            Text(title).font(size == .small ? .caption : .subheadline.bold()).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .padding(.vertical, 11).padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: size == .small ? 62 : 96, maxHeight: .infinity)
        .background(Color.box(0.09), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value), \(title)")
    }

    // MARK: Records

    @ViewBuilder private func record(_ title: String, _ r: CaughtRecord?, byLuck: Bool = false) -> some View {
        if let r {
            let count = r.encounters == 1 ? "Encounter" : "Encounters", rare = byLuck ? Luck.oneIn(r) : nil
            let value = rare ?? Format.number(r.encounters), unit = rare == nil ? count : "\(Format.number(r.encounters)) at \(r.oddsLabel)"
            PaneLink(value: r) {
                if size == .wide {
                    PokemonFactCard(title, record: r, value: value, unit: unit)
                } else {
                    StatsBox(title: title, minHeight: height) {
                        switch size {
                        case .small:
                            SpriteView(record: r).frame(width: 40, height: 40)
                            Text(value).font(.headline.monospacedDigit())
                        case .half:
                            HStack(spacing: 6) {
                                SpriteView(record: r).frame(width: 62, height: 62)
                                VStack(alignment: .leading, spacing: 0) { big(value, 28); Text(unit).font(.caption.bold()).opacity(0.8) }
                            }
                            Text(r.displayName).font(.headline)
                        default:
                            HStack(spacing: 14) {
                                SpriteView(record: r).frame(width: 140, height: 130)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.displayName).font(.title2.bold())
                                    big(value, 44)
                                    Text(unit).font(.caption.bold()).opacity(0.8)
                                    Text(r.game.name).font(.subheadline.bold()).opacity(0.8)
                                }
                            }
                        }
                    } fill: { TypeFill(pokemonID: r.pokemonID) }
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            StatsBox(title, StatsLook.gray, size == .wide ? 70 : height) { Text("–").font(.title.bold()) }
        }
    }

    private var ranking: some View {
        StatsBox("Luck Ranking", StatsLook.gray, height) {
            let list = data.stats.ranking
            if list.isEmpty { Text("–").font(.title.bold()) }
            ForEach(Array(list.prefix(size == .small ? 1 : size == .half ? 2 : size == .wide ? 3 : 8).enumerated()), id: \.element.record.id) { i, r in
                if size == .small {
                    SpriteView(record: r.record).frame(width: 40, height: 40)
                    Text(Luck.chance(r.record) ?? "").font(.headline.monospacedDigit())
                } else {
                    LuckRow(place: i + 1, record: r.record, compact: size == .half)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Lists

    private func list(_ kind: StatsLayout.Kind) -> some View {
        let rows = data.rows(kind), most = rows.first?.count ?? 1
        return StatsBox(kind.title, StatsLook.gray, size == .large ? 0 : height) {
            if rows.isEmpty { Text("–").font(.title.bold()) }
            VStack(spacing: size == .large ? 0 : 5) {
                ForEach(rows.prefix(size == .small ? 1 : size == .half ? 2 : size == .wide ? 3 : rows.count)) { r in
                    Button { AppRouter.shared.visit = AppRouter.Visit(title: r.title, filter: r.filter) } label: { row(r, most) }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    @ViewBuilder private func row(_ r: StatsData.Row, _ most: Int) -> some View {
        let bar = OpenBar(share: Double(r.count) / Double(max(most, 1)), color: r.color, height: size == .large ? 8 : 6)
        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 0) { big(Format.number(r.count)); r.name.font(.caption.bold()) }.frame(maxWidth: .infinity, alignment: .leading)
        case .wide:
            HStack(spacing: 10) {
                r.name.font(.subheadline.bold()).frame(width: 120, alignment: .leading)
                bar
                Text(Format.number(r.count)).font(.subheadline.bold().monospacedDigit()).frame(minWidth: 26, alignment: .trailing)
            }
        default:
            HStack(spacing: 10) {
                if size == .large {
                    if let g = r.game { GameImage(game: g).frame(width: 40, height: 40) }
                    if let b = r.ball { BallImage(ball: b).frame(width: 30, height: 30) }
                }
                VStack(spacing: size == .large ? 5 : 3) {
                    HStack {
                        r.name.font(size == .large ? .headline : .subheadline.bold())
                        Spacer(minLength: 8)
                        Text(Format.number(r.count)).font((size == .large ? Font.headline : .subheadline.bold()).monospacedDigit())
                    }
                    bar
                }
            }
            .padding(.vertical, size == .large ? 6 : 0)
        }
    }
}

/// A shiny's place in the Luck Ranking, with the chance to have it by then.
struct LuckRow: View {
    let place: Int
    let record: CaughtRecord
    var compact = false
    var body: some View {
        HStack(spacing: 10) {
            if !compact { Text("\(place)").font(.headline.monospacedDigit()).opacity(0.6).frame(minWidth: 26, alignment: .trailing) }
            SpriteView(record: record).frame(width: compact ? 30 : 40, height: compact ? 30 : 40)
            VStack(alignment: .leading, spacing: 0) {
                Text(record.displayName).font(compact ? .subheadline.bold() : .headline)
                if !compact { Text("\(Format.number(record.encounters)) at \(record.oddsLabel)").font(.caption.bold()).opacity(0.7) }
            }
            Spacer(minLength: 6)
            Text(Luck.chance(record) ?? "").font((compact ? Font.subheadline.bold() : .headline).monospacedDigit()).layoutPriority(1)
        }
        .lineLimit(1).minimumScaleFactor(0.65)
    }
}

/// Every hunted shiny from the luckiest to the unluckiest.
struct LuckRankingView: View {
    @Query private var records: [CaughtRecord]
    var body: some View {
        let list = Luck.ranking(records)
        OpenPage(title: "Luck Ranking", types: StatsLook.types) {
            Text("Luck Ranking").font(.system(size: 42, weight: .black)).lineLimit(1).minimumScaleFactor(0.6).padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 10)
            LazyVStack(spacing: 2) {
                ForEach(Array(list.enumerated()), id: \.element.record.id) { i, r in
                    PaneLink(value: r.record) { LuckRow(place: i + 1, record: r.record).padding(.vertical, 6).contentShape(.rect) }
                        .buttonStyle(OpenRowStyle())
                }
            }
        } actions: { EmptyView() }
    }
}

// MARK: Editing

/// The tile being moved, and where the finger is on the page.
@MainActor @Observable final class StatsDrag {
    private(set) var id: String?
    private(set) var finger = CGPoint.zero
    /// Where the tile was touched.
    private(set) var grab = CGSize.zero
    static let space = "statsGrid"
    @ObservationIgnored var frames: [String: CGRect] = [:]
    @ObservationIgnored private var over: String?
    @ObservationIgnored private var lastMove = Date.distantPast

    func begin(_ id: String, at p: CGPoint) {
        guard let f = frames[id] else { return }
        finger = p
        grab = CGSize(width: p.x - f.minX, height: p.y - f.minY)
        over = nil
        self.id = id
    }

    /// The tile now under the finger; the dragged one takes its place.
    func target(at p: CGPoint) -> String? {
        finger = p
        // Tiles of different sizes would swap back and forth.
        guard let id, Date().timeIntervalSince(lastMove) > 0.25 else { return nil }
        let now = frames.first { $0.key != id && $0.value.contains(p) }?.key
        guard now != over else { return nil }
        over = now
        if now != nil { lastMove = Date() }
        return now
    }

    func shift(_ y: CGFloat) -> CGPoint { CGPoint(x: finger.x, y: finger.y + y) }
    func end() { id = nil; over = nil }
}

/// A tile while the page is edited: hold and drag it, the minus takes it away, the corner makes it bigger or smaller.
struct StatsEditTile<Content: View>: View {
    let tile: StatsLayout.Tile
    let title: String
    /// The width of the whole page.
    let width: CGFloat
    @Binding var layout: StatsLayout
    let drag: StatsDrag
    let remove: () -> Void
    @ViewBuilder let content: Content
    @State private var start: StatsLayout.Size?

    var body: some View {
        let moving = drag.id == tile.id
        content
            .allowsHitTesting(false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(moving ? 0 : 1)
            .overlay {
                if moving { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.ink.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [7, 6])) }
            }
            .contentShape(.rect(cornerRadius: 18))
            .modifier(StatsMove(begin: { drag.begin(tile.id, at: $0) }, move: move, scrolled: { move(drag.shift($0)) }, end: { withAnimation(.snappy) { drag.end() } }))
            .overlay(alignment: .topLeading) {
                if !moving {
                    Button(action: remove) { knob("minus") }
                        .buttonStyle(.plain).offset(x: -17, y: -17)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !moving { corner }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(StatsDrag.space)) } action: { drag.frames[tile.id] = $0 }
            .onDisappear { drag.frames[tile.id] = nil }
            .sensoryFeedback(.selection, trigger: tile.size)
            .sensoryFeedback(.impact, trigger: moving) { _, now in now }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(tile.size.name)
            .accessibilityAdjustableAction { way in
                guard let i = tile.sizes.firstIndex(of: tile.size) else { return }
                let j = way == .increment ? i + 1 : i - 1
                if tile.sizes.indices.contains(j) { layout.resize(tile.id, tile.sizes[j]) }
            }
            .accessibilityAction(named: "Move Up") { layout.move(tile.id, by: -1) }
            .accessibilityAction(named: "Move Down") { layout.move(tile.id, by: 1) }
            .accessibilityAction(named: "Remove", remove)
    }

    private func move(_ p: CGPoint) {
        if let to = drag.target(at: p) { withAnimation(.snappy) { layout.move(tile.id, to: to) } }
    }

    private var corner: some View {
        knob("arrow.up.left.and.arrow.down.right").offset(x: 15, y: 15)
            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged { g in
                let from = start ?? tile.size
                start = from
                let to = StatsLayout.size(from: from, dragged: g.translation, width: width, allowed: tile.sizes)
                if to != tile.size { withAnimation(.snappy) { layout.resize(tile.id, to) } }
            }.onEnded { g in
                // A tap goes to the next size.
                if abs(g.translation.width) < 6, abs(g.translation.height) < 6, let i = tile.sizes.firstIndex(of: tile.size) {
                    withAnimation(.snappy) { layout.resize(tile.id, tile.sizes[(i + 1) % tile.sizes.count]) }
                }
                start = nil
            })
    }

    private func knob(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .black)).foregroundStyle(.black)
            .frame(width: 26, height: 26).background(.white, in: .circle)
            .shadow(color: .black.opacity(0.35), radius: 2)
            .frame(width: 44, height: 44).contentShape(.rect)
    }
}

/// The dragged tile, following the finger above the others.
struct StatsFloating<Content: View>: View {
    let drag: StatsDrag
    @ViewBuilder let content: (String) -> Content

    var body: some View {
        if let id = drag.id, let f = drag.frames[id] {
            content(id)
                .frame(width: f.width, height: f.height)
                .scaleEffect(1.04)
                .shadow(color: .black.opacity(0.5), radius: 14)
                .offset(x: drag.finger.x - min(drag.grab.width, f.width), y: drag.finger.y - min(drag.grab.height, f.height))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Hold and drag on the iPhone, with the page scrolling along at its edges; just drag on the Mac.
private struct StatsMove: ViewModifier {
    let begin: (CGPoint) -> Void
    let move: (CGPoint) -> Void
    /// The page scrolled this far under the finger.
    let scrolled: (CGFloat) -> Void
    let end: () -> Void
    #if os(macOS)
    @State private var on = false
    #endif

    func body(content: Content) -> some View {
        #if os(macOS)
        content.gesture(DragGesture(minimumDistance: 5, coordinateSpace: .named(StatsDrag.space)).onChanged { g in
            if !on { on = true; begin(g.startLocation) }
            move(g.location)
        }.onEnded { _ in on = false; end() })
        #else
        content.gesture(HoldAndMove(begin: begin, move: move, scrolled: scrolled, end: end))
        #endif
    }
}

#if os(iOS)
private struct HoldAndMove: UIGestureRecognizerRepresentable {
    let begin: (CGPoint) -> Void
    let move: (CGPoint) -> Void
    let scrolled: (CGFloat) -> Void
    let end: () -> Void

    @MainActor final class Coordinator: NSObject {
        var scrolled: (CGFloat) -> Void = { _ in }
        private weak var page: UIScrollView?
        private weak var recognizer: UIGestureRecognizer?
        private var link: CADisplayLink?

        func start(_ r: UIGestureRecognizer) {
            stop()
            recognizer = r
            // SwiftUI keeps the recognizer on the whole page, outside of what scrolls.
            page = r.view.flatMap { Self.scrolling(in: $0, at: r) }
            link = CADisplayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        }
        private static func scrolling(in v: UIView, at r: UIGestureRecognizer) -> UIScrollView? {
            guard !v.isHidden, v.bounds.contains(r.location(in: v)) else { return nil }
            if let s = v as? UIScrollView, s.isScrollEnabled, s.contentSize.height > s.bounds.height { return s }
            for sub in v.subviews.reversed() { if let s = scrolling(in: sub, at: r) { return s } }
            return nil
        }
        func stop() { link?.invalidate(); link = nil }

        @objc private func tick() {
            guard let page, let recognizer, let window = page.window else { return }
            let y = recognizer.location(in: window).y, top = page.safeAreaInsets.top + 60, bottom = window.bounds.height - page.safeAreaInsets.bottom - 90
            let speed = y < top ? max(-1, (y - top) / 80) : y > bottom ? min(1, (y - bottom) / 80) : 0
            guard speed != 0 else { return }
            let least = -page.adjustedContentInset.top
            let most = max(least, page.contentSize.height + page.adjustedContentInset.bottom - page.bounds.height)
            let to = min(max(page.contentOffset.y + speed * 11, least), most), way = to - page.contentOffset.y
            guard way != 0 else { return }
            page.contentOffset.y = to
            scrolled(way)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let r = UILongPressGestureRecognizer()
        r.minimumPressDuration = 0.25
        return r
    }
    func handleUIGestureRecognizerAction(_ r: UILongPressGestureRecognizer, context: Context) {
        let p = context.converter.location(in: .named(StatsDrag.space))
        context.coordinator.scrolled = scrolled
        switch r.state {
        case .began: begin(p); context.coordinator.start(r)
        case .changed: move(p)
        case .ended, .cancelled, .failed: context.coordinator.stop(); end()
        default: break
        }
    }
}
#endif
