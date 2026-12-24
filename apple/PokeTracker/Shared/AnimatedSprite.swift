import ImageIO
import QuartzCore
import SwiftUI

/// The frames of a moving sprite, all on one picture. Handing the system one picture per sprite instead of 40 to 100
/// is what keeps scrolling smooth.
final class SpriteAnimation {
    let sheet: CGImage
    /// Where each frame is on the sheet, 0 to 1, from the top left.
    let rects: [CGRect]
    /// The size of a frame in pixels.
    let size: CGSize
    /// When each frame starts, 0 to 1, and 1 at the end.
    let times: [Double]
    let duration: Double
    /// Bytes in memory.
    var cost: Int { sheet.bytesPerRow * sheet.height }

    /// Slow enough to keep off the main thread.
    init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var frames: [CGImage] = [], delays: [Double] = []
        for i in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
            let gif = (CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0
            frames.append(frame)
            // As browsers do it: no time given means a tenth of a second.
            delays.append(delay > 0.01 ? delay : 0.1)
        }
        guard let first = frames.first else { return nil }
        // One empty pixel around each frame, so none shows the edge of the next.
        let w = first.width + 2, h = first.height + 2
        let columns = max(1, Int(Double(frames.count * h * w).squareRoot().rounded(.up)) / w), rows = (frames.count + columns - 1) / columns
        guard let context = CGContext(data: nil, width: columns * w, height: rows * h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.interpolationQuality = .none
        var rects: [CGRect] = []
        for (i, frame) in frames.enumerated() {
            let x = i % columns * w + 1, y = i / columns * h + 1
            context.draw(frame, in: CGRect(x: x, y: rows * h - y - first.height, width: first.width, height: first.height))
            rects.append(CGRect(x: Double(x) / Double(columns * w), y: Double(y) / Double(rows * h),
                                width: Double(first.width) / Double(columns * w), height: Double(first.height) / Double(rows * h)))
        }
        guard let sheet = context.makeImage() else { return nil }
        #if os(macOS)
        self.sheet = sheet
        #else
        self.sheet = UIImage(cgImage: sheet).preparingForDisplay()?.cgImage ?? sheet
        #endif
        self.rects = rects
        size = CGSize(width: first.width, height: first.height)
        let total = delays.reduce(0, +)
        var start = 0.0
        times = delays.map { d in defer { start += d }; return start / total } + [1]
        duration = total
    }
}

/// Plays a moving sprite in a square, at the size it has beside the still ones (96 pixels). The system's animation server
/// does the work, so a whole page of them stays smooth.
struct AnimatedSprite {
    let animation: SpriteAnimation

    static let canvas: CGFloat = 96

    /// Where the frame goes in a view: centered, whole, and in proportion to other sprites.
    static func frame(_ image: CGSize, in view: CGSize) -> CGRect {
        let side = min(view.width, view.height), scale = side / max(canvas, image.width, image.height)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(x: (view.width - size.width) / 2, y: (view.height - size.height) / 2, width: size.width, height: size.height)
    }

    /// The layer that plays.
    final class Player {
        let layer = CALayer()
        private var shown: SpriteAnimation?

        init() {
            layer.magnificationFilter = .nearest
            layer.contentsGravity = .resize
        }

        func show(_ a: SpriteAnimation) {
            guard shown !== a else { return }
            shown = a
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            layer.removeAllAnimations()
            layer.contents = a.sheet
            layer.contentsRect = place(a.rects[0])
            guard a.rects.count > 1 else { return }
            let play = CAKeyframeAnimation(keyPath: "contentsRect")
            #if os(macOS)
            play.values = a.rects.map { NSValue(rect: place($0)) }
            #else
            play.values = a.rects.map { NSValue(cgRect: place($0)) }
            #endif
            play.keyTimes = a.times.map { NSNumber(value: $0) }
            play.calculationMode = .discrete
            play.duration = a.duration
            play.repeatCount = .infinity
            // One clock for all, so normal and shiny move together in the comparison.
            play.beginTime = 1
            play.isRemovedOnCompletion = false
            layer.add(play, forKey: "play")
        }

        /// The Mac counts from the bottom.
        private func place(_ r: CGRect) -> CGRect {
            #if os(macOS)
            CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
            #else
            r
            #endif
        }

        func layout(_ size: CGSize) {
            guard let shown else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.frame = AnimatedSprite.frame(shown.size, in: size)
            CATransaction.commit()
        }
    }
}

#if os(macOS)
extension AnimatedSprite: NSViewRepresentable {
    final class Canvas: NSView {
        let player = Player()
        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.addSublayer(player.layer)
        }
        required init?(coder: NSCoder) { nil }
        override func layout() {
            super.layout()
            player.layout(bounds.size)
        }
    }
    func makeNSView(context: Context) -> Canvas { Canvas() }
    func updateNSView(_ view: Canvas, context: Context) {
        view.player.show(animation)
        view.needsLayout = true
    }
}
#else
extension AnimatedSprite: UIViewRepresentable {
    final class Canvas: UIView {
        let player = Player()
        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            layer.addSublayer(player.layer)
        }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() {
            super.layoutSubviews()
            player.layout(bounds.size)
        }
    }
    func makeUIView(context: Context) -> Canvas { Canvas() }
    func updateUIView(_ view: Canvas, context: Context) {
        view.player.show(animation)
        view.setNeedsLayout()
    }
}
#endif
