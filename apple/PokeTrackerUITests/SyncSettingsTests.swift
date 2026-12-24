import XCTest

final class SyncSettingsTests: XCTestCase {
    @MainActor
    func testSyncSettings() throws {
        let app = XCUIApplication()
        let version = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        app.launchArguments = ["-checkForUpdates", "NO", "-lastSeenVersion", version, "-sync.find", "NO"]
        app.launch()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let sync = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sync,")).firstMatch
        XCTAssertTrue(sync.waitForExistence(timeout: 5))
        if !sync.isHittable { app.swipeUp() }
        sync.tap()
        let toggle = app.switches["Find Devices"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertFalse(app.buttons["Connect by IP Address"].exists)
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        let connect = app.buttons["Connect by IP Address"].firstMatch
        XCTAssertTrue(connect.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Try Again"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        XCTAssertTrue(connect.waitForNonExistence(timeout: 5))
    }
}
