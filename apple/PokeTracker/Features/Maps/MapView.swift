import SwiftData
import SwiftUI

/// One map to walk through: drag and zoom it, take its doors, and see where each Pokémon appears.
struct MapView: View {
    let start: String
    private let store = MapStore.shared
    var body: some View {
        if let book = store.book, book.maps[start] != nil {
            MapWalk(book: book, start: start)
        } else {
            ContentUnavailableView("Map Not Found", systemImage: "map")
        }
    }
}

private struct MapWalk: View {
    /// The maps as they were when this opened; newer ones come with the next visit.
    @State private var book: MapBook
    @State private var mapID: String
    @State private var camera = MapCamera()
    @State private var size = CGSize.zero
    /// Until it's moved by hand, the whole map stays in view.
    @State private var moved = false
    /// A door to look at once the map it's on is drawn.
    @State private var arriving: String?
    @State private var shapes: MapShapes?
    @State private var scene: MapScene?
    @State private var door: String?
    @State private var thing: GameMap.Thing?
    @State private var table: String?
    @State private var pokemon: Int?
    @State private var glow: MapGlow?
    /// The highest layer shown; nil is all.
    @State private var upTo: Double?
    /// Worked out once per map.
    @State private var levels: [GameMap.Layer] = []
    @AppStorage("mapTilted") private var tilted = false
    @AppStorage("mapGame") private var gameRaw = ""
    @AppStorage("lastGame") private var lastGameRaw = ""
    @Query private var records: [CaughtRecord]
    private let encounters = EncounterStore.shared

    init(book: MapBook, start: String) { _book = State(initialValue: book); _mapID = State(initialValue: start) }

    private var map: GameMap { book.maps[mapID]! }
    private var games: [Game] { book.games(map.folder) }
    private var game: Game? { [gameRaw, lastGameRaw].compactMap(Game.init(rawValue:)).first(where: games.contains) ?? games.first }
    private struct Setup: Equatable { let map: String, game: Game?, ready: Bool }
    private struct Sight: Equatable { let map: String, game: Game?, upTo: Double? }

    var body: some View {
        let map = map, game = game, ready = game.map { encounters.files[$0] != nil } ?? false
        VStack(spacing: 0) {
            canvas(map)
            panel(map)
        }
        .background { Color.page.ignoresSafeArea() }
        .foregroundStyle(Color.ink)
        .look(.dark)
        .pageTitle(book.name(map))
        .navigationBarTitleDisplayMode(.inline)
        .tabBarHidden()
        .toolbar {
            if levels.count > 1 { levelMenu }
            Button("Whole Map", systemImage: "arrow.up.left.and.arrow.down.right") {
                camera.turn = camera.turn.remainder(dividingBy: 2 * .pi)
                withAnimation(.snappy) { camera.turn = 0; fit() }
            }
            Button(tilted ? "Flat" : "Tilted", systemImage: tilted ? "view.2d" : "view.3d") {
                // The short way round.
                camera.turn = camera.turn.remainder(dividingBy: 2 * .pi)
                tilted.toggle()
                withAnimation(.smooth(duration: 0.45)) { if moved { camera.tilt = tilted ? 1 : 0 } else { fit() } }
            }
        }
        // What is on a hidden level can't stay chosen.
        .onChange(of: upTo) { if upTo != nil { door = nil; thing = nil } }
        .task(id: Setup(map: mapID, game: game, ready: ready)) {
            if let game { _ = encounters.file(game) }
            levels = map.levels
            shapes = MapShapes(map, game: game, file: game.flatMap { encounters.files[$0] })
            if !(shapes!.tables.tables.contains { $0.id == table }) { choose(shapes!.tables.tables.first?.id) } else { light() }
            if let game { await encounters.load(game) }
        }
        .task(id: Sight(map: mapID, game: game, upTo: upTo)) {
            let made = await MapScene.make(map, game: game, leads: book.leads(map), upTo: upTo)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { scene = made } }
        }
    }

    // MARK: The map

    private func canvas(_ map: GameMap) -> some View {
        ZStack {
            if let shapes, let scene, size != .zero {
                MapPicture(map: map, shapes: shapes, scene: scene, camera: camera, upTo: upTo, glow: glow,
                           chosen: map.doors.first { $0.id == door }.map { .init(spot: $0.spot, layer: $0.layer) } ?? thing.map { .init(spot: $0.spot, layer: $0.layer) }, signs: signs(map))
                    .id(map.id)
                    .transition(.opacity)
            }
            MapTouch(
                pan: { d in moved = true; camera.pan(d, in: map) },
                fling: { d in withAnimation(.easeOut(duration: 0.5)) { camera.pan(d, in: map) } },
                zoom: { k, p in moved = true; camera.zoom(k, at: p, size) },
                rotate: { by, p in
                    guard tilted else { return }
                    moved = true; camera.rotate(by, at: p, size)
                },
                tap: { tap($0, map) },
                doubleTap: { p in moved = true; withAnimation(.snappy) { camera.zoom(2, at: p, size) } })
        }
        .clipped()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { new in
            size = new
            if arriving != nil { arrive() } else if !moved { fit() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Map of \(book.name(map))")
        .accessibilityActions {
            ForEach(map.doors) { d in if let end = book.other(d) { Button("Go to \(book.name(end.map, from: map))") { go(d) } } }
        }
        .overlay(alignment: .bottomTrailing) {
            if tilted {
                Button("Rotate", systemImage: "rotate.right") {
                    withAnimation(.smooth(duration: 0.45)) { camera.quarter(); if !moved { fit() } }
                }
                .labelStyle(.iconOnly).font(.title3.weight(.semibold))
                .frame(width: 44, height: 44).background(Color.box(0.16), in: .circle).background(Color.page.opacity(0.75), in: .circle).contentShape(.circle)
                .buttonStyle(.plain)
                .padding(.trailing, 16).padding(.bottom, 8)
                .transition(.opacity)
            }
        }
    }

    private func fit() { moved = false; camera.tilt = tilted ? 1 : 0; camera.fit(map, size) }

    private func signs(_ map: GameMap) -> [String: String] {
        Dictionary(uniqueKeysWithValues: map.doors.compactMap { d in book.other(d).flatMap { $0.map.id == map.id ? nil : (d.id, book.name($0.map, from: map)) } })
    }

    private var levelMenu: some View {
        Menu("Levels", systemImage: "square.3.layers.3d") {
            Picker("Levels", selection: $upTo) {
                Text("All").tag(Double?.none)
                // The top one is the same as all.
                ForEach(levels.dropFirst(), id: \.id) { Text($0.name).tag(Double?.some(Double($0.height))) }
            }
        }
    }

    private func tap(_ p: CGPoint, _ map: GameMap) {
        guard let shapes else { return }
        let layers = shapes.layers.filter { $0.height <= upTo ?? .infinity }
        func far(_ s: MapSpot, _ h: Double) -> Double {
            let m = camera.point(Double(s.x) + 0.5, Double(s.y) + 0.5, h, size)
            return hypot(m.x - p.x, m.y - p.y)
        }
        // A finger needs more room than a small map gives.
        let reach = max(22, camera.scale * 0.6)
        let doors = map.doors.compactMap { d in layers.first { $0.id == d.layer }.map { (d, far(d.spot, $0.height)) } }.filter { $0.1 < reach }
        let things = layers.flatMap { l in l.things.map { ($0, far($0.spot, l.height)) } }.filter { $0.1 < max(16, camera.scale * 0.6) }
        let near = doors.min { $0.1 < $1.1 }, other = things.min { $0.1 < $1.1 }
        withAnimation(.snappy) {
            if let near, near.1 <= other?.1 ?? .infinity {
                // The second tap goes through.
                if door == near.0.id, book.other(near.0) != nil { go(near.0) } else { door = near.0.id; thing = nil }
            } else if let other {
                thing = other.0 == thing ? nil : other.0; door = nil
            } else {
                door = nil; thing = nil
                // The ground says which Pokémon are shown.
                for l in layers.reversed() {
                    let q = camera.place(p, l.height, size), s = MapSpot(x: Int(q.x.rounded(.down)), y: Int(q.y.rounded(.down)))
                    let here = shapes.tables.tables.filter { $0.spots[l.id]?.contains(s) ?? false }
                    if !here.isEmpty {
                        if !here.contains(where: { $0.id == table }) { choose(here[0].id) }
                        break
                    }
                }
            }
        }
    }

    private func go(_ d: GameMap.Door) {
        guard let end = book.other(d) else { return }
        door = end.door.id; thing = nil; upTo = nil
        arriving = end.door.id
        if end.map.id != mapID { glow = nil; shapes = nil; scene = nil; table = nil; pokemon = nil; mapID = end.map.id }
        arrive()
    }
    /// The whole map if it's small, else close to the door.
    private func arrive() {
        guard let end = map.doors.first(where: { $0.id == arriving }), size != .zero else { return }
        arriving = nil
        fit()
        if camera.scale < 14 { 
            camera.scale = 14
            // Doors are mostly at a border: a little towards the middle shows more of the map.
            func near(_ at: Int, _ length: Int) -> Double { let a = Double(at) + 0.5, d = Double(length) / 2 - a; return a + min(max(d, -8), 8) }
            camera.center = CGPoint(x: near(end.x, map.width), y: near(end.y, map.depth))
            moved = true
        }
    }

    // MARK: Pokémon

    private func choose(_ id: String?) { table = id; pokemon = nil; light() }
    private func light() {
        guard let t = shapes?.tables.tables.first(where: { $0.id == table }), let pokemon else { glow = nil; return }
        glow = MapGlow(key: "\(mapID)|\(t.id)|\(pokemon)", spots: t.spots(of: pokemon), map: map)
    }

    @ViewBuilder private func panel(_ map: GameMap) -> some View {
        let tables = shapes?.tables.tables ?? []
        VStack(alignment: .leading, spacing: 10) {
            if let d = map.doors.first(where: { $0.id == door }) {
                doorCard(d, map)
            } else if let thing {
                thingCard(thing)
            }
            if let game, let shown = tables.first(where: { $0.id == table }) {
                HStack(spacing: 10) {
                    OpenChoice(options: tables.map { (id: $0.id, name: $0.area.isEmpty ? $0.name : "\($0.name) · \($0.area)", count: nil) }, shown: shown.id) { id in withAnimation(.snappy) { choose(id) } }
                        // Not under the game.
                        .clipped()
                    if games.count > 1 { gameMenu(game) }
                }
                strip(shown)
            } else if let game, encounters.files[game] == nil, map.place != nil || map.things.contains(where: { $0.entry != nil }) {
                DownloadState(failed: encounters.failed.contains(game)) { await encounters.load(game) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func gameMenu(_ game: Game) -> some View {
        Menu {
            Picker("Game", selection: Binding(get: { game }, set: { gameRaw = $0.rawValue })) { ForEach(games) { Text($0.name).tag($0) } }.pickerStyle(.inline)
        } label: {
            OpenChip { HStack(spacing: 5) { game.nameText; Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).foregroundStyle(.secondary) } }
        }
        .buttonStyle(.plain).fixedSize()
        .accessibilityLabel("Game").accessibilityValue(game.name)
    }

    @ViewBuilder private func strip(_ t: MapWild.Table) -> some View {
        let owned = PlaceOwned(records: records, profile: nil)
        if let row = t.rows.first(where: { $0.pokemonID == pokemon }), let entry = Pokedex.shared.entry(row.pokemonID) {
            PaneLink(value: entry) {
                HStack(spacing: 8) {
                    Text(Pokedex.shared.name(row.pokemonID)).font(.headline)
                    Text(([row.levels] + row.needs.flatMap(\.needs).map(\.text)).filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    OpenArrow()
                }
                .lineLimit(1).minimumScaleFactor(0.7).frame(minHeight: 30).contentShape(.rect)
            }
            .buttonStyle(OpenRowStyle())
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(t.rows) { row in
                    let on = row.pokemonID == pokemon, mark = owned.mark(row.pokemonID)
                    Button { withAnimation(.snappy) { pokemon = on ? nil : row.pokemonID; light() } } label: {
                        VStack(spacing: 2) {
                            SpriteView(id: row.pokemonID, shiny: false).frame(width: 52, height: 46)
                            HStack(spacing: 3) {
                                Text(row.rates.first?.text ?? row.levels).font(.caption.bold().monospacedDigit())
                                OwnedMarks(mark: mark).font(.caption2)
                            }
                        }
                        .lineLimit(1)
                        .padding(.horizontal, 8).padding(.vertical, 7)
                        .frame(minWidth: 72)
                        .background(Color.box(on ? 0.2 : 0.09), in: .rect(cornerRadius: 14))
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
                    }
                    .buttonStyle(OpenRowStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel([Pokedex.shared.name(row.pokemonID), row.rates.first?.text ?? "", mark.caught ? "Caught" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        .scrollClipDisabled()
    }

    // MARK: What was tapped

    private func doorCard(_ d: GameMap.Door, _ map: GameMap) -> some View {
        let end = book.other(d)
        return card(symbol: d.symbol, color: .white, title: end.map { book.name($0.map, from: map) } ?? "Leads Nowhere Yet", detail: d.isEdge ? "Way Out" : d.kind) {
            if end != nil {
                Button { withAnimation(.snappy) { go(d) } } label: {
                    Text("Go").font(.headline).foregroundStyle(.black).padding(.horizontal, 22).frame(minHeight: 40).background(Color.chosen, in: .capsule)
                }
                .buttonStyle(OpenRowStyle())
            }
        }
    }

    @ViewBuilder private func thingCard(_ t: GameMap.Thing) -> some View {
        let kind = MapKind.of(t.kind)
        if let id = t.entry?.p, let entry = Pokedex.shared.entry(id) {
            PaneLink(value: entry) {
                card(symbol: kind.symbol, color: Color(map: kind.color), title: Pokedex.shared.name(id), detail: kind.name) {
                    SpriteView(id: id, shiny: false).frame(width: 44, height: 44)
                    OpenArrow()
                }
            }
            .buttonStyle(OpenRowStyle())
        } else {
            card(symbol: kind.symbol, color: Color(map: kind.color), title: t.name ?? kind.name, detail: t.name == nil ? nil : kind.name) { EmptyView() }
        }
    }

    private func card(symbol: String, color: Color, title: String, detail: String?, @ViewBuilder _ end: () -> some View) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(.black.opacity(0.8))
                .frame(width: 38, height: 38).background(color, in: .rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            end()
        }
        .padding(10)
        .background(Color.box(0.12), in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
    }
}
