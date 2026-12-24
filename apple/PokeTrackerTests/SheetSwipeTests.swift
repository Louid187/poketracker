import XCTest
@testable import PokeTracker

final class SheetSwipeTests: XCTestCase {
    private final class Asked: NSObject, UIAdaptivePresentationControllerDelegate {
        var attempts = 0, allowed = false
        func presentationControllerShouldDismiss(_ sheet: UIPresentationController) -> Bool { allowed }
        func presentationControllerDidAttemptToDismiss(_ sheet: UIPresentationController) { attempts += 1 }
    }

    /// An open page goes back; the first page keeps what the form decides, such as staying open with unsaved changes.
    @MainActor func testSwipeClosesOnlyTheOpenPage() {
        let root = UIViewController(), nav = UINavigationController(rootViewController: UIViewController())
        root.addChild(nav)
        let sheet = UIPresentationController(presentedViewController: root, presenting: nil)
        let own = Asked(), handler = SheetSwipe.Handler()
        handler.original = own

        nav.pushViewController(UIViewController(), animated: false)
        own.allowed = true
        XCTAssertFalse(handler.presentationControllerShouldDismiss(sheet))
        handler.presentationControllerDidAttemptToDismiss(sheet)
        XCTAssertEqual(own.attempts, 0)

        nav.setViewControllers([UIViewController()], animated: false)
        XCTAssertTrue(handler.presentationControllerShouldDismiss(sheet))
        own.allowed = false
        XCTAssertFalse(handler.presentationControllerShouldDismiss(sheet))
        handler.presentationControllerDidAttemptToDismiss(sheet)
        XCTAssertEqual(own.attempts, 1)
    }
}
