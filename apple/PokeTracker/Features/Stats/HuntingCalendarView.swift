import SwiftData
import SwiftUI

enum DayRoute: Hashable { case today }

/// A month with its shinies and what was done on the chosen day, or a whole year (0.9.0). Done Today is this page on today.
struct HuntingCalendarView: View {
    @Query private var days: [HuntDay]
    @Query private var records: [CaughtRecord]
    @AppStorage("calendarYear") private var yearRaw = false
    /// Opened for a day: the month, whatever was shown last.
    @State private var asMonth: Bool
    @State private var day: Date

    init(today: Bool = false) {
        _asMonth = State(initialValue: today)
        _day = State(initialValue: Date())
    }

    private let calendar = Calendar.current
    private var showsYear: Bool { yearRaw && !asMonth }
    private var year: Int { calendar.component(.year, from: day) }
    private var month: Int { calendar.component(.month, from: day) }

    var body: some View {
        let data = HuntingYear(year: year, days: days, records: records)
        let total = data.total(month: month)
        OpenPage(title: showsYear ? String(year) : monthName(day), types: StatsLook.calendar) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    step(-1, "chevron.left", "Previous")
                    Spacer(minLength: 4)
                    Text(showsYear ? String(year) : monthName(day)).font(showsYear ? .system(size: 44, weight: .black) : .title.weight(.heavy))
                        .lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
                    Spacer(minLength: 4)
                    step(1, "chevron.right", "Next")
                }
                HStack {
                    let shown = showsYear ? (data.encounters.values.reduce(0, +), data.encounters.count, data.shinies.values.reduce(0, +))
                        : (total.encounters, total.days, total.shinies)
                    TopNumber(value: Format.number(shown.0), title: shown.0 == 1 ? "Encounter" : "Encounters")
                    TopNumber(value: Format.number(shown.1), title: shown.1 == 1 ? "Day Hunted" : "Days Hunted")
                    TopNumber(value: Format.number(shown.2), title: shown.2 == 1 ? "Shiny" : "Shinies")
                }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 12)
            if showsYear { yearPage(data) } else {
                monthGrid(data)
                DayView(day: day, days: days, records: records)
            }
        } actions: {
            Button(showsYear ? "Month" : "Year") {
                withAnimation(.snappy) {
                    yearRaw = !showsYear
                    asMonth = false
                }
            }
        }
    }

    private func monthName(_ date: Date) -> String { "\(calendar.standaloneMonthSymbols[calendar.component(.month, from: date) - 1]) \(String(calendar.component(.year, from: date)))" }

    // MARK: Going through it

    /// The earliest day with anything on it.
    private var first: Date {
        let logged = days.map(\.day).min().flatMap { HuntDay.date($0) }
        return min(logged ?? Date(), records.filter { !$0.dateUnknown }.map(\.date).min() ?? Date(), Date())
    }

    /// The month or year before or after; nil outside of what there is.
    private func target(_ n: Int) -> Date? {
        let unit: Calendar.Component = showsYear ? .year : .month
        guard let moved = calendar.date(byAdding: unit, value: n, to: day), let span = calendar.dateInterval(of: unit, for: moved) else { return nil }
        guard span.start <= Date(), span.end > first else { return nil }
        return min(moved, Date())
    }

    private func step(_ n: Int, _ symbol: String, _ label: String) -> some View {
        let to = target(n)
        return Button { if let to { withAnimation(.snappy) { day = to } } } label: {
            Image(systemName: symbol).font(.title3.bold()).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(OpenRowStyle())
        .disabled(to == nil).opacity(to == nil ? 0.3 : 1)
        .accessibilityLabel("\(label) \(showsYear ? "Year" : "Month")")
    }

    // MARK: Month

    private func monthGrid(_ data: HuntingYear) -> some View {
        let cells = HuntingYear.cells(year: year, month: month)
        let found = Dictionary(grouping: records.filter { $0.isShiny && !$0.dateUnknown && calendar.isDate($0.date, equalTo: day, toGranularity: .month) }) { HuntDay.key($0.date) }
        let names = calendar.veryShortStandaloneWeekdaySymbols
        return VStack(spacing: 5) {
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    Text(names[(i + calendar.firstWeekday - 1) % 7]).font(.caption.bold()).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ForEach(Array(stride(from: 0, to: cells.count, by: 7)), id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(row..<(row + 7), id: \.self) { i in
                        if cells.indices.contains(i), let date = cells[i] { dayCell(data, date, found[HuntDay.key(date)] ?? []) } else { Color.clear.frame(height: 48) }
                    }
                }
            }
        }
        .padding(.bottom, 8)
    }

    private func dayCell(_ data: HuntingYear, _ date: Date, _ shinies: [CaughtRecord]) -> some View {
        let future = date > Date(), chosen = calendar.isDate(date, inSameDayAs: day), key = HuntDay.key(date)
        return Button { withAnimation(.snappy) { day = date } } label: {
            RoundedRectangle(cornerRadius: 10).fill(future ? Color.box(0.04) : StatsLook.heat(data.level(key))).frame(height: 48)
                .overlay { if let r = shinies.last { SpriteView(record: r).padding(3) } }
                .overlay(alignment: .topLeading) {
                    Text("\(calendar.component(.day, from: date))").font(.caption2.bold()).foregroundStyle(Color.ink.opacity(future ? 0.35 : 1))
                        .shadow(color: .black, radius: 2).padding(5)
                }
                .overlay(alignment: .bottomTrailing) {
                    if shinies.count > 1 { Text("×\(shinies.count)").font(.caption2.bold()).foregroundStyle(.black).padding(.horizontal, 4).background(.yellow, in: .capsule).padding(3) }
                }
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(chosen ? Color.mark : .yellow, lineWidth: chosen ? 3 : shinies.isEmpty ? 0 : 2) }
        }
        .buttonStyle(OpenRowStyle())
        .disabled(future)
        .accessibilityLabel("\(Format.date(date)), \(data.encounters[key] ?? 0) encounters, \(shinies.count) shinies")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    // MARK: Year

    @ViewBuilder private func yearPage(_ data: HuntingYear) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 18) {
            ForEach(1...12, id: \.self) { monthTile(data, $0) }
        }
        HStack(spacing: 6) {
            Text("Less")
            ForEach(0...4, id: \.self) { RoundedRectangle(cornerRadius: 4).fill(StatsLook.heat($0)).frame(width: 16, height: 16) }
            Text("More")
            Spacer()
            RoundedRectangle(cornerRadius: 4).strokeBorder(.yellow, lineWidth: 2).frame(width: 16, height: 16)
            Text("Shiny")
        }
        .font(.caption).foregroundStyle(.secondary).padding(.vertical, 14)
        let best = data.busiest(3).compactMap { key in HuntDay.date(key).map { (key: key, date: $0) } }
        if !best.isEmpty {
            DexHeading(title: Text("Best Days"))
            VStack(spacing: 8) {
                ForEach(best, id: \.key) { b in
                    let most = days.filter { $0.day == b.key }.max { $0.encounters < $1.encounters }
                    Button { show(b.date) } label: {
                        PokemonFactCard(Format.date(b.date), pokemonID: most?.pokemonID ?? 0, name: Pokedex.shared.name(most?.pokemonID ?? 0),
                                        value: Format.number(data.encounters[b.key] ?? 0), unit: "Encounters")
                    }
                    .buttonStyle(OpenRowStyle())
                }
            }
        }
    }

    private func show(_ date: Date) {
        withAnimation(.snappy) {
            day = min(date, Date())
            yearRaw = false
        }
    }

    private func monthTile(_ data: HuntingYear, _ m: Int) -> some View {
        let cells = HuntingYear.cells(year: data.year, month: m), start = cells.compactMap { $0 }.first ?? Date()
        let shinies = data.total(month: m).shinies, future = start > Date()
        return Button { show(start) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(calendar.shortStandaloneMonthSymbols[m - 1]).font(.subheadline.bold())
                    Spacer()
                    if shinies > 0 { Text("\(shinies)").font(.caption.bold().monospacedDigit()).foregroundStyle(Color.gold) }
                }
                VStack(spacing: 2) {
                    // Always six weeks, so all months are the same height.
                    ForEach(0..<6, id: \.self) { w in
                        HStack(spacing: 2) {
                            ForEach(0..<7, id: \.self) { d in
                                let i = w * 7 + d
                                if cells.indices.contains(i), let date = cells[i] {
                                    let key = HuntDay.key(date)
                                    RoundedRectangle(cornerRadius: 3).fill(StatsLook.heat(data.level(key)))
                                        .overlay { if data.shinies[key] != nil { RoundedRectangle(cornerRadius: 3).strokeBorder(.yellow, lineWidth: 1.5) } }
                                } else {
                                    Color.clear
                                }
                            }
                        }
                        .frame(height: 13)
                    }
                }
            }
            .opacity(future ? 0.4 : 1)
        }
        .buttonStyle(OpenRowStyle())
        .disabled(future)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(calendar.standaloneMonthSymbols[m - 1]), \(data.total(month: m).encounters) encounters, \(shinies) shinies")
    }
}

/// What was done on a day: encounters, time, hunts, shinies and other catches.
struct DayView: View {
    let day: Date
    let days: [HuntDay]
    let records: [CaughtRecord]
    @Query private var hunts: [Hunt]

    var body: some View {
        // Ticks only while a timer runs.
        TimelineView(.periodic(from: .now, by: hunts.contains(where: \.isTimerRunning) ? 1 : 60)) { timeline in
            let s = DaySummary(day: day, days: days, hunts: hunts, records: records, now: timeline.date)
            VStack(alignment: .leading, spacing: 8) {
                DexHeading(title: Text(Calendar.current.isDateInToday(day) ? "Today" : Format.date(day)))
                if s.isEmpty {
                    ContentUnavailableView("Nothing Yet", systemImage: "moon.zzz").frame(maxWidth: .infinity)
                } else {
                    HStack(spacing: 8) {
                        OpenBlock(value: Format.number(s.encounters), title: s.encounters == 1 ? "Encounter" : "Encounters")
                        OpenBlock(value: Format.duration(s.seconds), title: "Time")
                        OpenBlock(value: Format.number(s.shinies.count), title: s.shinies.count == 1 ? "Shiny" : "Shinies")
                    }
                    // A few as cards; a filled box would be endless.
                    if s.shinies.count > 4 {
                        DexHeading(title: Text("Shinies"))
                        CatchTiles(records: s.shinies)
                    } else {
                        ForEach(s.shinies) { r in
                            PaneLink(value: r) {
                                PokemonFactCard("Shiny", record: r, value: r.encounters > 0 ? Format.number(r.encounters) : "", unit: r.encounters > 0 ? (r.encounters == 1 ? "Encounter" : "Encounters") : r.game.name)
                            }
                            .buttonStyle(OpenRowStyle())
                        }
                    }
                    ForEach(s.rows) { row in
                        PokemonFactCard("Hunt", pokemonID: row.pokemonID, name: row.title, value: Format.number(row.encounters),
                                        unit: row.seconds >= 1 ? Self.time(row) : row.encounters == 1 ? "Encounter" : "Encounters")
                    }
                    if !s.caught.isEmpty {
                        DexHeading(title: Text("Caught"))
                        CatchTiles(records: s.caught)
                    }
                }
            }
        }
    }

    /// "1:20:00 · 240 per Hour"; the pace needs at least five minutes.
    static func time(_ row: DaySummary.Row) -> String {
        let pace = Int(Double(row.encounters) / max(row.seconds, 1) * 3600)
        guard row.seconds >= 300, pace > 0 else { return Format.duration(row.seconds) }
        return "\(Format.duration(row.seconds)) · \(Format.number(pace)) per Hour"
    }
}

/// The last twenty weeks as small squares, for the Stats screen.
struct RecentDays: View {
    let days: [HuntDay]
    let records: [CaughtRecord]

    /// The first day shown: the start of the week nineteen weeks ago.
    static func start(_ now: Date = Date(), calendar: Calendar = .current) -> Date {
        let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        return calendar.date(byAdding: .day, value: -19 * 7, to: week) ?? week
    }

    var body: some View {
        let calendar = Calendar.current, start = Self.start(), now = Date()
        let from = calendar.component(.year, from: start), to = calendar.component(.year, from: now)
        let years = Dictionary(uniqueKeysWithValues: Set([from, to]).map { ($0, HuntingYear(year: $0, days: days, records: records)) })
        HStack(spacing: 4) {
            ForEach(0..<20, id: \.self) { w in
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { d in
                        let date = calendar.date(byAdding: .day, value: w * 7 + d, to: start) ?? now
                        let key = HuntDay.key(date), data = years[calendar.component(.year, from: date)]
                        RoundedRectangle(cornerRadius: 3).fill(StatsLook.heat(data?.level(key) ?? 0))
                            .overlay { if data?.shinies[key] != nil { RoundedRectangle(cornerRadius: 3).strokeBorder(.yellow, lineWidth: 1.5) } }
                            .opacity(date > now ? 0 : 1)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
