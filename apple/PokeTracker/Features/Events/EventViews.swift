import SwiftData
import SwiftUI

/// The color of the pages of events.
let eventType = "fairy"

/// Every event Pokémon, or those of one species (0.8.7). What runs now as cards, the rest by game (user, 2026-12-24).
struct EventsView: View {
    let species: Int?
    @Query private var records: [CaughtRecord]
    @AppStorage(RunningEvents.dismissedKey) private var dismissed = ""
    @State private var search = ""
    @FocusState private var searching: Bool

    /// The newest first, with how many events each has.
    static let games: [(game: Game, count: Int)] = Game.byGeneration.sorted { $0.generation > $1.generation }.flatMap(\.games)
        .map { g in (g, EventList.shared.all.count { $0.games.contains(g) }) }.filter { $0.count > 0 }

    var body: some View {
        let list = EventList.shared
        let all = species.map(list.events) ?? list.all
        let query = search.trimmingCharacters(in: .whitespaces)
        let mine = Set(records.compactMap(\.event))
        let running = species == nil && query.isEmpty ? RunningEvents.shared.running() : []
        let got = RunningEvents.ids(dismissed).union(RunningEvents.shared.got(records))
        let entry = species.flatMap { Pokedex.shared.entry($0) }
        let types = entry?.types ?? [eventType]
        OpenPage(title: "Events", types: types, find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                if let entry { Text(entry.displayName).font(.headline).opacity(0.75) }
                OpenTitle("Events")
                OpenSearch(prompt: "Pokémon, event, trainer or ID No.", text: $search, type: types.first ?? eventType, focus: $searching)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if !running.isEmpty {
                DexHeading(title: Text("Running Now"), count: running.count)
                ForEach(running) { item in
                    PaneLink(value: item) { RunningEventCard(item: item, checked: got.contains(item.id)) }.buttonStyle(OpenRowStyle())
                }
            }
            if species != nil || !query.isEmpty {
                let shown = query.isEmpty ? all : all.filter { $0.matches(query) }
                DexHeading(title: Text("Events"), count: shown.count)
                EventRows(events: shown, mine: mine)
            } else {
                DexHeading(title: Text("All Events"), count: all.count)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(Self.games, id: \.game) { g in
                        PaneLink(value: FactRoute.gameEvents(g.game)) { tile(g.game, g.count) }.buttonStyle(OpenRowStyle())
                    }
                }
                .padding(.top, 4)
            }
        } actions: { EmptyView() }
    }

    private func tile(_ game: Game, _ count: Int) -> some View {
        HStack(spacing: 8) {
            GameImage(game: game).frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 1) {
                game.nameText.font(.subheadline.bold())
                Text(Format.number(count)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.65)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(game.color.opacity(0.17), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

/// The events of one game.
struct GameEventsView: View {
    let game: Game
    private enum Kind { case all, shiny, got }
    @Query private var records: [CaughtRecord]
    @State private var kind = Kind.all
    @State private var search = ""
    @FocusState private var searching: Bool

    var body: some View {
        let mine = Set(records.compactMap(\.event))
        let query = search.trimmingCharacters(in: .whitespaces)
        let all = EventList.shared.all.filter { $0.games.contains(game) && (query.isEmpty || $0.matches(query)) }
        let shiny = all.filter(\.shiny), got = all.filter { mine.contains($0.id) }
        OpenPage(title: "Events", types: [eventType], find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle("Events")
                OpenChip { game.nameText }
                OpenSearch(prompt: "Pokémon, event, trainer or ID No.", text: $search, type: eventType, focus: $searching)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            OpenChoice(options: [(id: Kind.all, name: "All", count: all.count), (id: .shiny, name: "Shiny", count: shiny.count), (id: .got, name: "Got", count: got.count)],
                       shown: kind) { kind = $0 }
                .padding(.bottom, 8)
            EventRows(events: kind == .all ? all : kind == .shiny ? shiny : got, mine: mine)
        } actions: { EmptyView() }
    }
}

/// Events below each other on an open page.
private struct EventRows: View {
    let events: [EventList.Event]
    let mine: Set<String>

    var body: some View {
        if events.isEmpty { ContentUnavailableView("No Events", systemImage: "gift") }
        ForEach(events) { e in
            PaneLink(value: FactRoute.event(e)) { EventRow(event: e, checked: mine.contains(e.id)).openRow(5) }.buttonStyle(OpenRowStyle())
        }
    }
}

/// The top of a page about one event: its Pokémon in the Pokémon's colors.
struct EventTop: View {
    let title: String
    let name: String?
    let games: [Game]
    let image: AnyView

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    if let name { Text(title).font(.headline).opacity(0.75); OpenTitle(name) } else { OpenTitle(title) }
                }
                Spacer(minLength: 0)
                image.frame(width: 104, height: 104)
            }
            WrapLayout(spacing: 6) { ForEach(games) { g in OpenChip { g.nameText } } }
        }
        .padding(.bottom, 34)
    }
}

/// The Pokémon an event is about, to open its page.
struct EventPokemonRow: View {
    let entry: PokemonEntry
    var body: some View {
        PaneLink(value: entry) {
            HStack(spacing: 12) {
                SpriteView(id: entry.id, shiny: false).frame(width: 40, height: 40)
                Text(entry.displayName).font(.headline)
                Spacer(minLength: 0)
                OpenArrow()
            }
            .openRow()
        }
        .buttonStyle(OpenRowStyle())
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
                Text(line).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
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
        let entry = Pokedex.shared.entry(event.pokemon)
        OpenPage(title: event.title, types: entry?.types ?? [eventType]) {
            EventTop(title: event.title, name: Pokedex.shared.name(event.pokemon) + (event.shiny ? " ✨" : ""), games: event.games,
                     image: AnyView(SpriteView(id: event.pokemon, shiny: event.shiny)))
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            OpenButton("Add Catch", systemImage: "plus") {
                adding = CatchRequest(pokemonID: event.pokemon, shiny: event.shiny, event: event.id)
            }
            .padding(.bottom, 10)
            if let entry { EventPokemonRow(entry: entry) }
            OpenFact("Shiny", event.shiny ? "Yes" : "No")
            if event.egg { OpenFact("Given As", "Egg") }
            if !event.levels.isEmpty && !event.egg { OpenFact("Level", event.levels.map(String.init).joined(separator: " · ")) }
            if let ball = Ball.named(event.ball) {
                OpenFact(title: "Ball") { HStack { Text(ball.name); BallImage(ball: ball).frame(width: 24, height: 24) } }
            }
            if !event.languages.isEmpty { OpenFact("Languages", event.languages.map(TrainerInfo.languageName).joined(separator: " · ")) }
            if !event.trainerIDs.isEmpty { OpenFact(title: "ID No.") { Text(event.trainerIDs.joined(separator: " · ")).textSelection(.enabled) } }
            if !event.trainers.isEmpty {
                DexHeading(title: Text("OT"))
                ForEach(event.trainers.keys.sorted(), id: \.self) { key in
                    let name = Text(event.trainers[key] ?? "").textSelection(.enabled)
                    if key == "all" { name.font(.headline).openRow() } else { OpenFact(title: TrainerInfo.languageName(key)) { name } }
                }
            }
            if !mine.isEmpty {
                DexHeading(title: Text("Your Catches"), count: mine.count)
                CatchTimeline(records: mine)
            }
        } actions: { EmptyView() }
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
        ChoicePage(title: "Event", types: pokemonID.flatMap(Pokedex.shared.entry)?.types ?? ["normal"], prompt: "Event, trainer or ID No.", search: $search) {
            if query.isEmpty { row(EventList.other) { Text("Not in the List").font(.headline) } }
            if shown.isEmpty && !query.isEmpty { ContentUnavailableView("No Events", systemImage: "gift") }
            ForEach(shown) { e in row(e.id) { EventRow(event: e) } }
        }
    }

    private func row(_ id: String, @ViewBuilder label: () -> some View) -> some View {
        ChoiceRow(on: selection == id) { selection = id; dismiss() } label: { label() }
    }
}
