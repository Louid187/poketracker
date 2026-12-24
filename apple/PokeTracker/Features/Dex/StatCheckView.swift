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
    @State private var showTrained = false
    /// The catch it was opened from: takes the IVs over.
    private let details: Binding<CatchDetails>?
    private let fixed: Bool
    @Environment(\.dismiss) private var dismiss
    /// The stat being typed.
    @FocusState private var typing: Int?

    init(pokemonID: Int?, game: Game?, details: Binding<CatchDetails>? = nil) {
        let last = AppData.defaults.string(forKey: "lastGame").flatMap(Game.init(rawValue:)) ?? .scarlet
        _pokemonID = State(initialValue: pokemonID)
        _game = State(initialValue: game.flatMap { StatCheck.covers($0) ? $0 : nil } ?? (StatCheck.covers(last) ? last : .scarlet))
        _now = State(initialValue: .init(level: details?.wrappedValue.level ?? 50))
        _nature = State(initialValue: details?.wrappedValue.nature)
        self.details = details
        fixed = details != nil
    }

    private var types: [String] { pokemonID.flatMap(Pokedex.shared.entry)?.types ?? ["psychic"] }

    var body: some View {
        let check = pokemonID.flatMap { StatCheck(pokemonID: $0, game: game, level: now.level, nature: Nature.named(nature)) }
        let ivs = pokemonID.flatMap {
            IVCheck(pokemonID: $0, game: game, nature: Nature.named(nature), readings: earlier + [now], characteristic: characteristic, ratings: ratings)
        }
        OpenPage(title: "IV Calculator", types: types) {
            top
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if let check, let ivs {
                IVHexagon(check: ivs)
                header
                ForEach(Facts.statNames.indices, id: \.self) { line($0, check, ivs) }
                if let type = ivs.hiddenPower(in: game) {
                    HStack { Text("Hidden Power").font(.headline); Spacer(); TypeBadge(type: type) }.openRow()
                }
                if let details, !ivs.known.isEmpty {
                    Button {
                        var d = details.wrappedValue
                        for (stat, iv) in ivs.known { d.setIV(stat, iv, max: ivs.maxIV) }
                        details.wrappedValue = d
                        dismiss()
                    } label: {
                        Text("Use These IVs").font(.headline).foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 46).background(.yellow, in: .capsule)
                    }
                    .buttonStyle(OpenRowStyle())
                    .padding(.vertical, 10)
                }
                Color.clear.frame(height: 10)
                if IVCheck.Characteristic.has(game) {
                    NavigationLink { CharacteristicList(types: types, selection: $characteristic) } label: {
                        row("Characteristic", characteristic?.name ?? "None", "chevron.right")
                    }
                    .buttonStyle(OpenRowStyle())
                    if !ivs.characteristicFits {
                        Label("Doesn't Fit the Stats", systemImage: "exclamationmark.triangle").foregroundStyle(.orange).openRow()
                    }
                }
                ForEach(earlier) { r in
                    HStack {
                        Text("Lv. \(r.level)").font(.headline)
                        Spacer()
                        Text(r.seen.map { $0.map(String.init) ?? "–" }.joined(separator: " · ")).monospacedDigit().foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Button("Remove", systemImage: "xmark.circle.fill") { earlier.removeAll { $0.id == r.id } }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                    .openRow()
                }
                Button {
                    earlier.append(now)
                    now = .init(level: min(now.level + 1, 100), trained: now.trained)
                } label: {
                    row("Add Another Level", "", "plus")
                }
                .buttonStyle(OpenRowStyle())
                .disabled(untyped).opacity(untyped ? 0.4 : 1)
                if IVCheck.Rating.has(game) {
                    let given = ratings.count { $0 != nil }
                    fold("Rating in the Game", given == 0 ? "None" : "\(given) of 6", $showRatings)
                    if showRatings { unfolded(rating) }
                }
                let total = now.trained.reduce(0, +)
                fold(game.generation < 3 ? "Stat Experience" : "EVs", total == 0 ? "None" : "\(total)", $showTrained)
                if showTrained { unfolded(trained) }
            }
        } actions: { EmptyView() }
        // Room for the buttons above the keyboard, so they never cover the stat being typed.
        .safeAreaInset(edge: .bottom, spacing: 0) { if typing != nil { Color.clear.frame(height: 56) } }
        .keyboardDismissable(next: typing.flatMap { $0 < 5 ? $0 + 1 : nil }.map { stat in { typing = stat } })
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

    private var untyped: Bool { now.seen.allSatisfy { $0 == nil } }

    private var top: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("IV Calculator").font(.headline).opacity(0.75)
                    if fixed { name } else {
                        NavigationLink { PokemonPickerView(selection: $pokemonID) } label: { name }.buttonStyle(OpenRowStyle())
                    }
                }
                Spacer(minLength: 0)
                if let pokemonID { SpriteView(id: pokemonID, shiny: false).frame(width: 96, height: 96) }
            }
            WrapLayout(spacing: 6) {
                if fixed { OpenChip { game.nameText } } else { OpenGameMenu(game: $game, fits: StatCheck.covers) }
                OpenLevel(level: $now.level)
                if CatchDetails.hasNatures(game) {
                    NavigationLink { NatureList(types: types, selection: $nature) } label: {
                        OpenChip { Text(Nature.named(nature)?.name ?? "Nature") }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nature")
                    .accessibilityValue(Nature.named(nature)?.name ?? "None")
                }
            }
        }
        .padding(.bottom, 34)
    }

    private var name: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            OpenTitle(pokemonID.map(Pokedex.shared.name) ?? "Choose Pokémon")
            if !fixed { Image(systemName: "chevron.right").font(.headline).opacity(0.6) }
        }
    }

    private static let nameWidth: CGFloat = 70, ivWidth: CGFloat = 62

    private var header: some View {
        HStack(spacing: 10) {
            Text("Stat").frame(width: Self.nameWidth, alignment: .leading)
            Text("Worst to Best").frame(maxWidth: .infinity)
            Text("Yours").frame(width: 56)
            Text("IV").frame(width: Self.ivWidth, alignment: .trailing)
        }
        .font(.caption.bold()).foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    private func line(_ stat: Int, _ check: StatCheck, _ ivs: IVCheck) -> some View {
        let range = check.range(stat, ev: now.trained[stat])
        let at = now.seen[stat].map { min(max(Double($0 - range.lowerBound) / Double(max(range.count - 1, 1)), 0), 1) }
        return HStack(spacing: 10) {
            StatColor.name(stat).font(.headline).lineLimit(1).minimumScaleFactor(0.8).frame(width: Self.nameWidth, alignment: .leading)
            VStack(spacing: 4) {
                Capsule().fill(Color.track(0.13)).frame(height: 8)
                    .overlay {
                        GeometryReader { g in
                            if let at { Capsule().fill(StatColor.bar(stat)).frame(width: max(8, g.size.width * at)) }
                        }
                    }
                    .animation(StatMotion.change, value: at)
                HStack { Text("\(range.lowerBound)"); Spacer(minLength: 0); Text("\(range.upperBound)") }
                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            .accessibilityElement()
            .accessibilityLabel("\(Facts.statNames[stat]), \(range.lowerBound) to \(range.upperBound)")
            OpenNumber(title: Facts.statNames[stat], value: $now.seen[stat]).focused($typing, equals: stat)
            Group {
                if let label = ivs.label(stat) {
                    if ivs.isNarrowed(stat) {
                        Text(label.replacing("IV ", with: "")).font(.title3.bold().monospacedDigit()).lineLimit(1)
                            .foregroundStyle(ivs.ivs[stat].last == ivs.maxIV ? .green : .primary)
                            .accessibilityLabel(label)
                    } else {
                        Text("–").foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                } else {
                    Text("Doesn't fit").font(.caption.bold()).foregroundStyle(.orange)
                }
            }
            .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.trailing)
            .frame(width: Self.ivWidth, alignment: .trailing)
        }
        .frame(minHeight: 50)
    }

    private func row(_ title: String, _ value: String, _ symbol: String) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.headline)
            Spacer()
            Text(value).foregroundStyle(.secondary).lineLimit(1)
            Image(systemName: symbol).font(.footnote.bold()).foregroundStyle(.secondary)
        }
        .openRow()
        .contentShape(.rect)
    }

    private func fold(_ title: String, _ value: String, _ open: Binding<Bool>) -> some View {
        Button { withAnimation { open.wrappedValue.toggle() } } label: {
            row(title, value, open.wrappedValue ? "chevron.up" : "chevron.down")
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityHint(open.wrappedValue ? "Collapse" : "Expand")
    }

    /// One block: the lazy page leaves rows blank that share their ids with the stats above.
    private func unfolded<V: View>(_ row: @escaping (Int) -> V) -> some View {
        VStack(spacing: 0) { ForEach(Facts.statNames.indices, id: \.self, content: row) }
    }

    private func rating(_ stat: Int) -> some View {
        HStack {
            StatColor.name(stat).font(.headline)
            Spacer()
            Picker(Facts.statNames[stat], selection: $ratings[stat]) {
                Text("None").tag(IVCheck.Rating?.none)
                ForEach(IVCheck.Rating.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }
            .labelsHidden()
        }
        .openRow().padding(.leading, 16)
    }

    private func trained(_ stat: Int) -> some View {
        HStack {
            StatColor.name(stat).font(.headline)
            Spacer()
            OpenNumber(title: "\(Facts.statNames[stat]) EVs",
                       value: Binding(get: { now.trained[stat] == 0 ? nil : now.trained[stat] },
                                      set: { now.trained[stat] = min(max($0 ?? 0, 0), StatCheck.maxEV(game)) }), prompt: "0", width: 76)
        }
        .openRow().padding(.leading, 16)
    }
}

/// The lines of the summary, by the stat they're about.
private struct CharacteristicList: View {
    let types: [String]
    @Binding var selection: IVCheck.Characteristic?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ChoicePage(title: "Characteristic", types: types) {
            ForEach(IVCheck.Characteristic.all, id: \.self) { lines in
                DexHeading(title: StatColor.name(lines[0].stat))
                ForEach(lines) { c in
                    ChoiceRow(on: selection == c) { selection = c; dismiss() } label: { Text(c.name).font(.headline) }
                }
            }
        } actions: {
            Button("Clear") { selection = nil; dismiss() }.disabled(selection == nil)
        }
    }
}
