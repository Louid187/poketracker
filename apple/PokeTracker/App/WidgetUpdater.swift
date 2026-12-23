#if os(iOS)
import SwiftData
import UIKit
import WidgetKit

/// Writes what the widgets show and reloads them, whenever that changed.
@MainActor
enum WidgetUpdater {
    private static var written: [String]?
    private static var images: [String: Data] = [:]
    private static var task: Task<Void, Never>?

    /// Follows the data in use, so Test Mode shows its own hunts.
    static func refresh(_ context: ModelContext, defaults: UserDefaults = AppData.defaults) {
        let hunts = (try? context.fetch(FetchDescriptor<Hunt>())) ?? []
        let style = SpriteStyle(rawValue: defaults.string(forKey: SpriteStyle.storageKey) ?? "") ?? .home
        let home = WidgetChoice.home(hunts, chosen: defaults.string(forKey: WidgetChoice.key))
        let lock = WidgetChoice.current(hunts)
        let state = [home, lock].map { h in
            h.map { "\($0.id) \($0.pokemonID) \($0.gameRaw) \($0.encounters) \($0.isActive) \(style.rawValue)" } ?? "none"
        }
        guard state != written else { return }
        var file = WidgetFile(home: home.map(shown), lock: lock.map(shown))
        let homeID = home?.pokemonID, lockID = lock?.pokemonID
        // Leaving the app starts this: ask for the moment it needs.
        var background = UIBackgroundTaskIdentifier.invalid
        func end() {
            UIApplication.shared.endBackgroundTask(background)
            background = .invalid
        }
        background = UIApplication.shared.beginBackgroundTask { MainActor.assumeIsolated { end() } }
        task?.cancel()
        task = Task {
            defer { end() }
            if let homeID { file.home?.sprite = await image(homeID, style, outline: false) }
            if let lockID { file.lock?.outline = await image(lockID, style, outline: true) }
            guard !Task.isCancelled, file.write() else { return }
            // A sprite that couldn't be loaded is tried again next time.
            let complete = (homeID == nil || file.home?.sprite != nil) && (lockID == nil || file.lock?.outline != nil)
            written = complete ? state : nil
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private static func shown(_ hunt: Hunt) -> WidgetFile.Shown {
        let colors = hunt.game.readableHex
        return WidgetFile.Shown(id: hunt.id, encounters: hunt.encounters, game: hunt.game.name, lightColor: colors.light, darkColor: colors.dark,
                                isCompleted: !hunt.isActive)
    }

    private static func image(_ id: Int, _ style: SpriteStyle, outline: Bool) async -> Data? {
        let key = "\(style.rawValue) \(id) \(outline)"
        if let made = images[key] { return made }
        guard let sprite = await SpriteStore.shared.image(id: id, shiny: true, style: style) else { return nil }
        let data = await Task.detached { (outline ? SpriteOutline.outline(sprite) : SpriteOutline.fit(sprite, 256, inset: 0))?.pngData() }.value
        images[key] = data
        return data
    }
}

/// Sprites drawn for the widgets.
enum SpriteOutline {
    /// The visible part of the sprite, centered in a square of this many pixels.
    static func fit(_ image: UIImage, _ side: CGFloat, inset: CGFloat) -> UIImage? {
        guard let box = visibleBox(image) else { return nil }
        let scale = (side - 2 * inset) / max(box.width, box.height)
        return renderer(side).image { context in
            // Pixel sprites stay sharp.
            context.cgContext.interpolationQuality = image.size.width < 200 ? .none : .high
            image.draw(in: CGRect(x: side / 2 - box.midX * scale, y: side / 2 - box.midY * scale,
                                  width: image.size.width * scale, height: image.size.height * scale))
        }
    }

    /// Only the outer line, white on clear.
    static func outline(_ image: UIImage, side: Int = 320, width: Int = 9) -> UIImage? {
        guard let fitted = fit(image, CGFloat(side), inset: CGFloat(width) + 2), let inside = alpha(fitted)?.map({ $0 >= 100 }) else { return nil }
        let circle = (-width...width).flatMap { y in (-width...width).filter { $0 * $0 + y * y <= width * width }.map { (x: $0, y: y) } }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side where !inside[y * side + x] {
                let near = circle.contains { d in
                    let nx = x + d.x, ny = y + d.y
                    return nx >= 0 && ny >= 0 && nx < side && ny < side && inside[ny * side + nx]
                }
                if near { for c in 0..<4 { pixels[(y * side + x) * 4 + c] = 255 } }
            }
        }
        guard let full = pixels.withUnsafeMutableBytes({ canvas($0.baseAddress, side, side)?.makeImage() }) else { return nil }
        let half = CGFloat(side) / 2
        return renderer(half).image { _ in UIImage(cgImage: full).draw(in: CGRect(x: 0, y: 0, width: half, height: half)) }
    }

    private static func renderer(_ side: CGFloat) -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
    }

    private static func canvas(_ data: UnsafeMutableRawPointer?, _ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func alpha(_ image: UIImage) -> [UInt8]? {
        guard let cg = image.cgImage else { return nil }
        var pixels = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = canvas(bytes.baseAddress, cg.width, cg.height) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return true
        }
        return drawn ? stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] } : nil
    }

    /// In points; nil for an empty image.
    private static func visibleBox(_ image: UIImage) -> CGRect? {
        guard let cg = image.cgImage, let a = alpha(image) else { return nil }
        let w = cg.width
        var x0 = w, x1 = -1, y0 = cg.height, y1 = -1
        for i in a.indices where a[i] >= 40 {
            x0 = min(x0, i % w); x1 = max(x1, i % w); y0 = min(y0, i / w); y1 = max(y1, i / w)
        }
        guard x0 <= x1 else { return nil }
        let s = image.size.width / CGFloat(w)
        return CGRect(x: CGFloat(x0) * s, y: CGFloat(y0) * s, width: CGFloat(x1 - x0 + 1) * s, height: CGFloat(y1 - y0 + 1) * s)
    }
}
#endif
