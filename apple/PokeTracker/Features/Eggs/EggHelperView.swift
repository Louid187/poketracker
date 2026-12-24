import SwiftData
import SwiftUI

/// The box being filled, what's still to hatch and the steps, for a hunt. Opened from the Dex it takes the Pokémon's
/// egg hunt, or offers to start one (user, 2026-12-24).
struct EggHelperView: View {
    let entry: PokemonEntry
    /// The hunt it was opened from.
    var opened: Hunt?
    /// After a box was added to the hunt.
    var onAdd: () -> Void = {}
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @AppStorage("eggHatchAbility") private var ability = true
    @AppStorage("charmGames") private var charmGames = ""
    @State private var picked: Game?
    @State private var pickedMethod = HuntMethod.masuda
    /// The box looked at; nil = the one being filled.
    @State private var shownBox: Int?
    @State private var prefill: HuntPrefill?
    @Query private var days: [HuntDay]
    @Query private var hunts: [Hunt]

    init(entry: PokemonEntry, hunt: Hunt? = nil, onAdd: @escaping () -> Void = {}) {
        self.entry = entry
        opened = hunt
        self.onAdd = onAdd
    }

    private var games: [Game] { EggData.shared.games(for: entry) }

    /// The line's egg hunts that are running, the newest first.
    static func hunts(_ all: [Hunt], for entry: PokemonEntry) -> [Hunt] {
        let root = EggData.hatched(entry)
        return all.filter { h in
            h.isActive && !h.isOnHold && EggData.helps(h) && Pokedex.shared.entry(h.pokemonID).map { EggData.hatched($0) } == root
        }
        .sorted { $0.startedAt > $1.startedAt }
    }

    var body: some View {
        let running = opened == nil ? Self.hunts(hunts, for: entry) : []
        let game = opened?.game ?? picked ?? running.first?.game ?? lastGame
        let hunt = opened ?? running.first { $0.game == game }
        let root = EggData.hatched(entry)
        let hatches = root == entry.dex ? entry : Pokedex.shared.entry(root) ?? entry
        OpenPage(title: "Egg Helper", types: hatches.types) {
            top(hatches, game, shiny: hunt != nil)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if let steps = EggData.shared.steps(entry, in: game, ability: ability) {
                box(hunt, game)
                if let hunt { mine(hunt) }
                chances(hunt, game, steps: steps)
                heading("Steps")
                numbers([(Format.number(steps), "One Egg"),
                         (Format.number(steps / EggData.party), "Each, \(EggData.party) in Party"),
                         (Format.number(steps * EggData.box / EggData.party), "Box of \(EggData.box)")])
            }
        } actions: {
            if opened != nil { Button("Done") { dismiss() } }
        }
        .onChange(of: hunt?.phaseEncounters) { shownBox = nil }
        .onChange(of: game) { shownBox = nil }
        .appSheet(item: $prefill) { NewHuntView(prefill: $0) }
    }

    private var lastGame: Game {
        Game(rawValue: lastGameRaw).flatMap { games.contains($0) ? $0 : nil } ?? games.last ?? .scarlet
    }

    /// Masuda or Breeding, as far as the game has them.
    private func method(in game: Game) -> HuntMethod {
        game.methods.contains(pickedMethod) ? pickedMethod : game.methods.contains(.masuda) ? .masuda : .breeding
    }

    private func top(_ hatches: PokemonEntry, _ game: Game, shiny: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Egg Helper").font(.headline).opacity(0.75)
                    OpenTitle(hatches.displayName)
                }
                Spacer(minLength: 0)
                SpriteView(id: hatches.id, shiny: shiny).frame(width: 96, height: 96)
            }
            WrapLayout(spacing: 6) {
                if opened != nil { OpenChip { game.nameText } } else {
                    OpenGameMenu(game: Binding(get: { game }, set: { picked = $0 }), fits: games.contains)
                }
                if EggData.shared.hasAbility(game) {
                    Button { ability.toggle() } label: {
                        OpenChip { Label("Flame Body", systemImage: ability ? "checkmark.circle.fill" : "circle") }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Flame Body or Magma Armor")
                    .accessibilityAddTraits(ability ? .isSelected : [])
                }
            }
        }
        .padding(.bottom, 34)
    }

    private func heading(_ title: String) -> some View { DexHeading(title: Text(title)).padding(.top, 10).padding(.bottom, 6) }

    /// Numbers beside each other, each with what it is below.
    private func numbers(_ list: [(value: String, title: String)]) -> some View {
        HStack(spacing: 8) {
            ForEach(list, id: \.title) { n in
                VStack(spacing: 2) {
                    Text(n.value).font(.title2.bold().monospacedDigit()).contentTransition(.numericText())
                    Text(n.title).font(.caption).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.vertical, 14).padding(.horizontal, 6).frame(maxWidth: .infinity)
                .background(Color.box(0.09), in: .rect(cornerRadius: 14))
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// The box being filled, as in the games, and the full ones before it.
    private func box(_ hunt: Hunt?, _ game: Game) -> some View {
        let now = EggData.filling(hunt?.phaseEncounters ?? 0)
        let shown = min(shownBox ?? now.box, now.box)
        let eggs = shown < now.box ? EggData.box : now.eggs
        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                arrow("chevron.left", "Previous Box", on: shown > 1) { shownBox = shown - 1 }
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Box \(Format.number(shown))").font(.title3.bold())
                    Text("\(eggs) / \(EggData.box)").foregroundStyle(.secondary)
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                arrow("chevron.right", "Next Box", on: shown < now.box) { shownBox = shown + 1 }
            }
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(0..<5, id: \.self) { row in
                    GridRow {
                        ForEach(0..<6, id: \.self) { column in
                            let full = row * 6 + column < eggs
                            Image(systemName: full ? "oval.portrait.fill" : "oval.portrait").font(.title2)
                                .foregroundStyle(full ? Color(red: 0.96, green: 0.91, blue: 0.76) : Color.ink.opacity(0.2))
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(full ? Color.box(0.14) : .box(0.05), in: .rect(cornerRadius: 9))
                        }
                    }
                }
            }
            .accessibilityHidden(true)
            if let hunt {
                if hunt.isActive && !hunt.isOnHold {
                    OpenButton("Add Box of \(EggData.box) Eggs", systemImage: "plus") {
                        withAnimation { hunt.addEncounters(EggData.box) }
                        try? context.save()
                        onAdd()
                    }
                    .environment(\.entryTint, Color.gold)
                    .padding(.top, 4)
                }
            } else if !ShinyLocks.shared.neverShiny(entry.id) {
                OpenButton("Start Hunt", systemImage: "scope") {
                    prefill = HuntPrefill(pokemonID: Pokedex.shared.entry(EggData.hatched(entry))?.id ?? entry.id, game: game, method: method(in: game))
                }
                .environment(\.entryTint, Color.gold)
                .padding(.top, 4)
            }
        }
        .padding(.bottom, 6)
    }

    private func arrow(_ symbol: String, _ name: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Image(systemName: symbol).font(.headline).frame(width: 44, height: 40).contentShape(.rect)
        }
        .buttonStyle(OpenRowStyle())
        .opacity(on ? 1 : 0.25)
        .disabled(!on)
        .accessibilityLabel(name)
    }

    @ViewBuilder private func mine(_ hunt: Hunt) -> some View {
        heading("This Hunt")
        numbers([(Format.number(hunt.phaseEncounters), "Eggs"), (Self.boxes(hunt.phaseEncounters), "Boxes"),
                 (HuntPace.of(hunt, days: days).map { Format.number(Int($0.perHour.rounded())) } ?? "–", "Eggs per Hour")])
    }

    /// What's left until 50 % and 90 %; without a hunt from the first egg on, for the chosen method.
    @ViewBuilder private func chances(_ hunt: Hunt?, _ game: Game, steps: Int) -> some View {
        let methods = [HuntMethod.masuda, .breeding].filter(game.methods.contains)
        if hunt != nil || !(methods.isEmpty || ShinyLocks.shared.neverShiny(entry.id)) {
            if hunt == nil, methods.count > 1 {
                OpenSegments(options: methods.map { ($0, $0.name(in: game)) }, shown: Binding(get: { method(in: game) }, set: { pickedMethod = $0 }))
                    .padding(.top, 14)
            }
            let charm = charmGames.split(separator: ",").contains { $0 == game.rawValue }
            let odds = hunt?.odds ?? OddsCalculator.odds(game: game, method: method(in: game), settings: HuntSettings(shinyCharm: charm), chain: 0)
            ForEach([0.5, 0.9], id: \.self) { chance in
                let left = max(odds.encounters(forChance: chance) - (hunt?.phaseEncounters ?? 0), 0)
                heading("To \(Int(chance * 100)) % Chance")
                if left == 0 {
                    Label("Reached", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(.green).openRow()
                } else {
                    // Five eggs hatch on the same steps.
                    numbers([(Format.number(left), "Eggs"), (Self.boxes(left), "Boxes"),
                             (Format.number((left + EggData.party - 1) / EggData.party * steps), "Steps")])
                }
            }
        }
    }

    /// "2 + 12": full boxes and the rest.
    static func boxes(_ eggs: Int) -> String {
        let full = Format.number(eggs / EggData.box), rest = eggs % EggData.box
        return rest == 0 ? full : "\(full) + \(rest)"
    }
}

/// Opens the egg helper from a Breeding or Masuda hunt.
struct EggPill: View {
    let hunt: Hunt
    let onAdd: () -> Void
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            OpenChip { Label(EggData.boxes(hunt.phaseEncounters), systemImage: "oval.portrait").monospacedDigit() }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel("Egg Helper")
        .appSheet(isPresented: $showing) {
            if let entry = Pokedex.shared.entry(hunt.pokemonID) {
                NavigationStack {
                    EggHelperView(entry: entry, hunt: hunt, onAdd: onAdd)
                }
            }
        }
    }
}
