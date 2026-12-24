import Charts
import SwiftUI

/// Odds and expected encounters for any game, method and bonuses, without a hunt (0.6.0). Big odds, the curve and
/// every method of the game on one page (user, 2026-12-24).
struct OddsCalculatorView: View {
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @Environment(\.dismiss) private var dismiss
    @State private var game: Game = .scarlet
    @State private var method: HuntMethod = .randomEncounter
    @State private var settings = HuntSettings()
    @State private var chain: Int?
    @State private var encounters: Int?
    @State private var loaded = false

    /// Methods of a game with their odds, the fastest first.
    struct Row: Identifiable {
        let method: HuntMethod
        /// "1/4096", and "1/99" where a chain makes it better.
        let start: String
        let best: String?
        let half: Int
        var id: HuntMethod { method }
    }

    static func rows(_ game: Game, _ settings: HuntSettings) -> [Row] {
        game.methods.map { m in
            let odds = OddsCalculator.odds(game: game, method: m, settings: settings, chain: 0)
            let ahead = OddsCalculator.ahead(game: game, method: m, settings: settings, chain: 0)
            let best = ahead.max { $0.odds < $1.odds }.flatMap { $0.odds > odds.probability ? $0.label : nil }
            return Row(method: m, start: odds.label, best: best,
                       half: OddsHistory(stretches: [], odds: odds, ahead: ahead).encounters(forChance: 0.5))
        }
        .enumerated().sorted { ($0.element.half, $0.offset) < ($1.element.half, $1.offset) }.map(\.element)
    }

    var body: some View {
        let odds = OddsCalculator.odds(game: game, method: method, settings: settings, chain: chain ?? 0)
        let ahead = OddsCalculator.ahead(game: game, method: method, settings: settings, chain: chain ?? 0)
        let next = OddsHistory(stretches: [], odds: odds, ahead: ahead)
        let sofar = OddsHistory(stretches: OddsStretch.settled([], total: encounters ?? 0, odds: odds), odds: odds, ahead: ahead)
        NavigationStack {
            OpenPage(title: "Odds Calculator", types: ["electric"]) {
                VStack(alignment: .leading, spacing: 8) {
                    OpenTitle("Odds Calculator")
                    WrapLayout(spacing: 6) {
                        OpenGameMenu(game: $game) { !$0.methods.isEmpty }
                        methodMenu
                    }
                }
                .padding(.bottom, 34)
            } content: {
                // Below the lowest point of the colors.
                Color.clear.frame(height: 14)
                Text(odds.label).font(.system(size: 68, weight: .heavy).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText()).animation(.snappy, value: odds.label)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Odds \(odds.label)")
                HStack(spacing: 10) {
                    Text("Encounters So Far").font(.headline)
                    Spacer(minLength: 0)
                    OpenNumber(title: "Encounters So Far", value: $encounters, prompt: "0", width: 80)
                }
                .openRow()
                if let label = method.chainLabel(in: game) {
                    HStack(spacing: 10) {
                        Text(label).font(.headline)
                        Spacer(minLength: 0)
                        OpenNumber(title: label, value: $chain, prompt: "0", width: 80)
                    }
                    .openRow()
                }
                curve(sofar)
                HuntBonuses(game: game, method: method, settings: $settings)
                DexHeading(title: Text("Encounters For"))
                HStack(spacing: 8) {
                    ForEach([0.5, 0.9, 0.99], id: \.self) { c in
                        OpenBlock(value: Format.number(next.encounters(forChance: c)), title: "\(Int((c * 100).rounded())) %")
                    }
                    OpenBlock(value: Format.number(Int(next.expected.rounded())), title: "Expected")
                }
                DexHeading(title: Text("Chance Within"))
                HStack(spacing: 8) {
                    ForEach([500, 1000], id: \.self) { n in OpenBlock(value: Format.percent(next.chance(next: n)), title: Format.number(n)) }
                }
                DexHeading(title: Text("Methods"), count: game.methods.count)
                let rows = Self.rows(game, settings)
                let best = rows.first?.half ?? 1
                ForEach(rows) { r in
                    Button { method = r.method } label: { row(r, best: best) }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityAddTraits(r.method == method ? .isSelected : [])
                }
            } actions: {
                Button("Done") { dismiss() }
            }
            .keyboardDismissable()
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            game = Game(rawValue: lastGameRaw) ?? .scarlet
            method = game.methods.first ?? .randomEncounter
        }
        .onChange(of: game) { _, g in
            if !g.methods.contains(method) { method = g.methods.first ?? .randomEncounter }
            chain = nil
        }
        .onChange(of: method) { chain = nil }
    }

    private var methodMenu: some View {
        Menu {
            Picker("Method", selection: $method) { ForEach(game.methods) { Text($0.name(in: game)).tag($0) } }.pickerStyle(.inline)
        } label: {
            OpenChip {
                HStack(spacing: 5) {
                    Text(method.name(in: game))
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Method")
        .accessibilityValue(method.name(in: game))
    }

    /// The chance by encounters, with where you are.
    private func curve(_ history: OddsHistory) -> some View {
        let now = history.total
        let end = max(history.encounters(forChance: 0.95), Int(Double(now) * 1.15), 10)
        let points = stride(from: 0, through: end, by: max(end / 100, 1)).map { ($0, history.chance(after: $0)) }
        return VStack(alignment: .leading, spacing: 6) {
            Chart {
                ForEach(points, id: \.0) { p in
                    AreaMark(x: .value("Encounters", p.0), y: .value("Chance", p.1)).foregroundStyle(Color.gold.opacity(0.14))
                    LineMark(x: .value("Encounters", p.0), y: .value("Chance", p.1)).foregroundStyle(Color.gold)
                        .lineStyle(StrokeStyle(lineWidth: 3.5, lineCap: .round))
                }
                if now > 0 {
                    RuleMark(x: .value("Now", now)).foregroundStyle(Color.ink.opacity(0.6))
                    PointMark(x: .value("Now", now), y: .value("Chance", history.chanceNow)).foregroundStyle(Color.ink).symbolSize(130)
                }
            }
            .chartXScale(domain: 0...end)
            .chartYScale(domain: 0...1)
            .chartYAxis { AxisMarks(values: [0, 0.5, 1]) { v in
                AxisGridLine()
                AxisValueLabel { Text("\(Int((v.as(Double.self) ?? 0) * 100)) %") }
            } }
            .frame(height: 170)
            .accessibilityLabel("Odds curve")
            if now > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Format.percent(history.chanceNow)).font(.title2.bold().monospacedDigit()).foregroundStyle(Color.gold)
                    Text("Chance by Now").foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 10)
    }

    private func row(_ r: Row, best: Int) -> some View {
        let on = r.method == method
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(r.method.name(in: game)).font(.headline).foregroundStyle(on ? Color.gold : .primary)
                Spacer(minLength: 4)
                if let best = r.best {
                    Text(r.start).font(.subheadline).foregroundStyle(.secondary)
                    Image(systemName: "arrow.right").font(.caption2.bold()).foregroundStyle(.secondary).accessibilityLabel("to")
                    Text(best).font(.headline)
                } else {
                    Text(r.start).font(.headline)
                }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            OpenBar(share: Double(best) / Double(max(r.half, 1)), color: on ? Color.gold : Color.ink.opacity(0.55), height: 6)
            Text("50 % at \(Format.number(r.half))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .openRow(7)
        .accessibilityElement(children: .combine)
    }
}

/// The bonuses of a hunt on an open page.
struct HuntBonuses: View {
    let game: Game
    let method: HuntMethod
    @Binding var settings: HuntSettings

    var body: some View {
        let o = OddsCalculator.options(game: game, method: method)
        // The charm for every game that has it, as in the form.
        let toggles: [(String, Binding<Bool>)] = (game.hasShinyCharm ? [("Shiny Charm", $settings.shinyCharm)] : [])
            + (o.contains(.lure) ? [("Lure", $settings.lure)] : [])
            + (o.contains(.diglettBonus) ? [("Diglett Bonus", $settings.diglettBonus)] : [])
            + (o.contains(.shinyParent) ? [("Shiny Parent", $settings.shinyParent)] : [])
        VStack(alignment: .leading, spacing: 8) {
            if !toggles.isEmpty { HStack(spacing: 6) { ForEach(toggles, id: \.0) { OpenToggle($0.0, isOn: $0.1) } } }
            if o.contains(.sparklingPower) {
                Text("Sparkling Power").font(.headline).padding(.top, 4)
                SparklingLevels(level: $settings.sparklingPower)
            }
            if o.contains(.researchLevel) {
                Text("Research Level").font(.headline).padding(.top, 4)
                OpenSegments(options: ResearchLevel.allCases.map { ($0, $0.name) }, shown: $settings.researchLevel)
            }
        }
        .padding(.top, 4)
    }
}

/// None, Lv. 1, Lv. 2, Lv. 3.
struct SparklingLevels: View {
    @Binding var level: Int
    var body: some View { OpenSegments(options: [(0, "None")] + (1...3).map { ($0, "Lv. \($0)") }, shown: $level) }
}
