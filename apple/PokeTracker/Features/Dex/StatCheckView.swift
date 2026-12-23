import SwiftUI

/// The IV Calculator: which IVs fit the stats you see, and the range of every stat (0.8.7).
struct StatCheckView: View {
    @State private var pokemonID: Int?
    @State private var game: Game
    @State private var nature: String?
    @State private var now: IVCheck.Reading
    /// The same Pokémon at earlier levels.
    @State private var earlier: [IVCheck.Reading] = []
    @State private var characteristic: IVCheck.Characteristic?
    @State private var ratings = [IVCheck.Rating?](repeating: nil, count: 6)
    @State private var showRatings = false
    /// The catch it was opened from: takes the IVs over.
    private let details: Binding<CatchDetails>?
    private let fixed: Bool
    @Environment(\.dismiss) private var dismiss

    init(pokemonID: Int?, game: Game?, details: Binding<CatchDetails>? = nil) {
        let last = AppData.defaults.string(forKey: "lastGame").flatMap(Game.init(rawValue:)) ?? .scarlet
        _pokemonID = State(initialValue: pokemonID)
        _game = State(initialValue: game.flatMap { StatCheck.covers($0) ? $0 : nil } ?? (StatCheck.covers(last) ? last : .scarlet))
        _now = State(initialValue: .init(level: details?.wrappedValue.level ?? 50))
        _nature = State(initialValue: details?.wrappedValue.nature)
        self.details = details
        fixed = details != nil
    }

    var body: some View {
        let check = pokemonID.flatMap { StatCheck(pokemonID: $0, game: game, level: now.level, nature: Nature.named(nature)) }
        let ivs = pokemonID.flatMap {
            IVCheck(pokemonID: $0, game: game, nature: Nature.named(nature), readings: earlier + [now], characteristic: characteristic, ratings: ratings)
        }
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
                    TextField("Level", value: Binding(get: { now.level }, set: { now.level = min(max($0, 1), 100) }), format: .number)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit().labelsHidden()
                }
                if CatchDetails.hasNatures(game) {
                    NaturePicker(selection: $nature)
                }
                if IVCheck.Characteristic.has(game) {
                    Picker("Characteristic", selection: $characteristic) {
                        Text("None").tag(IVCheck.Characteristic?.none)
                        ForEach(IVCheck.Characteristic.all, id: \.self) { lines in
                            Section(Facts.statNames[lines[0].stat]) {
                                ForEach(lines) { Text($0.name).tag(Optional($0)) }
                            }
                        }
                    }
                    .pickerStyle(.navigationLink)
                    if ivs?.characteristicFits == false {
                        Label("Doesn't Fit the Stats", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
            }
            if let check, let ivs {
                Section("Your Stats") {
                    ForEach(Facts.statNames.indices, id: \.self) { stat in
                        LabeledContent {
                            HStack(spacing: 10) {
                                if let label = ivs.label(stat) {
                                    if ivs.isNarrowed(stat) {
                                        Text(label).foregroundStyle(ivs.ivs[stat].last == ivs.maxIV ? .green : .primary)
                                    }
                                } else {
                                    Text("Doesn't fit").foregroundStyle(.orange)
                                }
                                field("Stat", $now.seen[stat], width: 56)
                            }
                            .monospacedDigit()
                        } label: {
                            Text(Facts.statNames[stat])
                            let range = check.range(stat, ev: now.trained[stat])
                            Text("\(range.lowerBound)–\(range.upperBound)").monospacedDigit()
                        }
                    }
                    if let type = ivs.hiddenPower(in: game) {
                        LabeledContent("Hidden Power") { TypeBadge(type: type) }
                    }
                    if let details, !ivs.known.isEmpty {
                        Button("Use These IVs") {
                            var d = details.wrappedValue
                            for (stat, iv) in ivs.known { d.setIV(stat, iv, max: ivs.maxIV) }
                            details.wrappedValue = d
                            dismiss()
                        }
                    }
                }
                Section {
                    ForEach(earlier) { r in
                        LabeledContent("Lv. \(r.level)", value: r.seen.map { $0.map(String.init) ?? "–" }.joined(separator: " · ")).monospacedDigit()
                    }
                    .onDelete { earlier.remove(atOffsets: $0) }
                    Button("Add Another Level", systemImage: "plus") {
                        earlier.append(now)
                        now = .init(level: min(now.level + 1, 100), trained: now.trained)
                    }
                    .disabled(now.seen.allSatisfy { $0 == nil })
                    if IVCheck.Rating.has(game) {
                        DisclosureGroup("Rating in the Game", isExpanded: $showRatings) {
                            ForEach(Facts.statNames.indices, id: \.self) { stat in
                                Picker(Facts.statNames[stat], selection: $ratings[stat]) {
                                    Text("None").tag(IVCheck.Rating?.none)
                                    ForEach(IVCheck.Rating.allCases) { Text($0.rawValue).tag(Optional($0)) }
                                }
                            }
                        }
                    }
                }
                Section(game.generation < 3 ? "Stat Experience" : "EVs") {
                    ForEach(Facts.statNames.indices, id: \.self) { stat in
                        LabeledContent(Facts.statNames[stat]) {
                            field("EVs", Binding(get: { now.trained[stat] == 0 ? nil : now.trained[stat] },
                                                 set: { now.trained[stat] = min(max($0 ?? 0, 0), StatCheck.maxEV(game)) }), prompt: "0", width: 72)
                        }
                    }
                }
            }
        }
        .keyboardDismissable()
        .themed()
        .pageTitle("IV Calculator")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: game) {
            now.trained = now.trained.map { min($0, StatCheck.maxEV(game)) }
            earlier = []
        }
        .onChange(of: pokemonID) {
            now.seen = Array(repeating: nil, count: 6)
            earlier = []
            characteristic = nil
            ratings = Array(repeating: nil, count: 6)
        }
    }

    private func pokemonRow(_ id: Int) -> some View {
        HStack {
            SpriteView(id: id, shiny: false).frame(width: 44, height: 44)
            Text(Pokedex.shared.name(id))
        }
    }

    private func field(_ title: String, _ value: Binding<Int?>, prompt: String = "–", width: CGFloat) -> some View {
        TextField(title, value: value, format: .number.grouping(.never), prompt: Text(prompt))
            .keyboardType(.numberPad).multilineTextAlignment(.trailing).monospacedDigit().frame(width: width).labelsHidden()
    }
}
