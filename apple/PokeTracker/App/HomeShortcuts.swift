#if os(iOS)
import SwiftUI
import UIKit

/// What holding PokeTracker's icon on the Home Screen shows.
@MainActor enum HomeShortcuts {
    struct Item: Equatable {
        let shortcut: Shortcut
        let name: String
    }

    static func set(_ items: [Item]) {
        UIApplication.shared.shortcutItems = items.map {
            UIApplicationShortcutItem(type: $0.shortcut.raw, localizedTitle: $0.name, localizedSubtitle: nil,
                                      icon: UIApplicationShortcutIcon(systemImageName: $0.shortcut.symbol))
        }
    }

    @discardableResult static func run(_ item: UIApplicationShortcutItem) -> Bool {
        guard let shortcut = Shortcut(raw: item.type) else { return false }
        OpenSheets.close { AppRouter.shared.run(shortcut) }
        return true
    }
}

/// SwiftUI has no way of its own to hear about them.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // The app was closed.
        if let item = options.shortcutItem { HomeShortcuts.run(item) }
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        completionHandler(HomeShortcuts.run(item))
    }
}
#endif
