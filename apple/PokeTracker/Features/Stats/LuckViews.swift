import Charts
import SwiftData
import SwiftUI

/// The odds curve of a hunt: chance of having found the shiny by each encounter count.
struct OddsCurveView: View {
    let history: OddsHistory
    /// The hunt it belongs to; nil in the calculator.
    var hunt: Hunt?
    var luck: Double?
    @Environment(\.dismiss) private var dismiss

    private var types: [String] { hunt.flatMap { Pokedex.shared.entry($0.pokemonID)?.types } ?? ["normal"] }

    var body: some View {
        NavigationStack {
            OpenPage(title: "Odds Curve", types: types) { top } content: {
                Color.clear.frame(height: 14)
                curve
                blocks.padding(.top, 16)
                stretches
            } actions: {
                Button("Done", systemImage: "xmark") { dismiss() }
            }
        }
    }

    private var top: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Odds Curve").font(.headline).opacity(0.75)
                Text(Format.percent(history.chanceNow)).font(.system(size: 60, weight: .heavy, design: .rounded).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text("Chance by Now").font(.title3.bold())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let hunt { SpriteView(id: hunt.pokemonID).frame(width: 116, height: 116) }
        }
        .padding(.bottom, 34)
    }

    private var curve: some View {
        let encounters = history.total, color = TypeShade.pageLabel(types[0])
        let end = max(history.encounters(forChance: 0.99), Int(Double(encounters) * 1.15), 10)
        let points = stride(from: 0, through: end, by: max(end / 120, 1)).map { ($0, history.chance(after: $0)) }
        return Chart {
            ForEach(points, id: \.0) { p in
                AreaMark(x: .value("Encounters", p.0), y: .value("Chance", p.1))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.65), color.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Encounters", p.0), y: .value("Chance", p.1))
                    .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 4.5, lineCap: .round))
            }
            if encounters > 0 {
                RuleMark(x: .value("Now", encounters)).foregroundStyle(Color.ink.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 5]))
                PointMark(x: .value("Now", encounters), y: .value("Chance", history.chanceNow)).symbolSize(230).foregroundStyle(Color.ink)
                    .annotation(position: Double(encounters) > Double(end) * 0.75 ? .bottomLeading : .bottomTrailing) { Text("Now").font(.headline) }
            }
        }
        .chartYScale(domain: 0...1)
        .chartXScale(domain: 0...end)
        .chartYAxis { AxisMarks(values: [0, 0.25, 0.5, 0.75, 0.9]) { v in
            AxisGridLine()
            AxisValueLabel { Text("\(Int(((v.as(Double.self) ?? 0) * 100).rounded())) %").font(.caption.bold()) }
        } }
        .frame(height: 250)
    }

    private var blocks: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            OpenBlock(value: history.odds.label, title: "Odds")
            OpenBlock(value: Format.number(history.total), title: "Encounters")
            if let luck { OpenBlock(value: Format.percent(max(luck, 1 - luck)), title: luck >= 0.5 ? "Luckier Than" : "Unluckier Than") }
            OpenBlock(value: Format.percent(history.chance(next: 500)), title: "Within Next 500")
            OpenBlock(value: Format.percent(history.chance(next: 1000)), title: "Within Next \(Format.number(1000))")
            goal(0.5)
            // Three in every row, with or without the luck.
            if luck != nil { goal(0.75) }
            goal(0.9)
            if luck != nil { goal(0.99) }
        }
    }

    /// At how many encounters a chance is reached, and how many are left.
    private func goal(_ chance: Double) -> OpenBlock {
        let at = history.encounters(forChance: chance), left = at - history.total
        return OpenBlock(value: Format.number(at), title: "\(Int((chance * 100).rounded())) % · " + (left > 0 ? "\(Format.number(left)) to Go" : "Reached"))
    }

    @ViewBuilder private var stretches: some View {
        if history.stretches.count > 1 {
            DexHeading(title: Text("Odds So Far"))
            VStack(spacing: 12) {
                ForEach(history.stretches, id: \.odds) { s in
                    VStack(spacing: 6) {
                        HStack {
                            Text(s.label).font(.headline)
                            Spacer()
                            Text("\(Format.number(s.encounters)) \(s.encounters == 1 ? "encounter" : "encounters")").font(.subheadline.bold()).opacity(0.7)
                        }
                        .monospacedDigit()
                        OpenBar(share: Double(s.encounters) / Double(max(history.total, 1)), color: TypeShade.pageLabel(types[0]))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if let hunt, hunt.isActive {
                OpenButton("Use \(history.odds.label) for All", systemImage: "arrow.triangle.2.circlepath") { hunt.useCurrentOddsForAll() }.padding(.top, 16)
            }
        }
    }
}
