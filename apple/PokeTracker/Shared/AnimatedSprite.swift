import ImageIO
import QuartzCore
import SwiftUI

/// The frames of a moving sprite.
final class SpriteAnimation {
    let frames: [CGImage]
    /// When each frame starts, 0 to 1, and 1 at the end.
    let times: [Double]
    let duration: Double
    /// Bytes in memory.
    var cost: Int { frames.reduce(0) { $0 + $1.bytesPerRow * $1.height } }

    init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var frames: [CGImage] = [], delays: [Double] = []
        for i in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, i, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { continue }
            let gif = (CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0
            frames.append(frame)
            // As browsers do it: no time given means a tenth of a second.
            delays.append(delay > 0.01 ? delay : 0.1)
        }
        let total = delays.reduce(0, +)
        guard !frames.isEmpty else { return nil }
        var start = 0.0
        times = delays.map { d in defer { start += d }; return start / total } + [1]
        self.frames = frames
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
            layer.removeAllAnimations()
            layer.contents = a.frames[0]
            guard a.frames.count > 1 else { return }
            let play = CAKeyframeAnimation(keyPath: "contents")
            play.values = a.frames
            play.keyTimes = a.times.map { NSNumber(value: $0) }
            play.calculationMode = .discrete
            play.duration = a.duration
            play.repeatCount = .infinity
            // One clock for all, so normal and shiny move together in the comparison.
            play.beginTime = 1
            play.isRemovedOnCompletion = false
            layer.add(play, forKey: "play")
        }

        func layout(_ size: CGSize) {
            guard let first = shown?.frames.first else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.frame = AnimatedSprite.frame(CGSize(width: first.width, height: first.height), in: size)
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
