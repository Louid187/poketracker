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
    @State private var places: [(name: String, species: Set<Int>)]?
    @State private var other: MissingOther?
    @State private var search = ""
    private let store = EncounterStore.shared

    private var kindRaw: String { route.shiny ? shinyKind : normalKind }

    /// A missing shiny and the best way to it in this game.
    struct HuntRow: Identifiable {
        let id: Int
        let best: (method: HuntMethod, odds: Odds)
        /// The best way without Dynamax Adventures; nil when there is no other.
        let other: (method: HuntMethod, odds: Odds)?
    }

    var body: some View {
        Group {
            if let (profile, dex, missing, records, waiting) = route.state(profiles, allRecords) {
                if kindRaw == Kind.hunts.rawValue {
                    huntList(profile, dex)
                        .searchable(text: $search, prompt: "Name or number")
                        .task(id: OtherKey(missing: missing, loaded: store.file(profile.game) != nil)) {
                            await store.load(profile.game)
                            hunts = missing.compactMap { s in
                                Pokedex.shared.entry(dex.pokemonID(s)).flatMap { e in
                                    BestOdds.best(e, in: profile.game).map {
                                        HuntRow(id: s, best: $0, other: BestOdds.best(e, in: profile.game, adventures: false))
                                    }
                                }
                            }
                        }
                } else if kindRaw == Kind.evolve.rawValue {
                    evolve(Evolutions.shared.gaps(missing: missing, records: records, game: profile.game, shiny: route.shiny), dex, waiting)
                } else if kindRaw == Kind.other.rawValue {
                    otherList(profile.game, dex)
                        .task(id: OtherKey(missing: missing, loaded: store.file(profile.game) != nil)) {
                            await store.load(profile.game)
                            guard let file = store.file(profile.game) else { return }
                            let ready = Evolutions.shared.gaps(missing: missing, records: records, game: profile.game, shiny: route.shiny).map(\.target)
                            other = MissingOther(missing: missing, file: file, game: profile.game, ready: Set(ready))
                        }
                } else {
                    placeList(profile.game, dex, missing)
                        .searchable(text: $search, prompt: "Location")
                        .task(id: store.file(profile.game) == nil) {
                            await store.load(profile.game)
                            places = store.file(profile.game)?.speciesByLocation()
                        }
                }
            }
        }
        .themed()
        .pageTitle("What's Missing")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("What's Missing", selection: route.shiny ? $shinyKind : $normalKind) {
                    if route.shiny { Text("Hunts").tag(Kind.hunts.rawValue) }
                    Text("Places").tag(Kind.places.rawValue)
                    Text("Evolve").tag(Kind.evolve.rawValue)
                    Text("Other").tag(Kind.other.rawValue)
                }
                .segmented()
                .fixedSize()
            }
            if kindRaw == Kind.places.rawValue {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Order", selection: $mostFirst) {
                            Text("Most Missing First").tag(true)
                            Text("Game Order").tag(false)
                        }
                    } label: {
                        Label("Order", systemImage: "arrow.up.arrow.down")
                    }
                }
            }
        }
        .modifier(QuickActionHost())
    }

    @ViewBuilder private func huntList(_ profile: GameProfile, _ dex: RegionalDex) -> some View {
        if let hunts {
            let ids = Set(Pokedex.shared.search(search).map(\.dex))
            let rows = hunts.filter { ids.contains($0.id) }
            if hunts.isEmpty {
                ContentUnavailableView("Nothing Left to Hunt", systemImage: "checkmark.circle")
            } else {
                List {
                    if hunts.contains(where: { $0.best.method == .dynamaxAdventure }) {
                        Toggle("Hide Dynamax Adventures", isOn: $hideDynamax)
                    }
                    ForEach(rows) { row in
                        if let way = hideDynamax ? row.other : row.best {
                            MissingLink(species: row.id, dex: dex, route: route) {
                                HStack(spacing: 10) {
                                    SpriteView(id: dex.pokemonID(row.id), shiny: true).frame(width: 44, height: 44)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Pokedex.shared.name(dex.pokemonID(row.id)))
                                        Text("\(way.method.name(in: profile.game)) · \(way.odds.label)").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    HuntButton(pokemonID: dex.pokemonID(row.id), game: profile.game, method: way.method)
                                }
                            }
                        }
                    }
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private func placeList(_ game: Game, _ dex: RegionalDex, _ missing: [Int]) -> some View {
        if let places {
            let rows = Self.rows(places, missing: missing, mostFirst: mostFirst)
                .filter { search.isEmpty || $0.name.matchesSearch(search) }
            if rows.isEmpty {
                ContentUnavailableView("Nothing Missing in the Wild", systemImage: "checkmark.circle")
            } else {
                List(rows, id: \.name) { row in
                    PaneLink(value: MissingPlaceRoute(missing: route, location: row.name)) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(row.name)
                                Spacer()
                                Text("\(row.species.count)").font(.headline.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            HStack(spacing: 4) {
                                ForEach(row.species.prefix(7), id: \.self) { s in
                                    SpriteView(id: dex.pokemonID(s), shiny: route.shiny).frame(width: 34, height: 34)
                                }
                            }
                            .accessibilityHidden(true)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(row.name), \(row.species.count) missing")
                    }
                }
            }
        } else {
            waiting(game)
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
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private struct OtherKey: Equatable {
        let missing: [Int]
        let loaded: Bool
    }

    /// What a walk through the grass doesn't give you.
    @ViewBuilder private func otherList(_ game: Game, _ dex: RegionalDex) -> some View {
        if let other {
            if other.isEmpty {
                ContentUnavailableView("Nothing Else Missing", systemImage: "checkmark.circle")
            } else {
                List {
                    others("Only Once", other.once, dex, game) { Text($0) }
                    others("Breed", other.breed, dex, game) { Text($0) }
                    others("Evolve", other.evolve, dex, game) { Text($0) }
                    others("Trade", other.trade, dex, game) { $0.namesText() }
                    others("Not in This Game", other.elsewhere.map { ($0, ()) }, dex, game) { nil }
                }
            }
        } else {
            waiting(game)
        }
    }

    @ViewBuilder private func others<D>(_ title: String, _ rows: [(species: Int, detail: D)], _ dex: RegionalDex, _ game: Game,
                                        text: @escaping (D) -> Text?) -> some View {
        if !rows.isEmpty {
            Section("\(title) (\(rows.count))") {
                ForEach(rows, id: \.species) { row in
                    MissingLink(species: row.species, dex: dex, route: route) {
                        HStack(spacing: 10) {
                            SpriteView(id: dex.pokemonID(row.species), shiny: route.shiny).frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Pokedex.shared.name(dex.pokemonID(row.species)))
                                text(row.detail)?.font(.caption).foregroundStyle(.secondary)
                            }
                            if route.shiny, let entry = Pokedex.shared.entry(dex.pokemonID(row.species)),
                               let best = BestOdds.best(entry, in: game, adventures: !hideDynamax) ?? BestOdds.best(entry, in: game) {
                                Spacer()
                                HuntButton(pokemonID: entry.id, game: game, method: best.method)
                            }
                        }
                    }
                }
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

    @ViewBuilder private func evolve(_ gaps: [Evolutions.Gap], _ dex: RegionalDex, _ waiting: [Int: [CaughtRecord]]) -> some View {
        if gaps.isEmpty && waiting.isEmpty {
            ContentUnavailableView("Nothing to Evolve", systemImage: "checkmark.circle")
        } else {
            List {
                if !waiting.isEmpty {
                    Section("Needs Evolution") {
                        ForEach(dex.species.filter { waiting[$0] != nil }, id: \.self) { s in
                            let records = waiting[s] ?? []
                            MissingLink(species: s, dex: dex, route: route) {
                                HStack(spacing: 10) {
                                    SpriteView(id: dex.pokemonID(s), shiny: records.contains(where: \.isShiny)).frame(width: 44, height: 44)
                                        .waitingBorder(true)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Pokedex.shared.name(dex.pokemonID(s)))
                                        if let r = records.first, let to = r.evolvesTo,
                                           let how = Evolutions.shared.how(from: r.currentPokemonID, to: to, at: r.location) {
                                            Text(how).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if let r = records.first {
                                        SpriteView(record: r).frame(width: 34, height: 34)
                                            .accessibilityLabel("from \(Pokedex.shared.name(r.currentPokemonID))")
                                    }
                                }
                            }
                        }
                    }
                }
                section("You Have More Than One", gaps.filter { $0.count > 1 }, dex)
                section("You Have One", gaps.filter { $0.count == 1 }, dex)
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ gaps: [Evolutions.Gap], _ dex: RegionalDex) -> some View {
        if !gaps.isEmpty {
            Section(title) {
                ForEach(gaps) { g in
                    MissingLink(species: g.target, dex: dex, route: route) {
                        HStack(spacing: 10) {
                            SpriteView(id: dex.pokemonID(g.target), shiny: route.shiny).frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Pokedex.shared.name(dex.pokemonID(g.target)))
                                Text(g.how).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(spacing: 0) {
                                SpriteView(id: g.source, shiny: route.shiny).frame(width: 34, height: 34)
                                if g.count > 1 {
                                    Text("×\(g.count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityElement()
                            .accessibilityLabel("from \(Pokedex.shared.name(g.source)), you have \(g.count)")
                        }
                    }
                }
            }
        }
    }
}

/// One place: what's missing there and how to find it.
struct MissingPlaceView: View {
    let route: MissingPlaceRoute
    @Query private var profiles: [GameProfile]
    @Query private var allRecords: [CaughtRecord]
    private let store = EncounterStore.shared

    var body: some View {
        List {
            if let (profile, dex, missing, _, _) = route.missing.state(profiles, allRecords), let file = store.file(profile.game) {
                let here = file.missing(missing, at: route.location)
                ForEach(here, id: \.species) { row in
                    MissingLink(species: row.species, dex: dex, route: route.missing) {
                        HStack(alignment: .top, spacing: 12) {
                            SpriteView(id: dex.pokemonID(row.species), shiny: route.missing.shiny).frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(Pokedex.shared.name(dex.pokemonID(row.species)))
                                ForEach(row.places) { p in
                                    EncounterLine(place: p)
                                }
                            }
                            if route.missing.shiny {
                                Spacer()
                                HuntButton(pokemonID: dex.pokemonID(row.species), game: profile.game)
                            }
                        }
                    }
                }
                if here.isEmpty {
                    ContentUnavailableView("Nothing Missing Here", systemImage: "checkmark.circle")
                        .listRowBackground(Color.clear)
                }
            }
        }
        .themed()
        .pageTitle(route.location)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(QuickActionHost())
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
                .quickMenu(entry.id, profile: profiles.first { $0.id == route.profileID }, registered: route.shiny ? nil : false)
        }
    }
}

/// Start Hunt at the end of a row.
private struct HuntButton: View {
    let pokemonID: Int
    let game: Game
    var method: HuntMethod?
    @Environment(QuickActions.self) private var actions: QuickActions?

    var body: some View {
        Button { actions?.hunting = HuntPrefill(pokemonID: pokemonID, game: game, method: method) } label: {
            Label("Start Hunt", systemImage: "scope").labelStyle(.iconOnly).font(.title3)
                .frame(width: 36, height: 36)
                .background(.tint.opacity(0.15), in: .circle)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Start Hunt for \(Pokedex.shared.name(pokemonID))")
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
