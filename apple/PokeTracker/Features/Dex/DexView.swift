import SwiftData
import SwiftUI

/// The Dex tab: every Pokémon, the places of a game, moves and items.
struct DexView: View {
    @AppStorage(DexMode.storageKey) private var modeRaw = DexMode.pokemon.rawValue
    @State private var search = ""
    @State private var path = NavigationPath()
    @AppStorage("dexFilter") private var filterRaw = ""
    @State private var showingFilter = false
    @State private var sheet: DexTool?
    @Query private var records: [CaughtRecord]

    var body: some View {
        PaneStack(tab: .dex, path: $path, destinations: DexDestinations()) {
            Group {
                switch DexMode(rawValue: modeRaw) ?? .pokemon {
                case .pokemon: pokemonList
                case .places: PlacesRegionsView()
                case .moves: MoveListView()
                case .items: ItemListView()
                }
            }
            .environment(\.openDexTools) { path = NavigationPath([FactRoute.tools]) }
            .onChange(of: AppRouter.shared.action, initial: true) {
                guard case .tool(let name) = AppRouter.shared.take(.dex), let tool = DexTool(rawValue: name) else { return }
                if let route = tool.route { path = NavigationPath([route]) } else { sheet = tool }
            }
            .appSheet(item: $sheet) { ToolSheet(tool: $0) }
            .appSheet(isPresented: $showingFilter) { DexFilterSheet(filter: filter, count: { rows($0).count }) }
        }
    }

    private var filter: Binding<DexFilter> {
        Binding(get: { FilterStore.decode(filterRaw, as: DexFilter.self) ?? DexFilter() },
                set: { filterRaw = $0.isEmpty ? "" : FilterStore.encode($0) })
    }

    private var pokemonList: some View {
        PokemonListView(rows: rows(filter.wrappedValue), filters: filter.wrappedValue.activeCount, search: $search) { showingFilter = true }
    }

    private func rows(_ filter: DexFilter) -> [DexRow] {
        let found = Pokedex.shared.search(search) + Pokedex.shared.search(search, in: DexForms.shared.all)
        return DexRow.rows(filter.entries(found, caught: Set(records.map(\.currentPokemonID)),
                                          shiny: Set(records.filter(\.isShiny).map(\.currentPokemonID))))
    }
}

/// The pages opened from the Dex.
struct DexDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content
            .factDestinations()
            .navigationDestination(for: PokemonRoute.self) { PokemonPageView(entry: $0.entry, profileID: $0.profileID) }
            .navigationDestination(for: PokemonEntry.self) { PokemonPageView(entry: $0, startShiny: false) }
            .navigationDestination(for: Region.self) { RegionView(region: $0) }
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
    @State private var wishing: WishAsk?
    @AppStorage(WishLists.emptyKey) private var emptyLists = ""
    @AppStorage(PokemonPart.key) private var partsRaw = ""
    @State private var opened = false
    @Query private var records: [CaughtRecord]
    @Query private var wishes: [Wish]
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var systemScheme
    @State private var shiny = false
    @State private var enlarged = false
    @State private var scroll = EntryScroll()
    /// The game unfolded last, for Start Hunt.
    @State private var placesGame: Game?
    @State private var unfolded: Set<Game> = []
    /// Every game in Where to Find, not only the first three.
    @State private var allPlaces = false
    private let store = EncounterStore.shared
    /// The form or gender shown: its slot, or a form for a while.
    @State private var look: Int
    /// Scrolled past the name on the page.
    @State private var scrolled = false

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
        if e.id == 718 { return "50%" }
        if let first = FormList.shared.forms(of: e.id).first { return first.name.replacingOccurrences(of: "Type: ", with: "") }
        return FormList.shared.genders.contains(e.id) || looks.contains { $0.form == "Female" } ? "Male" : e.displayName
    }

    var body: some View {
        List {
            Section {
                compactTop
                    .environment(\.colorScheme, brightTop ? .light : scheme)
                    .padding(.vertical, 8)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scroll.top = $0 }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if ShinyLocks.shared.neverShiny(entry.id) {
                EntrySection {
                    Label("Can never be shiny", systemImage: "lock.fill").foregroundStyle(.orange)
                } header: {
                    EmptyView()
                }
            }
            EvolveSection(waiting: waiting, sheetScheme: systemScheme)
            saveFileSection
            if entry.id == SpindaSpots.pokemonID { SpotsGallery(records: records) }
            // The usual order is the user's (2026-12-23), chosen on a mockup page.
            ForEach(PartList<PokemonPart>(raw: partsRaw).shown, id: \.self) { part in
                switch part {
                case .catches: catchesSection
                case .battle: BattleSection(entry: entry, form: figure, profile: profile)
                case .evolutions: evolutionSection
                case .details: DetailsSection(entry: entry, form: figure, game: profile?.game, profileID: profileID)
                case .entry: DexEntrySection(entry: entry, game: profile?.game)
                case .odds: BestOddsSection(entry: entry, preferred: profile?.game) { prefill = HuntPrefill(pokemonID: entry.id, game: $0, method: $1) }
                case .places: whereSection
                }
            }
        }
        .scrollContentBackground(.hidden)
        .environment(\.entryTint, TypeShade.pageLabel(shown.types.first ?? "normal"))
        .environment(\.colorScheme, scheme)
        #if os(iOS)
        .toolbarColorScheme(AppLook.shared.colored ? (brightTop && !scrolled ? .light : .dark) : nil, for: .navigationBar)
        .toolbarColorScheme(AppLook.shared.colored && systemScheme != .dark ? .dark : nil, for: .tabBar)
        #endif
        .background {
            EntryBackground(types: shown.types, scroll: scroll).environment(\.colorScheme, scheme)
        }
        .onScrollGeometryChange(for: CGFloat.self) { min($0.contentOffset.y + $0.contentInsets.top, 1500) } action: { scroll.y = $1 }
        .modifier(SearchPull(on: true, scroll: scroll, isList: true))
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { scroll.bars = $1 }
        .pageTitle(figure.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .sheetBar(title: figure.displayName, scrolled: scrolled, dark: brightTop)
        .modifier(CompactTop(title: figure.displayName, dark: brightTop, scrolled: $scrolled))
        .appSheet(item: $adding) { CatchFormView(request: $0) }
        .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
        .appSheet(isPresented: $enlarged) { SpriteViewer(entry: shown, shiny: shiny) }
        .modifier(WishCheck(ask: $wishing))
        .onAppear {
            guard !opened else { return }
            opened = true
            shiny = startShiny ?? records.contains { $0.currentPokemonID == entry.id && $0.isShiny }
        }
    }

    @ViewBuilder private var evolutionSection: some View {
        let chain = evolutionChain
        if chain.count > 1, entry.evolves != false {
            let steps = Evolutions.shared.steps(in: chain.map(\.dex), game: profile?.game)
            EntrySection("Evolutions") {
                if let line = EvolutionLine(steps, dexOf: { Pokedex.shared.entry($0)?.dex }), line.stages.count == chain.count {
                    evolutionLine(line, chain)
                    EvolutionSteps(steps: line.rest)
                } else {
                    pokemonStrip(chain.map(sameForm))
                    EvolutionSteps(steps: steps)
                }
            }
        }
    }

    private var profile: GameProfile? { profiles.first { $0.id == profileID } }

    /// Catches meant to become this Pokémon; in a save file only its own, in any form.
    private var waiting: [CaughtRecord] {
        guard let profileID else { return WaitingToEvolve(records).byPokemon[entry.id] ?? [] }
        return WaitingToEvolve(records.filter { $0.profileID == profileID && $0.currentlyIn == nil }).bySpecies[entry.dex] ?? []
    }

    /// The open page is dark in light mode too: no white behind the colors (user, 2026-12-23).
    private var scheme: ColorScheme { AppLook.shared.colored ? .dark : systemScheme }
    /// Dark text at the top of the page, on bright types.
    private var brightTop: Bool { AppLook.shared.colored && PokemonType.isBright(shown.types.first ?? "normal") }

    // MARK: Top of the page

    /// Over the full width, with the enlarge icon at the right edge.
    private var spriteButton: some View {
        Button { enlarged = true } label: {
            SpriteView(id: look, shiny: shiny).frame(width: 200, height: 200)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 32, height: 32)
                        .background(brightTop ? AnyShapeStyle(Color.dim(0.75)) : AnyShapeStyle(.regularMaterial), in: .circle)
                        .environment(\.colorScheme, scheme)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Enlarge")
    }

    private var shinyPicker: some View {
        Picker("Sprite", selection: $shiny) {
            Text("Normal").tag(false)
            Text("Shiny").tag(true)
        }
        .segmented()
    }

    private var dexNumber: some View { Text(entry.dexLabel).monospacedDigit() }

    private var typeBadges: some View {
        HStack(spacing: 6) {
            ForEach(shown.types, id: \.self) {
                // The first type's badge has the color it stands on.
                TypeBadge(type: $0).overlay { Capsule().strokeBorder((brightTop ? Color.black : .ink).opacity(AppLook.shared.colored ? 0.45 : 0)) }
            }
        }
    }

    private var bigName: some View {
        Text(figure.displayName).font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.7)
            // Else the list squeezes the height and the name shrinks although there is room.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// Everything above Best Odds in one piece, without the list's gaps.
    private var compactTop: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    bigName
                    Spacer()
                    dexNumber.foregroundStyle(.primary.opacity(0.85))
                }
                typeBadges
            }
            .padding(.horizontal, 4)
            spriteButton
            shinyPicker.frame(width: 200)
            if !looks.isEmpty {
                if looks.count <= 4 {
                    HStack(spacing: 8) { ForEach(looks) { lookButton($0, wide: true) } }
                } else {
                    lookStrip
                }
            }
            actionButtons.environment(\.colorScheme, scheme)
        }
        .frame(maxWidth: .infinity)
    }

    private func lookButton(_ e: PokemonEntry, wide: Bool = false) -> some View {
        Button { select(e) } label: {
            VStack(spacing: 2) {
                SpriteView(id: e.id, shiny: shiny).frame(width: 52, height: 52)
                Text(lookName(e)).font(.caption2).lineLimit(1)
            }
            .frame(minWidth: wide ? 0 : 84, maxWidth: wide ? .infinity : 84)
            .padding(.vertical, 6)
            .background(look == e.id ? AnyShapeStyle(.primary.opacity(0.18)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.primary)
        .accessibilityAddTraits(look == e.id ? .isSelected : [])
        .id(e.id)
    }

    private var lookStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(looks) { lookButton($0) }
                }
                .frame(height: 84)
            }
            .onAppear { proxy.scrollTo(look, anchor: .center) }
        }
    }

    private var actionButtons: some View {
        let lists = WishState(wishes, empty: emptyLists), wished = lists.isWished(entry.id)
        let slot = shown.isPassing ? entry.id : look
        return HStack(spacing: 8) {
            action("Add Catch", "plus") { adding = CatchRequest(pokemonID: slot, shiny: false, profile: profile) }
            action("Add Shiny", "sparkles") { adding = CatchRequest(pokemonID: slot, shiny: true, profile: profile) }
            action("Start Hunt", "scope") { prefill = HuntPrefill(pokemonID: entry.id, game: profile?.game ?? placesGame) }
            Group {
                if lists.lists.isEmpty {
                    action("Wishlist", wished ? "star.fill" : "star") {
                        WishActions.toggle(entry.id, in: context) { wishing = $0 }
                    }
                } else {
                    Menu {
                        WishListItems(state: lists, pokemonID: entry.id) { wishing = $0 }
                    } label: {
                        actionLabel("Wishlist", wished ? "star.fill" : "star")
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                }
            }
            .accessibilityAddTraits(wished ? .isSelected : [])
        }
    }

    private func action(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { actionLabel(title, icon) }
            .buttonStyle(.borderless)
    }

    private func actionLabel(_ title: String, _ icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.title3).frame(height: 24)
            Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(AppLook.shared.colored ? Color.black.opacity(brightTop ? 0.75 : 0.35) : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14))
    }

    /// The Registered mark, and the games that have it when this one doesn't.
    @ViewBuilder private var saveFileSection: some View {
        if let profile, let dex = RegionalDexes.shared.dex(for: profile.game) {
            let state = ProfileProgress(dex: dex, records: records.filter { $0.profileID == profile.id },
                                        manual: profile.registered).state(entry.dex)
            let marked = profile.registered.contains(entry.dex)
            let games = state == .missing ? Availability.shared.exclusiveTo(species: entry.dex, missingFrom: profile.game) : []
            if state != .owned && (marked || state == .missing) {
                EntrySection {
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
            Section {
                CatchTimeline(records: mine)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            } header: {
                DexHeading(title: Text("Your Catches"), count: mine.count)
                    .foregroundStyle(.primary).textCase(nil)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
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

    /// Up to three stages in one row, the levels on the arrows.
    private func evolutionLine(_ line: EvolutionLine, _ chain: [PokemonEntry]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(line.stages, id: \.dex) { stage in
                    if stage.dex != line.stages.first?.dex {
                        VStack(spacing: 2) {
                            Image(systemName: "arrow.right")
                            if let level = stage.level { Text("Lv. \(level)").font(.caption.weight(.semibold)).fixedSize() }
                        }
                        .foregroundStyle(TypeShade.pageLabel(shown.types.first ?? "normal"))
                        .accessibilityElement(children: .combine)
                    }
                    if let e = chain.first(where: { $0.dex == stage.dex }).map(sameForm) { evolutionStage(e) }
                }
            }
            .containerRelativeFrame(.horizontal)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private func evolutionStage(_ e: PokemonEntry) -> some View {
        let label = VStack(spacing: 2) {
            SpriteView(id: e.id, shiny: shiny).frame(width: 72, height: 72)
            Text(e.displayName).font(.caption.weight(e.id == entry.id ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        return Group {
            if e.id == entry.id {
                label.accessibilityElement(children: .combine)
            } else if let profileID {
                PaneLink(value: PokemonRoute(entry: e, profileID: profileID)) { label }
            } else {
                PaneLink(value: e) { label }
            }
        }
        .buttonStyle(.plain)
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
        EntrySection("Where to Find") {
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
                ForEach(allPlaces ? games : Array(games.prefix(3)), id: \.game) { gameRow($0.game, places: $0.places) }
                if games.count > 3 {
                    Button(allPlaces ? "Show Less" : "Show All \(games.count)") { allPlaces.toggle() }
                }
            }
            if [Game.scarlet, .violet].contains(where: { RegionalDexes.shared.dex(for: $0)?.species.contains(entry.dex) ?? false }) {
                NavigationLink { SandwichView(types: entry.types) } label: { Label("Sandwich", systemImage: "fork.knife") }
            }
            // At the very end (user, 2026-12-23).
            if !EggData.shared.games(for: entry).isEmpty {
                NavigationLink { EggHelperView(entry: entry) } label: { Label("Egg Helper", systemImage: "oval.portrait") }
            }
        }
    }

    /// Where the game's name starts: after its picture (32) and the space (10).
    private static let gameIndent: CGFloat = 42

    /// One game, folded; unfolds to its places and shiny locks.
    private func gameRow(_ game: Game, places: Int) -> some View {
        DisclosureGroup(isExpanded: Binding(get: { unfolded.contains(game) }, set: {
            if $0 { unfolded.insert(game); placesGame = game } else { unfolded.remove(game) }
        })) {
            if unfolded.contains(game) {
                ForEach(EncounterPlace.outbreaksFirst(store.file(game)?.places(of: entry.id) ?? [])) { p in
                    PaneLink(value: PlaceRoute(game: game, location: p.location, area: p.area, method: p.method, profileID: profileID)) {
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
                        .entryChild(Self.gameIndent)
                    }
                }
                let locks = ShinyLocks.shared.locks(entry.id, in: game)
                if !locks.isEmpty {
                    Label("Shiny locked: \(locks.joined(separator: "; "))", systemImage: "lock.fill")
                        .foregroundStyle(.orange)
                        .entryChild(Self.gameIndent)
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
        .entryFold()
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
    /// The method to start with, by name; nil = the first.
    var method: String?
    /// The save file it was opened from.
    var profileID: UUID?
    /// All versions to show together; empty = only `game`.
    var together: [Game] = []
    var games: [Game] { together.isEmpty ? [game] : together }
}

extension EncounterPlace {
    static func outbreaksFirst(_ places: [EncounterPlace]) -> [EncounterPlace] {
        places.filter(\.isOutbreak) + places.filter { !$0.isOutbreak }
    }
    private var isOutbreak: Bool { method.localizedCaseInsensitiveContains("outbreak") }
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
    var preset: HuntPreset?
    let id = UUID()
}

extension HuntPrefill {
    init(_ preset: HuntPreset) {
        self.init(game: preset.game, method: preset.method, settings: preset.settings, preset: preset)
    }
}

/// Takes the gap above the page away; `title` shows in the bar only after scrolling past the name on the page.
struct CompactTop: ViewModifier {
    let title: String?
    /// Bright colors behind the bar.
    var dark = false
    @Binding var scrolled: Bool

    func body(content: Content) -> some View {
        content
            .contentMargins(.top, 0, for: .scrollContent)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 60 } action: { scrolled = $1 }
            #if os(iOS)
            .toolbar {
                if let title {
                    ToolbarItem(placement: .principal) {
                        Text(title).font(.headline).opacity(scrolled ? 1 : 0).animation(.default, value: scrolled)
                    }
                }
            }
            #else
            .environment(\.pageBar, PageBar(showsTitle: scrolled, dark: dark && !scrolled))
            .modifier(ClearBar(clear: !scrolled))
            #endif
    }
}

#if os(macOS)
/// The page's colors go up to the edge of the window, without the strip of the toolbar.
struct ClearBar: ViewModifier {
    let clear: Bool
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.toolbarBackgroundVisibility(clear ? .hidden : .automatic, for: .windowToolbar).scrollEdgeEffectHidden(clear, for: .top)
        } else {
            content.toolbarBackgroundVisibility(clear ? .hidden : .automatic, for: .windowToolbar)
        }
    }
}
#endif
