import SwiftData
import SwiftUI

/// Everything behind the Dex's tools button.
enum DexTool: String, CaseIterable, Identifiable {
    case effectiveness, natures, abilities, ivs, training, teams
    case exclusives, catchChance, safari, eggs, odds
    case maps, sandwich, donuts, events

    enum Group: String, CaseIterable, Identifiable {
        case pokemon = "Pokémon", catching = "Catching", games = "Games"
        var id: String { rawValue }
        var tools: [DexTool] {
            switch self {
            case .pokemon: [.effectiveness, .natures, .abilities, .ivs, .training, .teams]
            case .catching: [.exclusives, .catchChance, .safari, .eggs, .odds]
            case .games: [.maps, .sandwich, .donuts, .events]
            }
        }
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .effectiveness: "Effectiveness"
        case .natures: "Natures"
        case .abilities: "Abilities"
        case .ivs: "IV Calculator"
        case .training: "EV Training"
        case .teams: "Team Builder"
        case .exclusives: "Version Exclusives"
        case .catchChance: "Catch Chance"
        case .safari: "Safari Zone"
        case .eggs: "Egg Helper"
        case .odds: "Odds Calculator"
        case .maps: "Maps"
        case .sandwich: "Sandwich"
        case .donuts: "Donuts"
        case .events: "Events"
        }
    }

    var symbol: String {
        switch self {
        case .effectiveness: "tablecells"
        case .natures: "leaf.fill"
        case .abilities: "sparkles"
        case .ivs: "chart.bar.xaxis"
        case .training: "dumbbell.fill"
        case .teams: "person.3.fill"
        case .exclusives: "square.split.2x1.fill"
        case .catchChance: "circle.circle"
        case .safari: "binoculars.fill"
        case .eggs: "oval.portrait.fill"
        case .odds: "plus.forwardslash.minus"
        case .maps: "map.fill"
        case .sandwich: "fork.knife"
        case .donuts: "circle.circle.fill"
        case .events: "gift.fill"
        }
    }

    /// The type whose color it has.
    var type: String {
        switch self {
        case .effectiveness: "fire"
        case .natures: "grass"
        case .abilities: "psychic"
        case .ivs: "water"
        case .training: "fighting"
        case .teams: "flying"
        case .exclusives: "dragon"
        case .catchChance: "electric"
        case .safari: "rock"
        case .eggs: "fairy"
        case .odds: "ghost"
        case .maps: "steel"
        case .sandwich: "ground"
        case .donuts: "bug"
        case .events: "ice"
        }
    }

    /// nil: opens as a sheet.
    var route: FactRoute? {
        switch self {
        case .effectiveness, .natures, .odds: nil
        case .abilities: .abilities
        case .ivs: .statCheck(nil, nil)
        case .training: .training
        case .teams: .teams
        case .exclusives: .exclusives
        case .catchChance: .choose(.catchChance)
        case .safari: .safari
        case .eggs: .choose(.eggs)
        case .maps: .maps
        case .sandwich: .sandwich
        case .donuts: .donuts
        case .events: .events(nil)
        }
    }
}

/// The tools that open as a sheet.
struct ToolSheet: View {
    let tool: DexTool
    var body: some View {
        switch tool {
        case .effectiveness: EffectivenessView()
        case .natures: NaturesView()
        default: OddsCalculatorView()
        }
    }
}

extension EnvironmentValues { @Entry var openDexTools: () -> Void = {} }

/// The Dex's tools: the running event, then a list in three groups, or tiles (user, 2026-12-24: idea 3 with the tiles of idea 1).
struct ToolsView: View {
    @Query private var records: [CaughtRecord]
    @Query private var teams: [Team]
    @AppStorage("toolTiles") private var tiles = false
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @AppStorage(RunningEvents.dismissedKey) private var dismissed = ""
    @State private var sheet: DexTool?

    var body: some View {
        let running = RunningEvents.shared.running()
        let done = RunningEvents.ids(dismissed).union(RunningEvents.shared.got(records))
        OpenPage(title: "Tools", types: ["psychic"]) {
            HStack {
                OpenTitle("Tools")
                Spacer(minLength: 0)
                TilesButton(tiles: $tiles)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if let event = running.first(where: { !done.contains($0.id) }) {
                PaneLink(value: event) { ToolEventCard(item: event) }.buttonStyle(OpenRowStyle())
            }
            ForEach(DexTool.Group.allCases) { group in
                DexHeading(title: Text(group.rawValue))
                if tiles {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(group.tools) { tool in link(tool) { ToolTile(tool: tool) } }
                    }
                } else {
                    ForEach(group.tools) { tool in link(tool) { ToolRow(tool: tool, detail: detail(tool, running: running.count)) } }
                }
            }
        } actions: { EmptyView() }
        .appSheet(item: $sheet) { ToolSheet(tool: $0) }
    }

    @ViewBuilder private func link(_ tool: DexTool, @ViewBuilder label: () -> some View) -> some View {
        if let route = tool.route {
            PaneLink(value: route, label: label).buttonStyle(OpenRowStyle())
        } else {
            Button { sheet = tool } label: { label() }.buttonStyle(OpenRowStyle())
        }
    }

    private func detail(_ tool: DexTool, running: Int) -> String? {
        switch tool {
        case .exclusives:
            // Of the versions the page opens with.
            guard let pair = VersionPair.start(Game(rawValue: lastGameRaw)) else { return nil }
            let missing = Set(pair.games.flatMap { Availability.shared.exclusives(of: $0) }).subtracting(records.map(\.currentPokemonID)).count
            return missing > 0 ? "\(missing) missing" : nil
        case .teams: return teams.isEmpty ? nil : teams.count == 1 ? "1 team" : "\(teams.count) teams"
        case .events: return running > 0 ? "\(running) running now" : nil
        default: return nil
        }
    }
}

private struct ToolRow: View {
    let tool: DexTool
    let detail: String?
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: tool.symbol).font(.system(size: 18, weight: .bold))
                .foregroundStyle(AppLook.shared.colored ? .white : Color.accentColor)
                .frame(width: 40, height: 40)
                .background(TypeShade.tile(tool.type), in: .rect(cornerRadius: 11))
            Text(tool.name).font(.headline)
            Spacer(minLength: 0)
            if let detail { Text(detail).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary) }
            OpenArrow()
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.vertical, 5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct ToolTile: View {
    let tool: DexTool
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: tool.symbol).font(.system(size: 27, weight: .bold))
                .foregroundStyle(AppLook.shared.colored ? .white : Color.accentColor)
                .frame(height: 34)
            Text(tool.name).font(.subheadline.bold()).multilineTextAlignment(.center)
                .lineLimit(tool.name.contains(" ") ? 2 : 1).minimumScaleFactor(0.7)
                .frame(height: 38)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity).frame(height: 104)
        .background {
            TypeShade.tile(tool.type)
            CornerFill(.black.opacity(0.18))
        }
        .clipShape(.rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// The running event on its Pokémon's colors.
private struct ToolEventCard: View {
    let item: RunningEvents.Item
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Event").font(.caption.bold()).opacity(0.8)
                Text(item.title).font(.title2.bold()).lineLimit(2).minimumScaleFactor(0.7)
                Text("Until \(item.endDay)").font(.subheadline.bold()).opacity(0.85)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            RunningEventImage(item: item).frame(width: 88, height: 88)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 16).padding(.vertical, 4)
        .background {
            if let id = item.pokemon {
                TypeFill(pokemonID: id)
            } else {
                TypeShade.tile(DexTool.events.type)
                CornerFill(.black.opacity(0.18))
            }
        }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}
