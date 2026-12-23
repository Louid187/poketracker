import SwiftData
import SwiftUI

/// Every ball's chance to catch a Pokémon, best first (0.8.7).
struct CatchChanceView: View {
    let entry: PokemonEntry
    let profileID: UUID?
    @Query private var profiles: [GameProfile]
    @Query private var records: [CaughtRecord]
    @State private var game: Game?
    @State private var s = CatchChance.Situation()
    @State private var more = false

    var body: some View {
        let games = CatchChance.games(for: entry)
        Form {
            if let game, let catching = CatchChance(entry, in: game) {
                Section {
                    HStack(spacing: 12) {
                        SpriteView(id: entry.id, shiny: false).frame(width: 56, height: 56)
                        VStack(alignment: .leading) {
                            Text(entry.displayName).font(.headline)
                            Text("Catch Rate \(catching.rate)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    Picker(selection: Binding(get: { game }, set: { self.game = $0 })) {
                        ForEach(games.reversed()) { Text($0.name).tag($0) }
                    } label: {
                        Text("Game")
                    } currentValueLabel: {
                        game.nameText
                    }
                    .tint(game.color)
                    .id(game)
                    LabeledContent("Level") {
                        TextField("Level", value: clamped($s.level, 1...100), format: .number)
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit().labelsHidden()
                    }
                    Picker("HP", selection: $s.hp) { ForEach(CatchChance.HP.allCases) { Text($0.name).tag($0) } }.segmented()
                    Picker("Status", selection: $s.status) { ForEach(CatchChance.Status.allCases) { Text($0.name).tag($0) } }
                    DisclosureGroup("More", isExpanded: $more) { conditions(catching.era) }
                }
                Section("Balls") {
                    ForEach(rows(catching, game), id: \.ball.id) { row in
                        HStack(spacing: 12) {
                            BallImage(ball: row.ball).frame(width: 28, height: 28)
                            Text(row.ball.name)
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(Self.percent(row.chance)).monospacedDigit().fontWeight(.semibold)
                                if row.chance > 0 && row.chance < 1 {
                                    Text("about \(Self.average(row.chance))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } else {
                ContentUnavailableView("No Game With It", systemImage: "circle.circle")
            }
        }
        .keyboardDismissable()
        .themed()
        .pageTitle("Catch Chance")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard game == nil else { return }
            let profile = profiles.first { $0.id == profileID }
            game = profile.map(\.game).flatMap { games.contains($0) ? $0 : nil } ?? games.last
            if let profile, let dex = RegionalDexes.shared.dex(for: profile.game) {
                let progress = ProfileProgress(dex: dex, records: records.filter { $0.profileID == profile.id }, manual: profile.registered)
                s.species = dex.species.count { progress.state($0) != .missing }
            }
        }
    }

    private func rows(_ catching: CatchChance, _ game: Game) -> [(ball: Ball, chance: Double)] {
        CatchChance.balls(in: game).map { (ball: $0, chance: catching.chance($0.id, s)) }.enumerated()
            .sorted { $0.element.chance == $1.element.chance ? $0.offset < $1.offset : $0.element.chance > $1.element.chance }.map(\.element)
    }

    @ViewBuilder private func conditions(_ era: CatchChance.Era) -> some View {
        if era != .gsc {
            Stepper("Turn \(s.turn)", value: $s.turn, in: 1...50)
            Toggle("Caught Before", isOn: $s.caught)
        }
        if era.rawValue >= CatchChance.Era.gen4.rawValue { Toggle("Night or Cave", isOn: $s.dark) }
        Picker("Water", selection: $s.water) {
            Text("None").tag(CatchChance.Water.none)
            if era != .gsc { Text(era == .gen3 ? "Underwater" : "On Water").tag(CatchChance.Water.surfing) }
            if era != .gen3 && era != .sv { Text("Fishing").tag(CatchChance.Water.fishing) }
        }
        .onChange(of: era, initial: true) {
            if (era == .gsc && s.water == .surfing) || ((era == .gen3 || era == .sv) && s.water == .fishing) { s.water = .none }
        }
        LabeledContent("Your Level") {
            TextField("Your Level", value: clamped($s.yourLevel, 1...100), format: .number)
                .keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit().labelsHidden()
        }
        Toggle("Love Ball Works", isOn: $s.love)
        if era.rawValue >= CatchChance.Era.gen5.rawValue {
            LabeledContent("Species Caught") {
                CountField(title: "Species Caught", value: $s.species).multilineTextAlignment(.trailing).monospacedDigit().labelsHidden()
            }
        }
        if era.rawValue >= CatchChance.Era.swsh.rawValue { Toggle("Catching Charm", isOn: $s.charm) }
        if era == .swsh || era == .bdsp { Toggle("All 8 Badges", isOn: $s.allBadges) }
        if era == .sv {
            Stepper(s.badges == 1 ? "1 Gym Badge" : "\(s.badges) Gym Badges", value: $s.badges, in: 0...8)
            Picker("Capture Power", selection: $s.power) {
                Text("None").tag(0)
                ForEach(1...3, id: \.self) { Text("Lv. \($0)").tag($0) }
            }
            Toggle("Caught Off Guard", isOn: $s.offGuard)
        }
    }

    private func clamped(_ value: Binding<Int>, _ range: ClosedRange<Int>) -> Binding<Int> {
        Binding(get: { value.wrappedValue }, set: { value.wrappedValue = min(max($0, range.lowerBound), range.upperBound) })
    }

    static func percent(_ p: Double) -> String {
        let digits = p >= 0.9995 || p == 0 ? 0 : p >= 0.01 ? 1 : 2
        return "\((min(p, p < 1 ? 0.9999 : 1) * 100).formatted(.number.precision(.fractionLength(digits)).rounded(rule: .down))) %"
    }

    /// Balls until one works, on average.
    static func average(_ p: Double) -> String {
        let n = Int((1 / p).rounded())
        return n <= 1 ? "1 ball" : "\(Format.number(n)) balls"
    }
}
