import SwiftData
import SwiftUI

/// What's missing in a save file: by place, or by evolving what is there (0.7.4).
struct MissingRoute: Hashable {
    let profileID: UUID
    /// Only the shiny or the normal catches count, as in the view it was opened from; nil = both.
    let only: CollectionMode?

    var shiny: Bool { only == .shiny }
}

struct MissingPlaceRoute: Hashable {
    let missing: MissingRoute
    let location: String
}

@MainActor private extension MissingRoute {
    /// The save file's missing species in Dex order, and its catches.
    func state(_ profiles: [GameProfile], _ all: [CaughtRecord]) -> (profile: GameProfile, dex: RegionalDex, missing: [Int], records: [CaughtRecord], waiting: [Int: [CaughtRecord]])? {
        guard let profile = profiles.first(where: { $0.id == profileID }), let full = profile.dex else { return nil }
        let records = all.filter { $0.profileID == profileID && (!shiny || $0.isShiny) }
        // Never-shiny Pokémon aren't missing shinies.
        let dex = shiny ? full.shinyOnly(keeping: []) : full
        let progress = ProfileProgress(dex: dex, records: records, manual: profile.registered, only: only)
        // Only the evolving is left to do for these.
        let waiting = WaitingToEvolve(records.filter { (only == nil || $0.isShiny == shiny) && $0.currentlyIn == nil }).bySpecies
            .filter { progress.state($0.key) != .owned && dex.species.contains($0.key) }
        let sources = shiny ? EncounterStore.shared.file(profile.game)?.sources() : nil
        let missing = dex.species.filter {
            progress.state($0) == .missing && waiting[$0] == nil
                && !(shiny && ShinyLocks.shared.onlyLocked(dex.pokemonID($0), in: profile.game, sources: sources))
        }
        return (profile, dex, missing, records, waiting)
    }
}

struct MissingView: View {
    enum Kind: String { case hunts, places, evolve, other }
    let route: MissingRoute
    @Query private var profiles: [GameProfile]
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("missingKind") private var normalKind = Kind.places.rawValue
    @AppStorage("missingShinyKind") private var shinyKind = Kind.hunts.rawValue
    @State private var hunts: [HuntRow]?
    /// Nearly every Pokémon of Sword and Shield has the same 1/100 there (0.8.12: here instead of on the Pokémon page).
    @AppStorage("bestOddsHideDynamax") private var hideDynamax = false
    @AppStorage("missingPlacesMostFirst") private var mostFirst = true
    /// Every Pokémon once instead of the places (0.9.0).
    @AppStorage("missingByPokemon") private var byPokemon = false
    @State private var places: [(name: String, species: Set<Int>)]?
    @State private var best: BestPlace?
    @State private var other: MissingOther?
    @State private var search = ""
    @FocusState private var searching: Bool
    private let store = EncounterStore.shared

    private var kindRaw: String { route.shiny ? shinyKind : normalKind }

    /// A missing shiny and the best way to it in this game.
    struct HuntRow: Identifiable {
        let id: Int
        let best: (method: HuntMethod, odds: Odds)
        /// The best way without Dynamax Adventures; nil when there is no other.
        let other: (method: HuntMethod, odds: Odds)?
    }

    /// The place with the most missing Pokémon that are there without anything special.
    struct BestPlace: Equatable {
        let name: String
        /// All that are missing there.
        let count: Int
        /// The most common ones first.
        let top: [Row]
        struct Row: Equatable { let species: Int, rate: Double? }
    }

    private struct Key: Equatable {
        let missing: [Int]
        let loaded: Bool
    }

    var body: some View {
        if let (profile, dex, missing, records, waiting) = route.state(profiles, allRecords) {
            let gaps = Evolutions.shared.gaps(missing: missing, records: records, game: profile.game, shiny: route.shiny)
            OpenPage(title: "What's Missing", types: profile.cover.flatMap(Pokedex.shared.entry)?.types ?? ["normal"], find: canSearch ? { searching = true } : nil) {
                top(profile, count: missing.count + waiting.count, evolve: gaps.count + waiting.count)
            } content: {
                Color.clear.frame(height: 14)
                switch Kind(rawValue: kindRaw) ?? .places {
                case .hunts: huntList(profile, dex)
                case .places:
                    if byPokemon { pokemonList(profile.game, dex, missing, gaps, waiting) } else { placeList(profile.game, dex, missing) }
                case .evolve: evolve(gaps, dex, waiting)
                case .other: otherList(profile.game, dex)
                }
            } actions: { EmptyView() }
            .modifier(QuickActionHost())
            .task(id: Key(missing: missing, loaded: store.file(profile.game) != nil)) {
                await store.load(profile.game)
                if route.shiny {
                    hunts = missing.compactMap { s in
                        Pokedex.shared.entry(dex.pokemonID(s)).flatMap { e in
                            BestOdds.best(e, in: profile.game).map {
                                HuntRow(id: s, best: $0, other: BestOdds.best(e, in: profile.game, adventures: false))
                            }
                        }
                    }
                }
                guard let file = store.file(profile.game) else { return }
                let all = places ?? file.speciesByLocation()
                places = all
                best = file.bestPlace(missing, in: all)
                other = MissingOther(missing: missing, file: file, game: profile.game, ready: Set(gaps.map(\.target)))
            }
        }
    }

    private var canSearch: Bool { [Kind.hunts.rawValue, Kind.places.rawValue].contains(kindRaw) }

    private func top(_ profile: GameProfile, count: Int, evolve: Int) -> some View {
        let others = other.map { $0.once.count + $0.breed.count + $0.evolve.count + $0.trade.count + $0.elsewhere.count } ?? 0
        func name(_ title: String, _ n: Int) -> String { n > 0 ? "\(title) \(n)" : title }
        return VStack(alignment: .leading, spacing: 10) {
            OpenChip { Label(profile.displayName, systemImage: "gamecontroller.fill") }
            OpenTitle("What's Missing")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(count)").font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                Text(route.shiny ? "Shinies" : "Pokémon").font(.title3.bold()).opacity(0.75)
            }
            .accessibilityElement(children: .combine)
            FillSegments(options: (route.shiny ? [(id: Kind.hunts.rawValue, name: "Hunts")] : []) + [
                (id: Kind.places.rawValue, name: byPokemon ? "All" : "Places"),
                (id: Kind.evolve.rawValue, name: name("Evolve", evolve)),
                (id: Kind.other.rawValue, name: name("Other", others)),
            ], shown: route.shiny ? $shinyKind : $normalKind)
        }
        .padding(.bottom, 34)
    }

    // MARK: Hunts

    @ViewBuilder private func huntList(_ profile: GameProfile, _ dex: RegionalDex) -> some View {
        if let hunts {
            if hunts.isEmpty {
                ContentUnavailableView("Nothing Left to Hunt", systemImage: "checkmark.circle")
            } else {
                OpenSearch(prompt: "Name or number", text: $search, type: "dark", focus: $searching).padding(.bottom, 10)
                if hunts.contains(where: { $0.best.method == .dynamaxAdventure }) {
                    OpenToggle("Hide Dynamax Adventures", isOn: $hideDynamax).padding(.bottom, 10)
                }
                let ids = Set(Pokedex.shared.search(search).map(\.dex))
                ForEach(hunts.filter { ids.contains($0.id) }) { row in
                    if let way = hideDynamax ? row.other : row.best {
                        MissingCard(species: row.id, dex: dex, route: route, text: way.method.name(in: profile.game), value: way.odds.label,
                                    hunt: HuntPrefill(pokemonID: dex.pokemonID(row.id), game: profile.game, method: way.method))
                    }
                }
            }
        } else {
            waiting(profile.game)
        }
    }

    // MARK: Places

    private func controls(_ prompt: String) -> some View {
        HStack(spacing: 8) {
            OpenSearch(prompt: prompt, text: $search, type: "dark", focus: $searching)
            if !byPokemon {
                Menu {
                    Picker("Order", selection: $mostFirst) {
                        Text("Most Missing First").tag(true)
                        Text("Game Order").tag(false)
                    }
                } label: {
                    RoundIcon(name: "arrow.up.arrow.down")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Order")
            }
            Button {
                search = ""
                byPokemon.toggle()
            } label: { RoundIcon(name: byPokemon ? "map.fill" : "list.bullet") }
                .buttonStyle(.plain)
                .accessibilityLabel(byPokemon ? "Places" : "By Pokémon")
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder private func placeList(_ game: Game, _ dex: RegionalDex, _ missing: [Int]) -> some View {
        controls("Location")
        if let places {
            let best = search.isEmpty ? best : nil
            let rows = Self.rows(places, missing: missing, mostFirst: mostFirst)
                .filter { $0.name != best?.name && (search.isEmpty || $0.name.matchesSearch(search)) }
            if rows.isEmpty && best == nil {
                ContentUnavailableView(search.isEmpty ? "Nothing Missing in the Wild" : "No Results", systemImage: search.isEmpty ? "checkmark.circle" : "magnifyingglass")
            }
            if let best { bestCard(best, dex) }
            if best != nil && !rows.isEmpty { DexHeading(title: Text("Other Places")) }
            ForEach(rows, id: \.name) { row in
                PaneLink(value: MissingPlaceRoute(missing: route, location: row.name)) { placeCard(row.name, row.species, dex) }
                    .buttonStyle(OpenRowStyle())
                    .padding(.bottom, 8)
            }
        } else {
            waiting(game)
        }
    }

    private func bestCard(_ best: BestPlace, _ dex: RegionalDex) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Best Place").font(.headline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(Terms.place(best.name)).font(.title.bold()).lineLimit(2).minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                Text("\(best.count) Pokémon").font(.headline.monospacedDigit()).foregroundStyle(.green).fixedSize()
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(best.top.prefix(8), id: \.species) { r in
                    MissingLink(species: r.species, dex: dex, route: route) {
                        MissingTile(id: dex.pokemonID(r.species), shiny: route.shiny, label: r.rate.map(PokemonPageView.rateText) ?? "")
                    }
                }
            }
            PaneLink(value: MissingPlaceRoute(missing: route, location: best.name)) {
                HStack { Text("Show All \(best.count)").font(.headline); Spacer(); OpenArrow() }.frame(minHeight: 32)
            }
            .buttonStyle(OpenRowStyle())
        }
        .padding(14)
        .background(Color.box(0.1), in: .rect(cornerRadius: 20))
    }

    private func placeCard(_ name: String, _ species: [Int], _ dex: RegionalDex) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(Terms.place(name)).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                Text("\(species.count)").font(.title3.bold().monospacedDigit()).foregroundStyle(.green)
                OpenArrow()
            }
            HStack(spacing: 6) {
                ForEach(0..<6, id: \.self) { i in
                    if i < species.count {
                        MissingTile(id: dex.pokemonID(species[i]), shiny: route.shiny)
                    } else {
                        Color.clear.aspectRatio(1, contentMode: .fit)
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .padding(12)
        .background(Color.box(0.07), in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(species.count) missing")
    }

    /// Every missing Pokémon once, with its best way.
    @ViewBuilder private func pokemonList(_ game: Game, _ dex: RegionalDex, _ missing: [Int], _ gaps: [Evolutions.Gap], _ waiting: [Int: [CaughtRecord]]) -> some View {
        controls("Name or number")
        if let file = store.file(game), let other {
            let ids = Set(Pokedex.shared.search(search).map(\.dex))
            let open = Set(missing).union(waiting.keys)
            let ready = Dictionary(gaps.map { ($0.target, $0) }, uniquingKeysWith: { a, _ in a })
            let special = other.ways()
            ForEach(dex.species.filter { open.contains($0) && ids.contains(Pokedex.shared.species(of: $0)) }, id: \.self) { s in
                if let records = waiting[s] {
                    waitingCard(s, records, dex)
                } else if let g = ready[s] {
                    MissingCard(species: s, dex: dex, route: route, text: "\(Pokedex.shared.name(g.source)) · \(Terms.step(g.how))", icon: "arrow.up", value: "Evolve")
                } else if let way = special[s] {
                    MissingCard(species: s, dex: dex, route: route, text: way.text, icon: way.icon, value: way.name)
                } else {
                    WildCard(species: s, dex: dex, route: route, file: file)
                }
            }
        } else {
            self.waiting(game)
        }
    }

    // Both lists fill themselves once the file is there.
    @ViewBuilder private func waiting(_ game: Game) -> some View {
        if store.failed.contains(game) {
            ContentUnavailableView {
                Label("Download Failed", systemImage: "wifi.exclamationmark")
            } actions: {
                Button("Try Again") { Task { await store.load(game) } }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 200)
        }
    }

    // MARK: Other

    /// What a walk through the grass doesn't give you.
    @ViewBuilder private func otherList(_ game: Game, _ dex: RegionalDex) -> some View {
        if let other {
            if other.isEmpty {
                ContentUnavailableView("Nothing Else Missing", systemImage: "checkmark.circle")
            } else {
                others("Only Once", other.once, dex, game) { $0 }
                others("Breed", other.breed, dex, game) { $0 }
                others("Evolve", other.evolve, dex, game) { $0 }
                others("Trade", other.trade, dex, game) { $0.map(\.name).joined(separator: " · ") }
                others("Not in This Game", other.elsewhere.map { ($0, ()) }, dex, game) { "" }
            }
        } else {
            waiting(game)
        }
    }

    @ViewBuilder private func others<D>(_ title: String, _ rows: [(species: Int, detail: D)], _ dex: RegionalDex, _ game: Game,
                                        text: @escaping (D) -> String) -> some View {
        if !rows.isEmpty {
            DexHeading(title: Text(title), count: rows.count)
            ForEach(rows, id: \.species) { row in
                let entry = route.shiny ? Pokedex.shared.entry(dex.pokemonID(row.species)) : nil
                let best = entry.flatMap { BestOdds.best($0, in: game, adventures: !hideDynamax) ?? BestOdds.best($0, in: game) }
                MissingCard(species: row.species, dex: dex, route: route, text: text(row.detail),
                            hunt: best.map { HuntPrefill(pokemonID: dex.pokemonID(row.species), game: game, method: $0.method) })
            }
        }
    }

    /// The places with something missing, each with its missing species in Dex order.
    static func rows(_ places: [(name: String, species: Set<Int>)], missing: [Int], mostFirst: Bool) -> [(name: String, species: [Int])] {
        let rows = places.compactMap { p -> (name: String, species: [Int])? in
            let here = missing.filter(p.species.contains)
            return here.isEmpty ? nil : (p.name, here)
        }
        guard mostFirst else { return rows }
        return rows.enumerated().sorted {
            ($1.element.species.count, $0.offset) < ($0.element.species.count, $1.offset)
        }.map(\.element)
    }

    // MARK: Evolve

    @ViewBuilder private func evolve(_ gaps: [Evolutions.Gap], _ dex: RegionalDex, _ waiting: [Int: [CaughtRecord]]) -> some View {
        if gaps.isEmpty && waiting.isEmpty {
            ContentUnavailableView("Nothing to Evolve", systemImage: "checkmark.circle")
        } else {
            if !waiting.isEmpty {
                DexHeading(title: Text("Needs Evolution"), count: waiting.count)
                ForEach(dex.species.filter { waiting[$0] != nil }, id: \.self) { waitingCard($0, waiting[$0] ?? [], dex) }
            }
            section("You Have More Than One", gaps.filter { $0.count > 1 }, dex)
            section("You Have One", gaps.filter { $0.count == 1 }, dex)
        }
    }

    private func waitingCard(_ s: Int, _ records: [CaughtRecord], _ dex: RegionalDex) -> some View {
        let r = records.first
        let how = r.flatMap { r in r.evolvesTo.flatMap { Evolutions.shared.how(from: r.currentPokemonID, to: $0, at: r.location) } }
        return MissingCard(species: s, dex: dex, route: route, text: how ?? "", shiny: records.contains(where: \.isShiny),
                           source: r.map { (id: $0.currentPokemonID, shiny: $0.isShiny, count: records.count) }, waits: true)
    }

    @ViewBuilder private func section(_ title: String, _ gaps: [Evolutions.Gap], _ dex: RegionalDex) -> some View {
        if !gaps.isEmpty {
            DexHeading(title: Text(title), count: gaps.count)
            ForEach(gaps) { g in
                MissingCard(species: g.target, dex: dex, route: route, text: Terms.step(g.how), source: (id: g.source, shiny: route.shiny, count: g.count))
            }
        }
    }
}

/// One place: what's missing there and how to find it, the most common first.
struct MissingPlaceView: View {
    let route: MissingPlaceRoute
    @Query private var profiles: [GameProfile]
    @Query private var allRecords: [CaughtRecord]
    private let store = EncounterStore.shared

    var body: some View {
        if let (profile, dex, missing, _, _) = route.missing.state(profiles, allRecords), let file = store.file(profile.game) {
            let here = file.missing(missing, at: route.location).sorted { Self.top($0.places) > Self.top($1.places) }
            OpenPage(title: Terms.place(route.location), types: profile.cover.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]) {
                VStack(alignment: .leading, spacing: 10) {
                    OpenChip { Label(profile.displayName, systemImage: "gamecontroller.fill") }
                    OpenTitle(Terms.place(route.location))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(here.count)").font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                        Text("missing").font(.title3.bold()).opacity(0.75)
                    }
                    .accessibilityElement(children: .combine)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                if here.isEmpty { ContentUnavailableView("Nothing Missing Here", systemImage: "checkmark.circle") }
                ForEach(here, id: \.species) { row in
                    MissingLink(species: row.species, dex: dex, route: route.missing) {
                        HStack(alignment: .top, spacing: 12) {
                            SpriteView(id: dex.pokemonID(row.species), shiny: route.missing.shiny).frame(width: 52, height: 52)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(Pokedex.shared.name(dex.pokemonID(row.species))).font(.title3.bold())
                                    .padding(.trailing, route.missing.shiny ? 44 : 0)
                                ForEach(row.places.sorted { ($0.rate ?? 0) > ($1.rate ?? 0) }) { MissingWay(place: $0) }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .overlay(alignment: .topTrailing) {
                        if route.missing.shiny {
                            HuntButton(prefill: HuntPrefill(pokemonID: dex.pokemonID(row.species), game: profile.game)).padding(.top, 4)
                        }
                    }
                }
            } actions: { EmptyView() }
            .modifier(QuickActionHost())
        }
    }

    private static func top(_ places: [EncounterPlace]) -> Double { places.compactMap(\.rate).max() ?? 0 }
}

/// How to find it here: method and levels, the rate big, what it needs below.
private struct MissingWay: View {
    let place: EncounterPlace
    @Environment(\.entryTint) private var tint

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text([place.area, place.method].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline.weight(.semibold))
                    if !place.levels.isEmpty { Text(place.levels).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
                if let r = place.rate { Text(PokemonPageView.rateText(r)).font(.headline.monospacedDigit()) }
            }
            ForEach(place.conditions, id: \.self) { c in
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    let timed = ["morning", "day", "evening", "night"].contains { c.lowercased().split(separator: " ").contains(Substring($0)) }
                    Image(systemName: PlaceNeed.icon(timed ? "Time" : "", c))
                        .foregroundStyle(tint ?? .accentColor).imageScale(.small)
                    Text(c)
                }
                .font(.footnote.weight(.medium))
            }
            BestRateLine(place: place)
        }
        .multilineTextAlignment(.leading)
    }
}

/// Opens the Pokémon's page in the save file; holding shows the usual actions.
private struct MissingLink<Label: View>: View {
    let species: Int
    let dex: RegionalDex
    let route: MissingRoute
    @ViewBuilder let label: () -> Label
    @Query private var profiles: [GameProfile]

    var body: some View {
        if let entry = Pokedex.shared.entry(dex.pokemonID(species)) {
            PaneLink(value: PokemonRoute(entry: entry, profileID: route.profileID), label: label)
                .buttonStyle(OpenRowStyle())
                .roundedPreview()
                .quickMenu(entry.id, profile: profiles.first { $0.id == route.profileID }, registered: route.shiny ? nil : false)
        }
    }
}

/// A missing Pokémon on its types' colors, with how to get it.
private struct MissingCard: View {
    let species: Int
    let dex: RegionalDex
    let route: MissingRoute
    var text = ""
    var icon: String?
    var value: String?
    var shiny: Bool?
    /// The one to evolve, and how many there are.
    var source: (id: Int, shiny: Bool, count: Int)?
    /// Marked to evolve into this one.
    var waits = false
    var hunt: HuntPrefill?

    var body: some View {
        let id = dex.pokemonID(species)
        MissingLink(species: species, dex: dex, route: route) {
            HStack(spacing: 12) {
                SpriteView(id: id, shiny: shiny ?? route.shiny).frame(width: 56, height: 50)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(Pokedex.shared.name(id)).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
                        if waits { EvolveMark() }
                    }
                    if !text.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            if let icon { Image(systemName: icon).imageScale(.small).accessibilityHidden(true) }
                            Text(text).lineLimit(3).multilineTextAlignment(.leading)
                        }
                        .font(.subheadline).opacity(0.85)
                    }
                }
                Spacer(minLength: 0)
                if let value { Text(value).font(.title3.bold().monospacedDigit()).lineLimit(1).fixedSize() }
                if let source {
                    VStack(spacing: 0) {
                        SpriteView(id: source.id, shiny: source.shiny).frame(width: 42, height: 38)
                        if source.count > 1 { Text("×\(source.count)").font(.caption.bold().monospacedDigit()) }
                    }
                    .accessibilityElement()
                    .accessibilityLabel("from \(Pokedex.shared.name(source.id)), you have \(source.count)")
                }
                if hunt != nil { Color.clear.frame(width: 40, height: 40) }
            }
            .foregroundStyle(Color.ink)
            .padding(8).padding(.trailing, hunt == nil ? 6 : 0)
            .frame(minHeight: 66)
            .background { TypeFill(pokemonID: id) }
            .clipShape(.rect(cornerRadius: 16))
        }
        .overlay(alignment: .trailing) { if let hunt { HuntButton(prefill: hunt).padding(.trailing, 8) } }
        .padding(.bottom, 8)
    }
}

/// A wild one with its most common place, worked out once it's on screen.
private struct WildCard: View {
    let species: Int
    let dex: RegionalDex
    let route: MissingRoute
    let file: EncounterFile
    @State private var place: EncounterPlace?

    var body: some View {
        let place = place ?? file.commonest(species)
        MissingCard(species: species, dex: dex, route: route,
                    text: place.map { ([Terms.place($0.location), $0.method] + $0.conditions).joined(separator: " · ") } ?? "", icon: place == nil ? nil : "leaf.fill",
                    value: place?.rate.map(PokemonPageView.rateText))
            .onAppear { if self.place == nil { self.place = place } }
    }
}

/// A Pokémon on its types' colors, with a rate below.
private struct MissingTile: View {
    let id: Int
    let shiny: Bool
    var label: String?

    var body: some View {
        ZStack {
            TypeFill(pokemonID: id)
            SpriteView(id: id, shiny: shiny).padding(label == nil ? 4 : 5).padding(.bottom, label == nil ? 0 : 14)
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(alignment: .bottom) {
            if let label { Text(label).font(.footnote.bold().monospacedDigit()).foregroundStyle(Color.ink).padding(.bottom, 3) }
        }
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityElement()
        .accessibilityLabel(Pokedex.shared.name(id))
        .accessibilityValue(label ?? "")
    }
}

/// Start Hunt at the end of a row.
private struct HuntButton: View {
    let prefill: HuntPrefill
    @Environment(QuickActions.self) private var actions: QuickActions?

    var body: some View {
        Button { actions?.hunting = prefill } label: {
            Label("Start Hunt", systemImage: "scope").labelStyle(.iconOnly).font(.title3)
                .foregroundStyle(Color.ink)
                .frame(width: 40, height: 40)
                .background(Color.box(0.2), in: .circle).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start Hunt for \(prefill.pokemonID.map(Pokedex.shared.name) ?? "")")
    }
}

extension MissingOther {
    /// Each species' way in a word, with its detail.
    func ways() -> [Int: (name: String, text: String, icon: String)] {
        var out: [Int: (name: String, text: String, icon: String)] = [:]
        for r in once { out[r.species] = ("Once", r.detail, "mappin") }
        for r in breed { out[r.species] = ("Breed", r.detail, "oval.fill") }
        for r in evolve { out[r.species] = ("Evolve", r.detail, "arrow.up") }
        for r in trade { out[r.species] = ("Trade", r.detail.map(\.name).joined(separator: " · "), "arrow.left.arrow.right") }
        for s in elsewhere { out[s] = ("", "Not in This Game", "xmark") }
        return out
    }
}

extension ShinyLocks {
    /// Every way to get it in this game is shiny locked: no eggs, nothing to evolve, nowhere else to meet it (0.8.9).
    /// Without the game's places, a locked Pokémon that can't be bred counts as locked.
    func onlyLocked(_ pokemonID: Int, in game: Game, sources: [Int: EncounterFile.Source]?, pokedex: Pokedex = .shared) -> Bool {
        if neverShiny(pokemonID) { return true }
        guard !locks(pokemonID, in: game).isEmpty, let entry = pokedex.entry(pokemonID) else { return false }
        if entry.eggs != false && game.methods.contains(where: { $0 == .breeding || $0 == .masuda }) { return false }
        if sources?[entry.dex]?.once == false { return false }
        return pokedex.earlierStages(of: pokemonID).allSatisfy { onlyLocked($0.id, in: game, sources: sources, pokedex: pokedex) }
    }
}

extension EncounterFile {
    /// Where most of the missing ones can be met without anything special, such as a swarm or a set up Safari Zone.
    func bestPlace(_ missing: [Int], in places: [(name: String, species: Set<Int>)], pokedex: Pokedex = .shared) -> MissingView.BestPlace? {
        let wanted = Set(missing)
        var best: (name: String, rates: [Int: Double])?
        for loc in locations {
            // What a Safari Zone has depends on how you set it up, and not all of its areas are there at once.
            if loc.areas.contains(where: { $0.tables.contains { choices(for: $0).contains { $0.group == Self.safari } } }) { continue }
            var rates: [Int: Double] = [:]
            for area in loc.areas {
                for table in area.tables where methods[table.method]?.random == true {
                    for row in rows(for: table, chosen: defaultChoice(for: table)) {
                        guard let s = pokedex.entry(row.pokemonID)?.dex, wanted.contains(s) else { continue }
                        rates[s] = Swift.max(rates[s] ?? 0, row.rate ?? 0)
                    }
                }
            }
            if rates.count > best?.rates.count ?? 0 { best = (loc.name, rates) }
        }
        guard let best else { return nil }
        let count = places.filter { $0.name == best.name }.reduce(Set<Int>()) { $0.union($1.species) }.intersection(wanted).count
        return .init(name: best.name, count: Swift.max(count, best.rates.count),
                     top: best.rates.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { .init(species: $0.key, rate: $0.value > 0 ? $0.value : nil) })
    }

    /// The place with the highest rate for a species, in any form.
    func commonest(_ species: Int, pokedex: Pokedex = .shared) -> EncounterPlace? {
        let forms = Set(locations.flatMap { $0.areas.flatMap { $0.tables.flatMap { $0.entries.map(\.p) } } }.filter { pokedex.entry($0)?.dex == species })
        return forms.sorted().flatMap { places(of: $0) }.max { ($0.rate ?? 0) < ($1.rate ?? 0) }
    }

    /// The missing species found at a location, in the order given, with where and how.
    func missing(_ species: [Int], at location: String, pokedex: Pokedex = .shared) -> [(species: Int, places: [EncounterPlace])] {
        let ids = Set(locations.filter { $0.name == location }
            .flatMap { $0.areas.flatMap { $0.tables.flatMap { $0.entries.map(\.p) } } })
        let bySpecies = Dictionary(grouping: ids) { pokedex.entry($0)?.dex ?? 0 }
        return species.compactMap { s in
            guard let forms = bySpecies[s] else { return nil }
            var seen = Set<String>()
            return (s, forms.sorted().flatMap { places(of: $0, at: location) }.filter { seen.insert($0.id).inserted })
        }
    }
}
