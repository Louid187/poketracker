import SwiftUI

/// Where the map is seen from. `tilt` 0 is flat from above, 1 is turned and tilted.
struct MapCamera: Equatable {
    var tilt = 0.0, scale = 20.0
    /// How far the tilted view is turned by hand; flat, north stays up.
    var turn = 0.0
    var center = CGPoint(x: 12, y: 12)

    static let scales = 2.0...80.0
    private func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * tilt }
    private var angle: Double { mix(0, .pi / 4 + turn) }
    private var pitch: Double { mix(1, 0.56) }
    var rise: Double { mix(0, 0.88) }

    private func flat(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * cos(angle) - y * sin(angle), y: (x * sin(angle) + y * cos(angle)) * pitch) }
    func point(_ x: Double, _ y: Double, _ h: Double, _ size: CGSize) -> CGPoint {
        let p = flat(x, y), c = flat(center.x, center.y)
        return CGPoint(x: (p.x - c.x) * scale + size.width / 2, y: (p.y - c.y - h * rise) * scale + size.height / 2)
    }
    /// The place at height `h` under a point on screen.
    func place(_ p: CGPoint, _ h: Double, _ size: CGSize) -> CGPoint {
        let c = flat(center.x, center.y)
        let u = (p.x - size.width / 2) / scale + c.x, v = ((p.y - size.height / 2) / scale + c.y + h * rise) / pitch
        return CGPoint(x: u * cos(angle) + v * sin(angle), y: v * cos(angle) - u * sin(angle))
    }
    /// From the map's spots at height `h` to the screen.
    func transform(_ h: Double, _ size: CGSize) -> CGAffineTransform {
        let o = point(0, 0, h, size), x = point(1, 0, h, size), y = point(0, 1, h, size)
        return CGAffineTransform(a: x.x - o.x, b: x.y - o.y, c: y.x - o.x, d: y.y - o.y, tx: o.x, ty: o.y)
    }
    mutating func pan(_ d: CGSize, in map: GameMap) {
        let u = d.width / scale, v = d.height / scale / pitch
        center.x -= u * cos(angle) + v * sin(angle); center.y -= v * cos(angle) - u * sin(angle)
        // The middle of the screen stays on the map.
        center.x = min(max(center.x, 0), Double(map.width)); center.y = min(max(center.y, 0), Double(map.depth))
    }
    mutating func zoom(_ k: Double, at p: CGPoint, _ size: CGSize) {
        let old = place(p, 0, size)
        scale = min(max(scale * k, Self.scales.lowerBound), Self.scales.upperBound)
        let new = place(p, 0, size)
        center.x += old.x - new.x; center.y += old.y - new.y
    }
    /// Turns around the place under a point on screen.
    mutating func rotate(_ by: Double, at p: CGPoint, _ size: CGSize) {
        let old = place(p, 0, size)
        turn += by
        let new = place(p, 0, size)
        center.x += old.x - new.x; center.y += old.y - new.y
    }
    /// The next quarter turn.
    mutating func quarter() { turn = ((turn / (.pi / 2) + 0.05).rounded(.down) + 1) * .pi / 2 }
    /// Towards the one who looks, for what is in front of what.
    var sight: SIMD3<Float> { SIMD3(Float(sin(angle) * rise), Float(cos(angle) * rise), Float(pitch)) }
    /// Shows the whole map.
    mutating func fit(_ map: GameMap, _ size: CGSize, margin: Double = 24) {
        guard size.width > 2 * margin, size.height > 2 * margin else { return }
        center = CGPoint(x: Double(map.width) / 2, y: Double(map.depth) / 2); scale = 1
        let heights = map.layers.map { Double($0.height) }
        var box = CGRect.null
        for x in [0, Double(map.width)] { for y in [0, Double(map.depth)] { for h in [(heights.min() ?? 0) - 1, heights.max() ?? 0] {
            box = box.union(CGRect(origin: point(x, y, h, .zero), size: .zero))
        } } }
        scale = min(max(min((size.width - 2 * margin) / max(box.width, 1), (size.height - 2 * margin) / max(box.height, 1)), Self.scales.lowerBound), 44)
    }
}

/// What is on a map besides the landscape. Made once per map and game.
final class MapShapes {
    struct Layer {
        let id: String, height: Double
        /// Things that can be tapped, blocks before marks.
        let things: [GameMap.Thing]
    }
    let layers: [Layer]
    let tables: MapWild

    init(_ map: GameMap, game: Game?, file: EncounterFile?) {
        tables = if let game, let file { MapWild(map, game: game, file: file) } else { MapWild() }
        layers = map.layers.filter { !$0.hidden }.sorted { $0.height < $1.height }.map { layer in
            let things = map.things.filter { t in
                t.layer == layer.id && t.x >= 0 && t.y >= 0 && t.x < map.width && t.y < map.depth && (game == nil || t.only?.contains(game!.rawValue) ?? true) && MapKind.of(t.kind).look != .scenery
            }
            return Layer(id: layer.id, height: Double(layer.height), things: things.filter { MapKind.of($0.kind).look == .block } + things.filter { MapKind.of($0.kind).look == .mark })
        }
    }

    /// The border around spots.
    static func rim(_ spots: Set<MapSpot>) -> Path {
        var p = Path()
        func line(_ x: Int, _ y: Int, _ x2: Int, _ y2: Int) { p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x2, y: y2)) }
        for s in spots {
            if !spots.contains(.init(x: s.x, y: s.y - 1)) { line(s.x, s.y, s.x + 1, s.y) }
            if !spots.contains(.init(x: s.x, y: s.y + 1)) { line(s.x, s.y + 1, s.x + 1, s.y + 1) }
            if !spots.contains(.init(x: s.x - 1, y: s.y)) { line(s.x, s.y, s.x, s.y + 1) }
            if !spots.contains(.init(x: s.x + 1, y: s.y)) { line(s.x + 1, s.y, s.x + 1, s.y + 1) }
        }
        return p
    }
}

extension Color {
    init(map hex: UInt32) { self.init(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}

/// Lit spots, ready to draw; everything else goes dark.
struct MapGlow: Equatable {
    let key: String
    /// 1 for every lit spot, row by row.
    let lit: [UInt8]
    fileprivate let rims: [String: Path]
    init(key: String, spots: [String: Set<MapSpot>], map: GameMap) {
        self.key = key
        rims = spots.mapValues(MapShapes.rim)
        var lit = [UInt8](repeating: 0, count: map.width * map.depth)
        for s in spots.values.joined() where s.x >= 0 && s.y >= 0 && s.x < map.width && s.y < map.depth { lit[s.y * map.width + s.x] = 1 }
        self.lit = lit
    }
    static func == (a: Self, b: Self) -> Bool { a.key == b.key }
}

/// The landscape of a map with its symbols, doors and names on top.
struct MapPicture: View, Animatable {
    let map: GameMap, shapes: MapShapes, scene: MapScene
    var camera: MapCamera
    /// Layers above this one aren't shown.
    var upTo: Double?
    var glow: MapGlow?
    var chosen: Mark?
    struct Mark { let spot: MapSpot, layer: String }
    /// Where a door leads, by its id.
    var signs: [String: String] = [:]

    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<AnimatablePair<Double, Double>, Double>> {
        get { .init(.init(camera.tilt, camera.scale), .init(.init(camera.center.x, camera.center.y), camera.turn)) }
        set {
            camera.tilt = newValue.first.first; camera.scale = newValue.first.second
            camera.center = CGPoint(x: newValue.second.first.first, y: newValue.second.first.second)
            camera.turn = newValue.second.second
        }
    }

    var body: some View {
        ZStack {
            MapGround(scene: scene, camera: camera, glow: glow)
            symbols
        }
    }

    private var symbols: some View {
        Canvas(rendersAsynchronously: false) { g, size in
            let scale = camera.scale, view = CGRect(origin: .zero, size: size).insetBy(dx: -scale, dy: -scale)
            var symbols: [String: GraphicsContext.ResolvedImage] = [:]
            func symbol(_ name: String, at m: CGPoint, _ side: Double) {
                let image = symbols[name] ?? {
                    var i = g.resolve(Image(systemName: name)); i.shading = .color(.black.opacity(0.78)); symbols[name] = i; return i
                }()
                let k = side / max(image.size.width, image.size.height, 1), w = image.size.width * k, h = image.size.height * k
                g.draw(image, in: CGRect(x: m.x - w / 2, y: m.y - h / 2, width: w, height: h))
            }
            let shown = shapes.layers.filter { $0.height <= upTo ?? .infinity }
            for layer in shown {
                if let rim = glow?.rims[layer.id] { g.stroke(rim.applying(camera.transform(layer.height, size)), with: .color(.yellow.opacity(0.8)), style: .init(lineWidth: 1.5, lineCap: .round)) }
                var on = g
                if glow != nil { on.opacity = 0.45 }
                things(on, layer, view, size, symbol)
            }
            // Names under the badges of all doors, so none is covered by a badge.
            let doors = map.doors.compactMap { d -> (GameMap.Door, CGPoint)? in
                guard let layer = shown.first(where: { $0.id == d.layer }) else { return nil }
                let m = camera.point(Double(d.x) + 0.5, Double(d.y) + 0.5, layer.height, size)
                return view.contains(m) ? (d, m) : nil
            }
            let r = min(max(scale * 0.5, 7), 15)
            for (d, m) in doors {
                let inside = d.to.map { to in map.doors.contains { $0.id == to } } ?? false
                let color = inside ? Self.pairs[d.letter.unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) } % Self.pairs.count] : .white
                let shape = Path(roundedRect: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r), cornerRadius: r * 0.45)
                g.fill(shape, with: .color(color)); g.stroke(shape, with: .color(.black.opacity(0.7)), lineWidth: 1)
                // Two ends on the same map share a letter.
                if inside { g.draw(Text(d.letter).font(.system(size: r * 1.15, weight: .black)).foregroundStyle(.black), at: m) } else { symbol(d.symbol, at: m, r * 1.25) }
            }
            var taken: [CGRect] = []
            for (d, m) in doors.sorted(by: { $0.0.isEdge && !$1.0.isEdge }) where d.isEdge || scale > 15 {
                guard let name = signs[d.id] else { continue }
                let text = g.resolve(Text(name).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)), s = text.measure(in: CGSize(width: 170, height: 40))
                // Above the badge at the lower border, else below; never out of view.
                let below = m.y + r + 3 + s.height < size.height - 4
                var box = CGRect(x: m.x - s.width / 2 - 5, y: below ? m.y + r + 2 : m.y - r - 4 - s.height, width: s.width + 10, height: s.height + 3)
                box.origin.x = min(max(box.origin.x, 4), max(size.width - box.width - 4, 4))
                guard !taken.contains(where: { $0.intersects(box) }) else { continue }
                taken.append(box)
                g.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(.black.opacity(0.72)))
                g.draw(text, at: CGPoint(x: box.midX, y: box.midY))
            }
            if let chosen, let layer = shown.first(where: { $0.id == chosen.layer }) {
                let m = camera.point(Double(chosen.spot.x) + 0.5, Double(chosen.spot.y) + 0.5, layer.height, size), k = max(scale * 0.62, r + 4)
                let ring = Path(roundedRect: CGRect(x: m.x - k, y: m.y - k, width: 2 * k, height: 2 * k), cornerRadius: k * 0.5)
                g.stroke(ring, with: .color(.black.opacity(0.6)), lineWidth: 5); g.stroke(ring, with: .color(.white), lineWidth: 3)
            }
        }
    }
    private static let pairs = [0xFF7A5C, 0xFFD23F, 0x5BD6F0, 0x7BE07B, 0xC79BFF, 0xFF9F45, 0xFF8AC2].map { Color(map: $0) }

    /// An arrow that lies on the ground.
    private func arrow(_ g: GraphicsContext, _ thing: GameMap.Thing, _ side: MapSide, _ t: CGAffineTransform, _ strength: Double) {
        let c = (x: Double(thing.x) + 0.5, y: Double(thing.y) + 0.5), s = (x: Double(side.step.x), y: Double(side.step.y))
        var arrow = Path()
        arrow.addLines([CGPoint(x: c.x + s.x * 0.3, y: c.y + s.y * 0.3), CGPoint(x: c.x - s.x * 0.18 + s.y * 0.28, y: c.y - s.y * 0.18 + s.x * 0.28),
                        CGPoint(x: c.x - s.x * 0.18 - s.y * 0.28, y: c.y - s.y * 0.18 - s.x * 0.28)])
        arrow.closeSubpath()
        g.fill(arrow.applying(t), with: .color(.black.opacity(strength)))
    }

    private func things(_ g: GraphicsContext, _ layer: MapShapes.Layer, _ view: CGRect, _ size: CGSize, _ symbol: (String, CGPoint, Double) -> Void) {
        let scale = camera.scale, t = camera.transform(layer.height, size)
        for thing in layer.things {
            let kind = MapKind.of(thing.kind), m = camera.point(Double(thing.x) + 0.5, Double(thing.y) + 0.5, layer.height, size)
            guard view.contains(m) else { continue }
            let color = Color(map: kind.color)
            // What stands there as a model needs no symbol; from above, people and signs keep theirs.
            var g = g
            if MapLand.models.contains(thing.kind) {
                if kind.look == .mark { g.opacity *= max(0, 1 - camera.tilt * 1.6) } else if thing.kind != "ledge" { continue }
                if g.opacity <= 0.01 { continue }
            }
            if thing.kind == "ledge" {
                // Only the way it drops.
                if scale > 9, let f = thing.faces?.first { arrow(g, thing, f, camera.transform(layer.height + 0.22, size), 0.28) }
            } else if kind.look == .mark {
                let r = max(scale * 0.42, 3), dot = Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r))
                g.fill(dot, with: .color(color)); g.stroke(dot, with: .color(.black.opacity(0.5)), lineWidth: 1)
                if scale > 11 {
                    symbol(kind.symbol, m, scale * 0.5)
                    // A small beak on the side they look to.
                    for f in thing.faces ?? [] {
                        let c = (x: Double(thing.x) + 0.5, y: Double(thing.y) + 0.5), s = (x: Double(f.step.x), y: Double(f.step.y))
                        var beak = Path()
                        beak.addLines([CGPoint(x: c.x + s.x * 0.66, y: c.y + s.y * 0.66), CGPoint(x: c.x + s.x * 0.44 + s.y * 0.17, y: c.y + s.y * 0.44 + s.x * 0.17),
                                       CGPoint(x: c.x + s.x * 0.44 - s.y * 0.17, y: c.y + s.y * 0.44 - s.x * 0.17)])
                        beak.closeSubpath()
                        g.fill(beak.applying(t), with: .color(.white))
                    }
                }
            } else {
                let square = Path(CGRect(x: thing.x, y: thing.y, width: 1, height: 1)).applying(t)
                g.fill(square, with: .color(color))
                guard scale > 9 else { continue }
                if let f = thing.faces?.first {
                    arrow(g, thing, f, t, 0.6)
                } else {
                    symbol(kind.symbol, m, scale * 0.55)
                }
            }
        }
    }
}

/// A small picture of a whole map.
struct MapThumbnail: View {
    let map: GameMap
    @Environment(\.displayScale) private var scale
    @State private var size = CGSize.zero
    @State private var picture: CGImage?
    private struct Need: Equatable { let map: String, size: CGSize }
    var body: some View {
        ZStack {
            Color.clear
            if let picture { Image(decorative: picture, scale: scale).transition(.opacity) }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .task(id: Need(map: map.id, size: size)) {
            guard size.width > 1 else { return }
            let made = await MapPictures.shared.picture(map, MapStore.shared.book?.leads(map) ?? [:], size, scale)
            if picture == nil { withAnimation(.easeOut(duration: 0.15)) { picture = made } } else { picture = made }
        }
        .accessibilityHidden(true)
    }
}

/// Draws the small pictures one after another and keeps them for a while.
actor MapPictures {
    static let shared = MapPictures()
    private final class Kept { let image: CGImage; init(_ image: CGImage) { self.image = image } }
    private let kept = NSCache<NSString, Kept>()
    func picture(_ map: GameMap, _ leads: [String: String], _ size: CGSize, _ scale: Double) -> CGImage? {
        let key = "\(map.id)|\(size.width)|\(size.height)" as NSString
        if let k = kept.object(forKey: key) { return k.image }
        guard !Task.isCancelled, let painter = MapPainter.shared, let scene = MapScene(MapLand(map, game: nil, leads: leads), painter) else { return nil }
        var camera = MapCamera()
        camera.fit(map, size, margin: 0)
        guard let image = painter.picture(scene, camera, size, scale: scale) else { return nil }
        kept.setObject(Kept(image), forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }
    init() { kept.totalCostLimit = 40_000_000 }
}

/// Moving, zooming and tapping a map.
#if os(iOS)
struct MapTouch: UIViewRepresentable {
    let pan: (CGSize) -> Void, fling: (CGSize) -> Void, zoom: (Double, CGPoint) -> Void, rotate: (Double, CGPoint) -> Void, tap: (CGPoint) -> Void, doubleTap: (CGPoint) -> Void

    func makeCoordinator() -> Hands { Hands(self) }
    func makeUIView(context: Context) -> UIView {
        let v = UIView(), hands = context.coordinator
        let pan = UIPanGestureRecognizer(target: hands, action: #selector(Hands.pan)), pinch = UIPinchGestureRecognizer(target: hands, action: #selector(Hands.pinch))
        let tap = UITapGestureRecognizer(target: hands, action: #selector(Hands.tap)), twice = UITapGestureRecognizer(target: hands, action: #selector(Hands.twice))
        twice.numberOfTapsRequired = 2
        tap.require(toFail: twice)
        pan.maximumNumberOfTouches = 2
        let turn = UIRotationGestureRecognizer(target: hands, action: #selector(Hands.turn))
        for g in [pan, pinch, turn, tap, twice] { g.delegate = hands; v.addGestureRecognizer(g) }
        return v
    }
    func updateUIView(_ view: UIView, context: Context) { context.coordinator.touch = self }

    @MainActor final class Hands: NSObject, UIGestureRecognizerDelegate {
        var touch: MapTouch
        init(_ touch: MapTouch) { self.touch = touch }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view)
            touch.pan(CGSize(width: t.x, height: t.y))
            g.setTranslation(.zero, in: g.view)
            let v = g.velocity(in: g.view)
            if g.state == .ended, hypot(v.x, v.y) > 250 { touch.fling(CGSize(width: v.x * 0.16, height: v.y * 0.16)) }
        }
        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            // With one finger left its middle jumps.
            if g.numberOfTouches > 1 { touch.zoom(g.scale, g.location(in: g.view)) }
            g.scale = 1
        }
        @objc func turn(_ g: UIRotationGestureRecognizer) {
            if g.numberOfTouches > 1 { touch.rotate(g.rotation, g.location(in: g.view)) }
            g.rotation = 0
        }
        @objc func tap(_ g: UITapGestureRecognizer) { touch.tap(g.location(in: g.view)) }
        @objc func twice(_ g: UITapGestureRecognizer) { touch.doubleTap(g.location(in: g.view)) }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { g.view === other.view && !(g is UITapGestureRecognizer) && !(other is UITapGestureRecognizer) }
        /// From the left border it goes back a page.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer, pan.numberOfTouches < 2 else { return true }
            let v = pan.velocity(in: pan.view), start = pan.location(in: pan.view).x - pan.translation(in: pan.view).x
            return !(start < 24 && v.x > abs(v.y))
        }
        /// The page's own swipe back waits for the map.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { g is UIPanGestureRecognizer && other is UIPanGestureRecognizer && other.view !== g.view }
    }
}
#else
struct MapTouch: View {
    let pan: (CGSize) -> Void, fling: (CGSize) -> Void, zoom: (Double, CGPoint) -> Void, rotate: (Double, CGPoint) -> Void, tap: (CGPoint) -> Void, doubleTap: (CGPoint) -> Void
    @State private var moved = CGSize.zero
    @State private var zoomed = 1.0
    @State private var turned = 0.0
    var body: some View {
        Color.clear.contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 3).onChanged { d in
                pan(CGSize(width: d.translation.width - moved.width, height: d.translation.height - moved.height)); moved = d.translation
            }.onEnded { _ in moved = .zero })
            .simultaneousGesture(MagnifyGesture().onChanged { m in zoom(m.magnification / zoomed, m.startLocation); zoomed = m.magnification }.onEnded { _ in zoomed = 1 })
            .simultaneousGesture(RotateGesture().onChanged { r in rotate(r.rotation.radians - turned, r.startLocation); turned = r.rotation.radians }.onEnded { _ in turned = 0 })
            .gesture(SpatialTapGesture(count: 2).onEnded { doubleTap($0.location) }.exclusively(before: SpatialTapGesture().onEnded { tap($0.location) }))
    }
}
#endif
