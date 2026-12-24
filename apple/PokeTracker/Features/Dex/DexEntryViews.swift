import SwiftUI

/// A species' Dex entries, with the game of the save file it was opened from.
struct DexEntriesRoute: Hashable {
    let entry: PokemonEntry
    let game: Game?
}

private enum DexEntryLanguage {
    static let key = "dexEntryLanguage"
    /// The chosen one, or that of the Pokémon names.
    static func wanted(_ raw: String) -> String { raw.isEmpty ? PokemonNames.shared.code : raw }
}

/// The Dex entry on the Pokémon page: of the save file's game, else the newest. Opens all of them.
struct DexEntrySection: View {
    let entry: PokemonEntry
    let game: Game?
    @AppStorage(DexEntryLanguage.key) private var language = ""
    private let store = DexEntryStore.shared

    var body: some View {
        let entries = store.entries(entry.dex)
        let row = entries.flatMap { e in e.language(DexEntryLanguage.wanted(language)).flatMap { e.row($0, game: game) } }
        EntrySection("Dex Entry") {
            if let row {
                PaneLink(value: DexEntriesRoute(entry: entry, game: game)) { DexEntryRow(row: row) }
            } else if entries != nil {
                Text("No Entries").foregroundStyle(.secondary)
            } else {
                DownloadState(failed: store.failed.contains(entry.dex)) { await store.load(entry.dex) }
            }
        }
        .task(id: entry.dex) { await store.load(entry.dex) }
    }
}

struct DexEntryRow: View {
    let row: DexEntries.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(row.text)
            Self.games(row.versions).font(.caption)
        }
        .padding(.vertical, 2)
    }

    /// "Red · Blue", each in its color; Generation 1 has none in the app.
    static func games(_ versions: [String]) -> Text {
        versions.enumerated().reduce(Text(verbatim: "")) { text, v in
            let name = DexEntries.game(v.element)?.nameText ?? Text(verbatim: v.element.capitalized).foregroundStyle(.secondary)
            return v.offset == 0 ? name : text + Text(verbatim: " · ").foregroundStyle(.secondary) + name
        }
    }
}

/// Every Dex entry in one language, newest game first, each on its game's color (user, 2026-12-24: idea 3, "Game Colors").
struct DexEntriesView: View {
    let route: DexEntriesRoute
    @AppStorage(DexEntryLanguage.key) private var language = ""
    private let store = DexEntryStore.shared

    var body: some View {
        let entries = store.entries(route.entry.dex)
        let shown = entries?.language(DexEntryLanguage.wanted(language))
        OpenPage(title: route.entry.displayName, types: route.entry.types) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    OpenTitle(route.entry.displayName)
                    Text("Dex Entries").font(.headline)
                }
                Spacer()
                SpriteView(id: route.entry.id, shiny: false).frame(width: 96, height: 96)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if let entries, let shown {
                ForEach(entries.rows(shown)) { DexEntryCard(row: $0).padding(.bottom, 10) }
            } else if entries != nil {
                ContentUnavailableView("No Entries", systemImage: "text.book.closed")
            } else {
                DownloadState(failed: store.failed.contains(route.entry.dex)) { await store.load(route.entry.dex) }
            }
        } actions: {
            if let entries, let shown {
                Menu {
                    Picker("Language", selection: Binding(get: { shown }, set: { language = $0 })) {
                        ForEach(entries.languages, id: \.code) { Text($0.name).tag($0.code) }
                    }
                } label: {
                    Label("Language", systemImage: "globe")
                }
            }
        }
        .task(id: route.entry.dex) { await store.load(route.entry.dex) }
    }
}

/// One text on the colors of its games, with the box Pokémon of the newest one: the cards are sorted by it.
private struct DexEntryCard: View {
    let row: DexEntries.Row

    var body: some View {
        let games = row.versions.compactMap(DexEntries.game)
        // Of a pair such as Sword · Shield the first.
        let main = games.first { $0.generation == games.last?.generation }
        let corner = games.last == main ? games.first : games.last
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                DexEntryRow.games(row.versions).font(.headline)
                Text(row.text).textSelection(.enabled)
            }
            Spacer(minLength: 0)
            Group {
                if let main {
                    GameImage(game: main)
                } else if let id = DexEntries.boxPokemon[row.versions.first ?? ""] {
                    SpriteView(id: id, shiny: false)
                }
            }
            .frame(width: 60, height: 60)
            .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color.wash(main?.color ?? .gray, 0.22)
            CornerFill((corner?.color ?? .gray).opacity(0.16))
        }
        .clipShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

