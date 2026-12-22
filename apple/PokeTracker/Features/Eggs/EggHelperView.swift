import SwiftData
import SwiftUI

/// Steps to hatch an egg; opened from a hunt also its eggs in boxes of 30 and what's still to hatch.
struct EggHelperView: View {
    let entry: PokemonEntry
    var hunt: Hunt?
    /// After a box was added to the hunt.
    var onAdd: () -> Void = {}
    @Environment(\.modelContext) private var context
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @AppStorage("eggHatchAbility") private var ability = true
    @State private var picked: Game?
    @Query private var days: [HuntDay]

    private var games: [Game] { EggData.shared.games(for: entry) }
    private var game: Game {
        if let hunt { return hunt.game }
        if let picked { return picked }
        let last = Game(rawValue: lastGameRaw)
        return last.flatMap { games.contains($0) ? $0 : nil } ?? games.last ?? .scarlet
    }

    var body: some View {
        let root = EggData.hatched(entry)
        Form {
            Section {
                HStack(spacing: 14) {
                    SpriteView(id: root == entry.dex ? entry.id : root, shiny: hunt != nil).frame(width: 64, height: 64)
                    LabeledContent("Hatches", value: root == entry.dex ? entry.displayName : Pokedex.shared.name(root))
                }
                if hunt == nil {
                    Picker(selection: Binding(get: { game }, set: { picked = $0 })) {
                        ForEach(games) { Text($0.name).tag($0) }
                    } label: {
                        Text("Game")
                    } currentValueLabel: {
                        game.nameText
                    }
                    .tint(game.color)
                    .id(game)
                }
                if EggData.shared.hasAbility(game) {
                    Toggle("Flame Body or Magma Armor", isOn: $ability)
                }
            }
            if let steps = EggData.shared.steps(entry, in: game, ability: ability) {
                Section("Steps") {
                    LabeledContent("One Egg", value: "≈ \(Format.number(steps))")
                    LabeledContent("Per Egg with \(EggData.party) in the Party",
                                   value: "≈ \(Format.number(steps / EggData.party))")
                    LabeledContent("Box of \(EggData.box), \(EggData.party) at a Time",
                                   value: "≈ \(Format.number(steps * EggData.box / EggData.party))")
                }
                if let hunt { huntSections(hunt, steps: steps) }
            }
        }
        .themed()
        .navigationTitle("Egg Helper")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func huntSections(_ hunt: Hunt, steps: Int) -> some View {
        Section("This Hunt") {
            LabeledContent("Eggs", value: Format.number(hunt.phaseEncounters))
            LabeledContent("Boxes", value: EggData.boxes(hunt.phaseEncounters))
            if let pace = HuntPace.of(hunt, days: days) {
                LabeledContent("Eggs per Hour", value: Format.number(Int(pace.perHour.rounded())))
            }
            if hunt.isActive && !hunt.isOnHold {
                Button("Add Box of \(EggData.box) Eggs", systemImage: "plus.square.on.square") {
                    withAnimation { hunt.addEncounters(EggData.box) }
                    try? context.save()
                    onAdd()
                }
            }
        }
        ForEach([0.5, 0.9], id: \.self) { chance in
            let left = max(hunt.odds.encounters(forChance: chance) - hunt.phaseEncounters, 0)
            Section("To \(Int(chance * 100)) % Chance") {
                if left == 0 {
                    Label("Reached", systemImage: "checkmark.circle.fill")
                } else {
                    LabeledContent("Eggs", value: Format.number(left))
                    LabeledContent("Boxes", value: EggData.boxes(left))
                    // Five eggs hatch on the same steps.
                    LabeledContent("Steps, \(EggData.party) at a Time",
                                   value: "≈ \(Format.number((left + EggData.party - 1) / EggData.party * steps))")
                }
            }
        }
    }
}

/// Opens the egg helper from a Breeding or Masuda hunt.
struct EggPill: View {
    let hunt: Hunt
    let onAdd: () -> Void
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label(EggData.boxes(hunt.phaseEncounters), systemImage: "oval.portrait")
                .font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityLabel("Egg Helper")
        .sheet(isPresented: $showing) {
            if let entry = Pokedex.shared.entry(hunt.pokemonID) {
                NavigationStack {
                    EggHelperView(entry: entry, hunt: hunt, onAdd: onAdd)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showing = false } } }
                }
            }
        }
    }
}
