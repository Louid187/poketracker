#if os(iOS)
import SwiftUI
import UIKit

/// Stands before SwiftUI's own delegate, so the round button never opens its empty page.
@MainActor final class TabGate: NSObject, UITabBarControllerDelegate {
    /// How many tabs open a page; the round button comes after them.
    var pages = 0
    var side: () -> Void = {}
    /// The open tab was tapped again on its first page; true = that did something.
    var again: (Int) -> Bool = { _ in false }
    private weak var controller: UITabBarController?
    private weak var own: (any UITabBarControllerDelegate)?

    func stand(before new: UITabBarController) {
        controller = new
        guard new.delegate !== self else { return }
        own = new.delegate
        new.delegate = self
    }

    func tabBarController(_ c: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        if let i = c.tabs.firstIndex(where: { $0 === tab }), i >= pages {
            side()
            return false
        }
        // Further in, the tap goes back as everywhere on the iPhone.
        if tab === c.selectedTab, let i = c.tabs.firstIndex(where: { $0 === tab }), c.presentedViewController == nil,
           Self.isFirstPage(c.selectedViewController), again(i) { return false }
        return own?.tabBarController?(c, shouldSelectTab: tab) ?? true
    }

    private static func isFirstPage(_ c: UIViewController?) -> Bool {
        guard let c else { return true }
        if let pages = c as? UINavigationController { return pages.viewControllers.count < 2 }
        return c.children.allSatisfy(isFirstPage)
    }

    /// If the bar went there all the same.
    func goBack(to place: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let c = self?.controller, c.tabs.indices.contains(place) else { return }
            c.selectedTab = c.tabs[place]
        }
    }

    // Everything else is SwiftUI's.
    override func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || own?.responds(to: selector) == true }
    override func forwardingTarget(for selector: Selector!) -> Any? { own?.responds(to: selector) == true ? own : super.forwardingTarget(for: selector) }
}

/// What SwiftUI can't do with Apple's bar: a second icon for the tab under the glass, and a menu for holding a tab.
struct TabMenus: UIViewRepresentable {
    let gate: TabGate
    let tabs: [BarTab]
    /// Per tab: not chosen, chosen.
    let icons: [[UIImage]]
    /// For the chosen tab's name. Set on the bar only: a tint in SwiftUI goes on to every page and its buttons.
    let tint: UIColor
    /// nil = holding does nothing.
    let menu: ((BarTab) -> UIMenu)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Finder {
        let view = Finder()
        view.isUserInteractionEnabled = false
        view.dimmed = { [c = context.coordinator] in c.renew = 4 }
        view.found = { [c = context.coordinator, gate] in
            if let controller = $0.delegate as? UITabBarController { gate.stand(before: controller) }
            c.attach(to: $0)
        }
        return view
    }

    func updateUIView(_ view: Finder, context: Context) {
        context.coordinator.tabs = tabs
        if context.coordinator.icons != icons || context.coordinator.tint != tint { context.coordinator.renew = 4 }
        context.coordinator.icons = icons
        context.coordinator.tint = tint
        context.coordinator.menu = menu
        view.search()
    }

    /// Looks for the bar for a while: it can come late, and it makes its tabs anew after a change.
    final class Finder: UIView {
        var found: (UITabBar) -> Void = { _ in }
        var dimmed: () -> Void = {}
        private var task: Task<Void, Never>?

        /// An alert greys the bar, which then comes back in the app's color.
        override func tintColorDidChange() {
            super.tintColorDidChange()
            dimmed()
            search()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            search()
        }

        func search() {
            task?.cancel()
            task = Task { @MainActor [weak self] in
                for _ in 0..<12 {
                    guard let self, !Task.isCancelled else { return }
                    if let window, let bar = Self.bar(in: window.rootViewController) { found(bar) }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        }

        private static func bar(in controller: UIViewController?) -> UITabBar? {
            guard let controller else { return nil }
            if let tabs = controller as? UITabBarController { return tabs.tabBar }
            for child in controller.children { if let bar = bar(in: child) { return bar } }
            return nil
        }
    }

    /// Lies in the bar and hears when somebody changes its color: SwiftUI puts the app's own back whenever it likes.
    final class TintWatch: UIView {
        var changed: () -> Void = {}
        override func tintColorDidChange() {
            super.tintColorDidChange()
            DispatchQueue.main.async { [weak self] in self?.changed() }
        }
    }

    @MainActor final class Coordinator: NSObject, UIContextMenuInteractionDelegate {
        var tabs: [BarTab] = []
        var icons: [[UIImage]] = []
        /// How often the icons are still set anew: a tab that moved shows the icon of its old place until it gets another picture.
        var renew = 0
        var tint = UIColor.label
        private let watch = TintWatch()
        var menu: ((BarTab) -> UIMenu)?
        private weak var bar: UITabBar?
        /// The held tab's place, in the bar.
        private var held = CGRect.zero

        /// Not while an alert greys the bar: it reports again after it.
        private func color(_ bar: UITabBar) {
            if bar.tintAdjustmentMode != .dimmed, bar.tintColor != tint { bar.tintColor = tint }
        }

        func attach(to new: UITabBar) {
            if watch.superview !== new {
                watch.changed = { [weak self, weak new] in if let self, let new { color(new) } }
                new.addSubview(watch)
            }
            color(new)
            if #available(iOS 26.1, *), let shown = (new.delegate as? UITabBarController)?.tabs {
                for (tab, pair) in zip(shown, icons) {
                    if renew > 0 {
                        tab.image = pair[0].withRenderingMode(pair[0].renderingMode)
                        tab.selectedImage = pair[1].withRenderingMode(pair[1].renderingMode)
                    } else {
                        if tab.image != pair[0] { tab.image = pair[0] }
                        if tab.selectedImage != pair[1] { tab.selectedImage = pair[1] }
                    }
                }
                renew = max(0, renew - 1)
            }
            guard bar !== new else { return }
            bar = new
            new.addInteraction(UIContextMenuInteraction(delegate: self))
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
            guard let menu, let bar, let (tab, frame) = tab(at: location, in: bar) else { return nil }
            held = frame
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in menu(tab) }
        }

        /// Without this the whole bar lifts off and moves up.
        private func anchor() -> UITargetedPreview? {
            guard let bar, let window = bar.window else { return nil }
            let view = UIView(frame: CGRect(origin: .zero, size: held.size)), look = UIPreviewParameters()
            view.backgroundColor = .clear
            look.backgroundColor = .clear
            look.shadowPath = UIBezierPath()
            return UITargetedPreview(view: view, parameters: look, target: UIPreviewTarget(container: window, center: bar.convert(CGPoint(x: held.midX, y: held.midY), to: window)))
        }
        func contextMenuInteraction(_ i: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, highlightPreviewForItemWithIdentifier id: any NSCopying) -> UITargetedPreview? { anchor() }
        func contextMenuInteraction(_ i: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, dismissalPreviewForItemWithIdentifier id: any NSCopying) -> UITargetedPreview? { anchor() }

        /// By place only: the names are empty on an iPhone unless an accessibility feature runs.
        private func tab(at p: CGPoint, in bar: UITabBar) -> (BarTab, CGRect)? {
            var frames: [CGRect] = []
            func look(_ v: UIView) {
                if v is UIControl {
                    let f = v.convert(v.bounds, to: bar)
                    // The shrunken tab and the round button are circles. The glass has a second copy of every tab with the same middle.
                    if f.width - f.height > 4, !frames.contains(where: { abs($0.midX - f.midX) < 8 }) { frames.append(f) }
                }
                v.subviews.forEach(look)
            }
            look(bar)
            frames.sort { $0.minX < $1.minX }
            guard frames.count == tabs.count, let i = frames.indices.min(by: { abs(frames[$0].midX - p.x) < abs(frames[$1].midX - p.x) }),
                  frames[i].insetBy(dx: -6, dy: -6).contains(p) else { return nil }
            return (tabs[i], frames[i])
        }
    }
}
#endif
