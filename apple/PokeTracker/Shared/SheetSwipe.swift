#if os(iOS)
import SwiftUI
import UIKit

/// Swiping down on a page inside a sheet goes back one page instead of closing the whole sheet (user, 2026-12-24).
/// On the sheet's first page it closes the sheet as usual. Every `appSheet` has it.
struct SheetSwipe: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Finder { Finder() }
    func updateUIViewController(_ finder: Finder, context: Context) { finder.install() }

    final class Finder: UIViewController {
        private let handler = Handler()

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
        }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            install()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        func install() {
            var top: UIViewController = self
            while let parent = top.parent { top = parent }
            guard top.presentingViewController != nil, let sheet = top.presentationController, sheet.delegate !== handler else { return }
            handler.original = sheet.delegate
            sheet.delegate = handler
        }
    }

    /// Stands before SwiftUI's own delegate and passes on everything else.
    final class Handler: NSObject, UIAdaptivePresentationControllerDelegate {
        weak var original: UIAdaptivePresentationControllerDelegate?

        override func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || original?.responds(to: selector) == true }
        override func forwardingTarget(for selector: Selector!) -> Any? { original }

        func presentationControllerShouldDismiss(_ sheet: UIPresentationController) -> Bool {
            if Self.pages(in: sheet.presentedViewController) != nil { return false }
            return original?.presentationControllerShouldDismiss?(sheet) ?? true
        }

        func presentationControllerDidAttemptToDismiss(_ sheet: UIPresentationController) {
            if let pages = Self.pages(in: sheet.presentedViewController) {
                pages.popViewController(animated: true)
            } else {
                original?.presentationControllerDidAttemptToDismiss?(sheet)
            }
        }

        /// The navigation inside the sheet, when a page is open in it.
        static func pages(in controller: UIViewController) -> UINavigationController? {
            if let nav = controller as? UINavigationController, nav.viewControllers.count > 1 { return nav }
            for child in controller.children {
                if let nav = pages(in: child) { return nav }
            }
            return nil
        }
    }
}

/// Everything lying over the tabs, for a tap on a widget.
@MainActor
enum OpenSheets {
    /// Closes it, then goes on. A form with something entered stays, and nothing else happens.
    static func close(then go: @escaping () -> Void) {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard let root = windows.first?.rootViewController, let first = root.presentedViewController else { return go() }
        var next: UIViewController? = first
        while let sheet = next {
            if holdsInput(sheet) { return }
            next = sheet.presentedViewController
        }
        root.dismiss(animated: true, completion: go)
    }

    static func holdsInput(_ controller: UIViewController) -> Bool {
        controller.isModalInPresentation || controller.children.contains(where: holdsInput)
    }
}
#endif
