import SwiftUI
#if os(iOS)
import AudioToolbox
import UIKit
#endif

extension View {
    /// The vibration and sound of a count, as chosen under Customize.
    func countFeedback(_ count: Int) -> some View { modifier(CountFeedback(count: count)) }
}

private struct CountFeedback: ViewModifier {
    let count: Int
    @AppStorage(CountVibration.key) private var vibration = CountVibration.light
    @AppStorage(CountSound.key) private var sound = CountSound.off

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(trigger: count) { _, _ in
                switch vibration {
                case .off: nil
                case .light: .impact(weight: .light)
                case .strong: .impact(weight: .heavy)
                }
            }
            #if os(iOS)
            // The keyboard's own clicks: they are silent with the mute switch on.
            .onChange(of: count) {
                switch sound {
                case .off: break
                case .low: AudioServicesPlaySystemSound(1104)
                case .high: AudioServicesPlaySystemSound(1103)
                }
            }
            #endif
    }
}

/// Swiping a hunt on the Hunts page. The card follows the finger and shows what letting go does.
struct HuntSwiping: ViewModifier {
    let run: (HuntSwipe) -> Void
    #if os(iOS)
    @AppStorage(HuntSwipe.left) private var left = HuntSwipe.usualLeft
    @AppStorage(HuntSwipe.right) private var right = HuntSwipe.usualRight
    @State private var x: CGFloat = 0
    private static let far: CGFloat = 84
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        let swipe = x < 0 ? left : right, ready = abs(x) >= Self.far
        content
            .offset(x: x)
            .background(alignment: x < 0 ? .trailing : .leading) {
                if x != 0, swipe != .none {
                    VStack(spacing: 4) {
                        Image(systemName: swipe.symbol).font(.title3.bold()).frame(height: 24)
                        Text(swipe.name).font(.caption.bold()).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(ready ? .black : .white)
                    .frame(width: 74).frame(maxHeight: .infinity)
                    .background(ready ? .yellow : Color(white: 0.3), in: .rect(cornerRadius: 18))
                    .accessibilityHidden(true)
                }
            }
            .gesture(AxisPan(vertical: false, allowed: { ($0 < 0 ? left : right) != .none }) { move in
                x = max(-110, min(110, move))
            } end: { _ in
                if abs(x) >= Self.far { run(x < 0 ? left : right) }
                withAnimation(.snappy) { x = 0 }
            })
            .sensoryFeedback(.selection, trigger: ready)
        #else
        content
        #endif
    }
}

#if os(iOS)
/// A drag along one axis that the page's scrolling and a sheet's closing wait for.
struct AxisPan: UIGestureRecognizerRepresentable {
    let vertical: Bool
    var allowed: (CGFloat) -> Bool = { _ in true }
    let move: (CGFloat) -> Void
    let end: (CGFloat) -> Void

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var vertical = false
        var allowed: (CGFloat) -> Bool = { _ in true }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let v = (g as? UIPanGestureRecognizer)?.velocity(in: g.view) else { return false }
            let along = vertical ? v.y : v.x, across = vertical ? v.x : v.y
            return abs(along) > abs(across) && allowed(along)
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.maximumNumberOfTouches = 1
        g.delegate = context.coordinator
        update(context)
        return g
    }
    func updateUIGestureRecognizer(_ g: UIPanGestureRecognizer, context: Context) { update(context) }
    private func update(_ context: Context) {
        context.coordinator.vertical = vertical
        context.coordinator.allowed = allowed
    }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        let t = g.translation(in: nil), way = vertical ? t.y : t.x
        switch g.state {
        case .began, .changed: move(way)
        case .ended, .cancelled, .failed: end(way)
        default: break
        }
    }
}
#endif
