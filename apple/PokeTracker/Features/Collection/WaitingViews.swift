import SwiftData
import SwiftUI

extension View {
    /// The orange border and arrow of a Pokémon that a catch is waiting to become (0.8.0).
    func waitingBorder(_ on: Bool, radius: CGFloat = 8) -> some View {
        overlay {
            if on { RoundedRectangle(cornerRadius: radius).strokeBorder(.orange, lineWidth: 2) }
        }
        .overlay(alignment: .topTrailing) {
            if on { Image(systemName: "arrow.up.circle.fill").font(.caption).foregroundStyle(.orange).padding(4) }
        }
    }
}

/// On the page of a Pokémon that catches are waiting to become: evolves the only one, or asks which.
struct EvolveSection: View {
    let waiting: [CaughtRecord]
    /// Light or dark for the sheet, which isn't part of the dark page.
    let sheetScheme: ColorScheme
    @Environment(\.modelContext) private var context
    @State private var choosing = false

    var body: some View {
        if let first = waiting.first {
            EntrySection("Needs Evolution") {
                if waiting.count == 1 {
                    WaitingRow(record: first)
                } else {
                    Label("\(waiting.count) to Evolve", systemImage: "arrow.up.circle.fill").foregroundStyle(.orange)
                }
                Button("Evolve", systemImage: "arrow.up.circle.fill") {
                    if waiting.count == 1 { evolve(first) } else { choosing = true }
                }
                .appSheet(isPresented: $choosing) {
                    EvolveChooser(waiting: waiting) { r in
                        choosing = false
                        if let r { evolve(r) }
                    }
                    .environment(\.colorScheme, sheetScheme)
                }
            }
        }
    }

    private func evolve(_ r: CaughtRecord) {
        guard let to = r.evolvesTo else { return }
        withAnimation { CatchActions.evolve(r, to: to, in: context) }
    }
}

/// Which of several waiting catches evolves, each on its own colors.
private struct EvolveChooser: View {
    let waiting: [CaughtRecord]
    /// nil = closed without a choice.
    let choose: (CaughtRecord?) -> Void

    var body: some View {
        let target = waiting.first?.evolvesTo ?? 0
        NavigationStack {
            OpenPage(title: "Evolve", types: Pokedex.shared.entry(target)?.types ?? ["normal"]) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Evolve to").font(.title3.bold())
                        OpenTitle(Pokedex.shared.name(target))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SpriteView(id: target, shiny: waiting.allSatisfy(\.isShiny)).frame(width: 110, height: 110)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                VStack(spacing: 8) {
                    ForEach(waiting) { r in
                        Button { choose(r) } label: {
                            HStack(spacing: 8) {
                                WaitingRow(record: r, onCard: AppLook.shared.colored)
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.up").font(.headline.weight(.heavy)).foregroundStyle(.black)
                                    .frame(width: 42, height: 42).background(.orange, in: .circle).accessibilityHidden(true)
                            }
                            .foregroundStyle(Color.ink)
                            .padding(12).background { TypeFill(pokemonID: r.currentPokemonID) }.clipShape(.rect(cornerRadius: 18))
                        }
                        .buttonStyle(OpenRowStyle())
                    }
                }
            } actions: {
                Button("Cancel", systemImage: "xmark") { choose(nil) }
            }
        }
    }
}

/// A catch with what tells it apart from the others.
struct WaitingRow: View {
    let record: CaughtRecord
    /// On a colored card: everything in white.
    var onCard = false
    @Query private var profiles: [GameProfile]

    var body: some View {
        HStack(spacing: 12) {
            SpriteView(record: record).frame(width: 52, height: 52)
                .shinyBorder(record.isShiny)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(record.nickname.isEmpty ? Pokedex.shared.name(record.currentPokemonID) : record.nickname).font(.headline)
                    if let g = record.gender, g != .genderless { Text(g.symbol).foregroundStyle(g.color) }
                    if let b = Ball.named(record.ballRaw) { BallImage(ball: b).frame(width: 22, height: 22) }
                }
                if let how { Text(how).font(.subheadline) }
                (onCard ? Text(plainPlace).bold() : place).font(.subheadline).foregroundStyle(onCard ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                Text(Self.details(record)).font(.caption).foregroundStyle(onCard ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var plainPlace: String {
        let name = [record.game.name, record.currentlyIn?.name].compactMap { $0 }.joined(separator: " → ")
        guard let p = profiles.first(where: { $0.id == record.profileID }), p.displayName != p.game.name else { return name }
        return "\(name) · \(p.displayName)"
    }

    private var place: Text {
        guard let p = profiles.first(where: { $0.id == record.profileID }), p.displayName != p.game.name else { return record.gameText }
        return Text("\(record.gameText) · \(p.displayName)")
    }

    private var how: String? {
        record.evolvesTo.flatMap { Evolutions.shared.how(from: record.currentPokemonID, to: $0, at: record.location) }
    }

    /// "Shiny · Lv. 12 · Adamant · 22 Dec 2026", only what is known.
    static func details(_ r: CaughtRecord) -> String {
        [r.isShiny ? "Shiny" : nil,
         r.nickname.isEmpty ? nil : Pokedex.shared.name(r.currentPokemonID),
         r.level.map { "Lv. \($0)" }, Nature.named(r.natureRaw)?.name, r.dateLabel]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// How the family evolves, one row per step (0.8.0).
struct EvolutionSteps: View {
    let steps: [Evolutions.Step]

    var body: some View {
        ForEach(steps) { step in
            VStack(alignment: .leading, spacing: 3) {
                Text("\(Pokedex.shared.name(step.from)) → \(Pokedex.shared.name(step.to))").font(.subheadline.weight(.medium))
                ForEach(step.ways, id: \.how) { way in
                    (way.games.isEmpty ? Text(Terms.step(way.how)) : Text("\(Terms.step(way.how)) (\(way.games.namesText()))"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}
