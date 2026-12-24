import SwiftUI

extension Items.Kind {
    /// The type whose color it has.
    var type: String {
        switch self {
        case .balls: "fire"
        case .evolution: "psychic"
        case .held: "steel"
        case .berries: "grass"
        case .medicine: "fairy"
        case .training: "electric"
        case .battle: "fighting"
        case .mega: "dragon"
        case .z: "ghost"
        case .other: "ground"
        }
    }
    /// The item on its tile.
    var example: Items.Item? {
        let name = switch self {
        case .balls: "Ultra Ball"
        case .evolution: "Fire Stone"
        case .held: "Leftovers"
        case .berries: "Sitrus Berry"
        case .medicine: "Potion"
        case .training: "Rare Candy"
        case .battle: "X Attack"
        case .mega: "Charizardite X"
        case .z: "Pikanium Z"
        case .other: "Escape Rope"
        }
        return Items.shared.all.first { $0.name == name }
    }
}

/// The kinds of items as tiles; a search goes through all of them (user, 2026-12-23: idea 1, "Kinds First").
struct ItemListView: View {
    @State private var search = ""
    @AppStorage(ItemGameMenu.key) private var gameRaw = ""

    var body: some View {
        let game = Game(rawValue: gameRaw)
        let byKind = Dictionary(grouping: Items.shared.all.filter {
            (search.isEmpty || $0.name.matchesSearch(search)) && (game == nil || $0.games.contains(game!))
        }, by: \.kind)
        let kinds = Items.Kind.allCases.filter { byKind[$0] != nil }
        DexPage(mode: .items, search: $search, prompt: "Item") {
            if let game { game.nameText.font(.headline).padding(.bottom, 10) }
            if kinds.isEmpty { ContentUnavailableView("No Items", systemImage: "bag") }
            if search.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(kinds, id: \.self) { kind in
                        PaneLink(value: FactRoute.items(kind)) { KindTile(kind: kind, count: byKind[kind]?.count ?? 0) }
                            .buttonStyle(OpenRowStyle())
                    }
                }
            } else {
                ForEach(kinds, id: \.self) { kind in
                    DexHeading(title: Text(kind.name), count: byKind[kind]?.count)
                    ItemRows(items: byKind[kind] ?? [], game: game, tiles: false)
                }
            }
        } actions: {
            ItemGameMenu()
        }
    }
}

/// The items of one kind, as a list or as tiles.
struct ItemKindView: View {
    let kind: Items.Kind
    @State private var search = ""
    @FocusState private var searching: Bool
    @AppStorage(ItemGameMenu.key) private var gameRaw = ""
    @AppStorage("itemTiles") private var tiles = false

    var body: some View {
        let game = Game(rawValue: gameRaw)
        let shown = Items.shared.all.filter {
            $0.kind == kind && (search.isEmpty || $0.name.matchesSearch(search)) && (game == nil || $0.games.contains(game!))
        }
        OpenPage(title: kind.name, types: [kind.type], find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    OpenTitle(kind.name)
                    Spacer()
                    Text("\(shown.count)").font(.title2.bold().monospacedDigit()).opacity(0.7)
                }
                HStack(spacing: 8) {
                    OpenSearch(prompt: "Item", text: $search, type: kind.type, focus: $searching)
                    TilesButton(tiles: $tiles)
                }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if let game { game.nameText.font(.headline).padding(.bottom, 10) }
            if shown.isEmpty { ContentUnavailableView("No Items", systemImage: "bag") }
            ItemRows(items: shown, game: game, tiles: tiles)
        } actions: {
            ItemGameMenu()
        }
    }
}

/// Which game's items to show.
private struct ItemGameMenu: View {
    static let key = "itemsGame"
    @AppStorage(key) private var gameRaw = ""

    var body: some View {
        Menu {
            Picker("Game", selection: $gameRaw) {
                Text("All Games").tag("")
                ForEach(Facts.shared.groups.reversed().flatMap(\.list).filter { g in Items.shared.all.contains { $0.games.contains(g) } }) {
                    Text($0.name).tag($0.rawValue)
                }
            }
        } label: {
            Label("Game", systemImage: Game(rawValue: gameRaw) == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
    }
}

private struct ItemRows: View {
    let items: [Items.Item]
    let game: Game?
    let tiles: Bool

    var body: some View {
        if tiles {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                ForEach(items) { i in link(i) { ItemTile(item: i) } }
            }
        } else {
            ForEach(items) { i in
                link(i) {
                    HStack(spacing: 14) {
                        ItemImage(item: i).frame(width: 36, height: 36)
                        Text(i.name).fontWeight(.medium).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        OpenArrow()
                    }
                    .frame(minHeight: 50)
                }
            }
        }
    }

    private func link(_ item: Items.Item, @ViewBuilder label: () -> some View) -> some View {
        PaneLink(value: FactRoute.item(item.id, game), label: label).buttonStyle(OpenRowStyle())
    }
}

private struct ItemTile: View {
    let item: Items.Item
    var body: some View {
        VStack(spacing: 6) {
            ItemImage(item: item).frame(width: 56, height: 56)
            Text(item.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.75)
                .frame(maxHeight: .infinity)
        }
        .padding(8)
        .frame(maxWidth: .infinity).frame(height: 124)
        .background(Color.box(0.1), in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
    }
}

/// A kind of item on its color.
private struct KindTile: View {
    let kind: Items.Kind
    let count: Int
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.name).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                Text("\(count)").font(.subheadline.monospacedDigit()).opacity(0.85)
            }
            Spacer(minLength: 0)
            if let item = kind.example { ItemImage(item: item).frame(width: 52, height: 52) }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 96)
        .background {
            // Dark enough for white text.
            TypeShade.tile(kind.type)
            CornerFill(.black.opacity(0.16))
        }
        .clipShape(.rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - One item

private extension String {
    var shopID: String { "shop:" + self }
    var foundID: String { "found:" + self }
}

/// What an item or TM costs in the shown game (user, 2026-12-23).
struct PriceLine: View {
    let price: String
    /// Only where the versions differ.
    var games: [Game] = []

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "tag.fill").foregroundStyle(Color.gold).frame(width: 24)
            if games.isEmpty { Text("Price").fontWeight(.medium) } else { games.namesText().fontWeight(.medium) }
            Spacer(minLength: 8)
            Text(price).font(.headline.monospacedDigit()).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One item: what it does, what it evolves, and one game at a time where to get it and who holds it (user, 2026-12-23: idea 1).
struct ItemView: View {
    let id: Int
    let start: Game?
    @State private var chosen: Game?
    private let store = GameDataStore.shared

    var body: some View {
        if let item = Items.shared.item(id) {
            let holders = Facts.shared.holders(of: id)
            let groups = Self.groups(item, holders.flatMap(\.held.games))
            let games = groups.first { g in (chosen ?? start).map(g.contains) ?? false } ?? groups.first ?? []
            OpenPage(title: item.name, types: [item.kind.type]) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        OpenTitle(item.name)
                        Text(item.kind.name).font(.headline).opacity(0.7)
                    }
                    Spacer(minLength: 8)
                    ItemImage(item: item).frame(width: 104, height: 104)
                }
                .padding(.bottom, 36)
            } content: {
                // Below the lowest point of the colors.
                Color.clear.frame(height: 12)
                if !item.text.isEmpty { Text(item.text).font(.title3.weight(.medium)).padding(.bottom, 6) }
                evolutions(Evolutions.shared.steps(with: item.name))
                if !games.isEmpty {
                    DexHeading(title: Text("Where to Get"))
                    gameMenu(groups, games)
                    ForEach(Prices.shared.together(item: id, games), id: \.price) { p in
                        PriceLine(price: p.price, games: p.games.count < games.count ? p.games : []).openRow()
                    }
                    places(item, games)
                    held(games)
                }
            } actions: {}
        }
    }

    /// Versions together, newest first.
    private static func groups(_ item: Items.Item, _ more: [Game]) -> [[Game]] {
        let all = Set(item.games + more)
        var out: [[Game]] = []
        for g in Game.allCases where all.contains(g) && !out.contains(where: { $0.contains(g) }) { out.append(g.versionGroup.filter(all.contains)) }
        // Within a generation the games are listed oldest first.
        return out.enumerated().sorted { ($0.element[0].generation, $0.offset) > ($1.element[0].generation, $1.offset) }.map(\.element)
    }

    @ViewBuilder private func evolutions(_ steps: [Evolutions.Step]) -> some View {
        if !steps.isEmpty {
            DexHeading(title: Text("Evolves"), count: steps.count)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                ForEach(steps) { s in
                    if let to = Pokedex.shared.entry(s.to) {
                        PaneLink(value: to) {
                            HStack(spacing: 6) {
                                SpriteView(id: s.from, shiny: false).frame(width: 52, height: 52)
                                Image(systemName: "arrow.right").font(.footnote.bold()).foregroundStyle(.secondary)
                                SpriteView(id: s.to, shiny: false).frame(width: 58, height: 58)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 5)
                            .background(Color.box(0.1), in: .rect(cornerRadius: 14))
                        }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(Pokedex.shared.name(s.from)) to \(Pokedex.shared.name(s.to))")
                        .accessibilityAddTraits(.isButton)
                    }
                }
            }
            .padding(.bottom, 4)
        }
    }

    private func gameMenu(_ groups: [[Game]], _ shown: [Game]) -> some View {
        Menu {
            Picker("Game", selection: Binding(get: { shown[0] }, set: { chosen = $0 })) {
                ForEach(groups, id: \.self) { g in Text(g.map(\.name).joined(separator: " · ")).tag(g[0]) }
            }
        } label: {
            HStack(spacing: 10) {
                GameImage(game: shown[0]).frame(width: 36, height: 36)
                shown.namesText().font(.headline).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if groups.count > 1 { Image(systemName: "chevron.up.chevron.down").font(.footnote.bold()).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 52)
            .background(Color.box(0.12), in: .rect(cornerRadius: 26))
            .contentShape(.rect)
        }
        .menuStyle(.button).buttonStyle(.plain)
        .disabled(groups.count < 2)
        .padding(.bottom, 6)
    }

    @ViewBuilder private func places(_ item: Items.Item, _ games: [Game]) -> some View {
        let known = games.filter(item.games.contains)
        let files = known.compactMap { g in store.items(g).map { (game: g, places: $0.items[String(id)]) } }
        if files.count < known.count {
            DownloadState(failed: known.contains { store.failed.contains(GameDataStore.itemsPath($0)) }) { await load(known) }
                .openRow().task(id: known) { await load(known) }
        } else {
            // A place can be in both lists: equal ids would leave the second row empty.
            ForEach(VersionPlaces.together(files.map { $0.places?.shops ?? [] }), id: \.shopID) { p in
                line("cart.fill", .yellow, p, files.filter { $0.places?.shops.contains(p) ?? false }.map(\.game), games)
            }
            ForEach(VersionPlaces.together(files.map { $0.places?.found ?? [] }), id: \.foundID) { p in
                line("mappin.and.ellipse", .green, p, files.filter { $0.places?.found.contains(p) ?? false }.map(\.game), games)
            }
        }
    }

    private func load(_ games: [Game]) async { for g in games { await store.load(g) } }

    /// The game is only named where the versions differ.
    private func line(_ icon: String, _ color: Color, _ text: String, _ here: [Game], _ all: [Game]) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 24)
                .accessibilityLabel(icon.hasPrefix("cart") ? "Shop" : "Found")
            Text(text).fontWeight(.medium)
            Spacer(minLength: 0)
            if here.count < all.count { here.namesText().font(.subheadline) }
        }
        .openRow()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func held(_ games: [Game]) -> some View {
        let rows = holders(games)
        if !rows.isEmpty {
            DexHeading(title: Text("Held by Wild Pokémon"), count: rows.count)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                ForEach(rows, id: \.entry.id) { r in
                    PaneLink(value: r.entry) {
                        VStack(spacing: 1) {
                            SpriteView(id: r.entry.id, shiny: false).frame(width: 54, height: 50)
                            Text(Pokedex.shared.name(r.entry.id)).font(.caption.weight(.semibold))
                            Text(r.percent).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            if r.games.count < games.count { r.games.namesText().font(.caption2.weight(.semibold)) }
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .background(Color.box(0.1), in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(OpenRowStyle())
                }
            }
        }
    }

    private func holders(_ games: [Game]) -> [(entry: PokemonEntry, percent: String, games: [Game])] {
        let each = games.map { g in (game: g, rows: Facts.shared.holders(of: id, in: g)) }
        var best: [Int: (entry: PokemonEntry, held: Facts.HeldItem, games: [Game])] = [:]
        for (g, rows) in each {
            for r in rows {
                let old = best[r.entry.id]
                best[r.entry.id] = (r.entry, old.map { $0.held.percent >= r.held.percent ? $0.held : r.held } ?? r.held, (old?.games ?? []) + [g])
            }
        }
        return best.values.sorted { ($0.held.percent, $1.entry.dex, $1.entry.id) > ($1.held.percent, $0.entry.dex, $0.entry.id) }
            .map { ($0.entry, $0.held.percentLabel, $0.games) }
    }
}
