import SwiftUI

/// A tool of the Dex that works on one Pokémon.
enum PokemonTool: Hashable {
    case catchChance, eggs

    var title: String { self == .eggs ? "Egg Helper" : "Catch Chance" }
    func works(_ entry: PokemonEntry) -> Bool {
        self == .eggs ? !EggData.shared.games(for: entry).isEmpty : !CatchChance.games(for: entry).isEmpty
    }
    func route(_ entry: PokemonEntry) -> FactRoute { self == .eggs ? .eggs(entry) : .catchChance(entry, nil) }
}

/// Every Pokémon a tool works for; tapping one opens it there.
struct PokemonToolList: View {
    let tool: PokemonTool
    @State private var search = ""
    @State private var fitting: Set<Int>?

    var body: some View {
        let shown = Pokedex.shared.search(search).filter { fitting?.contains($0.id) ?? false }
        List(shown) { e in
            PaneLink(value: tool.route(e)) {
                HStack(spacing: 12) {
                    SpriteView(id: e.id, shiny: false).frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text(e.displayName)
                        Text(e.dexLabel).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
            .themedPlainRow()
        }
        .listStyle(.plain)
        .overlay {
            if fitting == nil { ProgressView() } else if shown.isEmpty { ContentUnavailableView("No Pokémon", systemImage: "magnifyingglass") }
        }
        .pinnedSearch(text: $search, prompt: "Name or number")
        .themed()
        .pageTitle(tool.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if fitting == nil { fitting = Set(Pokedex.shared.entries.filter(tool.works).map(\.id)) } }
    }
}

/// Every ability with what it does.
struct AbilityListView: View {
    @State private var search = ""

    var body: some View {
        let shown = Facts.shared.abilityNames.filter { search.isEmpty || $0.name.matchesSearch(search) }
        List(shown, id: \.id) { a in
            PaneLink(value: FactRoute.ability(a.id, nil)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.name)
                    Text(Facts.shared.ability(a.id)?.d ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .themedPlainRow()
        }
        .listStyle(.plain)
        .overlay { if shown.isEmpty { ContentUnavailableView("No Abilities", systemImage: "sparkles") } }
        .pinnedSearch(text: $search, prompt: "Ability")
        .themed()
        .pageTitle("Abilities")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Where to train a stat in a game, and the Pokémon that give points for it.
struct TrainingView: View {
    @State private var stat = 1
    @State private var game: Game
    @State private var training: Training?
    @State private var all = false
    private let store = EncounterStore.shared
    private static let few = 8

    init() {
        let last = AppData.defaults.string(forKey: "lastGame").flatMap(Game.init(rawValue:)) ?? .scarlet
        _game = State(initialValue: Training.games.contains(last) ? last : .scarlet)
    }

    var body: some View {
        List {
            Section {
                Picker("Stat", selection: $stat) {
                    ForEach(Facts.statNames.indices, id: \.self) { Text(Facts.statNames[$0]).tag($0) }
                }
                Picker(selection: $game) {
                    ForEach(Game.byGeneration, id: \.generation) { group in
                        let games = group.games.filter(Training.games.contains)
                        if !games.isEmpty {
                            Section("Generation \(group.generation)") { ForEach(games) { Text($0.name).tag($0) } }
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
            if let training {
                if !training.spots.isEmpty {
                    Section("Best Places") {
                        ForEach(all ? training.spots : Array(training.spots.prefix(Self.few))) { row($0) }
                        if !all && training.spots.count > Self.few {
                            Button("Show All \(training.spots.count)") { all = true }
                        }
                    }
                }
                Section("Pokémon (\(training.pokemon.count))") {
                    ForEach(training.pokemon, id: \.entry.id) { PokemonLinkRow(entry: $0.entry, detail: "+\($0.points)") }
                }
            } else {
                DownloadState(failed: store.failed.contains(game)) { await store.load(game) }
            }
        }
        .themed()
        .pageTitle("EV Training")
        .navigationBarTitleDisplayMode(.inline)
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

    private func row(_ s: Training.Spot) -> some View {
        PaneLink(value: PlaceRoute(game: game, location: s.location, area: s.area)) {
            HStack(spacing: 12) {
                SpriteView(id: s.pokemon[0], shiny: false).frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.title)
                    Text([s.method, s.when].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                    Text(s.pokemon.prefix(3).map(Pokedex.shared.name).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing) {
                    Text("+\(s.points.formatted(.number.precision(.fractionLength(0...1))))").font(.headline.monospacedDigit())
                    Text("per battle").font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}
