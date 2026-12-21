import SwiftData
import SwiftUI

enum DayRoute: Hashable { case today }

/// What was done on a day: encounters, time, hunts, shinies and other catches.
struct DoneTodayView: View {
    @Query private var days: [HuntDay]
    @Query private var hunts: [Hunt]
    @Query private var records: [CaughtRecord]
    @State private var day: Date

    init(day: Date = Date()) { _day = State(initialValue: min(day, Date())) }

    private let columns = [GridItem(.adaptive(minimum: 64), spacing: 8)]
    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        // Ticks only while a timer runs.
        TimelineView(.periodic(from: .now, by: hunts.contains(where: \.isTimerRunning) ? 1 : 60)) { timeline in
            let s = DaySummary(day: day, days: days, hunts: hunts, records: records, now: timeline.date)
            List {
                Section {
                    HStack {
                        Button { move(-1) } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel("Previous Day")
                        Spacer()
                        DatePicker("Day", selection: $day, in: ...Date(), displayedComponents: .date).labelsHidden()
                        Spacer()
                        Button { move(1) } label: { Image(systemName: "chevron.right") }
                            .disabled(isToday)
                            .accessibilityLabel("Next Day")
                    }
                    .buttonStyle(.borderless)
                    HStack {
                        stat("Encounters", Format.number(s.encounters))
                        Divider()
                        stat("Time", Format.duration(s.seconds))
                        Divider()
                        stat("Shinies", Format.number(s.shinies.count))
                    }
                    .padding(.vertical, 6)
                }
                if s.isEmpty {
                    ContentUnavailableView("Nothing Yet", systemImage: "moon.zzz")
                        .listRowBackground(Color.clear)
                }
                if !s.shinies.isEmpty { catches("Shinies", s.shinies, shiny: true) }
                if !s.rows.isEmpty {
                    Section("Hunts") {
                        ForEach(s.rows) { row in
                            HStack(spacing: 12) {
                                SpriteView(id: row.pokemonID).frame(width: 48, height: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.title).lineLimit(1)
                                    if row.seconds >= 1 {
                                        Text(Self.time(row)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(Format.number(row.encounters)).font(.title3.monospacedDigit().weight(.semibold))
                            }
                        }
                    }
                }
                if !s.caught.isEmpty { catches("Caught", s.caught, shiny: false) }
            }
        }
        .themed()
        .navigationTitle(isToday ? "Done Today" : Format.date(day))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// "1:20:00 · 240 per Hour"; the pace needs at least five minutes.
    static func time(_ row: DaySummary.Row) -> String {
        guard row.seconds >= 300, row.encounters > 0 else { return Format.duration(row.seconds) }
        return "\(Format.duration(row.seconds)) · \(Format.number(Int(Double(row.encounters) / row.seconds * 3600))) per Hour"
    }

    private func move(_ n: Int) {
        guard let d = Calendar.current.date(byAdding: .day, value: n, to: day) else { return }
        day = min(d, Date())
    }

    private func catches(_ title: String, _ list: [CaughtRecord], shiny: Bool) -> some View {
        Section(title) {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(list) { r in
                    SpriteView(id: r.pokemonID, shiny: shiny)
                        .frame(width: 60, height: 60)
                        .accessibilityLabel(r.pokemonName)
                }
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold().monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
