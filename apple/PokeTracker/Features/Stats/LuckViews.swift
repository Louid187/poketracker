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

    var body: some View {
        let odds = history.odds, encounters = history.total
        let half = history.encounters(forChance: 0.5)
        let ninety = history.encounters(forChance: 0.9)
        let end = max(history.encounters(forChance: 0.99), Int(Double(encounters) * 1.15), 10)
        let step = max(end / 120, 1)
        let points = stride(from: 0, through: end, by: step).map { ($0, history.chance(after: $0)) }
        NavigationStack {
            List {
                Section {
                    Chart {
                        ForEach(points, id: \.0) { p in
                            LineMark(x: .value("Encounters", p.0), y: .value("Chance", p.1))
                                .foregroundStyle(.yellow)
                            AreaMark(x: .value("Encounters", p.0), y: .value("Chance", p.1))
                                .foregroundStyle(.yellow.opacity(0.15))
                        }
                        if encounters > 0 {
                            RuleMark(x: .value("Now", encounters))
                                .foregroundStyle(.primary)
                                .annotation(position: .top, alignment: .leading) {
                                    Text("Now").font(.caption.bold())
                                }
                        }
                    }
                    .chartYScale(domain: 0...1)
                    .chartYAxis { AxisMarks(values: [0, 0.25, 0.5, 0.75, 1]) { v in
                        AxisGridLine()
                        AxisValueLabel { Text("\(Int((v.as(Double.self) ?? 0) * 100)) %") }
                    } }
                    .frame(height: 240)
                    .padding(.vertical, 8)
                }
                Section {
                    LabeledContent("Odds", value: odds.label)
                    LabeledContent("Encounters", value: Format.number(encounters))
                    LabeledContent("Chance by Now", value: Format.percent(history.chanceNow))
                    LabeledContent("Within Next 500", value: Format.percent(history.chance(next: 500)))
                    LabeledContent("Within Next \(Format.number(1000))", value: Format.percent(history.chance(next: 1000)))
                    LabeledContent("50 % At", value: Format.number(half))
                    LabeledContent("90 % At", value: Format.number(ninety))
                    if let luck { LabeledContent("Luck", value: Luck.label(luck)) }
                }
                if history.stretches.count > 1 {
                    Section("Odds So Far") {
                        ForEach(history.stretches, id: \.odds) { s in
                            LabeledContent(s.label, value: "\(Format.number(s.encounters)) \(s.encounters == 1 ? "encounter" : "encounters")").monospacedDigit()
                        }
                        if let hunt, hunt.isActive {
                            Button("Use \(odds.label) for All") { hunt.useCurrentOddsForAll() }
                        }
                    }
                }
            }
            .themed()
            .navigationTitle("Odds Curve")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// A year's shinies at a glance.
struct YearRecapView: View {
    @Query private var records: [CaughtRecord]
    @State private var year: Int?
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 56), spacing: 6)]

    var body: some View {
        let years = YearRecap.years(records)
        let chosen = year ?? years.first ?? Calendar.current.component(.year, from: Date())
        let r = YearRecap(year: chosen, records: records)
        NavigationStack {
            List {
                if years.count > 1 {
                    Picker("Year", selection: Binding(get: { chosen }, set: { year = $0 })) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                }
                Section {
                    VStack(spacing: 4) {
                        Text(Format.number(r.shinies.count))
                            .font(.system(size: 56, weight: .heavy, design: .rounded))
                            .foregroundStyle(.yellow)
                        Text(r.shinies.count == 1 ? "Shiny in \(String(r.year))" : "Shinies in \(String(r.year))")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    if !r.shinies.isEmpty {
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(r.shinies) { s in
                                SpriteView(id: s.currentPokemonID).frame(width: 52, height: 52)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                if !r.shinies.isEmpty {
                    Section {
                        LabeledContent("Unique Pokémon", value: Format.number(r.uniquePokemon))
                        LabeledContent("Phases", value: Format.number(r.phases))
                        LabeledContent("Encounters for Shinies", value: Format.number(r.encounters))
                        if r.seconds > 0 { LabeledContent("Time for Shinies", value: Format.duration(r.seconds)) }
                        if let luck = r.luck { LabeledContent("Luck", value: Luck.label(luck)) }
                    }
                    Section {
                        if let m = r.topMethod { LabeledContent("Favourite Method", value: "\(m.0) · \(m.1)") }
                        if let g = r.topGame { LabeledContent("Top Game") { Text("\(g.0.nameText) · \(g.1)") } }
                        if let b = r.bestMonth {
                            LabeledContent("Best Month", value: "\(Calendar.current.monthSymbols[b.0 - 1]) · \(b.1)")
                        }
                        if let l = r.luckiest { highlight("Luckiest Find", l, Luck.value(l).map(Luck.label) ?? "") }
                        if let l = r.longest { highlight("Longest Hunt", l, "\(Format.number(l.encounters)) encounters") }
                        if let first = r.shinies.first { highlight("First", first, Format.date(first.date)) }
                        if let last = r.shinies.last, r.shinies.count > 1 { highlight("Latest", last, Format.date(last.date)) }
                    }
                }
            }
            .themed()
            .navigationTitle("Year in Shinies")
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func highlight(_ title: String, _ r: CaughtRecord, _ detail: String) -> some View {
        NavigationLink(value: r) {
            HStack(spacing: 12) {
                SpriteView(id: r.currentPokemonID).frame(width: 44, height: 44)
                VStack(alignment: .leading) {
                    Text(title).font(.caption).foregroundStyle(.secondary)
                    Text(r.displayName)
                }
                Spacer()
                Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
        }
    }
}
