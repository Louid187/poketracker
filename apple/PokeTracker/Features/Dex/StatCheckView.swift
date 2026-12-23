import SwiftUI

/// Which IVs fit the stats you see, and the range of every stat (0.8.7).
struct StatCheckView: View {
    @State private var pokemonID: Int?
    @State private var game: Game
    @State private var level: Int
    @State private var nature: String?
    @State private var seen = [Int?](repeating: nil, count: 6)
    @State private var trained = [Int](repeating: 0, count: 6)
    /// The catch it was opened from: takes the IVs over.
    private let details: Binding<CatchDetails>?
    private let fixed: Bool
    @Environment(\.dismiss) private var dismiss

    init(pokemonID: Int?, game: Game?, details: Binding<CatchDetails>? = nil) {
        let last = AppData.defaults.string(forKey: "lastGame").flatMap(Game.init(rawValue:)) ?? .scarlet
        _pokemonID = State(initialValue: pokemonID)
        _game = State(initialValue: game.flatMap { StatCheck.covers($0) ? $0 : nil } ?? (StatCheck.covers(last) ? last : .scarlet))
        _level = State(initialValue: details?.wrappedValue.level ?? 50)
        _nature = State(initialValue: details?.wrappedValue.nature)
        self.details = details
        fixed = details != nil
    }

    var body: some View {
        let check = pokemonID.flatMap { StatCheck(pokemonID: $0, game: game, level: level, nature: Nature.named(nature)) }
        Form {
            Section {
                if fixed {
                    if let pokemonID { pokemonRow(pokemonID) }
                    LabeledContent("Game") { game.nameText }
                } else {
                    NavigationLink {
                        PokemonPickerView(selection: $pokemonID)
                    } label: {
                        if let pokemonID { pokemonRow(pokemonID) } else { Label("Choose Pokémon", systemImage: "magnifyingglass") }
                    }
                    Picker(selection: $game) {
                        ForEach(Game.byGeneration, id: \.generation) { group in
                            Section("Generation \(group.generation)") {
                                ForEach(group.games.filter(StatCheck.covers)) { Text($0.name).tag($0) }
                            }
                        }
                    } label: {
                        Text("Game")
                    } currentValueLabel: {
                        game.nameText
                    }
                    .tint(game.color)
                    .id(game)
                }
                LabeledContent("Level") {
                    TextField("Level", value: Binding(get: { level }, set: { level = min(max($0, 1), 100) }), format: .number)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit().labelsHidden()
                }
                if CatchDetails.hasNatures(game) {
                    Picker("Nature", selection: $nature) {
                        Text("None").tag(String?.none)
                        ForEach(Nature.all) { n in Text(n.effect.isEmpty ? n.name : "\(n.name) (\(n.effect))").tag(Optional(n.id)) }
                    }
                }
            }
            if let check {
                Section("Your Stats") {
                    ForEach(Facts.statNames.indices, id: \.self) { stat in
                        LabeledContent {
                            HStack(spacing: 10) {
                                if let value = seen[stat] {
                                    if let ivs = check.ivs(stat, value: value, ev: trained[stat]) {
                                        Text(ivs.count == 1 ? "IV \(ivs.lowerBound)" : "IV \(ivs.lowerBound)–\(ivs.upperBound)")
                                            .foregroundStyle(ivs.upperBound == check.maxIV ? .green : .primary)
                                    } else {
                                        Text("Doesn't fit").foregroundStyle(.orange)
                                    }
                                }
                                field("Stat", $seen[stat], width: 56)
                            }
                            .monospacedDigit()
                        } label: {
                            Text(Facts.statNames[stat])
                            let range = check.range(stat, ev: trained[stat])
                            Text("\(range.lowerBound)–\(range.upperBound)").monospacedDigit()
                        }
                    }
                    if let details, let ivs = known(check) {
                        Button("Use These IVs") {
                            var d = details.wrappedValue
                            for (stat, iv) in ivs { d.setIV(stat, iv, max: check.maxIV) }
                            details.wrappedValue = d
                            dismiss()
                        }
                    }
                }
                Section(game.generation < 3 ? "Stat Experience" : "EVs") {
                    ForEach(Facts.statNames.indices, id: \.self) { stat in
                        LabeledContent(Facts.statNames[stat]) {
                            field("EVs", Binding(get: { trained[stat] == 0 ? nil : trained[stat] },
                                                 set: { trained[stat] = min(max($0 ?? 0, 0), StatCheck.maxEV(game)) }), prompt: "0", width: 72)
                        }
                    }
                }
            }
        }
        .keyboardDismissable()
        .themed()
        .pageTitle("Stat Check")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: game) { trained = trained.map { min($0, StatCheck.maxEV(game)) } }
    }

    private func pokemonRow(_ id: Int) -> some View {
        HStack {
            SpriteView(id: id, shiny: false).frame(width: 44, height: 44)
            Text(Pokedex.shared.name(id))
        }
    }

    /// The stats where only one IV fits.
    private func known(_ check: StatCheck) -> [(Int, Int)]? {
        let list = seen.indices.compactMap { stat -> (Int, Int)? in
            guard let value = seen[stat], let ivs = check.ivs(stat, value: value, ev: trained[stat]), ivs.count == 1 else { return nil }
            return (stat, ivs.lowerBound)
        }
        return list.isEmpty ? nil : list
    }

    private func field(_ title: String, _ value: Binding<Int?>, prompt: String = "–", width: CGFloat) -> some View {
        TextField(title, value: value, format: .number.grouping(.never), prompt: Text(prompt))
            .keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit().frame(width: width).labelsHidden()
    }
}
