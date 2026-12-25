import SwiftData
import SwiftUI

/// Pages of the game facts, opened from the Pokémon page, the Dex and save files (0.7.5).
enum FactRoute: Hashable {
    case moves(PokemonEntry, UUID?)
    case move(Int, Game?)
    /// An egg move of a Pokémon, with who can pass it on (0.8.8).
    case eggMove(Int, Game?, PokemonEntry)
    case ability(Int, Game?)
    /// The abilities of one kind (0.9.0).
    case abilityKind(AbilityKind)
    case item(Int, Game?)
    /// The items of one kind (0.9.0).
    case items(Items.Kind)
    case machines(UUID)
    /// With the save file it was opened from (0.8.7).
    case catchChance(PokemonEntry, UUID?)
    case statCheck(PokemonEntry?, Game?)
    /// Every event, or one species' by Dex number.
    case events(Int?)
    // Tools of the Dex (0.8.11).
    case abilities, training, sandwich
    /// All of them (0.9.2).
    case tools
    /// What only one of two versions has (0.9.1).
    case exclusives
    /// Donuts of Legends: Z-A, and one put together by hand (0.9.0).
    case donuts, donutMix(DonutMix)
    /// The events of one game (0.9.0).
    case gameEvents(Game)
    case eggs(PokemonEntry)
    /// The Safari Zones and the Great Marsh (0.9.6).
    case safari
    case safariPokemon(Int, Game)
    /// The Team Builder.
    case teams
    /// The maps of the games, one folder of them, and one map (0.9.9).
    case maps, mapFolder(String), map(String)
    /// Choose a Pokémon for a tool first.
    case choose(PokemonTool)
    case event(EventList.Event)
}

extension View {
    /// What's Missing of a save file.
    func missingDestinations() -> some View {
        navigationDestination(for: MissingRoute.self) { MissingView(route: $0) }
            .navigationDestination(for: MissingPlaceRoute.self) { MissingPlaceView(route: $0) }
            .navigationDestination(for: RunRoute.self) { RunRouteView(route: $0) }
    }

    func factDestinations() -> some View {
        navigationDestination(for: FactRoute.self) { route in
            switch route {
            case .moves(let entry, let profileID): LearnsetView(entry: entry, profileID: profileID)
            case .move(let id, let game): MoveView(id: id, start: game)
            case .eggMove(let id, let game, let child): MoveView(id: id, start: game, child: child)
            case .ability(let id, let game): AbilityView(id: id, game: game)
            case .abilityKind(let kind): AbilityKindView(kind: kind)
            case .item(let id, let game): ItemView(id: id, start: game)
            case .items(let kind): ItemKindView(kind: kind)
            case .machines(let id): MachinesView(profileID: id)
            case .catchChance(let entry, let id): CatchChanceView(entry: entry, profileID: id)
            case .statCheck(let entry, let game): StatCheckView(pokemonID: entry?.id, game: game)
            case .events(let dex): EventsView(species: dex)
            case .event(let event): EventView(event: event)
            case .tools: ToolsView()
            case .abilities: AbilityListView()
            case .training: TrainingView()
            case .sandwich: SandwichView(types: [])
            case .exclusives: ExclusivesView()
            case .safari: SafariView()
            case .safariPokemon(let id, let game): if let entry = Pokedex.shared.entry(id) { SafariPokemonView(entry: entry, game: game) }
            case .teams: TeamListView()
            case .maps: MapsView()
            case .mapFolder(let id): MapFolderView(id: id)
            case .map(let id): MapView(start: id)
            case .donuts: DonutsView()
            case .donutMix(let mix): DonutMixView(start: mix)
            case .gameEvents(let game): GameEventsView(game: game)
            case .eggs(let entry): EggHelperView(entry: entry)
            case .choose(let tool): PokemonToolList(tool: tool)
            }
        }
        .navigationDestination(for: RunningEvents.Item.self) { RunningEventView(item: $0) }
        .navigationDestination(for: TeamRoute.self) { TeamRouteView(route: $0) }
        .navigationDestination(for: PlaceRoute.self) { LocationView(route: $0) }
        .navigationDestination(for: DexEntriesRoute.self) { DexEntriesView(route: $0) }
    }
}

/// Type badges that wrap onto more lines.
struct TypeBadges: View {
    let types: [String]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(types, id: \.self) { TypeBadge(type: $0).fixedSize() }
        }
    }
}

/// The factor in front of its types, each strength with a look of its own:
/// 4× filled red, 2× outlined red, 0× filled white, ¼× filled green, ½× outlined green.
struct FactorTag: View {
    let factor: Double

    var body: some View {
        let color = factor == 0 ? Color.white : factor > 1 ? Color(red: 0.93, green: 0.27, blue: 0.25) : Color(red: 0.27, green: 0.78, blue: 0.40)
        let filled = factor >= 4 || factor <= 0.25
        Text(Facts.factorLabel(factor))
            .font(.subheadline.weight(.heavy))
            .foregroundStyle(filled ? (factor > 1 ? Color.white : .black) : color)
            .frame(width: 42, height: 28)
            .background(filled ? color : .clear, in: .rect(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(color, lineWidth: 1.5) }
    }
}

/// "2×" and the types it goes for.
struct FactorLine<More: View>: View {
    let factor: Double
    let types: [String]
    @ViewBuilder let more: More

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            FactorTag(factor: factor)
            WrapLayout(spacing: 6) {
                ForEach(types, id: \.self) { TypeBadge(type: $0, large: true) }
                more
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct MatchupRows: View {
    let rows: [(factor: Double, types: [String])]
    var body: some View {
        ForEach(rows, id: \.factor) { row in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(Facts.factorLabel(row.factor)).font(.headline.monospacedDigit()).frame(width: 36, alignment: .leading)
                TypeBadges(types: row.types)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// Stats, abilities, weaknesses and moves of a Pokémon, folded; with the values of the save file's game.
struct BattleSection: View {
    /// Whose moves and IVs these are.
    let entry: PokemonEntry
    /// Whose stats, types and abilities: the Pokémon, or its Mega and the like.
    let form: PokemonEntry
    let profile: GameProfile?
    /// Open on every page; folding them only counts for the page you are on.
    @State private var showStats = true
    @State private var showWeak = true
    @AppStorage("battleAbilities") private var showAbilities = false
    /// The stats as a hexagon in place of bars.
    @AppStorage("statHexagon") private var hexagon = false
    @Environment(\.entryTint) private var tint

    var body: some View {
        let facts = Facts.shared, game = profile?.game
        let generation = game?.generation
        let stats = facts.stats(form.id, generation: generation)
        let types = facts.types(form, generation: generation)
        let abilities = game.map(Facts.hasAbilities) ?? true ? facts.abilities(form.id, generation: generation) : []
        EntrySection {
            if tint != nil {
                open(stats: stats, types: types, abilities: abilities, generation: generation ?? Facts.newestGeneration)
            } else {
                folded(stats: stats, types: types, abilities: abilities, generation: generation ?? Facts.newestGeneration)
            }
            if !facts.learnsetGroups(entry).isEmpty {
                PaneLink(value: FactRoute.moves(entry, profile?.id)) { Text("Moves") }
            }
            if tint != nil, !stats.isEmpty {
                PaneLink(value: FactRoute.statCheck(entry, game)) { Text("IV Calculator") }
            }
        } header: {
            HStack {
                if let game { Text("Battle · ") + game.nameText } else { Text("Battle") }
                if tint != nil, stats.count == 6 {
                    Spacer()
                    Button { withAnimation { hexagon.toggle() } } label: {
                        Image(systemName: hexagon ? "chart.bar.fill" : "hexagon")
                            .rotationEffect(.degrees(hexagon ? 90 : 0))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(tint ?? .accentColor)
                            .frame(width: 44, height: 32)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(hexagon ? "Show Bars" : "Show Hexagon")
                }
            }
        }
    }

    /// Everything visible at once. The strongest effect comes first: 4× before 2×, and 0× before ¼× and ½×.
    @ViewBuilder private func open(stats: [Int], types: [String], abilities: [Facts.AbilitySlot], generation: Int) -> some View {
        let facts = Facts.shared, rows = facts.matchups(against: types, generation: generation)
        let weak = rows.filter { $0.factor > 1 }.sorted { $0.factor > $1.factor }
        let strong = rows.filter { $0.factor < 1 }.sorted { $0.factor < $1.factor }
        if hexagon, stats.count == 6 {
            StatHexagon(stats: stats)
        } else if !stats.isEmpty {
            VStack(spacing: 9) {
                ForEach(stats.indices, id: \.self) { StatRow(stat: $0, value: stats[$0]) }
                HStack(spacing: 10) {
                    Text("Total").font(.subheadline.weight(.semibold)).frame(width: 74, alignment: .leading)
                    Text("\(stats.reduce(0, +))").monospacedDigit().fontWeight(.semibold).frame(width: 36, alignment: .trailing)
                    Spacer()
                }
                .accessibilityElement(children: .combine)
            }
        }
        let natures = generation >= 3 ? Nature.suggested(for: stats) : []
        if !natures.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                EntryLabel("Suggested Natures")
                ForEach(natures) { n in
                    HStack {
                        Text(n.name)
                        Spacer()
                        n.effectText.font(.footnote)
                    }
                    .accessibilityElement(children: .combine)
                    .entryChild()
                }
            }
        }
        let immune = abilities.filter { Facts.immunity(ability: $0.id, generation: generation) != nil }
        if !weak.isEmpty || !strong.isEmpty || !immune.isEmpty || !abilities.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                if !weak.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        EntryLabel("Weaknesses")
                        ForEach(weak, id: \.factor) { matchupLine($0.factor, $0.types) }
                    }
                }
                if !strong.isEmpty || !immune.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        EntryLabel("Resistances")
                        if strong.first?.factor == 0 || !immune.isEmpty {
                            matchupLine(0, strong.first { $0.factor == 0 }?.types ?? [], immune, generation)
                        }
                        ForEach(strong.filter { $0.factor > 0 }, id: \.factor) { matchupLine($0.factor, $0.types) }
                    }
                }
                // In this row: one of its own would be too far from the first ability.
                if !abilities.isEmpty { EntryLabel("Abilities").padding(.top, 14) }
            }
            .padding(.bottom, abilities.isEmpty ? 0 : -8)
        }
        abilityRows(abilities)
    }

    /// One strength and its types; `immune` are abilities that stop a type.
    private func matchupLine(_ factor: Double, _ types: [String], _ immune: [Facts.AbilitySlot] = [], _ generation: Int = 0) -> some View {
        FactorLine(factor: factor, types: types) {
            ForEach(immune) { a in
                if let type = Facts.immunity(ability: a.id, generation: generation) {
                    HStack(spacing: 6) {
                        TypeBadge(type: type, large: true)
                        Text("with \(Facts.shared.ability(a.id)?.n ?? "")").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder private func immunities(_ abilities: [Facts.AbilitySlot], _ generation: Int) -> some View {
        ForEach(abilities) { a in
            if let type = Facts.immunity(ability: a.id, generation: generation) {
                HStack {
                    Text("0×").font(.headline).frame(width: 36, alignment: .leading)
                    TypeBadge(type: type)
                    Text("with \(Facts.shared.ability(a.id)?.n ?? "")").foregroundStyle(.secondary)
                }
            }
        }
    }

    private func abilityRows(_ abilities: [Facts.AbilitySlot]) -> some View {
        ForEach(abilities) { a in
            PaneLink(value: FactRoute.ability(a.id, profile?.game)) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(Facts.shared.ability(a.id)?.n ?? "")
                        if a.hidden { Text("Hidden").font(.caption).foregroundStyle(.secondary) }
                    }
                    GameText(kind: .ability, id: a.id, english: Facts.shared.ability(a.id)?.d ?? "").font(.caption).foregroundStyle(.secondary)
                }
                .entryChild()
            }
        }
    }

    /// The rows of the cards.
    @ViewBuilder private func folded(stats: [Int], types: [String], abilities: [Facts.AbilitySlot], generation: Int) -> some View {
        let facts = Facts.shared, game = profile?.game, rows = facts.matchups(against: types, generation: generation)
            if !stats.isEmpty {
                DisclosureGroup(isExpanded: $showStats) {
                    ForEach(stats.indices, id: \.self) { StatRow(stat: $0, value: stats[$0]) }
                    PaneLink(value: FactRoute.statCheck(entry, game)) { Text("IV Calculator") }
                } label: {
                    LabeledContent("Stats") { Text("\(stats.reduce(0, +))").monospacedDigit() }
                }
            }
            DisclosureGroup(isExpanded: $showWeak) {
                MatchupRows(rows: rows)
                immunities(abilities, generation)
            } label: {
                LabeledContent("Weaknesses") { Text("\(rows.filter { $0.factor > 1 }.flatMap(\.types).count)").monospacedDigit() }
            }
            if !abilities.isEmpty {
                DisclosureGroup(isExpanded: $showAbilities) {
                    abilityRows(abilities)
                } label: {
                    LabeledContent("Abilities") {
                        Text(abilities.compactMap { facts.ability($0.id)?.n }.joined(separator: " · ")).lineLimit(1)
                    }
                }
            }
    }
}

/// Catching, breeding and training, and what it holds in the wild (0.8.0).
struct DetailsSection: View {
    let entry: PokemonEntry
    /// Whose size, experience and EVs.
    let form: PokemonEntry
    let game: Game?
    var profileID: UUID?
    @AppStorage("detailsShown") private var shown = false
    @AppStorage("detailsHeld") private var showHeld = false
    @AppStorage("detailsNames") private var showNames = false
    @Environment(\.entryTint) private var tint

    var body: some View {
        let facts = Facts.shared
        if let d = facts.details(form.id) {
            let held = facts.heldItems(entry.id, in: game), events = EventList.shared.events(species: entry.dex).count
            EntrySection {
                if tint != nil { grid(d) }
                if !CatchChance.games(for: entry).isEmpty {
                    PaneLink(value: FactRoute.catchChance(entry, profileID)) { LabeledContent("Catch Chance", value: "Rate \(d.catchRate)") }
                }
                if tint == nil { DisclosureGroup(isExpanded: $shown) {
                    if let category = PokemonNames.shared.category(entry.dex) ?? d.category { LabeledContent("Category", value: category) }
                    LabeledContent("Generation", value: "\(form.gen ?? entry.generation)")
                    if CatchChance.games(for: entry).isEmpty { LabeledContent("Catch Rate", value: "\(d.catchRate)") }
                    LabeledContent("Gender", value: d.female.map(Self.gender) ?? "Genderless")
                    LabeledContent("Egg Groups", value: d.eggGroups.map(facts.eggGroupName).joined(separator: " · "))
                    if let cycles = entry.cycles { LabeledContent("Hatch Time", value: "\(cycles) Cycles") }
                    LabeledContent("Height", value: "\(d.height.formatted()) m · \(d.feet)")
                    LabeledContent("Weight", value: "\(d.weight.formatted()) kg · \(d.pounds.formatted()) lb")
                    if let growth = d.growth { LabeledContent("Leveling Rate", value: growth) }
                    if let experience = d.experience { LabeledContent("Base Experience", value: "\(experience)") }
                    LabeledContent("EV Yield") { StatColor.effort(d.effort.map { ($0.stat, $0.points) }, separator: " · ") }
                } label: {
                    Text("Details")
                } }
                DisclosureGroup(isExpanded: $showNames) {
                    let names = PokemonNames.shared.all(entry)
                    if tint == nil {
                        ForEach(names, id: \.language) { LabeledContent($0.language, value: $0.name).textSelection(.enabled) }
                    } else {
                        // One indented block, so the languages don't look like rows beside "Names".
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 20, verticalSpacing: 10) {
                            ForEach(names, id: \.language) { n in
                                GridRow {
                                    Text(n.language).foregroundStyle(.secondary)
                                    Text(n.name).textSelection(.enabled)
                                }
                            }
                        }
                        .entryChild()
                    }
                } label: {
                    Text("Names")
                }
                .entryFold()
                if events > 0 {
                    PaneLink(value: FactRoute.events(entry.dex)) { LabeledContent("Events", value: "\(events)") }
                }
                if !held.isEmpty {
                    DisclosureGroup(isExpanded: $showHeld) {
                        ForEach(held) { h in
                            PaneLink(value: FactRoute.item(h.item, game)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    LabeledContent(Items.shared.item(h.item)?.name ?? "", value: h.percentLabel)
                                    if game == nil { h.games.namesText().font(.caption) }
                                }
                                .entryChild()
                            }
                        }
                    } label: {
                        LabeledContent("Held in the Wild", value: "\(Set(held.map(\.item)).count)")
                    }
                    .entryFold()
                }
            } header: {
                if tint != nil { Text("Details") }
            }
        }
    }

    /// Every fact with its icon, two beside each other.
    private func grid(_ d: Facts.Details) -> some View {
        let facts = Facts.shared
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)],
                         alignment: .leading, spacing: 14) {
            if let category = PokemonNames.shared.category(entry.dex) ?? d.category { EntryFact("Category", .symbol("tag"), category) }
            EntryFact("Generation", .symbol("calendar"), "\(form.gen ?? entry.generation)")
            EntryFact("Height", .symbol("ruler"), "\(d.height.formatted()) m · \(d.feet)")
            EntryFact("Weight", .symbol("scalemass"), "\(d.weight.formatted()) kg · \(d.pounds.formatted()) lb")
            EntryFact("Gender", .text("⚥"), (d.female.map(Self.gender) ?? "Genderless").replacingOccurrences(of: " · ", with: "\n"))
            EntryFact("Egg Groups", .symbol("oval.portrait"), d.eggGroups.map(facts.eggGroupName).joined(separator: "\n"))
            if let cycles = entry.cycles { EntryFact("Hatch Time", .symbol("clock"), "\(cycles) Cycles") }
            if let growth = d.growth { EntryFact("Leveling Rate", .symbol("chart.bar.fill"), growth) }
            if let experience = d.experience { EntryFact("Base Experience", .symbol("star"), "\(experience)") }
            EntryFact("EV Yield", .symbol("dumbbell"), color: d.effort.first.map { StatColor.text($0.stat) },
                      StatColor.effort(d.effort.map { ($0.stat, $0.points) }, separator: "\n"))
            if CatchChance.games(for: entry).isEmpty { EntryFact("Catch Rate", .symbol("scope"), "\(d.catchRate)") }
        }
        .padding(.vertical, 2)
    }

    static func gender(_ female: Double) -> String {
        switch female {
        case 0: "Always Male"
        case 100: "Always Female"
        default: "♂ \((100 - female).formatted()) % · ♀ \(female.formatted()) %"
        }
    }
}

private struct StatRow: View {
    /// Its place in `Facts.statNames`.
    let stat: Int
    let value: Int
    @Environment(\.entryTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        HStack(spacing: 10) {
            StatColor.name(stat)
                .font(tint == nil ? .body : .subheadline.weight(.semibold))
                .frame(width: 74, alignment: .leading)
            Text("\(value)").monospacedDigit().fontWeight(.semibold).contentTransition(.numericText()).frame(width: 36, alignment: .trailing)
            GeometryReader { g in
                Capsule().fill(.fill.tertiary)
                    .overlay(alignment: .leading) {
                        Capsule().fill(StatColor.bar(stat))
                            .frame(width: grown ? g.size.width * min(Double(value) / 200, 1) : 0)
                    }
            }
            .frame(height: 8)
        }
        .animation(reduceMotion ? nil : StatMotion.change, value: value)
        .onAppear { withAnimation(reduceMotion ? nil : StatMotion.grow(stat)) { grown = true } }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Moves

/// Chooses between groups of games ("X · Y").
struct GroupMenu: View {
    let groups: [Facts.Group]
    @Binding var chosen: Facts.Group?

    var body: some View {
        Menu {
            Picker("Game", selection: $chosen) {
                ForEach(groups.reversed(), id: \.self) { g in
                    Text(g.list.map(\.name).joined(separator: " · ")).tag(Optional(g))
                }
            }
        } label: {
            Label("Game", systemImage: "gamecontroller")
        }
    }
}

/// Loads the learnset of a group and shows its content, or the download's state.
struct LearnsetLoader<Content: View>: View {
    let group: Facts.Group
    @ViewBuilder let content: (Learnset) -> Content
    private let store = GameDataStore.shared

    var body: some View {
        Group {
            if let l = store.learnset(group) {
                content(l)
            } else {
                DownloadState(failed: store.failed.contains(GameDataStore.learnsetPath(group))) { await store.load(group) }
            }
        }
        .task(id: group) { await store.load(group) }
    }
}

struct DownloadState: View {
    let failed: Bool
    let retry: () async -> Void
    var body: some View {
        if failed {
            HStack {
                Label("Download Failed", systemImage: "wifi.exclamationmark")
                Spacer()
                Button("Try Again") { Task { await retry() } }
            }
        } else {
            HStack { ProgressView(); Text("Downloading…") }
        }
    }
}

/// The kind of a move as the games show it: red with a yellow burst, blue with white rings, grey with white.
struct MoveKindBadge: View {
    let kind: Facts.MoveClass

    private var colors: (icon: Color, back: Color) {
        switch kind {
        case .physical: (Color(red: 1, green: 0.8, blue: 0.2), Color(red: 0.79, green: 0.13, blue: 0.07))
        case .special: (.white, Color(red: 0.2, green: 0.38, blue: 0.75))
        case .status: (.white, Color(red: 0.55, green: 0.53, blue: 0.55))
        }
    }

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.caption2.weight(.bold))
            .foregroundStyle(colors.icon)
            .frame(width: 28, height: 18)
            .background(colors.back, in: .capsule)
            .accessibilityLabel(kind.name)
    }
}

struct MoveRow: View {
    let move: Facts.Move
    var label = ""

    var body: some View {
        HStack(spacing: 10) {
            if !label.isEmpty { Text(label).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 48, alignment: .leading) }
            VStack(alignment: .leading, spacing: 3) {
                Text(move.name)
                HStack(spacing: 6) {
                    TypeBadge(type: move.type)
                    MoveKindBadge(kind: move.kind)
                }
            }
            Spacer()
            if let p = move.power {
                Text("\(p)").font(.headline.monospacedDigit()).accessibilityLabel("Power \(p)")
            }
        }
    }
}

/// Every move, by name.
struct MoveListView: View {
    @State private var search = ""
    @AppStorage("moveListType") private var type = ""
    @AppStorage("moveListClass") private var kindRaw = ""

    var body: some View {
        let shown = Facts.shared.moves.filter {
            (search.isEmpty || $0.name.matchesSearch(search, or: $0.english))
                && (type.isEmpty || $0.type == type) && (kindRaw.isEmpty || $0.kind.rawValue == kindRaw)
        }
        let columns = MoveColumns(shown)
        DexPage(mode: .moves, search: $search, prompt: "Move") {
            if shown.isEmpty {
                ContentUnavailableView("No Moves", systemImage: "line.3.horizontal.decrease.circle")
            } else {
                MoveTableHeader(columns: columns).padding(.bottom, 4)
            }
            ForEach(shown) { m in
                PaneLink(value: FactRoute.move(m.id, nil)) { MoveTableRow(move: m, columns: columns).frame(minHeight: 40) }
                    .buttonStyle(OpenRowStyle())
            }
        } actions: {
            Menu {
                Picker("Type", selection: $type) {
                    Text("All Types").tag("")
                    ForEach(Facts.shared.types(), id: \.self) { Text(Terms.type($0)).tag($0) }
                }
                .pickerStyle(.menu)
                Picker("Kind", selection: $kindRaw) {
                    Text("All").tag("")
                    ForEach([Facts.MoveClass.physical, .special, .status], id: \.self) { Text($0.name).tag($0.rawValue) }
                }
            } label: {
                Label("Filter", systemImage: type.isEmpty && kindRaw.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
            }
        }
    }
}

/// Where a TM is, in each version of a pair; one list when they agree.
struct MachinePlaces: View {
    let name: String
    let games: [Game]
    private let store = GameDataStore.shared

    var body: some View {
        let lists = games.map { store.items($0)?.machines[name]?.places ?? [] }
        let same = Set(lists).count == 1
        ForEach(Array(zip(games, lists)).prefix(same ? 1 : games.count), id: \.0) { game, places in
            VStack(alignment: .leading, spacing: 4) {
                if !same { game.nameText.font(.subheadline.bold()) }
                if store.items(game) == nil {
                    DownloadState(failed: store.failed.contains(GameDataStore.itemsPath(game))) { await store.load(game) }
                } else if places.isEmpty {
                    Text("No known place").foregroundStyle(.secondary)
                } else {
                    ForEach(places, id: \.self) { Text($0) }
                }
            }
        }
        .task(id: games) { for g in games { await store.load(g) } }
    }
}
