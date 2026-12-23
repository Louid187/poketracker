import SwiftData
import SwiftUI

/// Every event Pokémon, or those of one species (0.8.7).
struct EventsView: View {
    let species: Int?
    @Query private var records: [CaughtRecord]
    @AppStorage(RunningEvents.dismissedKey) private var dismissed = ""
    @State private var search = ""

    var body: some View {
        let list = EventList.shared
        let all = species.map(list.events) ?? list.all
        let shown = search.trimmingCharacters(in: .whitespaces).isEmpty ? all : all.filter { $0.matches(search) }
        let mine = Set(records.compactMap(\.event))
        let running = species == nil && search.isEmpty ? RunningEvents.shared.running() : []
        let got = RunningEvents.ids(dismissed).union(RunningEvents.shared.got(records))
        List {
            if !running.isEmpty {
                Section("Running Now") {
                    ForEach(running) { item in
                        PaneLink(value: item) {
                            RunningEventRow(item: item, checked: got.contains(item.id))
                        }
                    }
                }
            }
            Section(running.isEmpty ? "" : "All Events") {
                ForEach(shown) { e in
                    PaneLink(value: FactRoute.event(e)) { EventRow(event: e, checked: mine.contains(e.id)) }
                }
            }
        }
        .overlay { if shown.isEmpty && running.isEmpty { ContentUnavailableView("No Events", systemImage: "gift") } }
        .pinnedSearch(text: $search, prompt: "Pokémon, event, trainer or ID No.")
        .themed()
        .pageTitle("Events")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct EventRow: View {
    let event: EventList.Event
    var checked = false

    var body: some View {
        HStack(spacing: 12) {
            SpriteView(id: event.pokemon, shiny: event.shiny).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(Pokedex.shared.name(event.pokemon)) + Text(event.shiny ? " ✨" : "")
                Text(line).font(.subheadline).foregroundStyle(.secondary)
                event.games.namesText().font(.caption)
            }
            Spacer(minLength: 0)
            if checked { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
        }
        .accessibilityElement(children: .combine)
    }

    private var line: String {
        var parts = [event.title]
        if event.trainerIDs.count == 1 { parts.append("ID \(event.trainerIDs[0])") }
        if event.levels.count == 1 && !event.egg { parts.append("Lv. \(event.levels[0])") }
        // The same giveaway often ran in several regions.
        if event.languages.count == 1 { parts.append(TrainerInfo.languageName(event.languages[0])) }
        return parts.joined(separator: " · ")
    }
}

/// One event: what was given away, and your catches from it.
struct EventView: View {
    let event: EventList.Event
    @Query private var records: [CaughtRecord]
    @State private var adding: CatchRequest?

    var body: some View {
        let mine = records.filter { $0.event == event.id }
        List {
            Section {
                VStack(spacing: 8) {
                    SpriteView(id: event.pokemon, shiny: event.shiny).frame(width: 140, height: 140)
                    event.games.namesText().font(.headline).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            Section {
                Button("Add Catch", systemImage: "plus") {
                    adding = CatchRequest(pokemonID: event.pokemon, shiny: event.shiny, event: event.id)
                }
                if let e = Pokedex.shared.entry(event.pokemon) { PaneLink(value: e) { LabeledContent("Pokémon", value: e.displayName) } }
            }
            Section {
                LabeledContent("Shiny", value: event.shiny ? "Yes" : "No")
                if event.egg { LabeledContent("Given As", value: "Egg") }
                if !event.levels.isEmpty && !event.egg { LabeledContent("Level", value: event.levels.map(String.init).joined(separator: " · ")) }
                if let ball = Ball.named(event.ball) {
                    LabeledContent("Ball") { HStack { Text(ball.name); BallImage(ball: ball).frame(width: 24, height: 24) } }
                }
                if !event.languages.isEmpty {
                    LabeledContent("Languages", value: event.languages.map(TrainerInfo.languageName).joined(separator: " · "))
                }
                if !event.trainerIDs.isEmpty { LabeledContent("ID No.", value: event.trainerIDs.joined(separator: " · ")).textSelection(.enabled) }
            }
            if !event.trainers.isEmpty {
                Section("OT") {
                    ForEach(event.trainers.keys.sorted(), id: \.self) { key in
                        if key == "all" {
                            Text(event.trainers[key] ?? "").textSelection(.enabled)
                        } else {
                            LabeledContent(TrainerInfo.languageName(key), value: event.trainers[key] ?? "").textSelection(.enabled)
                        }
                    }
                }
            }
            if !mine.isEmpty {
                Section("Your Catches") {
                    ForEach(mine) { r in
                        PaneLink(value: r) {
                            HStack(spacing: 12) {
                                SpriteView(id: r.spriteID, shiny: r.isShiny).frame(width: 44, height: 44)
                                RecordRow(record: r)
                            }
                        }
                    }
                }
            }
        }
        .themed()
        .pageTitle(event.title)
        .navigationBarTitleDisplayMode(.inline)
        .appSheet(item: $adding) { CatchFormView(request: $0) }
    }
}

/// Links a catch to an event: the events of its species, or all of them before a Pokémon is chosen.
struct EventPicker: View {
    let pokemonID: Int?
    let game: Game
    let shiny: Bool
    @Binding var selection: String?
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        let list = EventList.shared
        let query = search.trimmingCharacters(in: .whitespaces)
        let own = pokemonID == nil ? list.all : list.suggestions(pokemonID: pokemonID, game: game, shiny: shiny)
        let shown = query.isEmpty ? own : own.filter { $0.matches(query) }
        List {
            if query.isEmpty { row(EventList.other) { Text("Not in the List") } }
            ForEach(shown) { e in row(e.id) { EventRow(event: e) } }
        }
        .overlay { if shown.isEmpty && !query.isEmpty { ContentUnavailableView("No Events", systemImage: "gift") } }
        .pinnedSearch(text: $search, prompt: "Event, trainer or ID No.")
        .themed()
        .pageTitle("Event")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ id: String, @ViewBuilder label: () -> some View) -> some View {
        let content = label()
        return Button {
            selection = id
            dismiss()
        } label: {
            HStack {
                content.foregroundStyle(Color.primary)
                Spacer()
                if selection == id { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .contentShape(Rectangle())
        }
        .rowButton()
    }
}
