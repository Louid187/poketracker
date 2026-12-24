import SwiftUI

/// Catches on a line, newest first (user, 2026-12-24: idea 2). Each folds; only the first is open at first.
/// Makes one row per part, so it works in a List and in an open page.
struct CatchTimeline: View {
    let records: [CaughtRecord]
    /// What the user folded or opened. It stays that way when a catch is added or deleted.
    @State private var chosen: [UUID: Bool] = [:]

    static func isOpen(_ index: Int, chosen: Bool?) -> Bool { chosen ?? (index == 0) }

    var body: some View {
        ForEach(Array(records.enumerated()), id: \.element.id) { i, r in
            let open = Self.isOpen(i, chosen: chosen[r.id]), last = i == records.count - 1
            Button {
                withAnimation(.snappy) { chosen[r.id] = !open }
            } label: {
                onLine(first: i == 0, last: last && !open, dot: r.isShiny ? .gold : .ink) { head(r, open: open) }
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            if open {
                PaneLink(value: r) { onLine(first: false, last: last, dot: nil) { detail(r) } }
                    .buttonStyle(OpenRowStyle())
                    // A List adds its own arrow otherwise.
                    .navigationLinkIndicatorVisibility(.hidden)
            }
        }
    }

    private func onLine(first: Bool, last: Bool, dot: Color?, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Rectangle().fill(first ? .clear : .primary.opacity(0.25)).frame(width: 3)
                if let dot { Circle().fill(dot).frame(width: 14, height: 14) }
                Rectangle().fill(last ? .clear : .primary.opacity(0.25)).frame(width: 3)
            }
            .frame(width: 14)
            content()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func head(_ r: CaughtRecord, open: Bool) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(r.dateLabel).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Text(r.displayName).font(.title3.bold())
                    if let g = r.gender, g != .genderless { Text(g.symbol).font(.headline).foregroundStyle(g.color) }
                    if let b = Ball.named(r.ballRaw) { BallImage(ball: b).frame(width: 22, height: 22) }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if !open { SpriteView(record: r).frame(width: 46, height: 42) }
            Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                .rotationEffect(.degrees(open ? 180 : 0)).frame(width: 20).accessibilityHidden(true)
        }
        .padding(.vertical, 8)
    }

    private func detail(_ r: CaughtRecord) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                r.gameText.font(.headline)
                let found = [r.methodName, r.isShiny && r.encounters > 0 ? "after \(Format.number(r.encounters))" : nil].compactMap { $0 }
                if !found.isEmpty { Text(found.joined(separator: " · ")).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
                let badges = Self.badges(r)
                if !badges.isEmpty { WrapLayout(spacing: 6) { ForEach(badges, id: \.text) { Badge(text: $0.text, color: $0.color) } } }
            }
            Spacer(minLength: 0)
            SpriteView(record: r).frame(width: 84, height: 76)
            OpenArrow().frame(width: 20)
        }
        .padding(.bottom, 14)
    }

    static func badges(_ r: CaughtRecord) -> [(text: String, color: Color)] {
        var out: [(text: String, color: Color)] = []
        if r.isPhase { out.append((r.phaseOfPokemonID.map { "Phase of \(Pokedex.shared.name($0))" } ?? "Phase", .orange)) }
        if r.isWaitingToEvolve { out.append((r.evolvesTo.map { "Evolves to \(Pokedex.shared.name($0))" } ?? "Needs Evolution", .orange)) }
        if let to = r.evolvedToPokemonID { out.append(("Evolved to \(Pokedex.shared.name(to))", .green)) }
        if r.shinyCharm { out.append(("Charm", .yellow)) }
        if let form = r.formName { out.append((form, .blue)) }
        if let level = r.level { out.append(("Lv. \(level)", .gray)) }
        return out
    }
}
