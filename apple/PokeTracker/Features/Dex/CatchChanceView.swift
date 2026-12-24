import SwiftData
import SwiftUI

/// Every ball's chance to catch a Pokémon, best first (0.8.7).
struct CatchChanceView: View {
    let entry: PokemonEntry
    let profileID: UUID?
    @Query private var profiles: [GameProfile]
    @Query private var records: [CaughtRecord]
    @State private var game: Game?
    @State private var s = CatchChance.Situation()
    @State private var more = false
    @AppStorage("ballTiles") private var tiles = false

    var body: some View {
        let games = CatchChance.games(for: entry)
        OpenPage(title: "Catch Chance", types: entry.types) {
            top(games)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if let game, let catching = CatchChance(entry, in: game) {
                let rows = rows(catching, game)
                if let best = rows.first(where: { !catching.alwaysWorks($0.ball.id) }) { hero(best) }
                if let group = Facts.shared.group(game) { LearnsetLoader(group: group) { warnings($0, game) } }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Text("HP").font(.headline)
                        health
                    }
                    OpenSegments(options: CatchChance.HP.allCases.map { ($0, $0.name) }, shown: $s.hp)
                    Text("Status").font(.headline).padding(.top, 6)
                    OpenSegments(options: CatchChance.Status.allCases.map { ($0, $0.name) }, shown: $s.status)
                    Button { withAnimation { more.toggle() } } label: {
                        HStack {
                            Text("More").font(.headline)
                            Spacer()
                            Image(systemName: more ? "chevron.up" : "chevron.down").font(.footnote.bold()).foregroundStyle(.secondary)
                        }
                        .openRow()
                    }
                    .buttonStyle(OpenRowStyle())
                    .accessibilityHint(more ? "Collapse" : "Expand")
                    if more { VStack(alignment: .leading, spacing: 8) { conditions(catching.era) }.toggleStyle(.switch) }
                }
                HStack {
                    DexHeading(title: Text("Balls"), count: rows.count)
                    Spacer()
                    TilesButton(tiles: $tiles)
                }
                .padding(.top, 8)
                if tiles {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(rows, id: \.ball.id) { tile($0) }
                    }
                    .padding(.top, 6)
                } else {
                    ForEach(rows, id: \.ball.id) { line($0) }
                }
            } else {
                ContentUnavailableView("No Game With It", systemImage: "circle.circle")
            }
        } actions: { EmptyView() }
        .keyboardDismissable()
        .onAppear {
            guard game == nil else { return }
            let profile = profiles.first { $0.id == profileID }
            game = profile.map(\.game).flatMap { games.contains($0) ? $0 : nil } ?? games.last
            if let profile, let dex = RegionalDexes.shared.dex(for: profile.game) {
                let progress = ProfileProgress(dex: dex, records: records.filter { $0.profileID == profile.id }, manual: profile.registered)
                s.species = dex.species.count { progress.state($0) != .missing }
            }
        }
    }

    private func rows(_ catching: CatchChance, _ game: Game) -> [(ball: Ball, chance: Double)] {
        CatchChance.balls(in: game).map { (ball: $0, chance: catching.chance($0.id, s)) }.enumerated()
            .sorted { $0.element.chance == $1.element.chance ? $0.offset < $1.offset : $0.element.chance > $1.element.chance }.map(\.element)
    }

    private func top(_ games: [Game]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Catch Chance").font(.headline).opacity(0.75)
                    OpenTitle(entry.displayName)
                }
                Spacer(minLength: 0)
                SpriteView(id: entry.id, shiny: false).frame(width: 96, height: 96)
            }
            if let game {
                WrapLayout(spacing: 6) {
                    OpenGameMenu(game: Binding(get: { game }, set: { self.game = $0 }), fits: games.contains)
                    OpenLevel(level: $s.level)
                    if let catching = CatchChance(entry, in: game) { OpenChip { Text("Catch Rate \(catching.rate)").monospacedDigit() } }
                }
            }
        }
        .padding(.bottom, 34)
    }

    static func color(_ p: Double) -> Color { p >= 0.5 ? .green : p >= 0.2 ? .yellow : p > 0 ? .orange : .gray }

    /// The best ball, apart from those that always work.
    private func hero(_ row: (ball: Ball, chance: Double)) -> some View {
        let color = Self.color(row.chance)
        return HStack(spacing: 20) {
            ZStack {
                Circle().stroke(Color.track(0.13), lineWidth: 11)
                Circle().trim(from: 0, to: row.chance).stroke(color, style: StrokeStyle(lineWidth: 11, lineCap: .round)).rotationEffect(.degrees(-90))
                BallImage(ball: row.ball).frame(width: 54, height: 54).accessibilityHidden(true)
            }
            .frame(width: 112, height: 112)
            VStack(alignment: .leading, spacing: 0) {
                Text(row.ball.name).font(.title3.bold())
                Text(Self.percent(row.chance)).font(.system(size: 44, weight: .heavy).monospacedDigit()).foregroundStyle(color)
                    .lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
                if row.chance > 0 { Text(row.chance < 1 ? "about \(Self.average(row.chance))" : "1 ball").foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .padding(6).padding(.bottom, 12)
        .animation(.snappy, value: row.chance)
        .accessibilityElement(children: .combine)
    }

    /// Moves that can cost you the catch. Those it doesn't know at this level are gray.
    @ViewBuilder private func warnings(_ learnset: Learnset, _ game: Game) -> some View {
        let ghost = Facts.shared.types(entry, generation: game.generation).contains("ghost")
        let moves = RiskyMove.all(learnset.pokemon[String(Facts.shared.learnsetID(entry))]?.l ?? [], ghost: ghost)
        if !moves.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(moves.filter { $0.known(at: s.level) } + moves.filter { !$0.known(at: s.level) }) { m in
                    let known = m.known(at: s.level)
                    PaneLink(value: FactRoute.move(m.id, game)) {
                        HStack(spacing: 10) {
                            Image(systemName: known ? "exclamationmark.triangle.fill" : "triangle").foregroundStyle(known ? .orange : .secondary)
                                .accessibilityHidden(true)
                            Text(Facts.shared.move(m.id)?.name ?? "").font(.headline).foregroundStyle(known ? .primary : .secondary)
                            Text(m.risk.name).font(.subheadline).foregroundStyle(known ? .orange : .secondary)
                            Spacer(minLength: 4)
                            Text(m.label).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .openRow(2)
                    }
                    .buttonStyle(OpenRowStyle())
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(moves.contains { $0.known(at: s.level) } ? Color.orange.opacity(0.14) : Color.box(0.06), in: .rect(cornerRadius: 14))
            .padding(.bottom, 14)
        }
    }

    /// The HP left, colored as in the games.
    private var health: some View {
        let left = switch s.hp { case .full: 1.0; case .half: 0.5; case .quarter: 0.25; case .one: 0.02 }
        return Capsule().fill(Color.track(0.13))
            .overlay { GeometryReader { g in Capsule().fill(left > 0.5 ? Color.green : left > 0.25 ? .yellow : .red).frame(width: max(8, g.size.width * left)) } }
            .frame(height: 8)
            .animation(.snappy, value: left)
            .accessibilityHidden(true)
    }

    private func line(_ row: (ball: Ball, chance: Double)) -> some View {
        HStack(spacing: 10) {
            BallImage(ball: row.ball).frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(row.ball.name).font(.headline).lineLimit(1)
                Capsule().fill(Color.track(0.13))
                    .overlay { GeometryReader { g in Capsule().fill(Self.color(row.chance)).frame(width: row.chance == 0 ? 0 : max(6, g.size.width * row.chance)) } }
                    .frame(height: 6)
            }
            VStack(alignment: .trailing, spacing: 0) {
                Text(Self.percent(row.chance)).font(.headline.monospacedDigit()).foregroundStyle(Self.color(row.chance))
                if row.chance > 0 { Text(Self.average(row.chance)).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
            }
            .frame(width: 76, alignment: .trailing)
        }
        .openRow(5)
        .accessibilityElement(children: .combine)
    }

    private func tile(_ row: (ball: Ball, chance: Double)) -> some View {
        let color = Self.color(row.chance)
        return VStack(spacing: 1) {
            BallImage(ball: row.ball).frame(width: 30, height: 30).accessibilityHidden(true)
            Text(Self.percent(row.chance)).font(.subheadline.bold().monospacedDigit()).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
            Text(row.ball.name.replacingOccurrences(of: " Ball", with: "")).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.vertical, 8).padding(.horizontal, 3).frame(maxWidth: .infinity)
        .background(color.opacity(0.14), in: .rect(cornerRadius: 13))
        .accessibilityElement(children: .combine)
    }

    private func number(_ title: String, _ value: Binding<Int?>) -> some View {
        HStack { Text(title); Spacer(); OpenNumber(title: title, value: value, width: 64) }
    }

    private func choice<T: Hashable>(_ title: String, _ options: [(id: T, name: String)], _ shown: Binding<T>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            OpenSegments(options: options, shown: shown)
        }
    }

    @ViewBuilder private func conditions(_ era: CatchChance.Era) -> some View {
        if era != .gsc {
            Stepper("Turn \(s.turn)", value: $s.turn, in: 1...50)
            Toggle("Caught Before", isOn: $s.caught).rowSwitch()
        }
        if era.rawValue >= CatchChance.Era.gen4.rawValue { Toggle("Night or Cave", isOn: $s.dark).rowSwitch() }
        choice("Water", [(CatchChance.Water.none, "None")]
            + (era != .gsc ? [(.surfing, era == .gen3 ? "Underwater" : "On Water")] : [])
            + (era != .gen3 && era != .sv ? [(.fishing, "Fishing")] : []), $s.water)
        .onChange(of: era, initial: true) {
            if (era == .gsc && s.water == .surfing) || ((era == .gen3 || era == .sv) && s.water == .fishing) { s.water = .none }
        }
        HStack { Text("Your Level"); Spacer(); OpenLevel(level: $s.yourLevel) }
        Toggle("Love Ball Works", isOn: $s.love).rowSwitch()
        if era.rawValue >= CatchChance.Era.gen5.rawValue {
            number("Species Caught", Binding(get: { s.species == 0 ? nil : s.species }, set: { s.species = $0 ?? 0 }))
        }
        if era.rawValue >= CatchChance.Era.swsh.rawValue { Toggle("Catching Charm", isOn: $s.charm).rowSwitch() }
        if era == .swsh || era == .bdsp { Toggle("All 8 Badges", isOn: $s.allBadges).rowSwitch() }
        if era == .sv {
            Stepper(s.badges == 1 ? "1 Gym Badge" : "\(s.badges) Gym Badges", value: $s.badges, in: 0...8)
            choice("Capture Power", [(0, "None")] + (1...3).map { ($0, "Lv. \($0)") }, $s.power)
            Toggle("Caught Off Guard", isOn: $s.offGuard).rowSwitch()
        }
    }

    static func percent(_ p: Double) -> String {
        let digits = p >= 0.9995 || p == 0 ? 0 : p >= 0.01 ? 1 : 2
        return "\((min(p, p < 1 ? 0.9999 : 1) * 100).formatted(.number.precision(.fractionLength(digits)).rounded(rule: .down))) %"
    }

    /// Balls until one works, on average.
    static func average(_ p: Double) -> String {
        let n = Int((1 / p).rounded())
        return n <= 1 ? "1 ball" : "\(Format.number(n)) balls"
    }
}
