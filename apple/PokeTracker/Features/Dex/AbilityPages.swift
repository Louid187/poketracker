import SwiftUI

/// What an ability is about (shared/data/ability-kinds.json, sorted by hand).
enum AbilityKind: String, CaseIterable, Hashable {
    case weather, damage, stats, protection, status, healing, items, forms, switching, other

    var name: String {
        switch self {
        case .weather: "Weather and Terrain"
        case .damage: "More Damage"
        case .stats: "Stat Changes"
        case .protection: "Protection"
        case .status: "Status"
        case .healing: "Healing"
        case .items: "Items and Berries"
        case .forms: "Types and Forms"
        case .switching: "Switching"
        case .other: "Other"
        }
    }
    var symbol: String {
        switch self {
        case .weather: "cloud.sun.rain.fill"
        case .damage: "flame.fill"
        case .stats: "arrow.up.arrow.down"
        case .protection: "shield.fill"
        case .status: "bolt.heart.fill"
        case .healing: "cross.fill"
        case .items: "bag.fill"
        case .forms: "theatermasks.fill"
        case .switching: "arrow.left.arrow.right"
        case .other: "sparkles"
        }
    }
    /// The type whose color it has.
    var type: String {
        switch self {
        case .weather: "water"
        case .damage: "fire"
        case .stats: "fighting"
        case .protection: "steel"
        case .status: "poison"
        case .healing: "grass"
        case .items: "ground"
        case .forms: "psychic"
        case .switching: "electric"
        case .other: "normal"
        }
    }

    private static let byID: [Int: AbilityKind] = read(DataFiles.url("ability-kinds").flatMap { try? Data(contentsOf: $0) })
    static func read(_ data: Data?) -> [Int: AbilityKind] {
        let lists = data.flatMap { try? JSONDecoder().decode([String: [Int]].self, from: $0) } ?? [:]
        return Dictionary(lists.flatMap { name, ids in ids.map { ($0, AbilityKind(rawValue: name) ?? .other) } }, uniquingKeysWith: { a, _ in a })
    }
    static func of(_ ability: Int) -> AbilityKind { byID[ability] ?? .other }
}

/// How the abilities are sorted.
private enum AbilityOrder: String { case name, kind }

/// The color of the pages of abilities.
private let abilityType = "psychic"

/// Every ability with what it does and who has it, A to Z or by kind (user, 2026-12-23: idea 1, "Faces").
struct AbilityListView: View {
    @State private var search = ""
    @FocusState private var searching: Bool
    @AppStorage("abilityTiles") private var tiles = false
    @AppStorage("abilityOrder") private var orderRaw = AbilityOrder.name.rawValue

    var body: some View {
        let order = AbilityOrder(rawValue: orderRaw) ?? .name
        let shown = Facts.shared.abilityNames.filter { search.isEmpty || $0.name.matchesSearch(search, or: $0.english) }
        // By kind, the tiles of the kinds come first.
        let overview = order == .kind && search.isEmpty
        OpenPage(title: "Abilities", types: [abilityType], find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle("Abilities")
                HStack(spacing: 8) {
                    OpenSearch(prompt: "Ability", text: $search, type: abilityType, focus: $searching)
                    if !overview { TilesButton(tiles: $tiles) }
                }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            OpenChoice(options: [(id: AbilityOrder.name, name: "A to Z", count: nil), (id: .kind, name: "By Kind", count: nil)], shown: order) { orderRaw = $0.rawValue }
                .padding(.bottom, 8)
            if shown.isEmpty { ContentUnavailableView("No Abilities", systemImage: "sparkles") }
            switch order {
            case .name:
                let letters = Dictionary(grouping: shown) { String($0.name.prefix(1)) }
                ForEach(letters.keys.sorted(), id: \.self) { l in
                    DexHeading(title: Text(l))
                    AbilityRows(ids: letters[l]?.map(\.id) ?? [], tiles: tiles)
                }
            case .kind:
                let kinds = Dictionary(grouping: shown) { AbilityKind.of($0.id) }
                let used = AbilityKind.allCases.filter { kinds[$0] != nil }
                if overview {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                        ForEach(used, id: \.self) { k in
                            PaneLink(value: FactRoute.abilityKind(k)) { AbilityKindTile(kind: k, count: kinds[k]?.count ?? 0) }.buttonStyle(OpenRowStyle())
                        }
                    }
                } else {
                    ForEach(used, id: \.self) { k in
                        DexHeading(title: Text(k.name), count: kinds[k]?.count)
                        AbilityRows(ids: kinds[k]?.map(\.id) ?? [], tiles: tiles)
                    }
                }
            }
        } actions: { EmptyView() }
    }
}

/// The abilities of one kind.
struct AbilityKindView: View {
    let kind: AbilityKind
    @State private var search = ""
    @FocusState private var searching: Bool
    @AppStorage("abilityTiles") private var tiles = false

    var body: some View {
        let shown = Facts.shared.abilityNames.filter { AbilityKind.of($0.id) == kind && (search.isEmpty || $0.name.matchesSearch(search, or: $0.english)) }
        OpenPage(title: kind.name, types: [kind.type], find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    OpenTitle(kind.name)
                    Spacer()
                    Text("\(shown.count)").font(.title2.bold().monospacedDigit()).opacity(0.7)
                }
                HStack(spacing: 8) {
                    OpenSearch(prompt: "Ability", text: $search, type: kind.type, focus: $searching)
                    TilesButton(tiles: $tiles)
                }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            if shown.isEmpty { ContentUnavailableView("No Abilities", systemImage: "sparkles") }
            AbilityRows(ids: shown.map(\.id), tiles: tiles)
        } actions: { EmptyView() }
    }
}

private struct AbilityRows: View {
    let ids: [Int]
    let tiles: Bool

    var body: some View {
        if tiles {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                ForEach(ids, id: \.self) { id in link(id) { AbilityTile(id: id) } }
            }
        } else {
            ForEach(ids, id: \.self) { id in link(id) { AbilityRow(id: id) } }
        }
    }

    private func link(_ id: Int, @ViewBuilder label: () -> some View) -> some View {
        PaneLink(value: FactRoute.ability(id, nil), label: label).buttonStyle(OpenRowStyle())
    }
}

/// Up to three Pokémon that have it.
private struct AbilityFaces: View {
    let id: Int
    var size: CGFloat = 42
    var body: some View {
        HStack(spacing: -size / 4) {
            ForEach(Facts.shared.faces(ofAbility: id), id: \.self) { SpriteView(id: $0, shiny: false).frame(width: size, height: size) }
        }
        .accessibilityHidden(true)
    }
}

private struct AbilityRow: View {
    let id: Int
    var body: some View {
        let a = Facts.shared.ability(id)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(a?.n ?? "").font(.headline)
                Text(a?.d ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            AbilityFaces(id: id)
        }
        .openRow(6)
        .accessibilityElement(children: .combine)
    }
}

private struct AbilityTile: View {
    let id: Int
    var body: some View {
        let a = Facts.shared.ability(id)
        VStack(alignment: .leading, spacing: 3) {
            AbilityFaces(id: id, size: 44).frame(height: 42)
            Text(a?.n ?? "").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            Text(a?.d ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.box(0.1), in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

private struct AbilityKindTile: View {
    let kind: AbilityKind
    let count: Int
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.name).font(.headline).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
                Text("\(count)").font(.subheadline.monospacedDigit()).opacity(0.85)
            }
            Spacer(minLength: 0)
            Image(systemName: kind.symbol).font(.title.bold()).accessibilityHidden(true)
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

// MARK: - One ability

/// An ability: what it does and who has it, as a regular or as the hidden one.
struct AbilityView: View {
    let id: Int
    let game: Game?
    @State private var show = Show.all

    private enum Show: String { case all = "All", regular = "Regular", hidden = "Hidden" }

    var body: some View {
        let ability = Facts.shared.ability(id)
        let all = Facts.shared.holders(ofAbility: id, generation: game?.generation)
        let hidden = all.filter(\.hidden).count
        let list = all.filter { show == .all || $0.hidden == (show == .hidden) }
        let lines = stride(from: 0, to: list.count, by: 4).map { Array(list[$0..<min($0 + 4, list.count)]) }
        OpenPage(title: ability?.n ?? "", types: [abilityType]) {
            VStack(alignment: .leading, spacing: 6) {
                OpenTitle(ability?.n ?? "")
                if let g = ability?.g { Text("Since Generation \(g)").font(.headline).opacity(0.7) }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 10)
            if let game { game.nameText.font(.headline).openRow() }
            GameText(kind: .ability, id: id, english: ability?.d ?? "").font(.title3.weight(.medium)).padding(.bottom, 6)
            if !all.isEmpty {
                DexHeading(title: Text("Pokémon"), count: all.count)
                if hidden > 0, hidden < all.count {
                    OpenChoice(options: [(id: Show.all, name: "All", count: nil), (id: .regular, name: "Regular", count: all.count - hidden),
                                         (id: .hidden, name: "Hidden", count: hidden)], shown: show) { show = $0 }
                        .padding(.bottom, 8)
                }
                // Lines are rows of the page, so only those on screen load.
                ForEach(lines, id: \.first?.entry.id) { line in
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(line, id: \.entry.id) { tile($0.entry, hidden: $0.hidden) }
                        ForEach(line.count..<4, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                    .padding(.bottom, 6)
                }
            }
        } actions: { EmptyView() }
    }

    private func tile(_ e: PokemonEntry, hidden: Bool) -> some View {
        PaneLink(value: e) {
            VStack(spacing: 1) {
                SpriteView(id: e.id, shiny: false).frame(width: 64, height: 64)
                Text(e.displayName).font(.caption).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                if hidden { Text("Hidden").font(.caption.weight(.semibold)).foregroundStyle(Color.gold) }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
    }
}
