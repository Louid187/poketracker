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
    /// The Shiny Charm of a preset, kept while its game is being set.
    @State private var presetCharm: (game: Game, on: Bool)?
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]

    private var changed: Bool {
        loaded && (pokemonID != prefill?.pokemonID || slots != (prefill?.slots ?? []) || areaName != (prefill?.areaName ?? "")
            || startEncounters > 0 || startSeconds > 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Hunt", selection: $isArea) {
                        Text("Single").tag(false)
                        Text("Area").tag(true)
                    }
                    .segmented()
                    if isArea {
                        TextField("Area Name", text: $areaName)
                    } else {
                        NavigationLink {
                            PokemonPickerView(selection: $pokemonID)
                        } label: {
                            if let id = pokemonID {
                                HStack {
                                    SpriteView(id: id).frame(width: 44, height: 44)
                                    Text(Pokedex.shared.name(id))
                                }
                            } else {
                                Label("Choose Pokémon", systemImage: "magnifyingglass")
                            }
                        }
                    }
                }
                if !HuntPreset.list(presetsRaw).isEmpty {
                    Section { NavigationLink("Presets") { PresetListView(apply: apply) } }
                }
                if isArea {
                    AreaSlotsEditor(slots: $slots, showProgress: carryOver)
                }
                Section {
                    GamePicker(game: $game)
                    ProfilePicker(game: game, profileID: $profileID)
                    Picker("Method", selection: $method) {
                        ForEach(game.methods) { m in
                            Text(m.name(in: game)).tag(m)
                        }
                    }
                    if !isArea, let entry = pokemonID.flatMap(Pokedex.shared.entry), !ShinyLocks.shared.neverShiny(entry.id) {
                        NavigationLink("Best Odds") {
                            BestOddsPicker(entry: entry, game: game) {
                                game = $0
                                method = $1
                            }
                        }
                    }
                    Toggle("Carry Over", isOn: $carryOver)
                    if carryOver && !isArea {
                        LabeledContent("Encounters") {
                            CountField(value: $startEncounters).multilineTextAlignment(.trailing)
                        }
                        DurationField(title: "Time", seconds: $startSeconds)
                    }
                }
                HuntSettingsEditor(game: game, method: method, settings: $settings)
                Section {
                    LabeledContent("Odds") {
                        Text(OddsCalculator.odds(game: game, method: method, settings: settings, chain: 0).label)
                            .monospacedDigit()
                    }
                }
                Section {
                    Button("Save as Preset") { savingPreset = true }
                        .modifier(PresetNamePrompt(isPresented: $savingPreset, suggested: HuntPreset.suggestedName(game: game, method: method)) {
                            HuntPreset(name: $0, game: game, method: method, settings: settings)
                        })
                }
            }
            .keyboardDismissable()
            .themed()
            .pageTitle("New Hunt")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(changed)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton(changed: changed) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { start() }
                        .disabled(isArea ? slots.isEmpty : pokemonID == nil)
                }
            }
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

/// The Pokémon of an Area Hunt: targets (star), encounter rates in %, add and remove.
struct AreaSlotsEditor: View {
    @Binding var slots: [AreaSlot]
    /// When creating: each Pokémon's encounters and time so far (summed into the hunt).
    var showProgress = false
    /// When editing: each Pokémon's encounters (changes move the hunt total).
    var showCounts = false
    @State private var adding: Int?

    var body: some View {
        Section("Pokémon") {
            ForEach($slots) { $slot in
                VStack(spacing: 6) {
                HStack(spacing: 10) {
                    Button {
                        slot.isTarget.toggle()
                    } label: {
                        Image(systemName: slot.isTarget ? "star.fill" : "star")
                            .foregroundStyle(slot.isTarget ? .yellow : .secondary)
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(slot.isTarget ? "Target" : "Not a target")
                    SpriteView(id: slot.pokemonID, shiny: slot.isTarget).frame(width: 40, height: 40)
                    Text(Pokedex.shared.name(slot.pokemonID)).lineLimit(1)
                    Spacer()
                    TextField("Rate", value: $slot.rate, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 56)
                    Text("%").foregroundStyle(.secondary)
                }
                if showProgress || showCounts {
                    LabeledContent("Encounters") {
                        CountField(value: $slot.count)
                            .multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                }
                if showProgress {
                    DurationField(title: "Time", seconds: $slot.priorSeconds)
                        .font(.subheadline)
                }
                }
            }
            .onDelete { slots.remove(atOffsets: $0) }
            NavigationLink {
                PokemonPickerView(selection: $adding)
            } label: {
                Label("Add Pokémon", systemImage: "plus")
            }
            if slots.contains(where: { $0.rate != nil }) {
                LabeledContent("Total Rate", value: "\(Format.number(Int(slots.compactMap(\.rate).reduce(0, +).rounded())))%")
            }
            if showProgress && slots.contains(where: { $0.count > 0 || $0.priorSeconds > 0 }) {
                LabeledContent("Total Encounters", value: Format.number(slots.reduce(0) { $0 + $1.count }))
                LabeledContent("Total Time", value: Format.duration(slots.reduce(0) { $0 + $1.priorSeconds }))
            }
        }
        .onChange(of: adding) { _, id in
            guard let id else { return }
            if !slots.contains(where: { $0.pokemonID == id }) {
                slots.append(AreaSlot(pokemonID: id))
            }
            adding = nil
        }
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

/// The odds modifiers that apply to a game and method.
struct HuntSettingsEditor: View {
    let game: Game
    let method: HuntMethod
    @Binding var settings: HuntSettings

    var body: some View {
        let options = OddsCalculator.options(game: game, method: method)
        if !options.isEmpty || game.hasShinyCharm {
            Section("Bonuses") {
                // Shown for every game that has the charm, also where it doesn't change the odds
                // (e.g. raids): the caught record still notes that you had it.
                if game.hasShinyCharm {
                    Toggle("Shiny Charm", isOn: $settings.shinyCharm)
                }
                if options.contains(.lure) {
                    Toggle("Lure", isOn: $settings.lure)
                }
                if options.contains(.sparklingPower) {
                    Picker("Sparkling Power", selection: $settings.sparklingPower) {
                        Text("None").tag(0)
                        Text("Lv. 1").tag(1)
                        Text("Lv. 2").tag(2)
                        Text("Lv. 3").tag(3)
                    }
                }
                if options.contains(.researchLevel) {
                    Picker("Research Level", selection: $settings.researchLevel) {
                        ForEach(ResearchLevel.allCases) { Text($0.name).tag($0) }
                    }
                }
                if options.contains(.diglettBonus) {
                    Toggle("Diglett Bonus", isOn: $settings.diglettBonus)
                }
                if options.contains(.shinyParent) {
                    Toggle("Shiny Parent", isOn: $settings.shinyParent)
                }
            }
        }
    }
}
