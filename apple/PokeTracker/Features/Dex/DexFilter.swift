import SwiftData
import SwiftUI

/// What the Dex tab's list shows (0.7.4). Within one section any chosen value matches; all sections must match.
struct DexFilter: Codable, Equatable {
    enum Status: String, Codable, CaseIterable, Identifiable {
        case all, caught, missing, noShiny
        var id: String { rawValue }
        var name: String {
            switch self {
            case .all: "All"
            case .caught: "Caught"
            case .missing: "Not Caught"
            case .noShiny: "No Shiny"
            }
        }
    }

    var status = Status.all
    var generations: Set<Int> = []
    var types: Set<String> = []
    /// Games that have it.
    var games: Set<String> = []
    var includeForms = true
    /// Ids as in facts.json (0.8.0).
    var eggGroups: Set<Int> = []
    var abilities: Set<Int> = []

    init() {}

    // A filter kept by an older version has fewer keys.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = try c.decodeIfPresent(Status.self, forKey: .status) ?? .all
        generations = try c.decodeIfPresent(Set<Int>.self, forKey: .generations) ?? []
        types = try c.decodeIfPresent(Set<String>.self, forKey: .types) ?? []
        games = try c.decodeIfPresent(Set<String>.self, forKey: .games) ?? []
        includeForms = try c.decodeIfPresent(Bool.self, forKey: .includeForms) ?? true
        eggGroups = try c.decodeIfPresent(Set<Int>.self, forKey: .eggGroups) ?? []
        abilities = try c.decodeIfPresent(Set<Int>.self, forKey: .abilities) ?? []
    }

    var activeCount: Int {
        [status != .all, !generations.isEmpty, !types.isEmpty, !games.isEmpty, !includeForms, !eggGroups.isEmpty,
         !abilities.isEmpty].count { $0 }
    }
    var isEmpty: Bool { activeCount == 0 }

    /// `caught` and `shiny` hold the Pokémon ids in the collection, by their current form.
    func entries(_ candidates: [PokemonEntry], caught: Set<Int>, shiny: Set<Int>) -> [PokemonEntry] {
        guard !isEmpty else { return candidates }
        let available = Set(games.compactMap(Game.init(rawValue:)).flatMap(Self.pokemon))
        return candidates.filter { e in
            if !generations.isEmpty && !generations.contains(e.generation) { return false }
            if !types.isEmpty && types.isDisjoint(with: e.types) { return false }
            if !eggGroups.isEmpty && eggGroups.isDisjoint(with: Facts.shared.details(e.id)?.eggGroups ?? []) { return false }
            if !abilities.isEmpty && !Facts.shared.abilities(e.id).contains(where: { abilities.contains($0.id) }) { return false }
            if !includeForms && e.form != nil { return false }
            // Nobody has a Mega: only what can be owned is caught, missing or in a game.
            if e.isPassing && (status != .all || !games.isEmpty) { return false }
            if !games.isEmpty && !available.contains(e.id) { return false }
            switch status {
            case .all: return true
            case .caught: return caught.contains(e.id)
            case .missing: return !caught.contains(e.id)
            case .noShiny: return !shiny.contains(e.id) && !ShinyLocks.shared.neverShiny(e.id)
            }
        }
    }

    /// What the game has: found, evolved or bred there, and everything in its own Dex.
    private static func pokemon(in game: Game) -> Set<Int> {
        let dex = RegionalDexes.shared.dex(for: game)
        return Availability.shared.pokemon(in: game).union(dex.map { d in d.species.map(d.pokemonID) } ?? [])
    }
}

struct DexFilterSheet: View {
    @Binding var stored: DexFilter
    @State private var filter: DexFilter
    @Environment(\.dismiss) private var dismiss

    init(filter: Binding<DexFilter>) {
        _stored = filter
        _filter = State(initialValue: filter.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Show", selection: $filter.status) {
                        ForEach(DexFilter.Status.allCases) { Text($0.name).tag($0) }
                    }
                }
                Section {
                    MultiSelectLink(title: "Generation", selection: Binding(
                        get: { Set(filter.generations.map(String.init)) },
                        set: { filter.generations = Set($0.compactMap(Int.init)) }),
                        groups: [("", Pokedex.generations.map { (String($0), "Generation \($0)") })])
                    MultiSelectLink(title: "Type", selection: $filter.types,
                                    groups: [("", PokemonType.all.map { ($0, PokemonType.name($0)) })])
                    MultiSelectLink(title: "Egg Group", selection: Self.ids($filter.eggGroups),
                                    groups: [("", Facts.shared.eggGroups.map { (String($0.id), $0.name) })])
                    MultiSelectLink(title: "Ability", selection: Self.ids($filter.abilities),
                                    groups: [("", Facts.shared.abilityNames.map { (String($0.id), $0.name) })], searchable: true)
                    MultiSelectLink(title: "Available In", selection: $filter.games, groups: FilterSheet.gameGroups)
                    Toggle("Include Forms", isOn: $filter.includeForms)
                }
            }
            .themed()
            .pageTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset All") { filter = DexFilter() }.disabled(filter.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .onChange(of: filter) { _, new in stored = new }
    }

    private static func ids(_ set: Binding<Set<Int>>) -> Binding<Set<String>> {
        Binding(get: { Set(set.wrappedValue.map(String.init)) }, set: { set.wrappedValue = Set($0.compactMap(Int.init)) })
    }
}
