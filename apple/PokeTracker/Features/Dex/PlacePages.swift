import SwiftUI
import SwiftData

/// The regions; the versions of a region belong together (user, 2026-12-23).
struct PlacesRegionsView: View {
    @State private var search = ""

    var body: some View {
        let regions = Region.allCases.filter { r in
            search.isEmpty || r.name.matchesSearch(search) || r.games.contains { $0.name.matchesSearch(search) }
        }
        DexPage(mode: .places, search: $search, prompt: "Region or game") {
            if regions.isEmpty { ContentUnavailableView("No Regions", systemImage: "map") }
            ForEach(regions) { r in
                PaneLink(value: r) {
                    HStack(spacing: 14) {
                        HStack(spacing: -10) {
                            ForEach(r.sets[0].prefix(2)) { GameImage(game: $0).frame(width: 42, height: 42) }
                        }
                        .frame(width: 76)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.name).font(.title3.bold())
                            ForEach(r.sets, id: \.self) { $0.namesText().font(.subheadline) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        OpenArrow()
                    }
                    .padding(.vertical, 9)
                    .frame(minHeight: 62)
                }
                .buttonStyle(OpenRowStyle())
            }
        } actions: {
            EmptyView()
        }
    }
}

/// A region's places. Older and newer games of a region have their own.
struct RegionView: View {
    let region: Region
    @State private var search = ""
    @FocusState private var searching: Bool
    @AppStorage private var chosen: String
    private let store = EncounterStore.shared

    init(region: Region) {
        self.region = region
        _chosen = AppStorage(wrappedValue: "", "regionGames-\(region.rawValue)")
    }

    var body: some View {
        let games = region.sets.first { $0[0].rawValue == chosen } ?? region.sets[0]
        let versions = games.compactMap { g in store.file(g).map { (game: g, file: $0) } }
        OpenPage(title: region.name, types: [DexMode.places.type], find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle(region.name)
                OpenSearch(prompt: "Location", text: $search, type: DexMode.places.type, focus: $searching)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if region.sets.count > 1 {
                VStack(spacing: 8) { ForEach(region.sets, id: \.self) { set in setButton(set, on: set == games) } }
                    .padding(.bottom, 10)
            } else {
                games.namesText().font(.headline).padding(.bottom, 6)
            }
            if versions.count == games.count {
                let places = VersionPlaces(versions: versions).places.filter { search.isEmpty || Terms.place($0.name).matchesSearch(search, or: $0.name) }
                if places.isEmpty { ContentUnavailableView("No Locations", systemImage: "map") }
                ForEach(places) { p in
                    PaneLink(value: PlaceRoute(game: p.games[0], location: p.name, together: p.games)) {
                        HStack(spacing: 10) {
                            Text(Terms.place(p.name)).fontWeight(.medium).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            if p.games.count < games.count { p.games.namesText().font(.subheadline) }
                            OpenArrow()
                        }
                        .frame(minHeight: 48)
                    }
                    .buttonStyle(OpenRowStyle())
                }
            } else {
                DownloadState(failed: games.contains(where: store.failed.contains)) { await load(games) }
            }
        } actions: {
            EmptyView()
        }
        .task(id: games) { await load(games) }
    }

    private func load(_ games: [Game]) async {
        await withTaskGroup(of: Void.self) { group in
            for g in games { group.addTask { await store.load(g) } }
        }
    }

    private func setButton(_ set: [Game], on: Bool) -> some View {
        Button { chosen = set[0].rawValue } label: {
            HStack {
                set.namesText().font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(.subheadline.bold()) }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(on ? Color.box(0.16) : .box(0.06), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One location: a way to find Pokémon at a time, as a list or as tiles, with every Pokémon's rate and what it needs
/// (user, 2026-12-23: idea 1, "One Way at a Time", with tiles). Versions shown together only name a game where they differ.
struct LocationView: View {
    let route: PlaceRoute
    @State private var area: String?
    @State private var method: String?
    @State private var chosen: [String: [String: String?]] = [:]
    @State private var prefill: HuntPrefill?
    @AppStorage("placeTiles") private var tiles = false
    @Query private var records: [CaughtRecord]
    @Query private var profiles: [GameProfile]
    private let store = EncounterStore.shared

    var body: some View {
        let places = VersionPlaces(versions: route.games.compactMap { g in store.file(g).map { (game: g, file: $0) } })
        let areas = places.areas(of: route.location)
        let shown = [area, route.area].compactMap { $0 }.first(where: areas.contains) ?? areas.first ?? ""
        let tables = places.tables(at: route.location, area: shown)
        let table = tables.first { $0.id == method } ?? tables.first { $0.name == route.method } ?? tables.first
        let key = "\(shown)-\(table?.id ?? "")"
        let current = chosen[key] ?? table?.defaultChoice ?? [:]
        let rows = table?.all(chosen: current) ?? (now: [], other: [])
        OpenPage(title: Terms.place(route.location), types: [DexMode.places.type]) {
            VStack(alignment: .leading, spacing: 8) {
                OpenTitle(Terms.place(route.location))
                HStack(spacing: 8) {
                    if let region = Region.allCases.first(where: { $0.games.contains(route.game) }) {
                        Text(region.name).font(.headline).opacity(0.7).fixedSize()
                    }
                    Spacer(minLength: 0)
                    if areas.count > 1 { areaMenu(areas, shown) }
                    TilesButton(tiles: $tiles)
                }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if route.games.count == 1 { route.game.nameText.font(.headline).padding(.bottom, 10) }
            if let table {
                OpenChoice(options: tables.map { (id: $0.id, name: $0.shortName, count: Set($0.parts.flatMap { $0.table.entries.map(\.p) }).count) },
                           shown: table.id, wraps: true) { method = $0 }
                    .padding(.bottom, 10)
                if table.parts.count < route.games.count { table.parts.map(\.game).namesText().font(.headline).padding(.bottom, 10) }
                if !table.choices.isEmpty {
                    conditions(table, current, key).padding(.bottom, 10)
                }
                pokemon(rows.now, table)
                if !rows.other.isEmpty {
                    DexHeading(title: Text("Other Conditions"), count: rows.other.count)
                    pokemon(rows.other, table)
                }
            }
            let weather = places.weather(of: route.location)
            if !weather.isEmpty {
                DexHeading(title: Text("Weather"))
                Text(weather.joined(separator: " · ")).openRow()
            }
        } actions: {
            if let table { huntButton(table, rows.now, shown) }
        }
        .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
    }

    private func areaMenu(_ areas: [String], _ shown: String) -> some View {
        Menu {
            Picker("Area", selection: Binding(get: { shown }, set: { area = $0 })) {
                ForEach(areas, id: \.self) { Text($0.isEmpty ? Terms.place(route.location) : $0).tag($0) }
            }
        } label: {
            HStack(spacing: 5) {
                Text(shown.isEmpty ? Terms.place(route.location) : shown).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption.bold())
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppLook.shared.colored && PokemonType.isBright(DexMode.places.type) ? .black : Color.ink)
            .padding(.horizontal, 13).frame(minHeight: 40)
            .background(.primary.opacity(0.12), in: .capsule)
        }
        .menuStyle(.button).buttonStyle(.plain)
    }

    /// The conditions to choose: the usual ones by their group's name, others filled in.
    private func conditions(_ table: VersionPlaces.Table, _ current: [String: String?], _ key: String) -> some View {
        WrapLayout(spacing: 8) {
            ForEach(table.choices) { c in
                let value = current[c.group] ?? c.initial, usual = value == c.initial
                Menu {
                    Picker(c.group, selection: Binding(
                        get: { value },
                        set: { v in var m = current; m[c.group] = .some(v); chosen[key] = m })) {
                        ForEach(c.options, id: \.self) { Text($0.flatMap(table.conditionName) ?? "None").tag($0) }
                    }
                } label: {
                    let name = value.flatMap(table.conditionName)
                    HStack(spacing: 6) {
                        Image(systemName: PlaceNeed.icon(c.group, name ?? ""))
                        Text(usual && !["Time", "Season", "Weekday", EncounterFile.habitat].contains(c.group) ? c.group : PlaceNeed.short(name ?? c.group)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2.bold()).opacity(0.6)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(usual ? Color.ink : .black)
                    .padding(.horizontal, 12).frame(minHeight: 32).frame(maxWidth: 260)
                    .background(usual ? .clear : Color.chosen, in: .capsule)
                    .overlay { Capsule().strokeBorder(Color.track(0.35)) }
                }
                .menuStyle(.button).buttonStyle(.plain)
                .fixedSize()
            }
        }
    }

    @ViewBuilder private func pokemon(_ rows: [VersionPlaces.Row], _ table: VersionPlaces.Table) -> some View {
        let owned = PlaceOwned(records: records, profile: profiles.first { $0.id == route.profileID })
        if tiles {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8, alignment: .top)], spacing: 8) {
                ForEach(rows) { r in link(r.pokemonID) { PlaceTile(row: r, versions: table.parts.count, mark: owned.mark(r.pokemonID), locked: table.locked(r)) } }
            }
        } else {
            ForEach(rows) { r in link(r.pokemonID) { PlaceLine(row: r, versions: table.parts.count, mark: owned.mark(r.pokemonID), locked: table.locked(r)) } }
        }
    }

    @ViewBuilder private func link(_ id: Int, @ViewBuilder label: () -> some View) -> some View {
        let entry = Pokedex.shared.entry(id) ?? Pokedex.shared.entries[0]
        if let profileID = route.profileID {
            PaneLink(value: PokemonRoute(entry: entry, profileID: profileID), label: label).buttonStyle(OpenRowStyle())
        } else {
            PaneLink(value: entry, label: label).buttonStyle(OpenRowStyle())
        }
    }

    @ViewBuilder private func huntButton(_ table: VersionPlaces.Table, _ rows: [VersionPlaces.Row], _ area: String) -> some View {
        let games = table.isRandom ? table.parts.map(\.game).filter { g in rows.count { $0.games.contains(g) } > 1 } : []
        if games.count == 1 {
            Button("Start Area Hunt", systemImage: "scope") { startHunt(games[0], table, rows, area) }
        } else if !games.isEmpty {
            Menu {
                Section("Start Area Hunt") { ForEach(games) { g in Button(g.name) { startHunt(g, table, rows, area) } } }
            } label: {
                Label("Start Area Hunt", systemImage: "scope")
            }
        }
    }

    private func startHunt(_ game: Game, _ table: VersionPlaces.Table, _ rows: [VersionPlaces.Row], _ area: String) {
        guard let method = table.parts.first(where: { $0.game == game })?.table.method else { return }
        let name = area.isEmpty ? route.location : "\(route.location) \(area)"
        prefill = HuntPrefill(
            game: game, method: HuntMethod.from(encounterMethod: method, game: game),
            areaName: "\(name) · \(table.name)",
            slots: rows.compactMap { r in
                r.versions.first { $0.game == game }.map { AreaSlot(pokemonID: r.pokemonID, rate: $0.row.rate.map { ($0 * 10).rounded() / 10 }) }
            })
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) { configuration.icon.imageScale(.small); configuration.title }
    }
}

/// How requirements look.
enum PlaceNeed {
    static func icon(_ group: String, _ text: String) -> String {
        switch group {
        case "Time":
            let t = text.lowercased()
            let parts = ["morning", "day", "evening", "dawn", "dusk", "night"].filter(t.contains)
            return switch parts {
            case ["night"]: "moon.fill"
            case ["day"]: "sun.max.fill"
            case ["morning"], ["dawn"]: "sunrise.fill"
            case ["evening"], ["dusk"]: "sunset.fill"
            default: "clock.fill"
            }
        case EncounterFile.habitat: return "map.fill"
        case "Weather": return "cloud.sun.rain.fill"
        case "Season": return "leaf.fill"
        case "Weekday": return "calendar"
        case "Swarm": return "circle.hexagongrid.fill"
        case "Poké Radar", "Radio": return "dot.radiowaves.left.and.right"
        case "Slot 2", "Save Data": return "gamecontroller.fill"
        case "Item", "Coins": return "bag.fill"
        case "Trade": return "arrow.left.arrow.right"
        case "Stars", "Max Raid Rating": return "star.fill"
        case "Headbutt Tree", "Honey Tree": return "tree.fill"
        default: return "flag.fill"
        }
    }

    /// "In the morning or during the day" → "Morning or day"
    static func short(_ text: String) -> String {
        let parts = text.components(separatedBy: " or ").enumerated().map { i, part in
            var t = part
            for start in ["During the ", "During a ", "During ", "In the ", "At the ", "At ", "In ", "Using ", "Enter the "] where t.lowercased().hasPrefix(start.lowercased()) && !t.lowercased().hasPrefix("at least") {
                t = String(t.dropFirst(start.count))
                if i == 0 { t = t.prefix(1).uppercased() + t.dropFirst() }
                break
            }
            return t.hasSuffix(" weather") ? String(t.dropLast(8)) : t
        }
        return parts.joined(separator: " or ")
    }
}

private struct PlaceNeedLabel: View {
    let need: EncounterFile.Requirement
    @Environment(\.entryTint) private var tint
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: PlaceNeed.icon(need.group, need.text)).foregroundStyle(tint ?? .accentColor).imageScale(.small)
            Text(need.text).multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A Pokémon at a place: rate on the right, what it needs below the name.
private struct PlaceLine: View {
    let row: VersionPlaces.Row
    let versions: Int
    let mark: PlaceOwned.Mark
    let locked: [Game]
    @Environment(\.entryTint) private var tint

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SpriteView(id: row.pokemonID, shiny: false).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(Pokedex.shared.name(row.pokemonID)).fontWeight(.semibold)
                            OwnedMarks(mark: mark).font(.footnote)
                        }
                        if !row.levels.isEmpty { Text(row.levels).font(.caption).foregroundStyle(.secondary) }
                        if row.games.count < versions { row.games.namesText().font(.caption.weight(.semibold)) }
                    }
                    Spacer(minLength: 0)
                    rates
                }
                ForEach(row.needs.filter { !$0.needs.isEmpty }, id: \.games) { n in
                    if n.games.count < row.games.count { n.games.namesText().font(.caption2.weight(.semibold)) }
                    ForEach(n.needs, id: \.self) { PlaceNeedLabel(need: $0).font(.footnote.weight(.medium)) }
                }
                if !locked.isEmpty {
                    HStack(spacing: 5) {
                        Label("Shiny Locked", systemImage: "lock.fill").labelStyle(TightLabel()).foregroundStyle(.orange)
                        if locked.count < row.games.count { locked.namesText() }
                    }
                    .font(.footnote.weight(.medium))
                }
                ForEach(row.best, id: \.games) { b in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("Up to \(PokemonPageView.rateText(b.best.rate)):").fontWeight(.semibold).monospacedDigit()
                        Text(b.best.conditions.joined(separator: " · ")).multilineTextAlignment(.leading)
                        if b.games.count < row.games.count { b.games.namesText() }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .contentShape(.rect)
    }

    private var rates: some View {
        VStack(alignment: .trailing, spacing: 4) {
            let rates = row.rates
            ForEach(rates, id: \.text) { r in
                VStack(alignment: .trailing, spacing: 3) {
                    // Two versions with their own rate still fit beside the name and level.
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if rates.count > 1 { r.games.namesText().font(.caption2.weight(.semibold)) }
                        Text(r.text).font((rates.count > 1 ? Font.subheadline : .title3).weight(.bold).monospacedDigit())
                    }
                    Capsule().fill(Color.track(0.14)).frame(width: 64, height: 5)
                        .overlay(alignment: .leading) {
                            Capsule().fill(tint ?? .accentColor).frame(width: max(2, 64 * min(r.value, 100) / 100))
                        }
                        .accessibilityHidden(true)
                }
            }
        }
        .fixedSize()
    }
}

/// A Pokémon at a place on its types' colors: the rate beside the sprite, so the tile stays low.
private struct PlaceTile: View {
    let row: VersionPlaces.Row
    let versions: Int
    let mark: PlaceOwned.Mark
    let locked: [Game]

    var body: some View {
        // Dark enough for white text.
        let colors = (Pokedex.shared.entry(row.pokemonID)?.types ?? []).map { TypeShade.tile($0) }
        let rates = row.rates
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 0) {
                SpriteView(id: row.pokemonID, shiny: false).frame(width: 42, height: 46)
                VStack(alignment: .trailing, spacing: 0) {
                    if let top = rates.first {
                        Text(rates.count > 1 ? "\(rates.map(\.value).min()!.formatted(.number.precision(.fractionLength(0))))–\(top.text)" : top.text)
                            .font((rates.count > 1 ? Font.subheadline.bold() : .headline).monospacedDigit())
                    }
                    if !row.levels.isEmpty { Text(row.levels).font(.caption2).opacity(0.85) }
                    OwnedMarks(mark: mark).font(.caption)
                }
                // The same size on every tile.
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            HStack(spacing: 4) {
                Text(Pokedex.shared.name(row.pokemonID)).font(.subheadline.bold())
                if !locked.isEmpty { Image(systemName: "lock.fill").font(.caption2).accessibilityLabel("Shiny Locked") }
            }
            // Which version has which rate, or the only ones it's in.
            if rates.count > 1 {
                ForEach(rates, id: \.text) { r in
                    HStack(spacing: 4) { Text(r.text).monospacedDigit(); names(r.games) }.font(.caption2.bold())
                }
            } else if row.games.count < versions {
                names(row.games).font(.caption2.bold())
            }
            ForEach(VersionPlaces.together(row.needs.map(\.needs)), id: \.self) { n in
                HStack(spacing: 3) {
                    Image(systemName: PlaceNeed.icon(n.group, n.text)).imageScale(.small)
                    Text(PlaceNeed.short(n.text)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .font(.caption2.weight(.semibold))
            }
        }
        .lineLimit(1).minimumScaleFactor(0.65)
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 8).padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            colors.first ?? .gray
            CornerFill(colors.count > 1 ? colors[1] : .black.opacity(0.16))
        }
        .clipShape(.rect(cornerRadius: 14))
        .contentShape(.rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func names(_ games: [Game]) -> some View {
        games.namesText().padding(.horizontal, 6).padding(.vertical, 1).background(Color.dim(0.75), in: .capsule)
    }
}
