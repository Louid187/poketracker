import SwiftData
import SwiftUI

/// The Dex tab: every Pokémon, or the places of a game.
struct DexView: View {
    enum Mode: String { case pokemon, places }
    @AppStorage("dexMode") private var modeRaw = Mode.pokemon.rawValue
    @State private var search = ""
    @State private var path = NavigationPath()
    @State private var showingCalculator = false
    @AppStorage("dexFilter") private var filterRaw = ""
    @State private var showingFilter = false
    @Query private var records: [CaughtRecord]
    @AppStorage(TestLayout.key) private var testLayout = true

    private var mode: Mode { Mode(rawValue: modeRaw) ?? .pokemon }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                switch mode {
                case .pokemon: pokemonList
                case .places: PlacesGamesView()
                }
            }
            .themed()
            .navigationTitle("Dex")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Dex", selection: $modeRaw) {
                        Text("Pokémon").tag(Mode.pokemon.rawValue)
                        Text("Places").tag(Mode.places.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showingCalculator = true } label: {
                        Label("Odds Calculator", systemImage: "plus.forwardslash.minus")
                    }
                }
            }
            .toolbar {
                if mode == .pokemon {
                    ToolbarItem(placement: .primaryAction) {
                        let active = filter.wrappedValue.activeCount
                        Button { showingFilter = true } label: {
                            Label(active > 0 ? "Filter (\(active))" : "Filter",
                                  systemImage: active > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingFilter) { DexFilterSheet(filter: filter) }
            .sheet(isPresented: $showingCalculator) { OddsCalculatorView() }
            .navigationDestination(for: PokemonEntry.self) { PokemonPageView(entry: $0, startShiny: false) }
            .navigationDestination(for: Game.self) { PlacesListView(game: $0) }
            .navigationDestination(for: PlaceRoute.self) { LocationView(route: $0) }
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
        }
    }

    private var filter: Binding<DexFilter> {
        Binding(get: { FilterStore.decode(filterRaw, as: DexFilter.self) ?? DexFilter() },
                set: { filterRaw = $0.isEmpty ? "" : FilterStore.encode($0) })
    }

    private var pokemonList: some View {
        let shown = filter.wrappedValue.entries(Pokedex.shared.search(search), caught: Set(records.map(\.currentPokemonID)),
                                                shiny: Set(records.filter(\.isShiny).map(\.currentPokemonID)))
        return List(shown) { e in
            NavigationLink(value: e) {
                HStack(spacing: 12) {
                    SpriteView(id: e.id, shiny: false).frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text(e.displayName)
                        Text(e.dexLabel).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
            .quickMenu(testLayout, e.id)
            .themedPlainRow()
        }
        .modifier(QuickActionHost())
        .listStyle(.plain)
        .overlay {
            if shown.isEmpty { ContentUnavailableView("No Pokémon", systemImage: "line.3.horizontal.decrease.circle") }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or number")
    }
}

// MARK: - Pokémon page

/// One Pokémon: sprite, types, catches, evolutions, forms, where to find it, best odds, Start Hunt.
struct PokemonPageView: View {
    let entry: PokemonEntry
    /// The save file it was opened from (test layout).
    var profileID: UUID?
    /// Which sprite comes first; nil = shiny when you have one.
    var startShiny: Bool?
    @AppStorage(TestLayout.key) private var testLayout = true
    @Query private var profiles: [GameProfile]
    @State private var adding: CatchRequest?
    @State private var prefill: HuntPrefill?
    @State private var opened = false
    @Query private var records: [CaughtRecord]
    @Query private var wishes: [Wish]
    @Environment(\.modelContext) private var context
    @State private var shiny = false
    /// A Best Odds row shared by several games was tapped.
    @State private var choosingGame: OddsRow?
    @State private var showingHunt = false
    @State private var showAllOdds = false
    @AppStorage("bestOddsHideDynamax") private var hideDynamax = false
    /// The game unfolded last, for Start Hunt.
    @State private var placesGame: Game?
    @State private var unfolded: Set<Game> = []
    private let store = EncounterStore.shared

    var body: some View {
        let dex = Pokedex.shared
        let mine = records.filter { $0.pokemonID == entry.id || $0.currentPokemonID == entry.id }
        List {
            Section {
                VStack(spacing: 8) {
                    SpriteView(id: entry.id, shiny: shiny).frame(width: 160, height: 160)
                    Picker("Sprite", selection: $shiny) {
                        Text("Normal").tag(false)
                        Text("Shiny").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                    HStack(spacing: 6) {
                        Text(entry.dexLabel).monospacedDigit().foregroundStyle(.secondary)
                        ForEach(entry.types, id: \.self) { TypeBadge(type: $0) }
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            if testLayout { actionRow }
            if ShinyLocks.shared.neverShiny(entry.id) {
                Section {
                    Label("Can never be shiny", systemImage: "lock.fill").foregroundStyle(.orange)
                }
            }
            if testLayout {
                saveFileSection
                catchesSection
            } else {
            Section("Your Catches") {
                catchesLink(mode: .shiny, count: mine.filter(\.isShiny).count)
                catchesLink(mode: .normal, count: mine.filter { !$0.isShiny }.count)
            }
            }
            let chain = evolutionChain
            if chain.count > 1 {
                Section("Evolutions") { pokemonStrip(chain) }
            }
            let forms = dex.entries.filter { $0.dex == entry.dex && $0.id != entry.id }
            if !forms.isEmpty {
                Section("Forms") { pokemonStrip(forms) }
            }
            whereSection
            oddsSection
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
        .themed()
        .navigationTitle(entry.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !testLayout {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if let w = wishes.first(where: { $0.pokemonID == entry.id }) {
                        Trash.delete([w], in: context, offerUndo: false)
                    } else {
                        context.insert(Wish(pokemonID: entry.id))
                    }
                    try? context.save()
                } label: {
                    let wished = wishes.contains { $0.pokemonID == entry.id }
                    Label(wished ? "Remove from Wishlist" : "Add to Wishlist", systemImage: wished ? "star.fill" : "star")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showingHunt = true } label: { Label("Start Hunt", systemImage: "scope") }
            }
            }
        }
        .sheet(isPresented: $showingHunt) {
            NewHuntView(prefill: HuntPrefill(pokemonID: entry.id, game: placesGame))
        }
        .sheet(item: $adding) { CatchFormView(request: $0) }
        .sheet(item: $prefill) { NewHuntView(prefill: $0) }
        .onAppear {
            guard !opened else { return }
            opened = true
            shiny = startShiny ?? records.contains { $0.currentPokemonID == entry.id && $0.isShiny }
        }
        .task { await store.refreshOutdated() }
        .navigationDestination(for: CollectionMode.self) { PokemonRecordsView(entry: entry, mode: $0) }
    }

    // MARK: Test layout

    private var profile: GameProfile? { profiles.first { $0.id == profileID } }

    private var actionRow: some View {
        let wished = wishes.contains { $0.pokemonID == entry.id }
        return Section {
            HStack(spacing: 8) {
                action("Add Catch", "plus") { adding = CatchRequest(pokemonID: entry.id, shiny: false, profile: profile) }
                action("Add Shiny", "sparkles") { adding = CatchRequest(pokemonID: entry.id, shiny: true, profile: profile) }
                action("Start Hunt", "scope") { prefill = HuntPrefill(pokemonID: entry.id, game: profile?.game ?? placesGame) }
                action("Wishlist", wished ? "star.fill" : "star") { WishActions.toggle(entry.id, in: context) }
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
            .background(.tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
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
                    NavigationLink(value: r) {
                        HStack(spacing: 12) {
                            SpriteView(id: r.currentPokemonID, shiny: r.isShiny).frame(width: 44, height: 44)
                            RecordRow(record: r)
                        }
                    }
                }
            }
        }
    }

    private func catchesLink(mode: CollectionMode, count: Int) -> some View {
        NavigationLink(value: mode) {
            LabeledContent(mode == .shiny ? "Shiny" : "Normal", value: Format.number(count))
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
                            NavigationLink(value: PokemonRoute(entry: e, profileID: profileID)) { label }
                        } else {
                            NavigationLink(value: e) { label }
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
                ForEach(store.file(game)?.places(of: entry.id) ?? []) { p in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(p.title)
                            Spacer()
                            if let r = p.rate { Text(Self.rateText(r)).monospacedDigit() }
                        }
                        Text(([p.method, p.levels] + p.conditions).filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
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

    /// Every game and method it can be hunted with, best odds first.
    @ViewBuilder private var oddsSection: some View {
        let all = bestOdds
        let hasDynamax = all.contains { $0.method == .dynamaxAdventure }
        let rows = hideDynamax ? all.filter { $0.method != .dynamaxAdventure } : all
        if !all.isEmpty {
            Section("Best Odds") {
                if hasDynamax {
                    Toggle("Hide Dynamax Adventures", isOn: $hideDynamax)
                }
                ForEach(showAllOdds ? rows : Array(rows.prefix(8)), id: \.self) { r in
                    let row = HStack(spacing: 10) {
                        GameImage(game: r.game).frame(width: 32, height: 32)
                        VStack(alignment: .leading) {
                            Text(r.method.name(in: r.game))
                            r.games.namesText().font(.caption).foregroundStyle(.secondary)
                            let need = OddsCalculator.bestOddsNeed(game: r.game, method: r.method)
                            if !need.isEmpty { Text(need).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        if isLocked(r) {
                            Image(systemName: "lock.fill").foregroundStyle(.orange)
                        }
                        Text(r.odds.label).monospacedDigit()
                    }
                    if testLayout {
                        Button {
                            if let game = r.games.count == 1 ? r.game : profile.map(\.game).flatMap({ r.games.contains($0) ? $0 : nil }) {
                                prefill = HuntPrefill(pokemonID: entry.id, game: game, method: r.method)
                            } else {
                                choosingGame = r
                            }
                        } label: {
                            row.contentShape(Rectangle())
                        }
                        .confirmationDialog("Which game?", isPresented: Binding(get: { choosingGame == r }, set: { if !$0 { choosingGame = nil } }),
                                            titleVisibility: .visible) {
                            ForEach(r.games) { g in
                                Button(g.name) { prefill = HuntPrefill(pokemonID: entry.id, game: g, method: r.method) }
                            }
                        }
                        .foregroundStyle(.primary)
                    } else {
                        row
                    }
                }
                if rows.count > 8 {
                    Button(showAllOdds ? "Show Less" : "Show All \(rows.count)") { showAllOdds.toggle() }
                }
            }
        }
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

    private func isLocked(_ r: OddsRow) -> Bool {
        ShinyLocks.applies(to: r.method) && !ShinyLocks.shared.locks(entry.id, in: r.game).isEmpty
    }

    /// Games where it can be found (regional Dex or encounter data) × the methods that fit, best first.
    /// With encounter data, methods tied to a place (SOS, raids, fishing…) need the data to show it there.
    private var bestOdds: [OddsRow] {
        guard !ShinyLocks.shared.neverShiny(entry.id) else { return [] }
        let unbreedable = entry.eggs == false
        let rows = Game.allCases.flatMap { g -> [OddsRow] in
            let inDex = RegionalDexes.shared.dex(for: g)?.species.contains(entry.dex) ?? false
            let file = store.file(g)
            let inData = file?.contains(entry.id) ?? false
            guard inDex || inData else { return [] }
            let methods = g.methods.filter { m in
                if unbreedable && (m == .breeding || m == .masuda) { return false }
                if let file {
                    return file.supports(m, pokemonID: entry.id) ?? true
                }
                // No (downloaded) data: only methods that don't depend on a place.
                return ![.softReset, .runAway, .fossil, .friendSafari, .horde, .sosChain, .islandScan,
                         .dynamaxAdventure, .maxRaid, .pokeRadar, .chainFishing, .ultraWormhole].contains(m)
            }
            return methods.map { OddsRow(games: [g], method: $0, odds: OddsCalculator.bestOdds(game: g, method: $0)) }
        }
        .sorted { $0.odds.probability != $1.odds.probability ? $0.odds.probability > $1.odds.probability
                  : $0.game.generation > $1.game.generation }
        return OddsRow.merged(rows, isLocked: isLocked)
    }
}

// MARK: - Places

/// A place inside a game: location (and area) to show.
struct PlaceRoute: Hashable {
    let game: Game
    let location: String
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
                            NavigationLink(value: g) {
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
                let locs = file.locations.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
                List(locs, id: \.name) { loc in
                    NavigationLink(value: PlaceRoute(game: game, location: loc.name)) { Text(loc.name) }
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
        .navigationTitle(game.name)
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
    private let store = EncounterStore.shared

    var body: some View {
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
                    tableSection(file: file, loc: loc, area: area, table: area.tables[i], key: "\(areaIndex)-\(i)")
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
        .navigationTitle(route.location)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $prefill) { NewHuntView(prefill: $0) }
    }

    @ViewBuilder
    private func tableSection(file: EncounterFile, loc: EncounterFile.Location, area: EncounterFile.Area,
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
                NavigationLink(value: Pokedex.shared.entry(r.pokemonID) ?? Pokedex.shared.entries[0]) {
                    HStack(spacing: 10) {
                        SpriteView(id: r.pokemonID, shiny: false).frame(width: 40, height: 40)
                        VStack(alignment: .leading) {
                            Text(Pokedex.shared.name(r.pokemonID))
                            if !r.levels.isEmpty { Text(r.levels).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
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
    let id = UUID()
}
