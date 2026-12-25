import SwiftData
import SwiftUI

/// The global search: the best match big, everything else in groups below (idea 2, user, 2026-12-24).
struct SearchView: View {
    @State private var text = ""
    @State private var results = GlobalSearch.Results()
    @State private var facts: [GlobalSearch.Entry] = []
    @State private var own: [GlobalSearch.Entry] = []
    @State private var open: Set<GlobalSearch.Kind> = []
    @Bindable private var state = SearchState.shared
    #if os(iOS)
    @State private var shown = false
    @State private var scroll = EntryScroll()
    @State private var height: CGFloat = 0
    #endif
    @State private var adding: CatchRequest?
    @State private var prefill: HuntPrefill?
    @FocusState private var searching: Bool
    @Query private var hunts: [Hunt]
    @Query private var records: [CaughtRecord]
    @Query private var profiles: [GameProfile]
    @Query private var wishes: [Wish]
    @Query private var teams: [Team]
    @Query private var plans: [RoutePlan]

    var body: some View {
        NavigationStack(path: $state.path) {
            search
                .modifier(HuntsDestinations(path: $state.path, mode: .shiny))
                .onAppear { own = GlobalSearch.own(hunts: hunts, records: records, profiles: profiles, wishes: wishes, plans: plans, teams: teams) }
        }
        .appSheet(item: $adding) { CatchFormView(request: $0) }
        .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
        .task(id: state.asked) {
            guard state.asked > 0 else { return }
            // Once the page is gone: a keyboard that comes up before would cover the bar.
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled, state.path.isEmpty { searching = true }
        }
        .task(id: PokemonNames.shared.code) {
            searching = true
            let files = EncounterStore.shared.urls
            facts = await Task.detached(priority: .userInitiated) { GlobalSearch.facts(places: files) }.value
        }
        .task(id: Ask(text: text, facts: facts.count, own: own.count)) {
            let all = own + facts, text = text
            let found = await Task.detached(priority: .userInitiated) { GlobalSearch.find(text, in: all) }.value
            guard !Task.isCancelled else { return }
            results = found
            open = []
        }
    }

    private var nothingFound: Bool { results.best == nil && GlobalSearch.isEnough(text) && !facts.isEmpty }

    #if os(macOS)
    private var search: some View {
        let types = types(results.best)
        return OpenPage(title: "Global Search", types: types, barTitle: text.isEmpty ? "Global Search" : text, find: { searching = true }, pullsSearch: false) {
            VStack(alignment: .leading, spacing: 18) {
                OpenSearch(prompt: "Global Search", text: $text, type: types[0], focus: $searching)
                if let best = results.best { bestMatch(best) }
            }
            // The points of the colors stay clear of the buttons.
            .padding(.bottom, results.best == nil || !AppLook.shared.colored ? 34 : 58)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if nothingFound { ContentUnavailableView.search(text: text) }
            ForEach(results.groups) { group($0) }
        } actions: {
            Button("Close", systemImage: "xmark") { state.isOpen = false }
        }
    }
    #else
    /// Only a bar at the bottom over the page; what is found stands above it (user, 2026-12-24).
    private var search: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .bottom) {
                Color.clear.contentShape(.rect).onTapGesture(perform: close)
                    .accessibilityHidden(true)
                if !text.isEmpty, results.best != nil || nothingFound {
                    panel.transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            bar
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .opacity(shown ? 1 : 0)
        .background { Color.black.opacity(shown ? 0.4 : 0).ignoresSafeArea() }
        .animation(.snappy(duration: 0.25), value: results.best == nil)
        .containerBackground(.clear, for: .navigation)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .onAppear { withAnimation(.easeOut(duration: 0.2)) { shown = true } }
    }

    private var bar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Global Search", text: $text)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($searching)
                if !text.isEmpty {
                    Button("Clear", systemImage: "xmark.circle.fill") { text = ""; searching = true }
                        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).frame(height: 48)
            .background(.thickMaterial, in: .capsule)
            .contentShape(.capsule)
            .onTapGesture { searching = true }
            Button(action: close) {
                Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 48, height: 48)
                    .background(.thickMaterial, in: .circle).contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .look(.dark)
    }

    private var panel: some View {
        let types = types(results.best)
        return ScrollView {
            VStack(spacing: 0) {
                if let best = results.best {
                    bestMatch(best)
                        .look(AppLook.shared.colored && PokemonType.isBright(types[0]) ? .light : .dark)
                        .padding(.top, 18)
                        // The points of the colors stay clear of the buttons.
                        .padding(.bottom, AppLook.shared.colored ? 58 : 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scroll.top = $0 }
                } else {
                    ContentUnavailableView.search(text: text).fixedSize(horizontal: false, vertical: true).padding(.vertical, 20)
                }
                // Lazy rows would keep the panel low: they load only once it is high enough.
                if open.isEmpty {
                    VStack(alignment: .leading, spacing: 0) { ForEach(results.groups) { group($0) } }
                } else {
                    LazyVStack(alignment: .leading, spacing: 0) { ForEach(results.groups) { group($0) } }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 14)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .onScrollGeometryChange(for: CGFloat.self) { min($0.contentOffset.y, 1500) } action: { scroll.y = $1 }
        .scrollDismissesKeyboard(.immediately)
        // As high as what was found, up to the whole screen.
        .frame(maxHeight: height)
        .background {
            if results.best == nil { Color.page } else { EntryBackground(types: types, scroll: scroll) }
        }
        .look(.dark)
        .clipShape(.rect(cornerRadius: 28))
    }

    /// Fades out, then goes without the slide of a full screen page.
    private func close() {
        searching = false
        withAnimation(.easeIn(duration: 0.2)) { shown = false } completion: { SearchState.shared.close() }
    }
    #endif

    private struct Ask: Equatable { let text: String, facts: Int, own: Int }

    // MARK: Best match

    @ViewBuilder private func bestMatch(_ hit: GlobalSearch.Hit) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title(hit)).font(.system(size: 36, weight: .heavy)).lineLimit(3).minimumScaleFactor(0.5)
                        .accessibilityAddTraits(.isHeader)
                    bestFacts(hit)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                picture(hit, size: [.places, .moves, .items, .abilities, .plans].contains(hit.kind) ? 110 : 150)
            }
            .contentShape(.rect)
            .onTapGesture { go(hit) }
            HStack(spacing: 8) {
                pill("Open", "arrow.up.right") { go(hit) }
                if let entry = pokemon(hit), !entry.isPassing {
                    pill("Add Catch", "plus") { adding = CatchRequest(pokemonID: entry.id, shiny: false, profile: nil) }
                    pill("Hunt", "scope") { prefill = HuntPrefill(pokemonID: entry.id) }
                }
            }
        }
    }

    @ViewBuilder private func bestFacts(_ hit: GlobalSearch.Hit) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            foundText(hit)
            if let entry = pokemon(hit) {
                let caught = records.count { $0.currentPokemonID == entry.id }
                let encounters = hunts.filter { !$0.isArea && $0.pokemonID == entry.id }.reduce(0) { $0 + $1.encounters }
                Text(entry.dexLabel).monospacedDigit()
                if caught > 0 { Label(caught == 1 ? "1 Catch" : "\(caught) Catches", systemImage: "checkmark.circle.fill") }
                if encounters > 0 { Label("\(Format.number(encounters)) Encounters", systemImage: "scope") }
            } else {
                Text(hit.kind.single)
                if ![.items, .wishes, .abilities].contains(hit.kind) {
                    // Dark, for the games' colors.
                    detail(hit).foregroundStyle(Color.ink).look(.dark)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(AppLook.shared.colored ? .black.opacity(0.6) : .box(0.14), in: .rect(cornerRadius: 16))
                }
            }
        }
        .font(.subheadline.weight(.semibold))
    }

    private func pill(_ title: String, _ symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(Color.ink)
                .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 42)
                .background(AppLook.shared.colored ? .black.opacity(0.28) : .box(0.14), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(OpenRowStyle())
    }

    // MARK: Groups

    @ViewBuilder private func group(_ group: GlobalSearch.Results.Group) -> some View {
        let few = group.kind == .pokemon ? 8 : 4
        let shown = open.contains(group.kind) ? group.hits : Array(group.hits.prefix(few))
        HStack(alignment: .firstTextBaseline) {
            DexHeading(title: Text(group.kind.name))
            if group.hits.count <= few {
                Text("\(group.hits.count)").font(.headline.monospacedDigit()).foregroundStyle(.secondary)
            } else {
                Button(open.contains(group.kind) ? "Less" : "All \(group.hits.count)") { withAnimation(.snappy) { if open.remove(group.kind) == nil { open.insert(group.kind) } } }
                    .font(.headline.monospacedDigit()).buttonStyle(OpenRowStyle())
            }
        }
        if group.kind == .pokemon {
            let caught = Set(records.map(\.currentPokemonID))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(shown) { hit in
                    if let entry = pokemon(hit) {
                        Button { go(hit) } label: { SearchTile(entry: entry, caught: caught.contains(entry.id)) }.buttonStyle(OpenRowStyle())
                    }
                }
            }
        } else {
            ForEach(shown) { hit in
                if exists(hit) {
                    Button { go(hit) } label: { row(hit) }.buttonStyle(OpenRowStyle())
                }
            }
        }
    }

    @ViewBuilder private func row(_ hit: GlobalSearch.Hit) -> some View {
        let hunt = hit.kind == .hunts ? hunt(hit) : nil
        let content = HStack(spacing: 14) {
            picture(hit, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(title(hit)).font(.headline).lineLimit(1)
                foundText(hit).font(.subheadline)
                if hit.kind != .moves { detail(hit).font(.subheadline).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if let hunt {
                Text(Format.number(hunt.encounters)).font(.title2.bold().monospacedDigit())
            } else if let move = move(hit) {
                TypeBadge(type: move.type)
                Text(move.power.map(String.init) ?? "–").font(.headline.monospacedDigit()).frame(width: 36, alignment: .trailing)
                    .accessibilityLabel(move.power.map { "Power \($0)" } ?? "No Power")
            } else {
                OpenArrow()
            }
        }
        .multilineTextAlignment(.leading)
        if let hunt {
            content.foregroundStyle(Color.ink).padding(.horizontal, 12).padding(.vertical, 8)
                .background { TypeFill(pokemonID: hunt.pokemonID) }
                .clipShape(.rect(cornerRadius: 16)).contentShape(.rect(cornerRadius: 16)).padding(.vertical, 4)
        } else {
            content.frame(minHeight: 54)
        }
    }

    // MARK: What a result is

    /// Why it was found, where its name doesn't say.
    @ViewBuilder private func foundText(_ hit: GlobalSearch.Hit) -> some View {
        if let found = hit.found, found != title(hit) {
            Text(hit.language.map { "\(found) · \($0)" } ?? found.replacingOccurrences(of: "\n", with: " ")).lineLimit(2)
        }
    }

    @ViewBuilder private func detail(_ hit: GlobalSearch.Hit) -> some View {
        switch hit.kind {
        case .hunts: if let h = hunt(hit) { Text("\(Text(h.game.name).bold()) · \(h.method.name(in: h.game))") }
        case .catches:
            if let r = record(hit) { Text("\(r.nickname.isEmpty ? "" : "\(Pokedex.shared.name(r.currentPokemonID)) · ")\(r.game.nameText)") }
        case .saveFiles: if let p = profile(hit), p.displayName != p.game.name { p.game.nameText }
        case .teams: if let t = team(hit) { t.game.nameText }
        case .places: if case .place(_, let games) = hit.target { games.namesText() }
        case .moves:
            if let m = move(hit) {
                HStack(spacing: 8) {
                    TypeBadge(type: m.type)
                    if let p = m.power { Text("\(p)").monospacedDigit() }
                }
            }
        case .items: if case .id(let id) = hit.target, let i = Items.shared.item(id) { Text(i.kind.name).opacity(0.7) }
        case .plans: if let g = plan(hit)?.file.gameValue { g.nameText }
        case .pokemon, .wishes, .abilities: EmptyView()
        }
    }

    @ViewBuilder private func picture(_ hit: GlobalSearch.Hit, size: CGFloat) -> some View {
        Group {
            switch hit.target {
            case .id(let id) where hit.kind == .pokemon: SpriteView(id: id, shiny: false)
            case .id(let id) where hit.kind == .items:
                if let i = Items.shared.item(id) { ItemImage(item: i).padding(size * 0.1) }
            case .own:
                if let h = hunt(hit) { SpriteView(id: h.pokemonID) }
                else if let r = record(hit) { SpriteView(id: r.currentPokemonID, shiny: r.isShiny) }
                else if let w = wish(hit) { SpriteView(id: w.pokemonID) }
                else if let m = team(hit)?.members.first { SpriteView(id: m.pokemon, shiny: m.isShiny) }
                else if let p = profile(hit), let cover = p.cover { SpriteView(id: cover, shiny: false) }
                else { symbol("map.fill", types(hit)[0], size) }
            case .place: symbol("map.fill", types(hit)[0], size)
            case .id: symbol(hit.kind == .moves ? "bolt.fill" : "sparkles", types(hit)[0], size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func symbol(_ name: String, _ type: String, _ size: CGFloat) -> some View {
        Image(systemName: name).font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white)
            .frame(width: size * 0.9, height: size * 0.9)
            .background(TypeShade.tile(type), in: .rect(cornerRadius: size * 0.24))
    }

    private func title(_ hit: GlobalSearch.Hit) -> String {
        switch hit.target {
        case .place(let name, _): return Terms.place(name)
        case .id(let id):
            switch hit.kind {
            case .pokemon: return pokemon(hit)?.displayName ?? ""
            case .moves: return Facts.shared.move(id)?.name ?? ""
            case .items: return Items.shared.item(id)?.name ?? ""
            default: return Facts.shared.ability(id)?.n ?? ""
            }
        case .own:
            if let h = hunt(hit) { return h.title }
            if let r = record(hit) { return r.nickname.isEmpty ? Pokedex.shared.name(r.currentPokemonID) : r.nickname }
            if let w = wish(hit) { return Pokedex.shared.name(w.pokemonID) }
            return profile(hit)?.displayName ?? team(hit)?.displayName ?? plan(hit)?.file.title ?? ""
        }
    }

    private func types(_ hit: GlobalSearch.Hit?) -> [String] {
        guard let hit else { return ["water"] }
        let id: Int? = switch hit.target {
        case .id(let id): hit.kind == .pokemon ? id : nil
        case .own: hunt(hit)?.pokemonID ?? record(hit)?.currentPokemonID ?? wish(hit)?.pokemonID ?? team(hit)?.members.first?.pokemon ?? profile(hit)?.cover
        case .place: nil
        }
        if let id, let entry = Self.entry(id) { return entry.types }
        switch (hit.kind, hit.target) {
        case (.places, _): return [DexMode.places.type]
        case (.moves, .id(let id)): return [Facts.shared.move(id)?.type ?? "normal"]
        case (.items, .id(let id)): return [Items.shared.item(id)?.kind.type ?? "normal"]
        default: return ["psychic"]
        }
    }

    private static func entry(_ id: Int) -> PokemonEntry? { Pokedex.shared.entry(id) ?? DexForms.shared.all.first { $0.id == id } }
    private func pokemon(_ hit: GlobalSearch.Hit) -> PokemonEntry? {
        if hit.kind == .pokemon, case .id(let id) = hit.target { Self.entry(id) } else { nil }
    }
    private func move(_ hit: GlobalSearch.Hit) -> Facts.Move? {
        if hit.kind == .moves, case .id(let id) = hit.target { Facts.shared.move(id) } else { nil }
    }
    private func own<T>(_ hit: GlobalSearch.Hit, _ kind: GlobalSearch.Kind, _ all: [T], _ id: (T) -> UUID) -> T? {
        guard hit.kind == kind, case .own(let wanted) = hit.target else { return nil }
        return all.first { id($0) == wanted }
    }
    private func hunt(_ hit: GlobalSearch.Hit) -> Hunt? { own(hit, .hunts, hunts, \.id) }
    private func record(_ hit: GlobalSearch.Hit) -> CaughtRecord? { own(hit, .catches, records, \.id) }
    private func profile(_ hit: GlobalSearch.Hit) -> GameProfile? { own(hit, .saveFiles, profiles, \.id) }
    private func wish(_ hit: GlobalSearch.Hit) -> Wish? { own(hit, .wishes, wishes, \.id) }
    private func team(_ hit: GlobalSearch.Hit) -> Team? { own(hit, .teams, teams, \.id) }
    private func plan(_ hit: GlobalSearch.Hit) -> RoutePlan? { own(hit, .plans, plans, \.id) }

    /// Your own things may be deleted on a page opened from here.
    private func exists(_ hit: GlobalSearch.Hit) -> Bool {
        guard case .own = hit.target else { return true }
        return hunt(hit) != nil || record(hit) != nil || profile(hit) != nil || wish(hit) != nil || plan(hit) != nil || team(hit) != nil
    }

    private func go(_ hit: GlobalSearch.Hit) {
        searching = false
        switch hit.target {
        case .place(let name, let games): state.path.append(PlaceRoute(game: games[0], location: name, together: games))
        case .id(let id):
            switch hit.kind {
            case .pokemon: if let entry = pokemon(hit) { state.path.append(PokemonRoute(entry: entry, profileID: nil)) }
            case .moves: state.path.append(FactRoute.move(id, nil))
            case .items: state.path.append(FactRoute.item(id, nil))
            default: state.path.append(FactRoute.ability(id, nil))
            }
        case .own:
            if let h = hunt(hit) { state.path.append(h) }
            else if let r = record(hit) { state.path.append(r) }
            else if let p = profile(hit) { state.path.append(p) }
            else if let t = team(hit) { state.path.append(TeamRoute.team(t.id)) }
            else if let p = plan(hit) { state.path.append(p) }
            else if wish(hit) != nil { state.path.append(WishlistRoute.list) }
        }
    }
}

private struct SearchTile: View {
    let entry: PokemonEntry
    let caught: Bool

    var body: some View {
        VStack(spacing: 0) {
            SpriteView(id: entry.id, shiny: false).aspectRatio(1, contentMode: .fit)
            Text(entry.displayName).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.5).frame(height: 16)
        }
        .foregroundStyle(Color.ink)
        .padding(6)
        .background { TypeFill(pokemonID: entry.id) }
        .overlay(alignment: .topTrailing) {
            if caught { Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.black, .white).padding(5).accessibilityLabel("caught") }
        }
        .clipShape(.rect(cornerRadius: 14))
        .contentShape(.rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}
