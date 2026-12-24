import SwiftData
import SwiftUI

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

/// How to get it, until when, and its code to copy.
struct RunningEventView: View {
    let item: RunningEvents.Item
    @Query private var records: [CaughtRecord]
    @AppStorage(RunningEvents.dismissedKey) private var dismissed = ""
    @State private var adding: CatchRequest?
    @State private var copied = false

    var body: some View {
        let event = EventList.shared.event(item.event)
        let entry = item.pokemon.flatMap { Pokedex.shared.entry($0) }
        OpenPage(title: item.title, types: entry?.types ?? [eventType]) {
            EventTop(title: item.title, name: nil, games: item.gameList, image: AnyView(RunningEventImage(item: item)))
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if let id = item.pokemon {
                OpenButton("Add Catch", systemImage: "plus") {
                    adding = CatchRequest(pokemonID: id, shiny: item.isShiny, game: item.gameList.first, event: item.event)
                }
                .padding(.bottom, 10)
            }
            if let code = item.code {
                HStack {
                    Text("Code").font(.headline)
                    Spacer(minLength: 0)
                    Text(code).font(.title3.bold().monospaced()).textSelection(.enabled).lineLimit(1).minimumScaleFactor(0.6)
                    Button {
                        Platform.copy(code)
                        copied = true
                    } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 38, height: 38) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Copy Code")
                }
                .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
                .background(Color.box(0.09), in: .rect(cornerRadius: 14))
                .padding(.bottom, 6)
            }
            OpenFact("How", item.how)
            OpenFact("Until", item.endDay)
            if let entry { EventPokemonRow(entry: entry) }
            if let event {
                PaneLink(value: FactRoute.event(event)) {
                    HStack { Text("Details").font(.headline); Spacer(); OpenArrow() }.openRow()
                }
                .buttonStyle(OpenRowStyle())
            }
            let gone = RunningEvents.ids(dismissed).contains(item.id)
            Button(gone ? "Show on Hunts Again" : "Got It", systemImage: gone ? "arrow.uturn.backward" : "checkmark") {
                dismissed = gone ? RunningEvents.ids(dismissed).subtracting([item.id]).sorted().joined(separator: ",")
                    : RunningEvents.adding([item.id], to: dismissed)
            }
            .buttonStyle(.borderless).font(.headline).openRow()
        } actions: { EmptyView() }
        .appSheet(item: $adding) { CatchFormView(request: $0) }
    }
}

/// A running event as a card in its game's color.
struct RunningEventCard: View {
    let item: RunningEvents.Item
    var checked = false

    var body: some View {
        HStack(spacing: 14) {
            RunningEventImage(item: item).frame(width: 70, height: 70)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.75)
                Text("Until \(item.endDay)").foregroundStyle(.secondary)
                item.gameList.namesText().font(.subheadline.bold())
            }
            Spacer(minLength: 0)
            if checked { Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.green) }
        }
        .multilineTextAlignment(.leading)
        .padding(10)
        .background(Color.wash(item.gameList.first?.color ?? .white, 0.22), in: .rect(cornerRadius: 18))
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
