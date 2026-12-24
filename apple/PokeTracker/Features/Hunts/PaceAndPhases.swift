import SwiftData
import SwiftUI

/// Every shiny of a hunt on a line, with its encounters, and the phase running now (user, 2026-12-24).
struct PhaseTimelineView: View {
    private let huntID: UUID
    /// Closes the sheet it's in.
    private let done: (() -> Void)?
    @Query private var records: [CaughtRecord]
    @Query private var hunts: [Hunt]

    init(huntID: UUID, done: (() -> Void)? = nil) {
        self.huntID = huntID
        self.done = done
        _records = Query(filter: #Predicate<CaughtRecord> { $0.huntID == huntID })
        _hunts = Query(filter: #Predicate<Hunt> { $0.id == huntID })
    }

    var body: some View {
        let steps = PhaseStep.steps(huntID: huntID, records: records)
        let hunt = hunts.first
        let open = hunt.flatMap { $0.isActive ? $0 : nil }
        let longest = max(steps.map(\.record.encounters).max() ?? 0, open?.phaseEncounters ?? 0, 1)
        // The hunt can be deleted while its shinies stay.
        let main = steps.last { !$0.record.isPhase }?.record ?? steps.last?.record
        let id = hunt?.pokemonID ?? main?.pokemonID ?? 0
        OpenPage(title: "Phases", types: Pokedex.shared.entry(id)?.types ?? ["normal"]) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Phases").font(.headline).opacity(0.75)
                        OpenTitle(hunt?.title ?? main?.pokemonName ?? "Phases")
                        if let game = hunt?.game ?? main?.game { OpenChip { game.nameText } }
                    }
                    Spacer(minLength: 0)
                    SpriteView(id: id).frame(width: 118, height: 104)
                }
                blocks(steps, hunt: hunt)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { i, step in
                    let r = step.record
                    row(first: i == 0, last: i == steps.count - 1 && open == nil, color: r.isPhase ? .ink : .gold,
                        share: Double(r.encounters) / Double(longest), encounters: r.encounters, total: step.total, title: r.pokemonName,
                        tag: r.isPhase ? "Phase \(i + 1)" : nil,
                        detail: [r.dateLabel, r.knownDuration.map(Format.duration)].compactMap { $0 }.joined(separator: " · ")) {
                        SpriteView(id: r.pokemonID)
                    }
                }
                if let open {
                    row(first: steps.isEmpty, last: true, color: .gold, share: Double(open.phaseEncounters) / Double(longest),
                        encounters: open.phaseEncounters, total: open.encounters, title: open.title, tag: "Now",
                        detail: Format.duration(max(open.elapsed() - open.lastShinyElapsed, 0))) {
                        SpriteView(id: open.pokemonID, dimmed: true)
                    }
                }
            }
        } actions: {
            if let done { Button("Done", action: done) }
        }
    }

    private func blocks(_ steps: [PhaseStep], hunt: Hunt?) -> some View {
        let total = max(hunt?.encounters ?? 0, steps.last?.total ?? 0)
        let time = hunt?.elapsed() ?? steps.compactMap(\.record.knownDuration).reduce(0, +)
        return HStack(spacing: 6) {
            HuntBlock(value: "\(steps.count)", title: steps.count == 1 ? "Shiny" : "Shinies")
            HuntBlock(value: Format.number(total), title: "Total")
            if let each = PhaseStep.perShiny(steps) { HuntBlock(value: Format.number(each), title: "per Shiny") }
            if time > 0 { HuntBlock(value: Format.duration(time), title: "Time") }
        }
    }

    private func row(first: Bool, last: Bool, color: Color, share: Double, encounters: Int, total: Int, title: String,
                     tag: String?, detail: String, @ViewBuilder sprite: () -> some View) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Rectangle().fill(first ? .clear : Color.box(0.25)).frame(width: 3)
                Circle().fill(color).frame(width: 14, height: 14)
                Rectangle().fill(last ? .clear : Color.box(0.25)).frame(width: 3)
            }
            .frame(width: 14)
            sprite().frame(width: 62, height: 62)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    if let tag { Text(tag).font(.caption.bold()).foregroundStyle(tag == "Now" ? Color.gold : Color.ink.opacity(0.7)).fixedSize() }
                    Spacer(minLength: 4)
                    Text(Format.number(encounters)).font(.title2.weight(.heavy).monospacedDigit())
                }
                OpenBar(share: share, color: color == Color.gold ? .yellow : Color.ink.opacity(0.8), height: 6)
                HStack {
                    Text(detail).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Text("Total \(Format.number(total))").foregroundStyle(.secondary)
                }
                .font(.caption.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(height: 96)
        .accessibilityElement(children: .combine)
    }
}
