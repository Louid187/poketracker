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
        Section("Dex Entry") {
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

/// Every Dex entry in one language, newest game first.
struct DexEntriesView: View {
    let route: DexEntriesRoute
    @AppStorage(DexEntryLanguage.key) private var language = ""
    private let store = DexEntryStore.shared

    var body: some View {
        let entries = store.entries(route.entry.dex)
        let shown = entries?.language(DexEntryLanguage.wanted(language))
        List {
            if let entries, let shown {
                Section { ForEach(entries.rows(shown)) { DexEntryRow(row: $0).textSelection(.enabled) } }
            } else if entries == nil {
                DownloadState(failed: store.failed.contains(route.entry.dex)) { await store.load(route.entry.dex) }
            }
        }
        .themed()
        .pageTitle("Dex Entries")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let entries, let shown {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Language", selection: Binding(get: { shown }, set: { language = $0 })) {
                            ForEach(entries.languages, id: \.code) { Text($0.name).tag($0.code) }
                        }
                    } label: {
                        Label("Language", systemImage: "globe")
                    }
                }
            }
        }
        .task(id: route.entry.dex) { await store.load(route.entry.dex) }
    }
}

/// The colors of a Pokémon's types behind its whole page, strongest at the top.
struct TypeBackground: View {
    let types: [String]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let first = PokemonType.color(types.first ?? "normal"), last = PokemonType.color(types.last ?? "normal")
        ZStack {
            Color(.systemGroupedBackground)
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                ZStack {
                    LinearGradient(colors: [first, last], startPoint: .topLeading, endPoint: .bottomTrailing)
                    facet([(0, 0), (0.75, 0), (0, 0.36)], w, h).fill(.white.opacity(0.12))
                    facet([(1, 0.10), (0.30, 0.46), (1, 0.62)], w, h).fill(.black.opacity(0.10))
                    facet([(0, 0.48), (0.80, 1), (0, 1)], w, h).fill(.white.opacity(0.07))
                }
                .mask {
                    LinearGradient(colors: [.black.opacity(scheme == .dark ? 0.85 : 0.75), .black.opacity(scheme == .dark ? 0.35 : 0.3)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func facet(_ points: [(Double, Double)], _ w: Double, _ h: Double) -> Path {
        Path { p in
            p.addLines(points.map { CGPoint(x: $0.0 * w, y: $0.1 * h) })
            p.closeSubpath()
        }
    }
}
