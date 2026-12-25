import SwiftData
import SwiftUI

/// Sheet to set up a new hunt: target, game, method and odds modifiers.
struct NewHuntView: View {
    var prefill: HuntPrefill? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @AppStorage("charmGames") private var charmGamesRaw = ""

    @State private var pokemonID: Int?
    @State private var isArea = false
    @State private var areaName = ""
    @State private var slots: [AreaSlot] = []
    @State private var startEncounters = 0
    @State private var startSeconds: Double = 0
    @State private var game: Game = .scarlet
    @State private var method: HuntMethod = .randomEncounter
    @State private var settings = HuntSettings()
    @State private var loaded = false
    @State private var profileID: UUID?
    @State private var lockWarning: String?
    @State private var carryOver = false
    @AppStorage(HuntPreset.key) private var presetsRaw = ""
    @State private var savingPreset = false
    /// The preset it was filled in from. Its game, bonuses and method stay folded until it's tapped (user, 2026-12-24).
    @State private var preset: HuntPreset?
    /// The Shiny Charm of a preset, kept while its game is being set.
    @State private var presetCharm: (game: Game, on: Bool)?
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]

    private var changed: Bool {
        loaded && (pokemonID != prefill?.pokemonID || slots != (prefill?.slots ?? []) || areaName != (prefill?.areaName ?? "")
            || startEncounters > 0 || startSeconds > 0)
    }

    private var types: [String] {
        let id = isArea ? (slots.first(where: \.isTarget) ?? slots.first)?.pokemonID : pokemonID
        return id.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]
    }

    private var canStart: Bool { isArea ? !slots.isEmpty : pokemonID != nil }

    var body: some View {
        NavigationStack {
            OpenPage(title: "New Hunt", types: types) { top } content: {
                Color.clear.frame(height: 14)
                if isArea { OpenSlots(slots: $slots, showsProgress: carryOver) }
                if let preset {
                    DexHeading(title: Text("Preset"))
                    Button { withAnimation(.snappy) { self.preset = nil } } label: { PresetCard(preset: preset, folded: true) }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityHint("Shows game, bonuses and method")
                } else {
                    DexHeading(title: Text("Game"))
                    GameTiles(game: $game)
                    OpenBonuses(game: game, method: method, settings: $settings)
                    DexHeading(title: Text("Method"))
                    MethodList(game: game, settings: settings, method: $method)
                }
                DexHeading(title: Text("More"))
                more
            } actions: { EmptyView() }
            .bottomButton {
                Button { start() } label: {
                    ShinyButton("Start Hunt · \(OddsCalculator.odds(game: game, method: method, settings: settings, chain: 0).label)", systemImage: "play.fill")
                }
                .disabled(!canStart).opacity(canStart ? 1 : 0.5)
            }
            .keyboardDismissable()
            .interactiveDismissDisabled(changed)
            .sheetButton { CancelButton(changed: changed, isSymbol: true) { dismiss() } }
            .onAppear(perform: loadDefaults)
            .alert("Check This Hunt", isPresented: Binding(get: { lockWarning != nil }, set: { if !$0 { lockWarning = nil } })) {
                Button("Start Anyway") { create() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(lockWarning ?? "")
            }
            .onChange(of: game) { _, newGame in
                if !newGame.methods.contains(method) { method = newGame.methods[0] }
                settings.shinyCharm = presetCharm?.game == newGame ? presetCharm?.on == true : charmGames.contains(newGame.rawValue)
                presetCharm = nil
                preselectProfile()
            }
        }
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isArea {
                HStack(spacing: 8) {
                    TextField("Area Name", text: $areaName, prompt: Text("Area Name"), axis: .vertical)
                        .textFieldStyle(.plain).font(.largeTitle.bold()).lineLimit(1...2)
                    if let slot = slots.first(where: \.isTarget) ?? slots.first {
                        SpriteView(id: slot.pokemonID, shiny: slot.isTarget).frame(width: 118, height: 104)
                    }
                }
                .frame(minHeight: 104)
            } else {
                NavigationLink { PokemonPickerView(selection: $pokemonID) } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 8) {
                            OpenTitle(pokemonID.map(Pokedex.shared.name) ?? "New Hunt")
                            OpenChip { Label(pokemonID == nil ? "Choose Pokémon" : "Change", systemImage: "magnifyingglass") }
                        }
                        Spacer(minLength: 0)
                        if let pokemonID { SpriteView(id: pokemonID).frame(width: 118, height: 104) }
                    }
                    .frame(minHeight: 104)
                }
                .buttonStyle(OpenRowStyle())
            }
            FillSegments(options: [(false, "Single"), (true, "Area")], shown: $isArea)
        }
        .padding(.bottom, 34)
    }

    @ViewBuilder private var more: some View {
        if !HuntPreset.list(presetsRaw).isEmpty {
            NavigationLink { PresetListView(apply: apply) } label: { OpenFact(title: "Presets") { OpenArrow() } }
                .buttonStyle(OpenRowStyle())
        }
        if !isArea, let entry = pokemonID.flatMap(Pokedex.shared.entry), !ShinyLocks.shared.neverShiny(entry.id) {
            NavigationLink {
                BestOddsPicker(entry: entry, game: game) {
                    preset = nil
                    game = $0
                    method = $1
                }
            } label: { OpenFact(title: "Best Odds") { OpenArrow() } }
            .buttonStyle(OpenRowStyle())
        }
        OpenProfile(game: game, profileID: $profileID)
        Toggle(isOn: $carryOver.animation()) { Text("Carry Over").font(.headline) }.toggleStyle(.switch).openRow()
        if carryOver && !isArea {
            OpenCount("Encounters", value: $startEncounters)
            OpenDuration(title: "Time", seconds: $startSeconds)
        }
        if preset == nil {
            Button { savingPreset = true } label: { OpenFact(title: "Save as Preset") { Image(systemName: "plus") } }
                .buttonStyle(OpenRowStyle())
                .modifier(PresetNamePrompt(isPresented: $savingPreset, suggested: HuntPreset.suggestedName(game: game, method: method)) {
                    HuntPreset(name: $0, game: game, method: method, settings: settings)
                })
        }
    }

    /// A game with exactly one profile gets it preselected.
    private func preselectProfile() {
        let choices = profiles.filter { $0.game == game }
        profileID = choices.count == 1 ? choices[0].id : nil
    }

    private var charmGames: Set<String> {
        Set(charmGamesRaw.split(separator: ",").map(String.init))
    }

    /// Fills in a preset. The Pokémon chosen so far stay.
    private func apply(_ p: HuntPreset) {
        if p.game != game { presetCharm = (p.game, p.settings.shinyCharm) }
        game = p.game
        method = p.method
        settings = p.settings
        preset = p
        preselectProfile()
    }

    private func loadDefaults() {
        guard !loaded else { return }
        loaded = true
        game = Game(rawValue: lastGameRaw) ?? .scarlet
        preselectProfile()
        method = game.methods[0]
        settings.shinyCharm = charmGames.contains(game.rawValue)
        if let p = prefill {
            if let g = p.game { game = g; preselectProfile() }
            if let m = p.method, game.methods.contains(m) { method = m } else { method = game.methods[0] }
            settings.shinyCharm = charmGames.contains(game.rawValue)
            if let s = p.settings {
                settings = s
                presetCharm = (game, s.shinyCharm)
            }
            preset = p.preset
            pokemonID = p.pokemonID
            if !p.slots.isEmpty {
                isArea = true
                slots = p.slots
                areaName = p.areaName ?? ""
            }
        }
    }

    /// Warns first when the Pokémon is shiny locked in this game.
    private func start() {
        let ids = isArea ? slots.filter(\.isTarget).map(\.pokemonID) : [pokemonID].compactMap { $0 }
        let warnings = ids.compactMap {
            ShinyLocks.shared.warning($0, in: game, method: method)
                ?? Availability.shared.huntWarning($0, in: game, method: method)
        }
        if warnings.isEmpty { create() } else { lockWarning = warnings.joined(separator: "\n") }
    }

    private func create() {
        guard let pokemonID = isArea ? (slots.first(where: \.isTarget) ?? slots.first)?.pokemonID : pokemonID
        else { return }
        lastGameRaw = game.rawValue
        var games = charmGames
        if settings.shinyCharm { games.insert(game.rawValue) } else if game.hasShinyCharm { games.remove(game.rawValue) }
        charmGamesRaw = games.sorted().joined(separator: ",")

        let hunt = Hunt(pokemonID: pokemonID, game: game, method: method, settings: settings)
        hunt.increment = CountStep.start(hunt.increment)
        // Numbers typed before Carry Over was switched off don't count.
        if !carryOver {
            startEncounters = 0
            startSeconds = 0
            for i in slots.indices {
                slots[i].count = 0
                slots[i].priorSeconds = 0
            }
        }
        if isArea {
            hunt.areaName = areaName.trimmingCharacters(in: .whitespaces)
            hunt.slots = slots
            hunt.carryOver(encounters: slots.reduce(0) { $0 + $1.count },
                           seconds: slots.reduce(0) { $0 + $1.priorSeconds })
        } else {
            hunt.carryOver(encounters: startEncounters, seconds: startSeconds)
        }
        hunt.profileID = profiles.contains { $0.id == profileID && $0.game == game } ? profileID : nil
        context.insert(hunt)
        try? context.save()
        dismiss()
        AppRouter.shared.open(hunt)
    }
}

struct GamePicker: View {
    @Binding var game: Game

    var body: some View {
        Picker(selection: $game) {
            ForEach(Game.byGeneration, id: \.generation) { group in
                Section("Generation \(group.generation)") {
                    ForEach(group.games) { g in Text(g.name).tag(g) }
                }
            }
        } label: {
            Text("Game")
        } currentValueLabel: {
            game.nameText
        }
        .tint(game.color)
        .id(game) // The closed picker keeps its first color otherwise.
    }
}

/// Where it is now: "Same as Caught", Pokémon HOME, or a game. Stores a `Location.raw` or nil.
struct LocationPicker: View {
    var title = "Currently In"
    @Binding var raw: String?
    var sameLabel = "Same as Caught"

    var body: some View {
        Picker(selection: $raw) {
            Text(sameLabel).tag(String?.none)
            Text(Location.home.name).tag(String?.some(Location.homeRaw))
            ForEach(Game.byGeneration, id: \.generation) { group in
                Section("Generation \(group.generation)") {
                    ForEach(group.games) { g in Text(g.name).tag(String?.some(g.rawValue)) }
                }
            }
        } label: {
            Text(title)
        } currentValueLabel: {
            raw.flatMap(Location.init(raw:))?.nameText ?? Text(sameLabel)
        }
        .tint(raw.flatMap(Game.init(rawValue:))?.color)
        .id(raw)
    }
}
