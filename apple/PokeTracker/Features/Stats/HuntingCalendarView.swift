import SwiftData
import SwiftUI

/// A year at a glance: days shaded by encounters, shinies marked. A day opens its Done Today.
struct HuntingCalendarView: View {
    @Query private var days: [HuntDay]
    @Query(filter: #Predicate<CaughtRecord> { $0.isShiny }) private var records: [CaughtRecord]
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var opened: Date?

    private let months = [GridItem(.flexible(), spacing: 20), GridItem(.flexible())]
    private let week = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)

    var body: some View {
        let range = HuntingYear.range(days: days, records: records)
        let data = HuntingYear(year: year, days: days, records: records)
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    Button { year -= 1 } label: { Image(systemName: "chevron.left") }
                        .disabled(year <= range.lowerBound)
                        .accessibilityLabel("Previous Year")
                    Spacer()
                    Text(String(year)).font(.title2.bold().monospacedDigit())
                    Spacer()
                    Button { year += 1 } label: { Image(systemName: "chevron.right") }
                        .disabled(year >= range.upperBound)
                        .accessibilityLabel("Next Year")
                }
                HStack {
                    stat("Encounters", data.encounters.values.reduce(0, +))
                    Divider()
                    stat("Days Hunted", data.encounters.count)
                    Divider()
                    stat("Shinies", data.shinies.values.reduce(0, +))
                }
                LazyVGrid(columns: months, spacing: 22) {
                    ForEach(1...12, id: \.self) { month(data, $0) }
                }
                HStack(spacing: 6) {
                    Text("Less")
                    ForEach(0...4, id: \.self) { l in
                        RoundedRectangle(cornerRadius: 4).fill(Self.color(l)).frame(width: 16, height: 16)
                    }
                    Text("More")
                    Spacer()
                    RoundedRectangle(cornerRadius: 4).strokeBorder(.yellow, lineWidth: 2).frame(width: 16, height: 16)
                    Text("Shiny")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding()
        }
        .themed()
        .navigationTitle("Hunting Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { DoneTodayView(day: $0) }
    }

    private func month(_ data: HuntingYear, _ m: Int) -> some View {
        let cells = HuntingYear.cells(year: data.year, month: m)
        return VStack(alignment: .leading, spacing: 6) {
            Text(Calendar.current.shortStandaloneMonthSymbols[m - 1]).font(.subheadline.bold())
            LazyVGrid(columns: week, spacing: 3) {
                ForEach(cells.indices, id: \.self) { i in
                    if let date = cells[i] { day(data, date) } else { Color.clear.frame(height: 20) }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func day(_ data: HuntingYear, _ date: Date) -> some View {
        let key = HuntDay.key(date)
        let shinies = data.shinies[key] ?? 0
        return Button { opened = date } label: {
            RoundedRectangle(cornerRadius: 5)
                .fill(Self.color(data.level(key)))
                .overlay { if shinies > 0 { RoundedRectangle(cornerRadius: 5).strokeBorder(.yellow, lineWidth: 2) } }
                .frame(height: 20)
                .opacity(date > Date() ? 0.35 : 1)
        }
        .buttonStyle(.plain)
        .disabled(date > Date())
        .accessibilityLabel("\(Format.date(date)), \(data.encounters[key] ?? 0) encounters, \(shinies) shinies")
    }

    private static func color(_ level: Int) -> Color {
        level == 0 ? .secondary.opacity(0.15) : .green.opacity([0.3, 0.5, 0.75, 1][level - 1])
    }

    private func stat(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(Format.number(value)).font(.title3.bold().monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
