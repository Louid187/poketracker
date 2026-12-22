import SwiftData
import SwiftUI

/// Encounters per hour and the time left until 50 % and 90 % chance. Hidden until there's a pace.
struct PaceRow: View {
    let hunt: Hunt
    @Query private var days: [HuntDay]

    init(hunt: Hunt) {
        self.hunt = hunt
        let id = hunt.id
        _days = Query(filter: #Predicate<HuntDay> { $0.huntID == id })
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { ctx in
            if let pace = HuntPace.of(hunt, days: days, now: ctx.date) {
                let odds = hunt.targetOdds ?? hunt.odds
                HStack {
                    cell("per Hour", Format.number(Int(pace.perHour.rounded())))
                    ForEach([0.5, 0.9], id: \.self) { chance in
                        Divider().frame(height: 28)
                        cell("to \(Int(chance * 100)) %",
                             pace.secondsLeft(to: chance, encounters: (hunt.targetHistory ?? hunt.history).equivalent, odds: odds)
                                .map { "≈ " + Format.hours($0) } ?? "Reached")
                    }
                }
                .padding(.vertical, 8)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private func cell(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.subheadline.weight(.semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Every shiny of a hunt in order, with its encounters, and the phase running now.
struct PhaseTimelineView: View {
    private let huntID: UUID
    @Query private var records: [CaughtRecord]
    @Query private var hunts: [Hunt]

    init(huntID: UUID) {
        self.huntID = huntID
        _records = Query(filter: #Predicate<CaughtRecord> { $0.huntID == huntID })
        _hunts = Query(filter: #Predicate<Hunt> { $0.id == huntID })
    }

    var body: some View {
        let steps = PhaseStep.steps(huntID: huntID, records: records)
        let hunt = hunts.first
        let open = hunt.flatMap { $0.isActive ? $0 : nil }
        let longest = max(steps.map(\.record.encounters).max() ?? 0, open?.phaseEncounters ?? 0, 1)
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { i, step in
                    let r = step.record
                    row(first: i == 0, last: i == steps.count - 1 && open == nil,
                        color: r.isPhase ? .orange : .yellow, share: Double(r.encounters) / Double(longest),
                        encounters: r.encounters, total: step.total, title: r.pokemonName,
                        badge: r.isPhase ? "Phase \(i + 1)" : nil,
                        detail: [r.dateLabel, r.knownDuration.map(Format.duration)].compactMap { $0 }.joined(separator: " · ")) {
                        SpriteView(id: r.pokemonID)
                    }
                }
                if let open {
                    row(first: steps.isEmpty, last: true, color: .secondary, share: Double(open.phaseEncounters) / Double(longest),
                        encounters: open.phaseEncounters, total: open.encounters, title: open.title, badge: "Now",
                        detail: Format.duration(max(open.elapsed() - open.lastShinyElapsed, 0))) {
                        SpriteView(id: open.pokemonID, dimmed: true)
                    }
                }
            }
            .padding()
        }
        .themed()
        .navigationTitle("Phases")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(first: Bool, last: Bool, color: Color, share: Double, encounters: Int, total: Int, title: String,
                     badge: String?, detail: String, @ViewBuilder sprite: () -> some View) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Rectangle().fill(first ? .clear : Color.secondary.opacity(0.4)).frame(width: 3)
                Circle().fill(color).frame(width: 16, height: 16)
                Rectangle().fill(last ? .clear : Color.secondary.opacity(0.4)).frame(width: 3)
            }
            .frame(width: 16)
            sprite().frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).font(.headline).lineLimit(1)
                    if let badge { Badge(text: badge, color: color) }
                    Spacer(minLength: 0)
                    Text(Format.number(encounters)).font(.headline.monospacedDigit())
                }
                GeometryReader { g in
                    Capsule().fill(color.gradient).frame(width: max(g.size.width * share, 4))
                }
                .frame(height: 6)
                HStack {
                    Text(detail)
                    Spacer(minLength: 4)
                    Text("Total \(Format.number(total))")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
        .frame(height: 92)
    }
}
