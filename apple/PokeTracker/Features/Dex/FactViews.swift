import SwiftData
import SwiftUI

/// Pages of the game facts, opened from the Pokémon page, the Dex and save files (0.7.5).
enum FactRoute: Hashable {
    case moves(PokemonEntry, UUID?)
    case move(Int, Game?)
    /// An egg move of a Pokémon, with who can pass it on (0.8.8).
    case eggMove(Int, Game?, PokemonEntry)
    case ability(Int, Game?)
    case item(Int, Game?)
    case machines(UUID)
    /// With the save file it was opened from (0.8.7).
    case catchChance(PokemonEntry, UUID?)
    case statCheck(PokemonEntry?, Game?)
    /// Every event, or one species' by Dex number.
    case events(Int?)
    // Tools of the Dex (0.8.11).
    case abilities, training, sandwich
    case eggs(PokemonEntry)
    /// Choose a Pokémon for a tool first.
    case choose(PokemonTool)
    case event(EventList.Event)
}

extension View {
    /// What's Missing of a save file.
    func missingDestinations() -> some View {
        navigationDestination(for: MissingRoute.self) { MissingView(route: $0) }
            .navigationDestination(for: MissingPlaceRoute.self) { MissingPlaceView(route: $0) }
    }

    func factDestinations() -> some View {
        navigationDestination(for: FactRoute.self) { route in
            switch route {
            case .moves(let entry, let profileID): LearnsetView(entry: entry, profileID: profileID)
            case .move(let id, let game): MoveView(id: id, start: game)
            case .eggMove(let id, let game, let child): MoveView(id: id, start: game, child: child)
            case .ability(let id, let game): AbilityView(id: id, game: game)
            case .item(let id, let game): ItemView(id: id, start: game)
            case .machines(let id): MachinesView(profileID: id)
            case .catchChance(let entry, let id): CatchChanceView(entry: entry, profileID: id)
            case .statCheck(let entry, let game): StatCheckView(pokemonID: entry?.id, game: game)
            case .events(let dex): EventsView(species: dex)
            case .event(let event): EventView(event: event)
            case .abilities: AbilityListView()
            case .training: TrainingView()
            case .sandwich: SandwichView(types: [])
            case .eggs(let entry): EggHelperView(entry: entry)
            case .choose(let tool): PokemonToolList(tool: tool)
            }
        }
        .navigationDestination(for: RunningEvents.Item.self) { RunningEventView(item: $0) }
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

/// "2×" and the types it goes for.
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
    @AppStorage("battleStats") private var showStats = false
    @AppStorage("battleWeak") private var showWeak = false
    @AppStorage("battleAbilities") private var showAbilities = false

    var body: some View {
        let facts = Facts.shared, game = profile?.game
        let generation = game?.generation
        let stats = facts.stats(form.id, generation: generation)
        let types = facts.types(form, generation: generation)
        let abilities = game.map(Facts.hasAbilities) ?? true ? facts.abilities(form.id, generation: generation) : []
        Section {
            if !stats.isEmpty {
                DisclosureGroup(isExpanded: $showStats) {
                    ForEach(stats.indices, id: \.self) { StatRow(name: Facts.statNames[$0], value: stats[$0]) }
                    PaneLink(value: FactRoute.statCheck(entry, game)) { Text("IV Calculator") }
                } label: {
                    LabeledContent("Stats") { Text("\(stats.reduce(0, +))").monospacedDigit() }
                }
            }
            DisclosureGroup(isExpanded: $showWeak) {
                MatchupRows(rows: facts.matchups(against: types, generation: generation ?? Facts.newestGeneration))
                ForEach(abilities) { a in
                    if let type = Facts.immunity(ability: a.id, generation: generation ?? Facts.newestGeneration) {
                        HStack {
                            Text("0×").font(.headline).frame(width: 36, alignment: .leading)
                            TypeBadge(type: type)
                            Text("with \(facts.ability(a.id)?.n ?? "")").foregroundStyle(.secondary)
                        }
                    }
                }
            } label: {
                LabeledContent("Weaknesses") {
                    Text("\(facts.matchups(against: types, generation: generation ?? Facts.newestGeneration).filter { $0.factor > 1 }.flatMap(\.types).count)")
                        .monospacedDigit()
                }
            }
            if !abilities.isEmpty {
                DisclosureGroup(isExpanded: $showAbilities) {
                    ForEach(abilities) { a in
                        PaneLink(value: FactRoute.ability(a.id, game)) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(facts.ability(a.id)?.n ?? "")
                                    if a.hidden { Text("Hidden").font(.caption).foregroundStyle(.secondary) }
                                }
                                Text(facts.ability(a.id)?.d ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } label: {
                    LabeledContent("Abilities") {
                        Text(abilities.compactMap { facts.ability($0.id)?.n }.joined(separator: " · ")).lineLimit(1)
                    }
                }
            }
            if !facts.learnsetGroups(entry).isEmpty {
                PaneLink(value: FactRoute.moves(entry, profile?.id)) { Text("Moves") }
            }
        } header: {
            if let game { Text("Battle · ") + game.nameText } else { Text("Battle") }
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

    var body: some View {
        let facts = Facts.shared
        if let d = facts.details(form.id) {
            let held = facts.heldItems(entry.id, in: game), events = EventList.shared.events(species: entry.dex).count
            Section {
                if !CatchChance.games(for: entry).isEmpty {
                    PaneLink(value: FactRoute.catchChance(entry, profileID)) { LabeledContent("Catch Chance", value: "Rate \(d.catchRate)") }
                }
                DisclosureGroup(isExpanded: $shown) {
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
                    LabeledContent("EV Yield", value: d.effort.map { "\($0.points) \(Facts.statNames[$0.stat])" }.joined(separator: " · "))
                } label: {
                    Text("Details")
                }
                DisclosureGroup(isExpanded: $showNames) {
                    ForEach(PokemonNames.shared.all(entry), id: \.language) { LabeledContent($0.language, value: $0.name).textSelection(.enabled) }
                } label: {
                    Text("Names")
                }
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
                            }
                        }
                    } label: {
                        LabeledContent("Held in the Wild", value: "\(Set(held.map(\.item)).count)")
                    }
                }
            }
        }
    }

    static func gender(_ female: Double) -> String {
        switch female {
        case 0: "Always Male"
        case 100: "Always Female"
        default: "♂ \((100 - female).formatted()) % · ♀ \(female.formatted()) %"
        }
    }
}

/// Every nature with what it raises and lowers.
struct NaturesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Facts.statNames.indices.dropFirst(), id: \.self) { stat in
                    Section {
                        rows(Nature.all.filter { $0.up == stat && $0.up != $0.down })
                    } header: {
                        Nature.upText(stat)
                    }
                }
                Section("Neutral") { rows(Nature.all.filter { $0.up == nil || $0.up == $0.down }) }
            }
            .themed()
            .pageTitle("Natures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func rows(_ list: [Nature]) -> some View {
        ForEach(list) { n in
            LabeledContent(n.name) {
                if let down = n.down, n.down != n.up { Nature.downText(down) }
            }
        }
    }
}

private struct StatRow: View {
    let name: String
    let value: Int

    var body: some View {
        HStack(spacing: 10) {
            Text(name).frame(width: 74, alignment: .leading)
            Text("\(value)").monospacedDigit().fontWeight(.semibold).frame(width: 36, alignment: .trailing)
            GeometryReader { g in
                Capsule().fill(.fill.tertiary)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color(hue: min(Double(value) / 150, 1) * 0.4, saturation: 0.75, brightness: 0.85))
                            .frame(width: g.size.width * min(Double(value) / 200, 1))
                    }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}

/// An ability: what it does and who has it.
struct AbilityView: View {
    let id: Int
    let game: Game?

    var body: some View {
        let list = Facts.shared.pokemon(withAbility: id, generation: game?.generation)
        List {
            Section { Text(Facts.shared.ability(id)?.d ?? "") }
            Section("Pokémon (\(list.count))") {
                ForEach(list) { PokemonLinkRow(entry: $0, detail: "") }
            }
        }
        .themed()
        .pageTitle(Facts.shared.ability(id)?.n ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PokemonLinkRow: View {
    let entry: PokemonEntry
    let detail: String
    var body: some View {
        PaneLink(value: entry) {
            HStack(spacing: 12) {
                SpriteView(id: entry.id, shiny: false).frame(width: 40, height: 40)
                Text(entry.displayName)
                Spacer()
                Text(detail).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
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

/// What a Pokémon learns in one game.
struct LearnsetView: View {
    let entry: PokemonEntry
    let profileID: UUID?
    @Query private var profiles: [GameProfile]
    @AppStorage("movesGroup") private var lastGroup = ""
    @State private var group: Facts.Group?
    @State private var search = ""

    var body: some View {
        let groups = Facts.shared.learnsetGroups(entry)
        List {
            if let group {
                Section { group.list.namesText().font(.headline) }
                LearnsetLoader(group: group) { l in
                    let sections = l.rows(entry)
                    ForEach(sections, id: \.way) { way, rows in
                        let shown = rows.filter { search.isEmpty || Facts.shared.move($0.move)?.name.matchesSearch(search) == true }
                        if !shown.isEmpty {
                            Section(way.name) {
                                ForEach(shown) { row in
                                    if let m = Facts.shared.move(row.move, in: group.list.first) {
                                        PaneLink(value: way == .egg ? FactRoute.eggMove(m.id, group.list.first, entry)
                                            : .move(m.id, group.list.first)) { MoveRow(move: m, label: row.label) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Move")
        .themed()
        .pageTitle(entry.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { GroupMenu(groups: groups, chosen: $group) }
        .onAppear {
            guard group == nil else { return }
            let own = profiles.first { $0.id == profileID }.flatMap { Facts.shared.group($0.game) }
            group = [own, groups.first { $0.id == lastGroup }, groups.last].compactMap { $0 }.first(where: groups.contains)
        }
        .onChange(of: group) { old, new in if old != nil, let new { lastGroup = new.id } }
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
            (search.isEmpty || $0.name.matchesSearch(search))
                && (type.isEmpty || $0.type == type) && (kindRaw.isEmpty || $0.kind.rawValue == kindRaw)
        }
        List(shown) { m in
            PaneLink(value: FactRoute.move(m.id, nil)) { MoveRow(move: m) }.themedPlainRow()
        }
        .listStyle(.plain)
        .overlay { if shown.isEmpty { ContentUnavailableView("No Moves", systemImage: "line.3.horizontal.decrease.circle") } }
        .pinnedSearch(text: $search, prompt: "Move")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Type", selection: $type) {
                        Text("All Types").tag("")
                        ForEach(Facts.shared.types(), id: \.self) { Text($0.capitalized).tag($0) }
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
}

/// One move: values, effect, its TM and who learns it, in one game.
struct MoveView: View {
    let id: Int
    let start: Game?
    /// Opened from its egg moves.
    var child: PokemonEntry?
    @AppStorage("movesGroup") private var lastGroup = ""
    @State private var group: Facts.Group?
    private let store = GameDataStore.shared

    var body: some View {
        let groups = (Facts.shared.move(id)?.groups ?? []).map { Facts.shared.groups[$0] }
        List {
            if let m = Facts.shared.move(id, in: group?.list.first) {
                Section {
                    if let group { group.list.namesText().font(.headline) }
                    LabeledContent("Type") { TypeBadge(type: m.type) }
                    // Not a Label: the row grew to several times its height with one.
                    LabeledContent("Kind") { HStack(spacing: 6) { MoveKindBadge(kind: m.kind).accessibilityHidden(true); Text(m.kind.name) } }
                    if let p = m.power { LabeledContent("Power", value: "\(p)") }
                    if let a = m.accuracy { LabeledContent("Accuracy", value: "\(a) %") }
                    if let p = m.pp { LabeledContent("PP", value: "\(p)") }
                    if m.priority != 0 { LabeledContent("Priority", value: m.priority > 0 ? "+\(m.priority)" : "\(m.priority)") }
                    if let c = m.chance { LabeledContent("Effect Chance", value: "\(c) %") }
                }
                Section { Text(m.text) }
            }
            if let group {
                LearnsetLoader(group: group) { l in
                    if let child {
                        let parents = EggParents.find(move: id, child: child, in: l, generation: group.generation)
                        if !parents.isEmpty {
                            Section("Possible Parents (\(parents.count))") {
                                ForEach(parents) { PokemonLinkRow(entry: $0.entry, detail: $0.label) }
                            }
                        }
                    }
                    if let tm = l.machine(of: id) {
                        Section(tm) { MachinePlaces(name: tm, games: group.list) }
                    }
                    ForEach(l.learners(of: id), id: \.way) { way, list in
                        Section("\(way.name) (\(list.count))") {
                            ForEach(list, id: \.entry.id) { PokemonLinkRow(entry: $0.entry, detail: $0.label) }
                        }
                    }
                }
            }
        }
        .themed()
        .pageTitle(Facts.shared.move(id)?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { GroupMenu(groups: groups, chosen: $group) }
        .onAppear {
            guard group == nil else { return }
            group = [start.flatMap(Facts.shared.group), groups.first { $0.id == lastGroup }, groups.last].compactMap { $0 }.first(where: groups.contains)
        }
        .onChange(of: group) { old, new in if old != nil, let new { lastGroup = new.id } }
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

// MARK: - Items

/// Every item by kind, of all games or one.
struct ItemListView: View {
    @State private var search = ""
    @AppStorage("itemsGame") private var gameRaw = ""

    var body: some View {
        let game = Game(rawValue: gameRaw)
        let shown = Items.shared.all.filter {
            (search.isEmpty || $0.name.matchesSearch(search)) && (game == nil || $0.games.contains(game!))
        }
        let byKind = Dictionary(grouping: shown, by: \.kind)
        List {
            if let game { game.nameText.font(.headline).themedPlainRow() }
            ForEach(Items.Kind.allCases, id: \.self) { kind in
                if let items = byKind[kind] {
                    Section("\(kind.name) (\(items.count))") {
                        ForEach(items) { i in
                            PaneLink(value: FactRoute.item(i.id, game)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(i.name)
                                    Text(i.text).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                            .themedPlainRow()
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay { if shown.isEmpty { ContentUnavailableView("No Items", systemImage: "bag") } }
        .pinnedSearch(text: $search, prompt: "Item")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Game", selection: $gameRaw) {
                        Text("All Games").tag("")
                        ForEach(Facts.shared.groups.reversed().flatMap(\.list).filter { g in Items.shared.all.contains { $0.games.contains(g) } }) {
                            Text($0.name).tag($0.rawValue)
                        }
                    }
                } label: {
                    // The same width as the other filters, so the segments keep their full names.
                    Label("Game", systemImage: game == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
            }
        }
    }
}

/// One item: what it does and where to get it, by game.
struct ItemView: View {
    let id: Int
    let start: Game?
    @State private var unfolded: Set<Game> = []
    private let store = GameDataStore.shared

    var body: some View {
        if let item = Items.shared.item(id) {
            let games = item.games.reversed().filter { $0 == start } + item.games.reversed().filter { $0 != start }
            List {
                Section { Text(item.text) }
                if !games.isEmpty {
                    Section("Where to Get") {
                        ForEach(games) { gameRow($0) }
                    }
                }
                let holders = Facts.shared.holders(of: id, in: start)
                if !holders.isEmpty {
                    Section {
                        DisclosureGroup {
                            ForEach(holders, id: \.entry.id) { PokemonLinkRow(entry: $0.entry, detail: $0.held.percentLabel) }
                        } label: {
                            LabeledContent("Held by Wild Pokémon", value: "\(holders.count)")
                        }
                    } header: {
                        if let start { start.nameText }
                    }
                }
            }
            .themed()
            .pageTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { if let start, item.games.contains(start) { unfolded.insert(start) } }
        }
    }

    private func gameRow(_ game: Game) -> some View {
        DisclosureGroup(isExpanded: Binding(get: { unfolded.contains(game) }, set: {
            if $0 { unfolded.insert(game) } else { unfolded.remove(game) }
        })) {
            if unfolded.contains(game) {
                if let p = store.items(game)?.items[String(id)] {
                    ForEach(p.found, id: \.self) { Text($0) }
                    ForEach(p.shops, id: \.self) { Label($0, systemImage: "cart") }
                } else {
                    DownloadState(failed: store.failed.contains(GameDataStore.itemsPath(game))) { await store.load(game) }
                        .task { await store.load(game) }
                }
            }
        } label: {
            HStack(spacing: 10) {
                GameImage(game: game).frame(width: 32, height: 32)
                game.nameText
            }
        }
    }
}

/// The TMs of a save file, to tick off.
struct MachinesView: View {
    let profileID: UUID
    @Query private var profiles: [GameProfile]
    @Environment(\.modelContext) private var context
    @AppStorage("machinesMissingOnly") private var missingOnly = false
    @State private var search = ""
    private let store = GameDataStore.shared

    var body: some View {
        List {
            if let profile = profiles.first(where: { $0.id == profileID }) {
                if let data = store.items(profile.game) {
                    let names = data.machineNames
                    let have = profile.machines
                    let done = names.filter(have.contains).count
                    Section {
                        VStack(spacing: 6) {
                            Text("\(done) / \(names.count)").font(.title2.monospacedDigit().weight(.bold))
                            ProgressView(value: Double(done), total: Double(max(names.count, 1))).tint(.green)
                        }
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                    }
                    Section {
                        ForEach(names.filter { shown($0, data, have) }, id: \.self) { row($0, data, profile, have) }
                    }
                } else {
                    DownloadState(failed: store.failed.contains(GameDataStore.itemsPath(profile.game))) { await store.load(profile.game) }
                        .task { await store.load(profile.game) }
                }
            }
        }
        .searchable(text: $search, prompt: "TM, move or place")
        .themed()
        .pageTitle("TMs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Toggle("Missing Only", systemImage: "circle.dashed", isOn: $missingOnly)
                } label: {
                    Label("Filter", systemImage: missingOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
            }
        }
    }

    private func shown(_ name: String, _ data: ItemPlaces, _ have: Set<String>) -> Bool {
        if missingOnly && have.contains(name) { return false }
        guard !search.isEmpty, let m = data.machines[name] else { return true }
        return ([name, Facts.shared.move(m.m)?.name ?? ""] + m.places).contains { $0.matchesSearch(search) }
    }

    @ViewBuilder
    private func row(_ name: String, _ data: ItemPlaces, _ profile: GameProfile, _ have: Set<String>) -> some View {
        if let machine = data.machines[name], let move = Facts.shared.move(machine.m, in: profile.game) {
            let ticked = have.contains(name)
            HStack(spacing: 12) {
                Button {
                    if ticked { profile.machines.remove(name) } else { profile.machines.insert(name) }
                    try? context.save()
                } label: {
                    Image(systemName: ticked ? "checkmark.circle.fill" : "circle").font(.title2)
                        .foregroundStyle(ticked ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(name)
                .accessibilityValue(ticked ? "have it" : "missing")
                PaneLink(value: FactRoute.move(move.id, profile.game)) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(name).monospacedDigit().foregroundStyle(.secondary)
                            Text(move.name)
                            Spacer()
                            TypeBadge(type: move.type)
                        }
                        if !machine.places.isEmpty {
                            Text(machine.places.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Type check

/// What hits an opponent hard and what its own attacks hit hard.
struct TypeCheckView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("typeCheckGeneration") private var generation = Facts.newestGeneration
    @State private var pokemonID: Int?
    @State private var types: [String] = []

    var body: some View {
        let facts = Facts.shared
        NavigationStack {
            Form {
                Section("Opponent") {
                    NavigationLink {
                        PokemonPickerView(selection: $pokemonID)
                    } label: {
                        if let id = pokemonID {
                            HStack {
                                SpriteView(id: id).frame(width: 44, height: 44)
                                Text(Pokedex.shared.name(id))
                            }
                        } else {
                            Label("Choose Pokémon", systemImage: "magnifyingglass")
                        }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                        ForEach(facts.types(generation: generation), id: \.self) { t in
                            Button { toggle(t) } label: {
                                Text(t.capitalized).font(.subheadline.bold())
                                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                                    .foregroundStyle(PokemonType.textColor(t))
                                    .background(PokemonType.color(t), in: RoundedRectangle(cornerRadius: 8))
                                    .opacity(types.isEmpty || types.contains(t) ? 1 : 0.3)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(types.contains(t) ? .isSelected : [])
                        }
                    }
                    Picker("Generation", selection: $generation) {
                        ForEach(2...Facts.newestGeneration, id: \.self) { Text("\($0)").tag($0) }
                    }
                }
                if !types.isEmpty {
                    let rows = facts.matchups(against: types, generation: generation)
                    let strong = rows.filter { $0.factor > 1 }, weak = rows.filter { $0.factor < 1 }
                    let abilities = pokemonID.map { facts.abilities($0, generation: generation) } ?? []
                    if !strong.isEmpty { Section("Attack With") { MatchupRows(rows: strong) } }
                    if !weak.isEmpty || abilities.contains(where: { Facts.immunity(ability: $0.id, generation: generation) != nil }) {
                        Section("Not Very Effective") {
                            MatchupRows(rows: weak)
                            ForEach(abilities) { a in
                                if let t = Facts.immunity(ability: a.id, generation: generation) {
                                    HStack {
                                        Text("0×").font(.headline).frame(width: 36, alignment: .leading)
                                        TypeBadge(type: t)
                                        Text("with \(facts.ability(a.id)?.n ?? "")").foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    ForEach(types, id: \.self) { t in
                        let hits = facts.types(generation: generation).filter { facts.damage(t, on: [$0], generation: generation) > 1 }
                        if !hits.isEmpty {
                            Section("Avoid Against \(t.capitalized) Attacks") { TypeBadges(types: hits) }
                        }
                    }
                }
            }
            .themed()
            .pageTitle("Type Check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onChange(of: pokemonID) { _, _ in useTypes() }
            .onChange(of: generation) { _, new in
                if pokemonID != nil { useTypes() } else { types.removeAll { !facts.types(generation: new).contains($0) } }
            }
        }
    }

    private func useTypes() {
        guard let e = pokemonID.flatMap(Pokedex.shared.entry) else { return }
        types = Facts.shared.types(e, generation: generation)
    }

    /// Up to two types; a third replaces the first. Choosing by hand lets go of the Pokémon.
    private func toggle(_ t: String) {
        pokemonID = nil
        if let i = types.firstIndex(of: t) { types.remove(at: i) } else { types = Array((types + [t]).suffix(2)) }
    }
}
