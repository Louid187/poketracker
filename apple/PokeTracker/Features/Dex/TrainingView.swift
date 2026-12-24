import SwiftUI

/// Where to train a stat in a game, how many battles that takes, and the Pokémon that give points for it.
struct TrainingView: View {
    @State private var stat = 1
    @State private var game: Game
    @State private var training: Training?
    @State private var all = false
    @State private var from: Int? = 0
    @State private var to: Int? = 252
    @AppStorage("trainingTiles") private var tiles = false
    private let store = EncounterStore.shared
    private static let few = 8
    /// Per stat the type whose colors come closest to the stat's.
    private static let looks = ["grass", "electric", "fire", "ice", "water", "poison"]

    init() {
        let last = AppData.defaults.string(forKey: "lastGame").flatMap(Game.init(rawValue:)) ?? .scarlet
        _game = State(initialValue: Training.games.contains(last) ? last : .scarlet)
    }

    var body: some View {
        OpenPage(title: "EV Training", types: [Self.looks[stat]]) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    OpenTitle("EV Training")
                    Spacer()
                    OpenGameMenu(game: $game, fits: Training.games.contains)
                }
                StatButtons(stat: $stat)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 8)
            if let training {
                HStack(spacing: 8) {
                    if !training.spots.isEmpty {
                        Text("EVs").font(.headline)
                        OpenNumber(title: "EVs Now", value: limited($from), prompt: "0")
                        Image(systemName: "arrow.right").font(.footnote.bold()).foregroundStyle(.secondary).accessibilityHidden(true)
                        OpenNumber(title: "EVs Wanted", value: limited($to), prompt: "252")
                    }
                    Spacer()
                    TilesButton(tiles: $tiles)
                }
                .padding(.bottom, 8)
                if !training.spots.isEmpty {
                    DexHeading(title: Text("Best Places"), count: training.spots.count)
                    let shown = all ? training.spots : Array(training.spots.prefix(Self.few))
                    if tiles {
                        lines(shown, of: 2) { spotTile($0) }
                    } else {
                        ForEach(shown) { spotRow($0) }
                    }
                    if !all && training.spots.count > Self.few {
                        Button { all = true } label: {
                            Text("Show All \(training.spots.count)").font(.headline).foregroundStyle(.tint).openRow()
                        }
                        .buttonStyle(OpenRowStyle())
                    }
                }
                DexHeading(title: Text("Pokémon"), count: training.pokemon.count)
                if tiles {
                    lines(training.pokemon.map(Giver.init), of: 4) { pokemonTile($0) }
                } else {
                    ForEach(training.pokemon.map(Giver.init)) { pokemonRow($0) }
                }
            } else {
                DownloadState(failed: store.failed.contains(game)) { await store.load(game) }.frame(maxWidth: .infinity).padding(.top, 30)
            }
        } actions: { EmptyView() }
        .keyboardDismissable()
        .task(id: Key(stat: stat, game: game, loaded: store.files[game] != nil)) {
            all = false
            if store.file(game) == nil {
                training = nil
                await store.load(game)
            }
            guard !Task.isCancelled, let file = store.file(game) else { return }
            training = Training(stat: stat, file: file)
        }
    }

    private struct Key: Hashable {
        let stat: Int
        let game: Game
        let loaded: Bool
    }

    private struct Giver: Identifiable {
        let entry: PokemonEntry
        let points: Int
        var id: Int { entry.id }
    }

    private func limited(_ value: Binding<Int?>) -> Binding<Int?> {
        Binding { value.wrappedValue } set: { value.wrappedValue = $0.map { min(max($0, 0), StatCheck.maxEV(game)) } }
    }

    /// Battles until the wanted EVs are there, on average; nil when they already are.
    static func battles(from: Int, to: Int, points: Double) -> Int? {
        guard to > from, points > 0 else { return nil }
        return Int((Double(to - from) / points - 1e-9).rounded(.up))
    }

    private func battles(_ s: Training.Spot) -> String {
        guard let n = Self.battles(from: from ?? 0, to: to ?? 252, points: s.points) else { return "Done" }
        return n == 1 ? "1 battle" : "\(n) battles"
    }

    private func points(_ s: Training.Spot) -> some View {
        Text("+\(s.points.formatted(.number.precision(.fractionLength(0...1))))").monospacedDigit().foregroundStyle(StatColor.text(stat))
            .accessibilityLabel("\(s.points.formatted(.number.precision(.fractionLength(0...1)))) per battle")
    }

    /// Rows of the page, so only those on screen load.
    private func lines<T: Identifiable, V: View>(_ list: [T], of n: Int, @ViewBuilder tile: @escaping (T) -> V) -> some View {
        let rows = stride(from: 0, to: list.count, by: n).map { Array(list[$0..<min($0 + n, list.count)]) }
        return ForEach(rows, id: \.first?.id) { line in
            HStack(alignment: .top, spacing: 8) {
                ForEach(line) { tile($0) }
                ForEach(line.count..<n, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
            .padding(.bottom, 8)
        }
    }

    private func spotRow(_ s: Training.Spot) -> some View {
        PaneLink(value: PlaceRoute(game: game, location: s.location, area: s.area)) {
            HStack(spacing: 12) {
                SpriteView(id: s.pokemon[0], shiny: false).frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.title).font(.headline).lineLimit(2)
                    Text([s.method, s.when].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                    Text(s.pokemon.prefix(3).map(Pokedex.shared.name).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    points(s).font(.title2.bold())
                    Text(battles(s)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .fixedSize()
            }
            .openRow(6)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
    }

    private func spotTile(_ s: Training.Spot) -> some View {
        PaneLink(value: PlaceRoute(game: game, location: s.location, area: s.area)) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    SpriteView(id: s.pokemon[0], shiny: false).frame(width: 38, height: 38)
                    VStack(alignment: .leading, spacing: 0) {
                        points(s).font(.title3.bold())
                        Text(battles(s)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Text(s.title).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
                Text([s.method, s.when].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StatColor.bar(stat).opacity(0.13), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
    }

    private func pokemonRow(_ g: Giver) -> some View {
        PaneLink(value: g.entry) {
            HStack(spacing: 12) {
                SpriteView(id: g.id, shiny: false).frame(width: 46, height: 46)
                Text(g.entry.displayName).font(.headline)
                Spacer(minLength: 0)
                Text("+\(g.points)").font(.title3.bold().monospacedDigit()).foregroundStyle(StatColor.text(stat))
            }
            .openRow()
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
    }

    private func pokemonTile(_ g: Giver) -> some View {
        PaneLink(value: g.entry) {
            VStack(spacing: 1) {
                SpriteView(id: g.id, shiny: false).frame(width: 60, height: 60)
                Text(g.entry.displayName).font(.caption).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                Text("+\(g.points)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(StatColor.text(stat))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
    }
}

/// The six stats as buttons on the colors.
private struct StatButtons: View {
    @Binding var stat: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(Facts.statNames.indices, id: \.self) { s in
                Button { stat = s } label: {
                    Text(Facts.statNames[s]).font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(s == stat ? (scheme == .light ? Color.white : .black) : .primary)
                        .background(.primary.opacity(s == stat ? 1 : 0.13), in: .capsule)
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityAddTraits(s == stat ? .isSelected : [])
            }
        }
    }
}
