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

/// "3 to evolve" under a progress bar.
struct ToEvolveLabel: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Label("\(count) to Evolve", systemImage: "arrow.up.circle.fill")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.orange)
        }
    }
}

/// On the page of a Pokémon that catches are waiting to become: evolves the only one, or asks which.
struct EvolveSection: View {
    let waiting: [CaughtRecord]
    @Environment(\.modelContext) private var context
    @State private var choosing = false

    var body: some View {
        if let first = waiting.first {
            Section("Needs Evolution") {
                if waiting.count == 1 {
                    WaitingRow(record: first)
                } else {
                    Label("\(waiting.count) to Evolve", systemImage: "arrow.up.circle.fill").foregroundStyle(.orange)
                }
                Button("Evolve", systemImage: "arrow.up.circle.fill") {
                    if waiting.count == 1 { evolve(first) } else { choosing = true }
                }
                .sheet(isPresented: $choosing) {
                    NavigationStack {
                        List(waiting) { r in
                            Button {
                                choosing = false
                                evolve(r)
                            } label: {
                                WaitingRow(record: r).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .themed()
                        .navigationTitle("Evolve")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { choosing = false } } }
                    }
                    .presentationDetents([.medium, .large])
                }
            }
        }
    }

    private func evolve(_ r: CaughtRecord) {
        guard let to = r.evolvesTo else { return }
        withAnimation { CatchActions.evolve(r, to: to, in: context) }
    }
}

/// A catch with what tells it apart from the others.
struct WaitingRow: View {
    let record: CaughtRecord
    @Query private var profiles: [GameProfile]

    var body: some View {
        HStack(spacing: 12) {
            SpriteView(id: record.currentPokemonID, shiny: record.isShiny).frame(width: 52, height: 52)
                .shinyBorder(record.isShiny)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(record.nickname.isEmpty ? Pokedex.shared.name(record.currentPokemonID) : record.nickname).font(.headline)
                    if let g = record.gender, g != .genderless { Text(g.symbol).foregroundStyle(g.color) }
                    if let b = Ball.named(record.ballRaw) { BallImage(ball: b).frame(width: 22, height: 22) }
                }
                if let how { Text(how).font(.subheadline) }
                place.font(.subheadline).foregroundStyle(.secondary)
                Text(Self.details(record)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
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
    let family: [PokemonEntry]
    let game: Game?

    var body: some View {
        ForEach(Evolutions.shared.steps(in: family.map(\.dex), game: game)) { step in
            VStack(alignment: .leading, spacing: 3) {
                Text("\(Pokedex.shared.name(step.from)) → \(Pokedex.shared.name(step.to))").font(.subheadline.weight(.medium))
                ForEach(step.ways, id: \.how) { way in
                    (way.games.isEmpty ? Text(way.how) : Text("\(way.how) (\(way.games.namesText()))"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}
