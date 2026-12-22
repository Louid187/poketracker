import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import PokeTracker

@MainActor
final class MacTests: XCTestCase {
    private var container: ModelContainer!

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func hunt(_ id: Int) -> Hunt {
        let h = Hunt(pokemonID: id, game: .scarlet, method: .randomEncounter, settings: HuntSettings())
        container.mainContext.insert(h)
        return h
    }

    /// Debug builds and tests must never open the real collection, nor the file other apps share.
    func testDebugBuildsKeepTheirOwnData() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "app.louid.poketracker.debug")
        XCTAssertEqual(Platform.supportFolder.lastPathComponent, "PokeTracker Debug")
        XCTAssertEqual(AppData.testSuite, "app.louid.poketracker.debug.test")
        let url = AppData.mainContainer.configurations.first?.url
        XCTAssertEqual(url?.deletingLastPathComponent().lastPathComponent, "PokeTracker Debug")
        XCTAssertEqual(url?.lastPathComponent, "PokeTracker.store")
    }

    func testOnlyTheMacFileIsAnnounced() {
        XCTAssertTrue(UpdateCheck.isOurs("PokeTracker-macOS-0.9.0.zip"))
        XCTAssertFalse(UpdateCheck.isOurs("PokeTracker-Windows-0.9.0.zip"))
        XCTAssertFalse(UpdateCheck.isOurs("PokeTracker-0.9.0.ipa"))
        XCTAssertEqual(Platform.sync, "macos")
    }

    func testCountersShowTheChosenHuntWhileItCanBeCounted() {
        let a = hunt(25), b = hunt(6)
        b.addEncounters(1)
        XCTAssertEqual(CounterHunt.pick([a, b], chosen: "")?.pokemonID, 6)
        XCTAssertEqual(CounterHunt.pick([a, b], chosen: a.id.uuidString)?.pokemonID, 25)
        a.setOnHold(true)
        XCTAssertEqual(CounterHunt.pick([a, b], chosen: a.id.uuidString)?.pokemonID, 6)
        b.setOnHold(true)
        XCTAssertNil(CounterHunt.pick([a, b], chosen: ""))
    }

    /// Clicks in the floating counter must not take the keyboard from the app in front.
    func testTheFloatingCounterStaysAboveAndDoesNotActivate() throws {
        let counter = FloatingCounter()
        let panel = counter.make(CounterView(floating: true).modelContainer(container))
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertEqual(panel.level, .floating)
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertTrue(panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]))
    }

    /// A page opened from the list replaces what the side page shows.
    func testOpeningFromTheListReplacesThePage() {
        var path = NavigationPath()
        path.append(1); path.append(2)
        let opener = PaneOpener(selected: nil) { _, open in
            var new = NavigationPath()
            open(&new)
            path = new
        }
        opener(3)
        XCTAssertEqual(path.count, 1)
    }

    func testSpritesAreShrunkToTheirPixels() throws {
        let big = NSImage(size: NSSize(width: 512, height: 512), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        let data = try XCTUnwrap(Platform.resizedPNG(big, to: 256))
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: data))
        XCTAssertEqual(bitmap.pixelsWide, 256)
        XCTAssertEqual(bitmap.colorAt(x: 128, y: 128)?.redComponent ?? 0, 1, accuracy: 0.1)
    }
}
