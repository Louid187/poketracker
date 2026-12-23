import SwiftData
import SwiftUI

struct RunningEventRow: View {
    let item: RunningEvents.Item
    var checked = false

    var body: some View {
        HStack(spacing: 12) {
            RunningEventImage(item: item).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                Text("Until \(item.endDay)").font(.subheadline).foregroundStyle(.secondary)
                item.gameList.namesText().font(.caption)
            }
            Spacer(minLength: 0)
            if checked { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct RunningEventImage: View {
    let item: RunningEvents.Item
    var body: some View {
        if let id = item.pokemon {
            SpriteView(id: id, shiny: item.isShiny)
        } else {
            Image(systemName: "gift.fill").resizable().scaledToFit().padding(8).foregroundStyle(.tint)
        }
    }
}

/// The running event that ends first, on Hunts. Dismissing it shows the next one.
struct RunningEventSection: View {
    let records: [CaughtRecord]
    let games: Set<Game>
    @AppStorage(RunningEvents.dismissedKey) private var dismissed = ""
    @AppStorage(EventReminder.key) private var reminders = false

    var body: some View {
        let open = RunningEvents.shared.open(games: games, got: RunningEvents.shared.got(records), dismissed: RunningEvents.ids(dismissed))
        Group {
            if let item = open.first {
                Section(open.count > 1 ? "Events (\(open.count))" : "Events") {
                    HStack(spacing: 8) {
                        PaneLink(value: item) { RunningEventRow(item: item) }
                        Button { dismiss([item.id]) } label: {
                            Image(systemName: "xmark").foregroundStyle(.secondary).frame(width: 32, height: 32).contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Dismiss")
                    }
                    .contextMenu {
                        Button("Dismiss", systemImage: "xmark") { dismiss([item.id]) }
                        if open.count > 1 { Button("Dismiss All", systemImage: "xmark.circle") { dismiss(open.map(\.id)) } }
                    }
                }
            }
        }
        .task(id: "\(reminders) \(open.map(\.id))") { await EventReminder.update(open, on: reminders) }
    }

    private func dismiss(_ ids: [String]) {
        withAnimation { dismissed = RunningEvents.adding(ids, to: dismissed) }
    }
}

/// How to get it, until when, and its code to copy.
struct RunningEventView: View {
    let item: RunningEvents.Item
    @Query private var records: [CaughtRecord]
    @AppStorage(RunningEvents.dismissedKey) private var dismissed = ""
    @State private var adding: CatchRequest?
    @State private var copied = false

    var body: some View {
        let event = EventList.shared.event(item.event)
        List {
            Section {
                VStack(spacing: 8) {
                    RunningEventImage(item: item).frame(width: 140, height: 140)
                    item.gameList.namesText().font(.headline).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            Section {
                LabeledContent("How", value: item.how)
                if let code = item.code {
                    LabeledContent("Code") {
                        HStack {
                            Text(code).monospaced().textSelection(.enabled)
                            Button {
                                Platform.copy(code)
                                copied = true
                            } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Copy Code")
                        }
                    }
                }
                LabeledContent("Until", value: item.endDay)
            }
            Section {
                if let id = item.pokemon {
                    Button("Add Catch", systemImage: "plus") {
                        adding = CatchRequest(pokemonID: id, shiny: item.isShiny, game: item.gameList.first, event: item.event)
                    }
                    if let e = Pokedex.shared.entry(id) { PaneLink(value: e) { LabeledContent("Pokémon", value: e.displayName) } }
                }
                if let event { PaneLink(value: FactRoute.event(event)) { Text("Details") } }
                let gone = RunningEvents.ids(dismissed).contains(item.id)
                Button(gone ? "Show on Hunts Again" : "Got It", systemImage: gone ? "arrow.uturn.backward" : "checkmark") {
                    dismissed = gone ? RunningEvents.ids(dismissed).subtracting([item.id]).sorted().joined(separator: ",")
                        : RunningEvents.adding([item.id], to: dismissed)
                }
            }
        }
        .themed()
        .pageTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
        .appSheet(item: $adding) { CatchFormView(request: $0) }
    }
}
