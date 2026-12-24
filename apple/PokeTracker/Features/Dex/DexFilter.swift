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

/// The Dex's filter: everything to tap on one page (user, 2026-12-24: idea 1, "All on One Page"). Always dark, like the Dex's pages.
struct DexFilterSheet: View {
    @Binding var stored: DexFilter
    @State private var filter: DexFilter
    /// How many rows the list has with a filter.
    let count: (DexFilter) -> Int
    @Environment(\.dismiss) private var dismiss

    init(filter: Binding<DexFilter>, count: @escaping (DexFilter) -> Int) {
        _stored = filter
        _filter = State(initialValue: filter.wrappedValue)
        self.count = count
    }

    var body: some View {
        NavigationStack {
            // The color of the Dex's Pokémon tab.
            OpenPage(title: "Filter", types: [Self.type]) {
                VStack(alignment: .leading, spacing: 12) {
                    OpenTitle("Filter")
                    HStack(spacing: 6) {
                        ForEach(DexFilter.Status.allCases) { s in
                            let on = s == filter.status
                            Button { filter.status = s } label: {
                                Text(s.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                    .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 36)
                                    .foregroundStyle(AppLook.shared.colored ? (on ? .white : .black) : on ? .black : .primary)
                                    .background(AppLook.shared.colored ? .black.opacity(on ? 1 : 0.12) : on ? .chosen : .box(0.12), in: .capsule)
                                    .contentShape(.capsule)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                .padding(.bottom, 34)
            } content: {
                // Below the lowest point of the colors.
                DexHeading(title: Text("Type"))
                types
                DexHeading(title: Text("Generation"))
                generations
                DexHeading(title: Text("Available In"), count: filter.games.isEmpty ? nil : filter.games.count)
                games
                more.padding(.top, 8)
            } actions: {
                Button("Close", systemImage: "xmark") { dismiss() }
            }
            .safeAreaInset(edge: .bottom) { show }
            .sheetButton {
                Button("Reset") { filter = DexFilter() }.disabled(filter.isEmpty).tint(.primary)
            }
        }
        .preferredColorScheme(AppLook.shared.colored ? .dark : nil)
        .onChange(of: filter) { _, new in stored = new }
    }

    private static let type = DexMode.pokemon.type
    private static var tint: Color { TypeShade.pageLabel(type) }

    private var types: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
            ForEach(PokemonType.all, id: \.self) { t in
                let on = filter.types.contains(t), color = PokemonType.color(t)
                // Without a choice all count, so all have their full color.
                let full = on || filter.types.isEmpty
                Button { filter.types.formSymmetricDifference([t]) } label: {
                    Text(PokemonType.name(t))
                        .font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .foregroundStyle(full ? PokemonType.textColor(t) : Color.ink)
                        .background(color.opacity(full ? 1 : 0.32), in: .capsule)
                        .overlay { if on { Capsule().strokeBorder(Color.mark, lineWidth: 2.5) } }
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var generations: some View {
        HStack(spacing: 6) {
            ForEach(Pokedex.generations, id: \.self) { g in
                let on = filter.generations.contains(g)
                Button { filter.generations.formSymmetricDifference([g]) } label: {
                    Text("\(g)").font(.headline)
                        .frame(maxWidth: .infinity).frame(height: 40)
                        .foregroundStyle(on ? .black : Color.ink)
                        .background(on ? Self.tint : Color.box(0.12), in: .rect(cornerRadius: 11))
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel("Generation \(g)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var games: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.allGames) { g in
                        let on = filter.games.contains(g.rawValue)
                        Button { filter.games.formSymmetricDifference([g.rawValue]) } label: {
                            VStack(spacing: 3) {
                                GameImage(game: g).frame(width: 46, height: 40)
                                g.nameText.font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .padding(.horizontal, 4)
                            .frame(width: 84, height: 68)
                            .background(g.color.opacity(on ? 0.45 : 0.2), in: .rect(cornerRadius: 13))
                            .overlay { if on { RoundedRectangle(cornerRadius: 13).strokeBorder(Color.mark, lineWidth: 2.5) } }
                        }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityLabel(g.name)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(g)
                    }
                }
            }
            .scrollClipDisabled()
            .onAppear {
                // A chosen game far to the right would go unseen.
                if let first = Self.allGames.first(where: { filter.games.contains($0.rawValue) }) { reader.scrollTo(first, anchor: .leading) }
            }
        }
    }

    /// Newest generation first.
    private static let allGames = Game.byGeneration.flatMap(\.games)

    private var more: some View {
        VStack(spacing: 0) {
            link("Egg Group", selection: $filter.eggGroups, options: Facts.shared.eggGroups.map { ($0.id, $0.name) })
            link("Ability", selection: $filter.abilities, options: Facts.shared.abilityNames.map { ($0.id, $0.name) }, searchable: true)
            Toggle("Include Forms", isOn: $filter.includeForms).rowSwitch().font(.headline).tint(.green).frame(minHeight: 42)
        }
    }

    private func link(_ title: String, selection: Binding<Set<Int>>, options: [(Int, String)], searchable: Bool = false) -> some View {
        let options = DexFilterChoice.Option.list(options)
        let chosen = options.filter { !selection.wrappedValue.isDisjoint(with: $0.ids) }.map(\.name)
        return NavigationLink {
            DexFilterChoice(title: title, options: options, searchable: searchable, selection: selection)
        } label: {
            HStack(spacing: 8) {
                Text(title).font(.headline)
                Spacer(minLength: 16)
                Text(chosen.isEmpty ? "Any" : chosen.joined(separator: ", ")).lineLimit(1)
                    .foregroundStyle(chosen.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(Self.tint))
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
            }
            .frame(minHeight: 42)
            .contentShape(.rect)
        }
        .buttonStyle(OpenRowStyle())
    }

    private var show: some View {
        let n = count(filter)
        return Button { dismiss() } label: {
            Text(n == 0 ? "No Pokémon" : "Show \(n) Pokémon")
                .font(.headline).foregroundStyle(.black).contentTransition(.numericText())
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(Self.tint, in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 2)
        .background { LinearGradient(colors: [.clear, Color.page], startPoint: .top, endPoint: .center).ignoresSafeArea() }
    }
}

/// The list to pick egg groups or abilities from.
private struct DexFilterChoice: View {
    /// Abilities with the same name, such as As One, are one row.
    struct Option: Identifiable {
        let name: String
        var ids: Set<Int>
        var id: String { name }

        static func list(_ all: [(Int, String)]) -> [Option] {
            var options: [Option] = [], at: [String: Int] = [:]
            for (id, name) in all {
                if let i = at[name] { options[i].ids.insert(id) } else {
                    at[name] = options.count
                    options.append(Option(name: name, ids: [id]))
                }
            }
            return options
        }
    }

    let title: String
    let options: [Option]
    let searchable: Bool
    @Binding var selection: Set<Int>
    @State private var search = ""
    @FocusState private var searching: Bool

    var body: some View {
        OpenPage(title: title, types: [DexMode.pokemon.type], find: searchable ? { searching = true } : nil) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle(title)
                if searchable { OpenSearch(prompt: title, text: $search, type: DexMode.pokemon.type, focus: $searching) }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 10)
            ForEach(options.filter { search.isEmpty || $0.name.matchesSearch(search) }) { o in
                let on = !selection.isDisjoint(with: o.ids)
                Button { if on { selection.subtract(o.ids) } else { selection.formUnion(o.ids) } } label: {
                    HStack {
                        Text(o.name).font(.headline)
                        Spacer()
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(on ? AnyShapeStyle(TypeShade.pageLabel(DexMode.pokemon.type)) : AnyShapeStyle(.tertiary))
                    }
                    .openRow()
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        } actions: {
            Button("Clear") { selection = [] }.disabled(selection.isEmpty)
        }
    }
}
