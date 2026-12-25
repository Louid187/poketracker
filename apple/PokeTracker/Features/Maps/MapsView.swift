import SwiftUI

/// The maps, one entry per game.
struct MapsView: View {
    private let store = MapStore.shared

    var body: some View {
        OpenPage(title: "Maps", types: [DexTool.maps.type]) {
            OpenTitle("Maps").padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            if let book = store.book {
                ForEach(book.starts, id: \.folder.id) { s in
                    PaneLink(value: FactRoute.mapFolder(s.folder.id)) { row(book, s.folder, s.games) }.buttonStyle(OpenRowStyle())
                }
                // Maps outside of any folder.
                MapTiles(book: book, maps: book.maps(in: nil), folders: [])
            } else {
                DownloadState(failed: store.failed) { await store.load() }.frame(maxWidth: .infinity, minHeight: 120)
            }
        } actions: { EmptyView() }
        .task { await store.load() }
    }

    private func row(_ book: MapBook, _ folder: MapFolder, _ games: [Game]) -> some View {
        let regions = book.regions(folder)
        return HStack(spacing: 14) {
            HStack(spacing: 4) { ForEach(games.prefix(2)) { GameImage(game: $0).frame(width: 40, height: 40) } }.frame(width: 84)
            VStack(alignment: .leading, spacing: 3) {
                (games.isEmpty ? Text(folder.name) : games.namesText()).font(.headline)
                if regions.map(\.id) != [folder.id] { Text(regions.map(\.name).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            OpenArrow()
        }
        .padding(.vertical, 9)
    }
}

/// A game with its regions, or a place with several maps.
struct MapFolderView: View {
    let id: String
    var body: some View {
        if let book = MapStore.shared.book, let folder = book.folders[id] {
            if folder.parent.flatMap({ book.folders[$0] }) == nil { MapGamePage(book: book, folder: folder) } else { MapPlacePage(book: book, folder: folder) }
        }
    }
}

/// The parts of a region's list.
enum MapGroup: String, CaseIterable, Identifiable {
    case towns = "Towns and Cities", routes = "Routes", places = "Places"
    var id: String { rawValue }
    static func of(_ name: String) -> MapGroup {
        if name.contains(/^(Sea )?Route [0-9]+/) { return .routes }
        return [" Town", " City", " Village", " Island"].contains { name.hasSuffix($0) } ? .towns : .places
    }
}

private struct MapGamePage: View {
    let book: MapBook, folder: MapFolder
    @State private var region: String?
    @State private var search = ""
    @FocusState private var searching: Bool

    var body: some View {
        let regions = book.regions(folder), games = book.games(folder.id)
        let shown = regions.first { $0.id == region } ?? regions.first
        OpenPage(title: "Maps", types: [DexTool.maps.type], find: { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle("Maps")
                OpenChip { games.isEmpty ? Text(folder.name) : games.namesText() }
                OpenSearch(prompt: "Place", text: $search, type: DexTool.maps.type, focus: $searching)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            if !search.isEmpty {
                // In all regions of the game.
                let found = book.all(in: folder.id).filter { book.name($0).matchesSearch(search) }
                if found.isEmpty { ContentUnavailableView("No Maps", systemImage: "map") }
                MapTiles(book: book, maps: found, folders: [], full: true)
            } else if let shown {
                if regions.count > 1 { OpenSegments(options: regions.map { (id: $0.id, name: $0.name) }, shown: Binding(get: { shown.id }, set: { region = $0 })) }
                let maps = book.maps(in: shown.id), folders = book.folders(in: shown.id).filter { !book.all(in: $0.id).isEmpty }
                ForEach(MapGroup.allCases) { group in
                    let maps = maps.filter { MapGroup.of($0.name) == group }, folders = folders.filter { MapGroup.of($0.name) == group }
                    if !maps.isEmpty || !folders.isEmpty {
                        DexHeading(title: Text(group.rawValue))
                        MapTiles(book: book, maps: maps, folders: folders)
                    }
                }
            }
        } actions: { EmptyView() }
        .keyboardDismissable()
    }
}

private struct MapPlacePage: View {
    let book: MapBook, folder: MapFolder
    var body: some View {
        OpenPage(title: folder.name, types: [DexTool.maps.type]) {
            OpenTitle(folder.name).padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            MapTiles(book: book, maps: book.maps(in: folder.id), folders: book.folders(in: folder.id).filter { !book.all(in: $0.id).isEmpty })
        } actions: { EmptyView() }
    }
}

private struct MapTiles: View {
    let book: MapBook, maps: [GameMap], folders: [MapFolder]
    /// With the building or cave a map is in.
    var full = false

    private enum Item: Identifiable {
        case map(GameMap), folder(MapFolder)
        var id: String { switch self { case .map(let m): m.id; case .folder(let f): f.id } }
        var name: String { switch self { case .map(let m): m.name; case .folder(let f): f.name } }
    }
    var body: some View {
        // Both in one order; the maps keep theirs among themselves.
        let items = folders.isEmpty ? maps.map(Item.map) : (maps.map(Item.map) + folders.map(Item.folder)).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
            ForEach(items) { item in
                switch item {
                case .map(let m):
                    PaneLink(value: FactRoute.map(m.id)) { MapTile(name: full ? book.name(m) : m.name, count: nil, map: m) }.buttonStyle(OpenRowStyle())
                case .folder(let f):
                    let all = book.all(in: f.id)
                    PaneLink(value: FactRoute.mapFolder(f.id)) { MapTile(name: f.name, count: all.count, map: all.max { $0.width * $0.depth < $1.width * $1.depth }) }.buttonStyle(OpenRowStyle())
                }
            }
        }
    }
}

private struct MapTile: View {
    let name: String, count: Int?, map: GameMap?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group { if let map { MapThumbnail(map: map) } else { Color.clear } }.frame(height: 96)
            HStack(spacing: 6) {
                Text(name).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if let count { Label("\(count)", systemImage: "square.stack.3d.up.fill").labelStyle(.titleAndIcon).font(.caption.bold().monospacedDigit()).opacity(0.7) }
            }
        }
        .foregroundStyle(Color.ink)
        .padding(10)
        .background(Color.box(0.09), in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count.map { "\(name), \($0) maps" } ?? name)
        .accessibilityAddTraits(.isButton)
    }
}
