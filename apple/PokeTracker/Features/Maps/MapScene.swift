import Metal
import QuartzCore
import simd
import SwiftUI

/// A landscape on the graphics chip with its shadows, made once per map. Made away from the main thread.
final class MapScene: @unchecked Sendable {
    let land: MapLand
    fileprivate let corners: MTLBuffer, count: Int, ground: MTLTexture, shadow: MTLTexture
    fileprivate let sunU: SIMD4<Float>, sunV: SIMD4<Float>, sunW: SIMD4<Float>

    init?(_ land: MapLand, _ painter: MapPainter) {
        let device = painter.device
        guard !land.corners.isEmpty,
              let corners = device.makeBuffer(bytes: land.corners, length: land.corners.count * MemoryLayout<MapLand.Corner>.stride),
              let ground = painter.spots(land.ground, land.width, land.depth) else { return nil }
        self.land = land; self.corners = corners; self.ground = ground
        count = land.corners.count
        // The sun looks at all of the map, as closely as it fits.
        let sun = simd_normalize(SIMD3<Float>(-0.62, 0.30, 0.95)), u = simd_normalize(simd_cross(sun, SIMD3(0, 1, 0))), v = simd_cross(sun, u)
        var least = SIMD3<Float>(repeating: .infinity), most = -least
        for x in [0, Float(land.width)] { for y in [0, Float(land.depth)] { for z in [land.low - 1.2, land.high + 3] {
            let p = SIMD3(x, y, z), q = SIMD3(simd_dot(p, u), simd_dot(p, v), simd_dot(p, sun))
            least = simd_min(least, q); most = simd_max(most, q)
        } } }
        let k = 1 / (most - least)
        // x and y from 0 to 1, z from 1 (far from the sun) to 0.
        sunU = SIMD4(u * k.x, -least.x * k.x); sunV = SIMD4(v * k.y, -least.y * k.y); sunW = SIMD4(-sun * k.z, most.z * k.z)
        let side = max(land.width, land.depth) > 44 ? 4096 : 2048
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth16Unorm, width: side, height: side, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
        guard let shadow = device.makeTexture(descriptor: d), let work = painter.queue.makeCommandBuffer() else { return nil }
        self.shadow = shadow
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = shadow; pass.depthAttachment.loadAction = .clear; pass.depthAttachment.clearDepth = 1; pass.depthAttachment.storeAction = .store
        guard let e = work.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        var sunny = [sunU, sunV, sunW]
        e.setRenderPipelineState(painter.shadows); e.setDepthStencilState(painter.nearest)
        e.setVertexBuffer(corners, offset: 0, index: 0); e.setVertexBytes(&sunny, length: 48, index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: count)
        e.endEncoding(); work.commit()
    }

    /// Nil where the device can't draw it.
    static func make(_ map: GameMap, game: Game?, leads: [String: String], upTo: Double? = nil) async -> MapScene? {
        await Task.detached(priority: .userInitiated) {
            guard let painter = MapPainter.shared else { return nil }
            return MapScene(MapLand(map, game: game, leads: leads, upTo: upTo), painter)
        }.value
    }
}

/// Draws landscapes. The shader is prepared when the first map opens.
final class MapPainter: @unchecked Sendable {
    static let shared = MapPainter()
    fileprivate let device: MTLDevice, queue: MTLCommandQueue, colors: MTLRenderPipelineState, still: MTLRenderPipelineState, shadows: MTLRenderPipelineState, nearest: MTLDepthStencilState
    private let samples = 4

    /// As the shader reads it.
    private struct Look {
        var turn = SIMD4<Float>(), move = SIMD4<Float>(), view = SIMD4<Float>(), sunU = SIMD4<Float>(), sunV = SIMD4<Float>(), sunW = SIMD4<Float>(), more = SIMD4<Float>()
    }

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let library = try? device.makeLibrary(source: Self.shader, options: nil) else { return nil }
        self.device = device; self.queue = queue
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "landCorner"); d.fragmentFunction = library.makeFunction(name: "landColor")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm; d.depthAttachmentPixelFormat = .depth32Float; d.rasterSampleCount = samples
        let s = MTLRenderPipelineDescriptor()
        s.vertexFunction = library.makeFunction(name: "landShadow"); s.depthAttachmentPixelFormat = .depth16Unorm
        let z = MTLDepthStencilDescriptor()
        z.depthCompareFunction = .less; z.isDepthWriteEnabled = true
        let f = MTLRenderPipelineDescriptor()
        f.vertexFunction = library.makeFunction(name: "stillCorner"); f.fragmentFunction = library.makeFunction(name: "stillColor")
        f.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let still = try? device.makeRenderPipelineState(descriptor: f), let colors = try? device.makeRenderPipelineState(descriptor: d), let shadows = try? device.makeRenderPipelineState(descriptor: s), let nearest = device.makeDepthStencilState(descriptor: z) else { return nil }
        self.colors = colors; self.still = still; self.shadows = shadows; self.nearest = nearest
    }

    /// One number for every spot of a map.
    func spots(_ numbers: [UInt8], _ width: Int, _ depth: Int) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Uint, width: width, height: depth, mipmapped: false)
        d.usage = .shaderRead
        let t = device.makeTexture(descriptor: d)
        t?.replace(region: MTLRegionMake2D(0, 0, width, depth), mipmapLevel: 0, withBytes: numbers, bytesPerRow: width)
        return t
    }
    /// Pictures that are only needed while drawing.
    fileprivate func sheets(_ width: Int, _ height: Int) -> (MTLTexture, MTLTexture)? {
        func make(_ f: MTLPixelFormat) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: width, height: height, mipmapped: false)
            d.textureType = .type2DMultisample; d.sampleCount = samples; d.usage = .renderTarget
            #if targetEnvironment(simulator)
            d.storageMode = .private
            #else
            d.storageMode = device.supportsFamily(.apple1) ? .memoryless : .private
            #endif
            return device.makeTexture(descriptor: d)
        }
        guard let a = make(.bgra8Unorm), let b = make(.depth32Float) else { return nil }
        return (a, b)
    }

    fileprivate func draw(_ scene: MapScene, _ camera: MapCamera, _ size: CGSize, glow: MTLTexture?, on target: MTLTexture, _ sheets: (MTLTexture, MTLTexture), _ work: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = sheets.0; pass.colorAttachments[0].resolveTexture = target
        pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = sheets.1; pass.depthAttachment.loadAction = .clear; pass.depthAttachment.clearDepth = 1; pass.depthAttachment.storeAction = .dontCare
        guard let e = work.makeRenderCommandEncoder(descriptor: pass) else { return }
        // The same places on screen as `MapCamera.point`.
        let o = camera.point(0, 0, 0, size), x = camera.point(1, 0, 0, size), y = camera.point(0, 1, 0, size), z = camera.point(0, 0, 1, size), k = (x: 2 / size.width, y: -2 / size.height)
        var look = Look()
        look.turn = SIMD4(Float((x.x - o.x) * k.x), Float((y.x - o.x) * k.x), Float((x.y - o.y) * k.y), Float((y.y - o.y) * k.y))
        look.move = SIMD4(Float(o.x * k.x - 1), Float(o.y * k.y + 1), Float((z.y - o.y) * k.y), 0)
        let sight = camera.sight, land = scene.land, reach = Float(land.width + land.depth) + land.high - land.low + 8
        let middle = simd_dot(sight, SIMD3(Float(land.width) / 2, Float(land.depth) / 2, (land.low + land.high) / 2))
        look.view = SIMD4(sight, 0)
        look.move.w = middle
        look.more = SIMD4(1 / reach, glow == nil ? 0 : 1, Float(camera.scale), 0)
        look.sunU = scene.sunU; look.sunV = scene.sunV; look.sunW = scene.sunW
        e.setRenderPipelineState(colors); e.setDepthStencilState(nearest)
        e.setVertexBuffer(scene.corners, offset: 0, index: 0)
        e.setVertexBytes(&look, length: MemoryLayout<Look>.stride, index: 1); e.setFragmentBytes(&look, length: MemoryLayout<Look>.stride, index: 1)
        e.setFragmentTexture(scene.ground, index: 0); e.setFragmentTexture(scene.shadow, index: 1); e.setFragmentTexture(glow ?? scene.ground, index: 2)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: scene.count)
        e.endEncoding()
    }

    // MARK: From above
    // Seen from above the landscape is drawn only once, as a picture; moving and zooming only moves that picture, which takes hardly any power.

    /// How large a spot is in that picture. Closer than this the landscape itself is drawn.
    fileprivate static func detail(_ land: MapLand) -> Double { min(3072 / Double(max(land.width, land.depth)), 96).rounded(.down) }
    fileprivate func above(_ scene: MapScene, glow: MTLTexture?, _ work: MTLCommandBuffer) -> MTLTexture? {
        let k = Self.detail(scene.land), size = CGSize(width: Double(scene.land.width) * k, height: Double(scene.land.depth) * k)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(size.width), height: Int(size.height), mipmapped: true)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
        guard let picture = device.makeTexture(descriptor: d), let sheets = sheets(d.width, d.height) else { return nil }
        draw(scene, MapCamera(scale: k, center: CGPoint(x: Double(scene.land.width) / 2, y: Double(scene.land.depth) / 2)), size, glow: glow, on: picture, sheets, work)
        if let b = work.makeBlitCommandEncoder() { b.generateMipmaps(for: picture); b.endEncoding() }
        return picture
    }
    fileprivate func move(_ picture: MTLTexture, _ land: MapLand, _ camera: MapCamera, _ size: CGSize, on target: MTLTexture, _ work: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target; pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); pass.colorAttachments[0].storeAction = .store
        guard let e = work.makeRenderCommandEncoder(descriptor: pass) else { return }
        let a = camera.point(0, 0, 0, size), b = camera.point(Double(land.width), Double(land.depth), 0, size)
        var box = SIMD4(Float(a.x / size.width * 2 - 1), Float(1 - a.y / size.height * 2), Float(b.x / size.width * 2 - 1), Float(1 - b.y / size.height * 2))
        e.setRenderPipelineState(still); e.setVertexBytes(&box, length: 16, index: 0); e.setFragmentTexture(picture, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        e.endEncoding()
    }

    /// A still picture, for the lists.
    func picture(_ scene: MapScene, _ camera: MapCamera, _ size: CGSize, scale: Double) -> CGImage? {
        let w = Int(size.width * scale), h = Int(size.height * scale)
        guard w > 0, h > 0, let sheets = sheets(w, h), let work = queue.makeCommandBuffer() else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = .renderTarget; d.storageMode = .shared
        guard let target = device.makeTexture(descriptor: d) else { return nil }
        draw(scene, camera, size, glow: nil, on: target, sheets, work)
        work.commit(); work.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        target.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    // Written here because Xcode only builds .metal files with an extra download.
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Corner { packed_float3 at; packed_char4 normal; packed_uchar4 color; };
    struct Look { float4 turn, move, view, sunU, sunV, sunW, more; };
    struct Out { float4 position [[position]]; float3 at; float3 normal [[flat]]; float3 color [[flat]]; uint skin [[flat]]; };

    vertex Out landCorner(uint i [[vertex_id]], const device Corner *corners [[buffer(0)]], constant Look &k [[buffer(1)]]) {
        Corner c = corners[i]; float3 p = c.at; Out o;
        o.position = float4(p.x * k.turn.x + p.y * k.turn.y + k.move.x, p.x * k.turn.z + p.y * k.turn.w + p.z * k.move.z + k.move.y,
                            0.5 - (dot(p, k.view.xyz) - k.move.w) * k.more.x, 1);
        o.at = p; o.normal = float3(char3(c.normal[0], c.normal[1], c.normal[2])) / 127;
        o.color = float3(c.color[0], c.color[1], c.color[2]) / 255; o.skin = c.color[3];
        return o;
    }
    vertex float4 landShadow(uint i [[vertex_id]], const device Corner *corners [[buffer(0)]], constant float4 *sun [[buffer(1)]]) {
        float4 p = float4(float3(corners[i].at), 1);
        return float4(dot(p, sun[0]) * 2 - 1, 1 - dot(p, sun[1]) * 2, dot(p, sun[2]), 1);
    }
    static float chance(float2 p) { float3 q = fract(float3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
    static float cloud(float2 p) {
        float2 i = floor(p), f = p - i; f = f * f * (3 - 2 * f);
        return mix(mix(chance(i), chance(i + float2(1, 0)), f.x), mix(chance(i + float2(0, 1)), chance(i + 1), f.x), f.y);
    }
    static uint letter(texture2d<uint> t, float2 p) {
        if (any(p < 0) || p.x >= t.get_width() || p.y >= t.get_height()) return 0;
        return t.read(uint2(p)).r;
    }
    static bool wet(uint c) { return c == 'w' || c == 'D' || c == 'h' || c == 'o' || c == 'e' || c == 'u' || c == 'H' || c == 'L' || c == 'W'; }
    static bool green(uint c) { return c == 'g' || c == 'f' || c == 'G' || c == 'V'; }

    fragment float4 landColor(Out in [[stage_in]], constant Look &k [[buffer(1)]], texture2d<uint> ground [[texture(0)]], depth2d<float> shadow [[texture(1)]], texture2d<uint> glow [[texture(2)]]) {
        constexpr sampler near(coord::normalized, filter::linear, address::clamp_to_edge, compare_func::less_equal);
        float3 n = normalize(in.normal); if (dot(n, k.view.xyz) < 0) n = -n;
        float3 c = in.color; float2 p = in.at.xy; uint s = in.skin;
        // Small patterns would only flicker from far away.
        float fine = smoothstep(7.0, 14.0, k.more.z);
        if (s == 1) { if (fract(p.y * 3.2) < 0.14) c *= mix(1.0, 0.86, fine); }
        else if (s == 'T') { float f = fract(in.at.y * 4); c *= f > 0.78 ? mix(0.9, 0.68, fine) : 0.94 + 0.1 * f; }
        else if (s == '1') { float2 f = fract(p); c *= any(f < 0.05) ? mix(1.0, 0.9, fine) : 0.98 + 0.04 * chance(floor(p)); }
        else if (s == 'b') { if (fract(p.x * 3) < 0.1) c *= mix(1.0, 0.8, fine); }
        else if (s > 1) {
            if (green(s)) {
                c *= 0.95 + 0.1 * cloud(p * 0.8);
                float2 a = p * 2.2, e = fract(a) - 0.5;
                if (chance(floor(a)) > 0.72 && abs(abs(e.x) - (e.y + 0.18) * 0.4) < 0.07 && abs(e.y) < 0.2) c *= mix(1.0, 0.86, fine);
            } else if (s == 'L') { c = mix(c, float3(1, 0.85, 0.35), smoothstep(0.55, 0.8, cloud(p * 2.5))); }
            else if (s == 'W') { if (fract(p.x * 4 + 0.3 * sin(in.at.z * 9)) < 0.3) c = mix(c, float3(1), 0.45); }
            else if (wet(s)) {
                if (sin(p.x * 2.6 + sin(p.y * 1.9) * 1.2 + p.y * 1.1) > 0.965) c = mix(c, float3(1), 0.45 * mix(0.5, 1.0, fine));
            } else { c *= 0.97 + 0.05 * cloud(p * 3); }
            float r = wet(s) ? 0.13 : 0.09; bool rim = false;
            if (n.z > 0.5) {
                uint around[4] = { letter(ground, p + float2(r, 0)), letter(ground, p - float2(r, 0)), letter(ground, p + float2(0, r)), letter(ground, p - float2(0, r)) };
                for (int i = 0; i < 4; i++) rim = rim || (wet(s) ? !wet(around[i]) && around[i] != 0 : s == 'p' && green(around[i]));
            }
            if (rim) c = wet(s) ? mix(c, float3(1), s == 'L' ? 0.0 : 0.55) : c * 0.88;
        }
        float4 q = float4(in.at, 1);
        float3 l = float3(dot(q, k.sunU), dot(q, k.sunV), dot(q, k.sunW));
        float light = max(0.0, dot(n, normalize(float3(-0.62, 0.30, 0.95))));
        float seen = 0, step = 1.4 / shadow.get_width(), off = 0.0016 + 0.0022 * (1 - light);
        for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) seen += shadow.sample_compare(near, l.xy + float2(x, y) * step, l.z - off);
        c *= float3(0.50, 0.54, 0.64) + float3(0.66, 0.62, 0.52) * light * seen / 9;
        if (k.more.y > 0) {
            bool lit = s > 1 && letter(glow, p) > 0;
            c = lit ? mix(c, float3(1, 0.84, 0.2), 0.32) : c * 0.36;
        }
        return float4(saturate(c), 1);
    }
    struct Still { float4 position [[position]]; float2 at; };
    vertex Still stillCorner(uint i [[vertex_id]], constant float4 &box [[buffer(0)]]) {
        float2 t = float2(i & 1, i >> 1);
        return { float4(mix(box.xy, box.zw, t), 0, 1), t };
    }
    fragment float4 stillColor(Still in [[stage_in]], texture2d<float> picture [[texture(0)]]) {
        constexpr sampler smooth(filter::linear, mip_filter::linear);
        return picture.sample(smooth, in.at);
    }
    """
}

/// The landscape on screen. It is drawn together with what SwiftUI puts on top, so both move as one.
struct MapGround {
    let scene: MapScene, camera: MapCamera
    var glow: MapGlow?
}

final class MapGroundLayer: CAMetalLayer {
    private var sheets: (MTLTexture, MTLTexture)?
    private var glowing: (key: String, picture: MTLTexture?)?
    /// The map from above.
    private var above: (scene: ObjectIdentifier, glow: String?, picture: MTLTexture)?
    var shown: MapGround?

    override init() { super.init(); setUp() }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { super.init(coder: coder); setUp() }
    private func setUp() {
        device = MapPainter.shared?.device
        pixelFormat = .bgra8Unorm; isOpaque = false; framebufferOnly = true; presentsWithTransaction = true
        colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    }
    func paint() {
        guard let shown, let painter = MapPainter.shared, bounds.width > 1, bounds.height > 1 else { return }
        let pixels = CGSize(width: (bounds.width * contentsScale).rounded(), height: (bounds.height * contentsScale).rounded())
        if drawableSize != pixels { drawableSize = pixels; sheets = nil }
        if glowing?.key != shown.glow?.key {
            glowing = shown.glow.map { ($0.key, painter.spots($0.lit, shown.scene.land.width, shown.scene.land.depth)) }
        }
        guard let next = nextDrawable(), let work = painter.queue.makeCommandBuffer() else { return }
        let land = shown.scene.land
        if shown.camera.tilt == 0, shown.camera.scale * contentsScale < MapPainter.detail(land) * 1.4 {
            if above?.scene != ObjectIdentifier(shown.scene) || above?.glow != shown.glow?.key {
                above = painter.above(shown.scene, glow: glowing?.picture, work).map { (ObjectIdentifier(shown.scene), shown.glow?.key, $0) }
            }
            if let above { painter.move(above.picture, land, shown.camera, bounds.size, on: next.texture, work) }
        } else {
            // Not needed while tilted.
            if shown.camera.tilt == 1 { above = nil }
            if sheets == nil { sheets = painter.sheets(Int(pixels.width), Int(pixels.height)) }
            guard let sheets else { return }
            painter.draw(shown.scene, shown.camera, bounds.size, glow: glowing?.picture, on: next.texture, sheets, work)
        }
        work.commit(); work.waitUntilScheduled(); next.present()
    }
}

#if os(iOS)
extension MapGround: UIViewRepresentable {
    final class Board: UIView {
        override class var layerClass: AnyClass { MapGroundLayer.self }
        var ground: MapGroundLayer { layer as! MapGroundLayer }
        override func layoutSubviews() {
            super.layoutSubviews()
            ground.contentsScale = traitCollection.displayScale
            ground.paint()
        }
    }
    func makeUIView(context: Context) -> Board { let v = Board(); v.isUserInteractionEnabled = false; v.isOpaque = false; v.backgroundColor = .clear; return v }
    func updateUIView(_ view: Board, context: Context) { view.ground.shown = self; view.ground.paint() }
}
#else
extension MapGround: NSViewRepresentable {
    final class Board: NSView {
        let ground = MapGroundLayer()
        override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; layer = ground }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override var isFlipped: Bool { true }
        override func layout() { super.layout(); ground.contentsScale = window?.backingScaleFactor ?? 2; ground.paint() }
    }
    func makeNSView(context: Context) -> Board { Board() }
    func updateNSView(_ view: Board, context: Context) { view.ground.shown = self; view.ground.paint() }
}
#endif
