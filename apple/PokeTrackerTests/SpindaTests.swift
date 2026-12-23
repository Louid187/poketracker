import SwiftData
import XCTest
@testable import PokeTracker

/// Spinda's spots (0.8.10).
final class SpindaTests: XCTestCase {
    private func spinda(_ spots: String?) -> CaughtRecord {
        let r = CaughtRecord(pokemonID: SpindaSpots.pokemonID, isShiny: false, game: .soulSilver, method: nil)
        r.spots = SpindaSpots(spots)
        return r
    }

    /// The games' own rule: 0x87654321 gives spot 1 x 1 and y 2, spot 2 x 3 and y 4, and so on.
    func testNumber() throws {
        let s = try XCTUnwrap(SpindaSpots("87654321"))
        XCTAssertEqual((0..<4).map { s.offset($0).x }, [1, 3, 5, 7])
        XCTAssertEqual((0..<4).map { s.offset($0).y }, [2, 4, 6, 8])
        XCTAssertEqual(s.text, "87654321")
        XCTAssertEqual(SpindaSpots("0000000f")?.text, "0000000F")
        for bad in ["", "123", "123456789", "1234567G", "+1234567"] { XCTAssertNil(SpindaSpots(bad), bad) }
    }

    func testMoveStopsAtTheEdge() {
        var s = SpindaSpots.centered
        s.move(2, toX: 20, y: -3)
        XCTAssertEqual(s.text, "880F8888")
        s.move(3, toX: 1, y: 2)
        XCTAssertEqual(s.text, "210F8888")
    }

    func testBrilliantDiamondReadsItBackwards() {
        XCTAssertEqual(SpindaSpots(number: "12345678", in: .brilliantDiamond)?.text, "78563412")
        XCTAssertEqual(SpindaSpots(number: "12345678", in: .shiningPearl)?.number(in: .shiningPearl), "12345678")
        XCTAssertEqual(SpindaSpots(number: "12345678", in: .soulSilver)?.text, "12345678")
    }

    /// Only fur is painted, light and shadow apart, and shared pixels once.
    func testPaint() {
        let w = 96
        var fur = [UInt8](), dark = [UInt8](), other = [UInt8]()
        for _ in 0..<w * w { fur += [0xE6, 0xD5, 0xA4, 255]; dark += [0xCD, 0xA4, 0x73, 255]; other += [0x10, 0x10, 0x10, 255] }
        func count(_ px: [UInt8], _ rgb: [UInt8]) -> Int { stride(from: 0, to: px.count, by: 4).filter { Array(px[$0..<$0 + 3]) == rgb }.count }
        var a = fur, b = dark, c = other, d = fur
        SpindaSpots.centered.paint(&a, width: w, height: w, shiny: false)
        SpindaSpots.centered.paint(&b, width: w, height: w, shiny: true)
        SpindaSpots.centered.paint(&c, width: w, height: w, shiny: false)
        XCTAssertEqual(count(a, [0xEE, 0x52, 0x4A]), 52 + 52 + 51 + 74)
        XCTAssertEqual(count(b, [0x7B, 0x9C, 0x00]), 52 + 52 + 51 + 74)
        XCTAssertEqual(c, other)
        // With all offsets at 8 the spots are where the 80 × 80 table has them, 6 to the right and 8 down.
        let i = ((15 + 8) * w + 27 + 6) * 4
        XCTAssertEqual(Array(a[i..<i + 3]), [0xEE, 0x52, 0x4A])
        XCTAssertEqual(Array(a[i - 4..<i - 1]), [0xE6, 0xD5, 0xA4])
        // Spots 3 and 4 overlap when pushed together.
        SpindaSpots("808F8888")!.paint(&d, width: w, height: w, shiny: false)
        XCTAssertLessThan(count(d, [0xEE, 0x52, 0x4A]), 52 + 52 + 51 + 74)
    }

    func testDraft() {
        let r = spinda("12345678")
        var d = CatchDraft(r)
        XCTAssertEqual(d.spots?.text, "12345678")
        d.spots = nil
        d.apply(to: r)
        XCTAssertEqual(r.spotsRaw, "")
        XCTAssertNil(r.spots)
        d.spots = .centered
        d.change(pokemonID: 25)
        XCTAssertNil(d.spots)
        XCTAssertNil(spinda(nil).spotsRaw)
    }

    @MainActor func testBackupAndSync() throws {
        let a = try LiveSyncTests.Device(), b = try LiveSyncTests.Device()
        let r = spinda("0A1B2C3D")
        a.context.insert(r)
        XCTAssertEqual(try Backup.load(Backup(hunts: [], shinies: [r]).data()).shinies.first?.spots, "0A1B2C3D")
        try a.send(b)
        func other() throws -> CaughtRecord { try XCTUnwrap(b.context.fetch(FetchDescriptor<CaughtRecord>()).first) }
        XCTAssertEqual(try other().spots?.text, "0A1B2C3D")
        r.spots = nil
        try a.send(b)
        XCTAssertNil(try other().spots)
        XCTAssertEqual(try other().spotsRaw, "")
    }
}
