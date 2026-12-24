import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PokeTracker

/// The Black/White sprites, still and moving (0.8.13).
final class MovingSpriteTests: XCTestCase {
    func testAddresses() {
        let base = "sprites/pokemon/versions/generation-v/black-white"
        let list = FormList.shared, unfezant = list.slot(521, form: nil, gender: .female)
        XCTAssertTrue(SpriteStyle.blackWhite.remoteURL(id: 387, shiny: false).path.hasSuffix("\(base)/387.png"))
        XCTAssertTrue(SpriteStyle.blackWhiteMoving.remoteURL(id: 387, shiny: true).path.hasSuffix("\(base)/animated/shiny/387.gif"))
        XCTAssertTrue(SpriteStyle.blackWhiteMoving.remoteURL(id: unfezant, shiny: false).path.hasSuffix("\(base)/animated/female/521.gif"))
        XCTAssertTrue(SpriteStyle.blackWhiteMoving.remoteURL(id: list.slot(201, form: "b", gender: nil), shiny: false).path.hasSuffix("animated/201-b.gif"))
        for e in list.extras(of: Pokedex.shared.entry(1012)!) { XCTAssertEqual(list.sprite(e.id, style: .blackWhite).file, "1012") }
        XCTAssertEqual(SpriteStore.shared.localURL(id: 25, shiny: false, style: .blackWhiteMoving).pathExtension, "gif")
        XCTAssertEqual(list.sprite(716, style: .blackWhiteMoving).file, "716-active")
        XCTAssertFalse(list.hasSprite(list.slot(133, form: nil, gender: .female), style: .blackWhiteMoving))
        XCTAssertTrue(list.hasSprite(133, style: .blackWhiteMoving))
        XCTAssertFalse(list.hasSprite(843, style: .blackWhiteMoving)) // the file shows Sandaconda
        XCTAssertTrue(list.hasSprite(844, style: .blackWhiteMoving))
        XCTAssertTrue(list.allSlots.allSatisfy { list.hasSprite($0, style: .blackWhite) })
        XCTAssertEqual(SpriteStyle.blackWhiteMoving.fileCount, SpriteStyle.blackWhite.fileCount * 2 - 6) // Eevee, and one file for both Xerneas
        XCTAssertEqual(SpriteStyle.blackWhiteMoving.still, .blackWhite)
        XCTAssertEqual(SpriteStyle.home.still, .home)
    }

    func testFramesAndTimes() throws {
        let data = NSMutableData()
        let out = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, 3, nil))
        for delay in [0.1, 0.3, 0.0] {
            let c = try XCTUnwrap(CGContext(data: nil, width: 20, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            c.setFillColor(red: delay, green: 0.5, blue: 0, alpha: 1)
            c.fill(CGRect(x: 0, y: 0, width: 20, height: 40))
            CGImageDestinationAddImage(out, try XCTUnwrap(c.makeImage()), [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: delay]] as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(out))
        let a = try XCTUnwrap(SpriteAnimation(data: data as Data))
        XCTAssertEqual(a.rects.count, 3)
        XCTAssertEqual(a.size, CGSize(width: 20, height: 40))
        // Each frame is whole and in its own place on the sheet.
        for (rect, red) in zip(a.rects, [0.1, 0.3, 0.0]) {
            let part = try XCTUnwrap(a.sheet.cropping(to: CGRect(x: rect.minX * Double(a.sheet.width), y: rect.minY * Double(a.sheet.height),
                                                                 width: rect.width * Double(a.sheet.width), height: rect.height * Double(a.sheet.height)).integral))
            XCTAssertEqual(part.width, 20)
            XCTAssertEqual(part.height, 40)
            var pixel = [UInt8](repeating: 0, count: 4)
            let c = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            c.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            XCTAssertEqual(Double(pixel[0]) / 255, red, accuracy: 0.05)
            XCTAssertEqual(pixel[3], 255)
        }
        XCTAssertEqual(a.duration, 0.5, accuracy: 0.001)
        for (t, want) in zip(a.times, [0, 0.2, 0.8, 1]) { XCTAssertEqual(t, want, accuracy: 0.001) }
        XCTAssertEqual(a.times.count, 4)
        XCTAssertNil(SpriteAnimation(data: Data("no picture".utf8)))
    }

    func testSizeBesideOtherSprites() {
        let view = CGSize(width: 192, height: 192)
        XCTAssertEqual(AnimatedSprite.frame(CGSize(width: 32, height: 42), in: view), CGRect(x: 64, y: 54, width: 64, height: 84))
        // Larger than the others: it still fits.
        XCTAssertEqual(AnimatedSprite.frame(CGSize(width: 192, height: 96), in: view), CGRect(x: 0, y: 48, width: 192, height: 96))
    }
}
