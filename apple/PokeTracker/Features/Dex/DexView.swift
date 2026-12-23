import SwiftData
import SwiftUI

/// The Dex tab: every Pokémon, or the places of a game.
struct DexView: View {
    enum Mode: String { case pokemon, places, moves, items }
    @AppStorage("dexMode") private var modeRaw = Mode.pokemon.rawValue
    @State private var search = ""
    @State private var path = NavigationPath()
    @State private var showingCalculator = false
    @State private var showingTypes = false
    @State private var showingNatures = false
    @AppStorage("dexFilter") private var filterRaw = ""
    @State private var showingFilter = false
    @Query private var records: [CaughtRecord]

    private var mode: Mode { Mode(rawValue: modeRaw) ?? .pokemon }

    var body: some View {
        PaneStack(tab: .dex, path: $path, destinations: DexDestinations()) {
            Group {
                switch mode {
                case .pokemon: pokemonList
                case .places: PlacesGamesView()
                case .moves: MoveListView()
                case .items: ItemListView()
                }
            }
            #if os(macOS)
            .safeAreaInset(edge: .top, spacing: 0) { modePicker.labelsHidden().padding(10).frame(maxWidth: .infinity).background(.bar) }
            #endif
            .themed()
            .pageTitle("Dex")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .principal) { modePicker }
                #endif
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section {
                            Button("Type Check", systemImage: "shield.lefthalf.filled") { showingTypes = true }
                            Button("Natures", systemImage: "leaf") { showingNatures = true }
                            Button("Abilities", systemImage: "sparkles") { open(.abilities) }
                            Button("IV Calculator", systemImage: "chart.bar.xaxis") { open(.statCheck(nil, nil)) }
                            Button("EV Training", systemImage: "dumbbell") { open(.training) }
                        }
                        Section {
                            Button("Catch Chance", systemImage: "circle.circle") { open(.choose(.catchChance)) }
                            Button("Egg Helper", systemImage: "oval.portrait") { open(.choose(.eggs)) }
                        }
                        Section {
                            Button("Odds Calculator", systemImage: "plus.forwardslash.minus") { showingCalculator = true }
                            Button("Sandwich", systemImage: "fork.knife") { open(.sandwich) }
                            Button("Events", systemImage: "gift") { open(.events(nil)) }
                        }
                    } label: {
                        Label("Tools", systemImage: "wrench.and.screwdriver")
                    }
                }
            }
            .toolbar {
                if mode == .pokemon {
                    ToolbarItem(placement: .primaryAction) {
                        FilterButton(active: filter.wrappedValue.activeCount) { showingFilter = true }
                    }
                }
            }
            .appSheet(isPresented: $showingFilter) { DexFilterSheet(filter: filter) }
            .appSheet(isPresented: $showingCalculator) { OddsCalculatorView() }
            .appSheet(isPresented: $showingTypes) { TypeCheckView() }
            .appSheet(isPresented: $showingNatures) { NaturesView() }
        }
    }

    private func open(_ route: FactRoute) { path = NavigationPath([route]) }

    private var modePicker: some View {
        Picker("Dex", selection: $modeRaw) {
            Text("Pokémon").tag(Mode.pokemon.rawValue)
            Text("Places").tag(Mode.places.rawValue)
            Text("Moves").tag(Mode.moves.rawValue)
            Text("Items").tag(Mode.items.rawValue)
        }
        .segmented()
    }

    private var filter: Binding<DexFilter> {
        Binding(get: { FilterStore.decode(filterRaw, as: DexFilter.self) ?? DexFilter() },
                set: { filterRaw = $0.isEmpty ? "" : FilterStore.encode($0) })
    }

    private var pokemonList: some View {
        let found = Pokedex.shared.search(search) + Pokedex.shared.search(search, in: DexForms.shared.all)
        let shown = filter.wrappedValue.entries(found, caught: Set(records.map(\.currentPokemonID)),
                                                shiny: Set(records.filter(\.isShiny).map(\.currentPokemonID)))
        return List(DexRow.rows(shown)) { row in
            let e = row.entry
            PaneLink(value: e) {
                HStack(spacing: 12) {
                    SpriteView(id: e.id, shiny: false).frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text(e.displayName)
                        Text(row.forms > 1 ? "\(e.dexLabel) · \(row.forms) Forms" : e.dexLabel).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
            .quickMenu(e.of ?? e.id)
            .themedPlainRow()
        }
        .modifier(QuickActionHost())
        .listStyle(.plain)
        .overlay {
            if shown.isEmpty { ContentUnavailableView("No Pokémon", systemImage: "line.3.horizontal.decrease.circle") }
        }
        .pinnedSearch(text: $search, prompt: "Name or number")
    }
}

/// The pages opened from the Dex.
private struct DexDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content
            .factDestinations()
            .navigationDestination(for: PokemonRoute.self) { PokemonPageView(entry: $0.entry, profileID: $0.profileID) }
            .navigationDestination(for: PokemonEntry.self) { PokemonPageView(entry: $0, startShiny: false) }
            .navigationDestination(for: Game.self) { PlacesListView(game: $0) }
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
    }
}

// MARK: - Pokémon page

/// One Pokémon with all its forms: sprite, types, catches, evolutions, where to find it, best odds, Start Hunt.
struct PokemonPageView: View {
    /// The Pokémon that catches, hunts and places are about; of a Mega the one that Mega Evolves.
    @State private var entry: PokemonEntry
    /// The save file it was opened from.
    var profileID: UUID?
    /// Which sprite comes first; nil = shiny when you have one.
    var startShiny: Bool?
    @Query private var profiles: [GameProfile]
    @State private var adding: CatchRequest?
    @State private var prefill: HuntPrefill?
    @State private var wishing: Int?
    @State private var opened = false
    @Query private var records: [CaughtRecord]
    @Query private var wishes: [Wish]
    @Environment(\.modelContext) private var context
    @State private var shiny = false
    @State private var enlarged = false
    /// The game unfolded last, for Start Hunt.
    @State private var placesGame: Game?
    @State private var unfolded: Set<Game> = []
    private let store = EncounterStore.shared
    /// The form or gender shown: its slot, or a form for a while.
    @State private var look: Int

    /// Of a form's slot: the Pokémon, with that form shown first.
    init(entry: PokemonEntry, profileID: UUID? = nil, startShiny: Bool? = nil) {
        _entry = State(initialValue: Pokedex.shared.owned(entry))
        self.profileID = profileID
        self.startShiny = startShiny
        _look = State(initialValue: entry.id)
    }

    /// Every form and gender, when there is more than one.
    private var looks: [PokemonEntry] {
        let all = Pokedex.shared.looks(of: entry.dex)
        return all.count > 1 ? all : []
    }

    /// What the page shows: its sprite, types, stats, abilities and size.
    private var shown: PokemonEntry { Pokedex.shared.entry(look) ?? entry }
    /// The form for a while that is shown, or else the Pokémon.
    private var figure: PokemonEntry { shown.isPassing ? shown : entry }

    private func select(_ e: PokemonEntry) {
        look = e.id
        entry = Pokedex.shared.owned(e)
    }

    private func lookName(_ e: PokemonEntry) -> String {
        if let form = PokemonNames.shared.form(e) { return form }
        if let first = FormList.shared.forms(of: e.id).first { return first.name.replacingOccurrences(of: "Type: ", with: "") }
        return FormList.shared.genders.contains(e.id) || looks.contains { $0.form == "Female" } ? "Male" : e.displayName
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Button { enlarged = true } label: {
                        SpriteView(id: look, shiny: shiny).frame(width: 160, height: 160)
                            .padding(.horizontal, 36)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tint)
                                    .frame(width: 32, height: 32)
                                    .background(.regularMaterial, in: .circle)
                            }
                            .contentShape(.rect)
                    }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Enlarge")
                    Picker("Sprite", selection: $shiny) {
                        Text("Normal").tag(false)
                        Text("Shiny").tag(true)
                    }
                    .segmented()
                    .frame(width: 200)
                    HStack(spacing: 6) {
                        Text(entry.dexLabel).monospacedDigit()
                        ForEach(shown.types, id: \.self) { TypeBadge(type: $0) }
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            if !looks.isEmpty {
                Section { lookStrip }
            }
            actionRow
            if ShinyLocks.shared.neverShiny(entry.id) {
                Section {
                    Label("Can never be shiny", systemImage: "lock.fill").foregroundStyle(.orange)
                }
            }
            BestOddsSection(entry: entry, preferred: profile?.game) { prefill = HuntPrefill(pokemonID: entry.id, game: $0, method: $1) }
            EvolveSection(waiting: waiting)
            saveFileSection
            if entry.id == SpindaSpots.pokemonID { SpotsGallery(records: records) }
            catchesSection
            let chain = evolutionChain
            if chain.count > 1, entry.evolves != false {
                Section("Evolutions") {
                    pokemonStrip(chain.map(sameForm))
                    EvolutionSteps(family: chain, game: profile?.game)
                }
            }
            DexEntrySection(entry: entry, game: profile?.game)
            BattleSection(entry: entry, form: figure, profile: profile)
            DetailsSection(entry: entry, form: figure, game: profile?.game, profileID: profileID)
            whereSection
            if !EggData.shared.games(for: entry).isEmpty {
                Section("Breeding") {
                    NavigationLink { EggHelperView(entry: entry) } label: { Label("Egg Helper", systemImage: "oval.portrait") }
                }
            }
            if [Game.scarlet, .violet].contains(where: { RegionalDexes.shared.dex(for: $0)?.species.contains(entry.dex) ?? false }) {
                Section("Scarlet/Violet") {
                    NavigationLink { SandwichView(types: entry.types) } label: { Label("Sandwich", systemImage: "fork.knife") }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { TypeBackground(types: shown.types) }
        .pageTitle(figure.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .appSheet(item: $adding) { CatchFormView(request: $0) }
        .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
        .appSheet(isPresented: $enlarged) { SpriteViewer(entry: shown, shiny: shiny) }
        .modifier(WishCheck(pokemonID: $wishing))
        .onAppear {
            guard !opened else { return }
            opened = true
            shiny = startShiny ?? records.contains { $0.currentPokemonID == entry.id && $0.isShiny }
        }
    }

    private var profile: GameProfile? { profiles.first { $0.id == profileID } }

    /// Catches meant to become this Pokémon; in a save file only its own, in any form.
    private var waiting: [CaughtRecord] {
        guard let profileID else { return WaitingToEvolve(records).byPokemon[entry.id] ?? [] }
        return WaitingToEvolve(records.filter { $0.profileID == profileID && $0.currentlyIn == nil }).bySpecies[entry.dex] ?? []
    }

    private var lookStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(looks) { e in
                        Button { select(e) } label: {
                            VStack(spacing: 2) {
                                SpriteView(id: e.id, shiny: shiny).frame(width: 52, height: 52)
                                Text(lookName(e)).font(.caption2).lineLimit(1)
                            }
                            .frame(width: 84)
                            .padding(.vertical, 6)
                            .background(look == e.id ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(look == e.id ? .isSelected : [])
                        .id(e.id)
                    }
                }
                .frame(height: 84)
            }
            .onAppear { proxy.scrollTo(look, anchor: .center) }
        }
    }

    private var actionRow: some View {
        let wished = wishes.contains { $0.pokemonID == entry.id }
        let slot = shown.isPassing ? entry.id : look
        return Section {
            HStack(spacing: 8) {
                action("Add Catch", "plus") { adding = CatchRequest(pokemonID: slot, shiny: false, profile: profile) }
                action("Add Shiny", "sparkles") { adding = CatchRequest(pokemonID: slot, shiny: true, profile: profile) }
                action("Start Hunt", "scope") { prefill = HuntPrefill(pokemonID: entry.id, game: profile?.game ?? placesGame) }
                action("Wishlist", wished ? "star.fill" : "star") {
                    WishActions.toggle(entry.id, in: context) { wishing = $0 }
                }
                    .accessibilityAddTraits(wished ? .isSelected : [])
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private func action(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3).frame(height: 24)
                Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.borderless)
    }

    /// The Registered mark, and the games that have it when this one doesn't.
    @ViewBuilder private var saveFileSection: some View {
        if let profile, let dex = RegionalDexes.shared.dex(for: profile.game) {
            let state = ProfileProgress(dex: dex, records: records.filter { $0.profileID == profile.id },
                                        manual: profile.registered).state(entry.dex)
            let marked = profile.registered.contains(entry.dex)
            let games = state == .missing ? Availability.shared.exclusiveTo(species: entry.dex, missingFrom: profile.game) : []
            if state != .owned && (marked || state == .missing) {
                Section {
                    Toggle("Registered", isOn: Binding(get: { marked }, set: {
                        profile.setRegistered(entry.dex, $0)
                        try? context.save()
                    }))
                    if !games.isEmpty {
                        LabeledContent("Available In") { games.namesText() }
                    }
                } header: {
                    profile.nameText
                }
            }
        }
    }

    /// Every catch, this save file's first (there all forms of the species count).
    @ViewBuilder private var catchesSection: some View {
        let mine = records.filter {
            $0.pokemonID == entry.id || $0.currentPokemonID == entry.id
                || (profileID != nil && $0.profileID == profileID && Pokedex.shared.entry($0.currentPokemonID)?.dex == entry.dex)
        }
        .sorted { a, b in
            let x = a.profileID == profileID, y = b.profileID == profileID
            return profileID != nil && x != y ? x : a.date > b.date
        }
        if !mine.isEmpty {
            Section("Your Catches") {
                ForEach(mine) { r in
                    PaneLink(value: r) {
                        HStack(spacing: 12) {
                            SpriteView(record: r).frame(width: 44, height: 44)
                            RecordRow(record: r)
                        }
                    }
                }
            }
        }
    }

    /// The whole evolution family, base forms, in dex order.
    private var evolutionChain: [PokemonEntry] {
        let dex = Pokedex.shared
        var root = entry.dex
        while let p = dex.parent(of: root) { root = p }
        guard let base = dex.base(of: root) else { return [] }
        let family = Set([root] + dex.evolutions(of: base.id).map(\.dex))
        return family.sorted().compactMap { dex.base(of: $0) }
    }

    /// Another stage in the form shown, where it has it: Alolan Ninetales beside Alolan Vulpix.
    private func sameForm(_ e: PokemonEntry) -> PokemonEntry {
        e.dex == entry.dex ? entry : Pokedex.shared.forms(of: e.dex).first { $0.form != nil && $0.form == entry.form } ?? e
    }

    private func pokemonStrip(_ list: [PokemonEntry]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(list) { e in
                    let label = VStack(spacing: 2) {
                        SpriteView(id: e.id, shiny: shiny).frame(width: 64, height: 64)
                        Text(e.displayName).font(.caption).lineLimit(1)
                    }
                    .frame(width: 84)
                    .opacity(e.id == entry.id ? 0.5 : 1)
                    Group {
                        if let profileID {
                            PaneLink(value: PokemonRoute(entry: e, profileID: profileID)) { label }
                        } else {
                            PaneLink(value: e) { label }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(e.id == entry.id)
                }
            }
        }
    }

    @ViewBuilder private var whereSection: some View {
        let downloaded = EncounterStore.games.filter(store.isDownloaded)
        let games = store.games(with: entry.id, first: profile?.game)
        Section("Where to Find") {
            if downloaded.isEmpty {
                Button {
                    Task { await store.downloadAll() }
                } label: {
                    if store.downloadingAll {
                        HStack { ProgressView(); Text("Downloading Encounter Data…") }
                    } else {
                        Label("Download Encounter Data", systemImage: "arrow.down.circle")
                    }
                }
                .disabled(store.downloadingAll)
            } else if games.isEmpty && downloaded.count < EncounterStore.games.count {
                Button {
                    Task { await store.downloadAll() }
                } label: {
                    if store.downloadingAll {
                        HStack { ProgressView(); Text("Downloading Encounter Data…") }
                    } else {
                        Label("Download All Games", systemImage: "arrow.down.circle")
                    }
                }
                .disabled(store.downloadingAll)
            } else if games.isEmpty {
                Text("Not found in the wild")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(games, id: \.game) { gameRow($0.game, places: $0.places) }
            }
        }
    }

    /// One game, folded; unfolds to its places and shiny locks.
    private func gameRow(_ game: Game, places: Int) -> some View {
        DisclosureGroup(isExpanded: Binding(get: { unfolded.contains(game) }, set: {
            if $0 { unfolded.insert(game); placesGame = game } else { unfolded.remove(game) }
        })) {
            if unfolded.contains(game) {
                ForEach(EncounterPlace.outbreaksFirst(store.file(game)?.places(of: entry.id) ?? [])) { p in
                    PaneLink(value: PlaceRoute(game: game, location: p.location, area: p.area, profileID: profileID)) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(p.title)
                                Spacer()
                                if let r = p.rate { Text(Self.rateText(r)).monospacedDigit() }
                            }
                            Text(([p.method, p.levels] + p.conditions).filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            BestRateLine(place: p)
                        }
                    }
                }
                let locks = ShinyLocks.shared.locks(entry.id, in: game)
                if !locks.isEmpty {
                    Label("Shiny locked: \(locks.joined(separator: "; "))", systemImage: "lock.fill")
                        .foregroundStyle(.orange)
                }
            }
        } label: {
            HStack(spacing: 10) {
                GameImage(game: game).frame(width: 32, height: 32)
                game.nameText
                Spacer()
                Text(places == 1 ? "1 place" : "\(Format.number(places)) places")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    static func rateText(_ r: Double) -> String {
        r >= 10 || r == r.rounded() ? "\(Int(r.rounded())) %" : String(format: "%.1f %%", r)
    }

    struct OddsRow: Hashable {
        /// One game, or the versions that share this row.
        var games: [Game]
        let method: HuntMethod
        let odds: Odds
        var game: Game { games[0] }
        static func == (a: OddsRow, b: OddsRow) -> Bool { a.games == b.games && a.method == b.method }
        func hash(into h: inout Hasher) { h.combine(games); h.combine(method) }

        /// Versions of the same games with the same method, odds and shiny lock in one row; the order stays.
        static func merged(_ rows: [OddsRow], isLocked: (OddsRow) -> Bool) -> [OddsRow] {
            var out: [OddsRow] = [], locked: [Bool] = []
            for r in rows {
                let lock = isLocked(r)
                if let i = out.indices.first(where: {
                    out[$0].method == r.method && out[$0].odds == r.odds && locked[$0] == lock
                        && out[$0].game.versionGroup.contains(r.game)
                }) {
                    let together = out[i].games + r.games
                    out[i].games = r.game.versionGroup.filter(together.contains)
                } else {
                    out.append(r)
                    locked.append(lock)
                }
            }
            return out
        }
    }
}

// MARK: - Places

/// A place inside a game: location (and area) to show.
struct PlaceRoute: Hashable {
    let game: Game
    let location: String
    /// The area to start with; nil = the first.
    var area: String?
    /// The save file it was opened from.
    var profileID: UUID?
}

extension EncounterPlace {
    static func outbreaksFirst(_ places: [EncounterPlace]) -> [EncounterPlace] {
        places.filter(\.isOutbreak) + places.filter { !$0.isOutbreak }
    }
    private var isOutbreak: Bool { method.localizedCaseInsensitiveContains("outbreak") }
}

/// Games with encounter data.
struct PlacesGamesView: View {
    private let store = EncounterStore.shared

    var body: some View {
        List {
            ForEach(Game.byGeneration, id: \.generation) { group in
                let games = group.games.filter(EncounterStore.hasData)
                if !games.isEmpty {
                    Section("Generation \(group.generation)") {
                        ForEach(games) { g in
                            PaneLink(value: g) {
                                HStack(spacing: 12) {
                                    GameImage(game: g).frame(width: 40, height: 40)
                                    g.nameText
                                    Spacer()
                                    if store.isDownloaded(g) {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// A game's locations.
struct PlacesListView: View {
    let game: Game
    @State private var search = ""
    private let store = EncounterStore.shared

    var body: some View {
        Group {
            if let file = store.file(game) {
                let locs = file.locations.filter { search.isEmpty || $0.name.matchesSearch(search) }
                List(locs, id: \.name) { loc in
                    PaneLink(value: PlaceRoute(game: game, location: loc.name)) { Text(loc.name) }
                }
                .searchable(text: $search, prompt: "Location")
            } else if store.failed.contains(game) {
                ContentUnavailableView {
                    Label("Download Failed", systemImage: "wifi.exclamationmark")
                } actions: {
                    Button("Try Again") { Task { await store.load(game) } }
                }
            } else {
                ProgressView()
            }
        }
        .themed()
        .pageTitle(game.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.load(game) }
    }
}

/// One location: its areas and their encounter tables, with condition choices and Start Area Hunt.
struct LocationView: View {
    let route: PlaceRoute
    @State private var areaIndex = 0
    @State private var chosen: [String: [String: String?]] = [:]
    @State private var prefill: HuntPrefill?
    @State private var opened = false
    @Query private var records: [CaughtRecord]
    @Query private var profiles: [GameProfile]
    private let store = EncounterStore.shared

    var body: some View {
        let owned = PlaceOwned(records: records, profile: profiles.first { $0.id == route.profileID })
        let file = store.file(route.game)
        let loc = file?.locations.first { $0.name == route.location }
        List {
            if let file, let loc {
                if loc.areas.count > 1 {
                    Picker("Area", selection: $areaIndex) {
                        ForEach(loc.areas.indices, id: \.self) { i in
                            Text(loc.areas[i].name.isEmpty ? loc.name : loc.areas[i].name).tag(i)
                        }
                    }
                }
                let area = loc.areas[min(areaIndex, loc.areas.count - 1)]
                ForEach(area.tables.indices, id: \.self) { i in
                    tableSection(owned: owned, file: file, loc: loc, area: area, table: area.tables[i], key: "\(areaIndex)-\(i)")
                }
                if let weather = loc.weather {
                    Section("Weather") { Text(weather.joined(separator: " · ")) }
                }
                let locks = ShinyLocks.shared.lockedHere(in: route.game, ids: Set(area.tables.flatMap { $0.entries.map(\.p) }))
                if !locks.isEmpty {
                    Section("Shiny Locked") {
                        ForEach(locks, id: \.self) { Label($0, systemImage: "lock.fill").foregroundStyle(.orange) }
                    }
                }
            }
        }
        .themed()
        .pageTitle(route.location)
        .navigationBarTitleDisplayMode(.inline)
        .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
        .onAppear {
            guard !opened else { return }
            opened = true
            let areas = store.file(route.game)?.locations.first { $0.name == route.location }?.areas ?? []
            areaIndex = areas.firstIndex { $0.name == route.area } ?? 0
        }
    }

    @ViewBuilder private func link(_ id: Int, @ViewBuilder label: () -> some View) -> some View {
        let entry = Pokedex.shared.entry(id) ?? Pokedex.shared.entries[0]
        if let profileID = route.profileID {
            PaneLink(value: PokemonRoute(entry: entry, profileID: profileID), label: label)
        } else {
            PaneLink(value: entry, label: label)
        }
    }

    @ViewBuilder
    private func tableSection(owned: PlaceOwned, file: EncounterFile, loc: EncounterFile.Location, area: EncounterFile.Area,
                              table: EncounterFile.Table, key: String) -> some View {
        let choices = file.choices(for: table)
        let current = chosen[key] ?? file.defaultChoice(for: table)
        let rows = file.rows(for: table, chosen: current)
        let random = file.methods[table.method]?.random ?? false
        Section(file.methodName(table.method)) {
            ForEach(choices) { c in
                Picker(c.group, selection: Binding(
                    get: { current[c.group] ?? c.initial },
                    set: { v in var m = current; m[c.group] = .some(v); chosen[key] = m })) {
                    ForEach(c.options, id: \.self) { o in
                        Text(o.flatMap { file.conditions[$0]?.name } ?? "None").tag(o)
                    }
                }
            }
            ForEach(rows) { r in
                link(r.pokemonID) {
                    HStack(spacing: 10) {
                        SpriteView(id: r.pokemonID, shiny: false).frame(width: 40, height: 40)
                        VStack(alignment: .leading) {
                            Text(Pokedex.shared.name(r.pokemonID))
                            if !r.levels.isEmpty { Text(r.levels).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        OwnedMarks(mark: owned.mark(r.pokemonID))
                        if let rate = r.rate { Text(PokemonPageView.rateText(rate)).monospacedDigit() }
                    }
                }
            }
            if random && rows.count > 1 {
                Button {
                    let name = area.name.isEmpty ? loc.name : "\(loc.name) \(area.name)"
                    prefill = HuntPrefill(
                        game: route.game, method: HuntMethod.from(encounterMethod: table.method, game: route.game),
                        areaName: "\(name) · \(file.methodName(table.method))",
                        slots: rows.map { AreaSlot(pokemonID: $0.pokemonID, rate: $0.rate.map { ($0 * 10).rounded() / 10 }) })
                } label: {
                    Label("Start Area Hunt", systemImage: "scope")
                }
            }
        }
    }
}

extension ShinyLocks {
    /// "Reshiram: N's Castle…" for the locked Pokémon among these ids.
    func lockedHere(in game: Game, ids: Set<Int>) -> [String] {
        ids.sorted().flatMap { id in
            locks(id, in: game).map { "\(Pokedex.shared.name(id)): \($0)" }
        }
    }
}

/// What a new hunt starts with when opened from the Dex.
struct HuntPrefill: Identifiable {
    var pokemonID: Int?
    var game: Game?
    var method: HuntMethod?
    var areaName: String?
    var slots: [AreaSlot] = []
    /// From a preset: the bonuses.
    var settings: HuntSettings?
    let id = UUID()
}

extension HuntPrefill {
    init(_ preset: HuntPreset) {
        self.init(game: preset.game, method: preset.method, settings: preset.settings)
    }
}
