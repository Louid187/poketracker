import AppKit
import SwiftData
import SwiftUI

@main
struct PokeTrackerMacApp: App {
    @AppStorage(MacSettings.menuBarKey) private var menuBar = true
    @NSApplicationDelegateAdaptor(MacDelegate.self) private var delegate

    var body: some Scene {
        Window("PokeTracker", id: "main") {
            if !MacSession.isTesting { MacRoot { RootView(test: $0).modifier(MacLook()) } }
        }
        .defaultSize(width: 1340, height: 860)
        .commands { MacCommands() }

        MenuBarExtra(isInserted: MacSession.isTesting ? .constant(false) : $menuBar) {
            MacRoot { _ in CounterView(floating: false) }
        } label: {
            MacRoot { _ in MenuBarLabel() }
        }
        .menuBarExtraStyle(.window)
    }
}

enum MacSettings {
    static let menuBarKey = "menuBarCounter"
    static let iconKey = "macAppIcon"
    /// The hunt of both counters; empty = the one being hunted.
    static let huntKey = "counterHunt"
}

/// The data every window of the app works on: the real one or Test Mode's. Switching starts over.
struct MacRoot<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content

    var body: some View {
        let mode = TestMode.shared
        content(mode.isOn)
            .id("\(mode.isOn)-\(mode.generation)")
            .modelContainer(AppData.container(test: mode.isOn))
            .defaultAppStorage(mode.isOn ? AppData.testDefaults : .standard)
    }
}

/// With colors the window is dark, also on a light Mac.
struct MacLook: ViewModifier {
    func body(content: Content) -> some View { content.preferredColorScheme(AppLook.shared.colored ? .dark : nil) }
}

/// One sync service for the whole app: it goes on while the window is closed and only the counters are in use.
@MainActor
enum MacSession {
    static let isTesting = NSClassFromString("XCTestCase") != nil
    private static var current: (test: Bool, generation: Int, sync: SyncService)?

    static func sync(test: Bool) -> SyncService {
        let generation = TestMode.shared.generation
        if let current, current.test == test, current.generation == generation { return current.sync }
        current?.sync.setActive(false)
        SidebarState.shared.pages = [:]
        AppRouter.shared.place = nil
        let sync = SyncService(defaults: test ? AppData.testDefaults : .standard, test: test)
        current = (test, generation, sync)
        return sync
    }
}

final class MacDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !MacSession.isTesting else { return }
        NSWindow.allowsAutomaticWindowTabbing = false
        MacIcon.apply()
        FloatingCounter.shared.restore()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        guard !MacSession.isTesting else { return }
        try? AppData.container(test: TestMode.shared.isOn).mainContext.save()
    }
}

struct MacCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                openWindow(id: "main")
                SidebarState.shared.showingSettings = true
            }
            .keyboardShortcut(",")
        }
        CommandGroup(before: .sidebar) {
            ForEach(AppTab.allCases) { tab in
                Button(tab.name) {
                    openWindow(id: "main")
                    SidebarState.shared.tab = tab
                }
            }
            Button("Global Search") {
                openWindow(id: "main")
                SearchState.shared.open()
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
            Divider()
        }
        CommandGroup(before: .windowArrangement) {
            Button(FloatingCounter.shared.isShown ? "Hide Floating Counter" : "Show Floating Counter") { FloatingCounter.shared.toggle() }
        }
    }
}

/// The Dock icon, chosen like on the iPhone. macOS shows it while the app runs.
@MainActor
enum MacIcon {
    static var current: Int? { UserDefaults.standard.object(forKey: MacSettings.iconKey) as? Int }

    static func set(_ pokemonID: Int?) {
        UserDefaults.standard.set(pokemonID, forKey: MacSettings.iconKey)
        apply()
    }

    static func apply() {
        guard let id = current else {
            NSApp.applicationIconImage = nil
            return
        }
        Task {
            guard let sprite = await SpriteStore.shared.image(id: id, shiny: true, style: .home), current == id else { return }
            let renderer = ImageRenderer(content: DockIcon(sprite: sprite))
            renderer.scale = 2
            if let image = renderer.nsImage { NSApp.applicationIconImage = image }
        }
    }
}

/// The icon in the shape and margins of Mac icons.
struct DockIcon: View {
    let sprite: NSImage

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.20, green: 0.14, blue: 0.40), Color(red: 0.04, green: 0.04, blue: 0.10)],
                           center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 154)
            Image(nsImage: sprite).resizable().interpolation(.high).scaledToFit().padding(20)
        }
        .frame(width: 206, height: 206)
        .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
        .frame(width: 256, height: 256)
    }
}
