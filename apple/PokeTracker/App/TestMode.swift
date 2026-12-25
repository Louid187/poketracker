import SwiftData
import SwiftUI

/// Where the app keeps its data. Test mode (0.6.7) has a database, settings, sync identity and sync channel
/// of its own; the real ones aren't opened while it's on.
enum AppData {
    static let testKey = "testMode"
    #if os(macOS)
    /// Follows the bundle ID, so debug builds have test settings of their own.
    static let testSuite = "\(Bundle.main.bundleIdentifier ?? "app.louid.poketracker").test"
    #else
    static let testSuite = "app.louid.poketracker.test"
    #endif
    static let testDefaults = UserDefaults(suiteName: testSuite)!

    static var isTest: Bool { UserDefaults.standard.bool(forKey: testKey) }
    static var defaults: UserDefaults { isTest ? testDefaults : .standard }

    static let models: [any PersistentModel.Type] = [
        Hunt.self, CaughtRecord.self, RoutePlan.self, GameProfile.self, Wish.self, BingoCard.self, Team.self,
        HuntDay.self, TrashItem.self, SyncMeta.self
    ]

    static func testStoreURL() throws -> URL {
        let folder = Platform.supportFolder
            .appending(path: "TestMode", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "test.store")
    }

    /// Opened on first use only.
    static let mainContainer: ModelContainer = {
        #if os(macOS)
        // The default place is shared with every other app on the Mac.
        open(ModelConfiguration(url: Platform.supportFolder.appending(path: "PokeTracker.store")))
        #else
        open(ModelConfiguration())
        #endif
    }()
    static let testContainer: ModelContainer = {
        do { return open(ModelConfiguration("Test", url: try testStoreURL())) }
        catch { fatalError("Can't create the test folder: \(error)") }
    }()
    static func container(test: Bool) -> ModelContainer { test ? testContainer : mainContainer }

    private static func open(_ configuration: ModelConfiguration) -> ModelContainer {
        do { return try ModelContainer(for: Schema(models), configurations: configuration) }
        catch { fatalError("Can't open the database: \(error)") }
    }

    /// Settings about this device rather than the collection; copied so test mode looks the same.
    static let copiedSettings = [
        SpriteStyle.storageKey, AppLook.storageKey, GameLogos.enabledKey,
        HuntMilestone.enabledKey, UpdateCheck.enabledKey, UpdateCheck.lastSeenVersionKey, "collectionLayout", SearchPull.key
    ]

    static func copySettings(from: UserDefaults = .standard, to: UserDefaults = testDefaults) {
        for key in copiedSettings { to.set(from.object(forKey: key), forKey: key) }
        to.set(true, forKey: DataMigration.doneKey)
    }

    /// Empties a database without delete markers, so linked devices keep theirs.
    static func erase(_ context: ModelContext) throws {
        func all<T: PersistentModel>(_ type: T.Type) throws {
            for item in try context.fetch(FetchDescriptor<T>()) { context.delete(item) }
        }
        for type in models { try all(type) }
        try context.save()
    }
}

/// Switches the whole app between the real data and test mode.
@MainActor @Observable
final class TestMode {
    static let shared = TestMode()
    private(set) var isOn = AppData.isTest
    /// Changes when the app has to start over on the current data.
    private(set) var generation = 0

    func set(_ on: Bool) {
        guard on != isOn else { return }
        try? AppData.container(test: isOn).mainContext.save()
        TrashUndo.shared.clear()
        if on { AppData.copySettings() }
        UserDefaults.standard.set(on, forKey: AppData.testKey)
        isOn = on
        AppLook.shared.reload()
        PageColors.shared.reload()
    }

    /// Deletes everything in test mode, its sync link included.
    func deleteTestData() throws {
        guard isOn else { return }
        TrashUndo.shared.clear()
        try AppData.erase(AppData.testContainer.mainContext)
        AppData.testDefaults.removePersistentDomain(forName: AppData.testSuite)
        AppData.copySettings()
        AppLook.shared.reload()
        PageColors.shared.reload()
        generation += 1
    }
}

/// The strip that shows test mode is on.
struct TestModeStrip: View {
    var body: some View {
        Label("Test Mode · Your Data Is Safe", systemImage: "flask.fill")
            .font(.caption.bold())
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(.orange)
    }
}

struct TestModeSwitch: View {
    let sync: SyncService
    /// Closes Settings.
    let close: () -> Void
    @State private var confirming = false
    private let mode = TestMode.shared

    var body: some View {
        VStack(spacing: 6) {
            SettingSwitch("Test Mode", isOn: Binding(get: { mode.isOn }, set: { on in
                // The app starts over on the other data: let Settings close first.
                close()
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    sync.setActive(false)
                    mode.set(on)
                }
            }))
            if mode.isOn {
                Button(role: .destructive) { confirming = true } label: {
                    Label("Delete Test Data", systemImage: "trash").font(.headline).foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 46).background(Color.box(0.12), in: .capsule)
                }
                .buttonStyle(OpenRowStyle())
            }
        }
        .confirmationDialog("Delete everything in Test Mode? Your real data isn't touched.", isPresented: $confirming,
                            titleVisibility: .visible) {
            Button("Delete Test Data", role: .destructive) {
                close()
                Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    sync.setActive(false)
                    // Nothing else shows an error once Settings is closed; the data then simply stays.
                    try? mode.deleteTestData()
                }
            }
        }
    }
}
