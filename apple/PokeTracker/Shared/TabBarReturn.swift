#if os(iOS)
import SwiftUI
import UIKit

/// Brings the tabs back together with the way back from a page that hides them. SwiftUI alone waits until the animation is over.
struct TabBarReturn: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Watcher { Watcher() }
    func updateUIViewController(_ watcher: Watcher, context: Context) {}
    static func dismantleUIViewController(_ watcher: Watcher, coordinator: ()) { TabBarState.shared.hiding.remove(ObjectIdentifier(watcher)) }

    final class Watcher: UIViewController {
        /// Kept: while the page closes it isn't reachable any more.
        private weak var tabs: UITabBarController?
        private weak var pages: UINavigationController?
        private weak var page: UIViewController?

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
        }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            // The strip goes with the tabs.
            TabBarState.shared.hiding.insert(ObjectIdentifier(self))
            tabs = tabBarController
            pages = navigationController
            var top: UIViewController = self
            while let parent = top.parent, !(parent is UINavigationController) { top = parent }
            page = top
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            TabBarState.shared.hiding.remove(ObjectIdentifier(self))
            // Only on the way back, not when another page or a sheet opens.
            guard let tabs, let pages, let page, !pages.viewControllers.contains(page) else { return }
            tabs.setTabBarHidden(false, animated: animated)
            // A swipe back that is let go of halfway.
            pages.transitionCoordinator?.notifyWhenInteractionChanges { context in
                if context.isCancelled { tabs.setTabBarHidden(true, animated: true) }
            }
        }
    }
}
#endif
