import ImageIO
import SwiftUI

/// Where a Spinda has its four spots (0.8.10): one byte per spot, 16 × 16 positions each, in a number the games keep per Pokémon.
/// Shapes and start points are those of Diamond, Pearl, Platinum, HeartGold and SoulSilver, whose picture the pixel sprite still is; see docs/technical.md.
struct SpindaSpots: Hashable {
    static let pokemonID = 327
    static let count = 4
    /// Every spot in the middle of its range.
    static let centered = SpindaSpots(value: 0x8888_8888)

    /// The pattern as drawn: spot 1 in the lowest byte, x in its low half.
    private(set) var value: UInt32

    init(value: UInt32) { self.value = value }

    /// Eight hex digits, as saved and as typed.
    init?(_ text: String?) {
        guard let text, text.count == 8, text.allSatisfy({ $0.isASCII && $0.isHexDigit }), let v = UInt32(text, radix: 16) else { return nil }
        value = v
    }

    var text: String { String(format: "%08X", value) }

    /// How far a spot is from its first position, 0–15 each way.
    func offset(_ spot: Int) -> (x: Int, y: Int) {
        let byte = Int(value >> UInt32(8 * spot)) & 0xFF
        return (byte & 15, byte >> 4)
    }

    /// Stops at the edge of the spot's range.
    mutating func move(_ spot: Int, toX x: Int, y: Int) {
        let byte = UInt32(min(max(y, 0), 15) << 4 | min(max(x, 0), 15))
        value = value & ~(0xFF << UInt32(8 * spot)) | byte << UInt32(8 * spot)
    }

    // MARK: The number in the game

    /// Brilliant Diamond and Shining Pearl read the bytes the other way round.
    init?(number: String, in game: Game) {
        guard let spots = SpindaSpots(number) else { return nil }
        self.init(value: Self.isReversed(game) ? spots.value.byteSwapped : spots.value)
    }

    func number(in game: Game) -> String {
        Self.isReversed(game) ? SpindaSpots(value: value.byteSwapped).text : text
    }

    private static func isReversed(_ game: Game) -> Bool { game == .brilliantDiamond || game == .shiningPearl }

    // MARK: Drawing

    /// The rows of each spot (y, first x, last x) on the 96 × 96 pixel sprite, with an offset of 0.
    static let shapes: [[(y: Int, x: ClosedRange<Int>)]] = [
        shape(top: 15, [27...30, 26...31, 25...32, 25...32, 25...32, 25...32, 26...31, 27...30]),
        shape(top: 17, [51...54, 50...55, 49...56, 49...56, 49...56, 49...56, 50...55, 51...54]),
        shape(top: 33, [30...32, 29...33, 28...34, 28...34, 28...34, 28...34, 28...34, 29...33, 30...32]),
        shape(top: 33, [43...45, 41...47, 40...48, 40...48, 40...48, 40...48, 40...48, 40...48, 41...47, 43...45])
    ]

    /// The table is made for a sprite of 80 × 80, which sits 6 to the right and 8 down in the one of 96 × 96. The games take 8 off each offset.
    private static func shape(top: Int, _ rows: [ClosedRange<Int>]) -> [(y: Int, x: ClosedRange<Int>)] {
        rows.enumerated().map { (top + $0.offset, $0.element.lowerBound - 2 ... $0.element.upperBound - 2) }
    }

    /// The part of the sprite that is shown.
    static let crop = CGRect(x: 18, y: 20, width: 54, height: 54)

    /// The square around a spot, on the sprite.
    func frame(_ spot: Int) -> CGRect {
        let rows = Self.shapes[spot], o = offset(spot)
        let x = rows.map(\.x.lowerBound).min()!, right = rows.map(\.x.upperBound).max()!
        return CGRect(x: x + o.x, y: rows[0].y + o.y, width: right - x + 1, height: rows.count)
    }

    /// Fur in light and shadow becomes a spot in light and shadow; everything else stays.
    private static func spotColor(_ rgb: Int, shiny: Bool) -> Int? {
        switch rgb {
        case 0xE6D5A4: shiny ? 0xA4CD10 : 0xEE524A
        case 0xCDA473: shiny ? 0x7B9C00 : 0xBD4A31
        default: nil
        }
    }

    /// Paints the spots on RGBA pixels of the sprite. A pixel two spots share is painted once.
    func paint(_ pixels: inout [UInt8], width: Int, height: Int, shiny: Bool) {
        for spot in 0..<Self.count {
            let o = offset(spot)
            for row in Self.shapes[spot] {
                for x in row.x {
                    let px = x + o.x, py = row.y + o.y
                    guard px < width, py < height else { continue }
                    let i = (py * width + px) * 4
                    let rgb = Int(pixels[i]) << 16 | Int(pixels[i + 1]) << 8 | Int(pixels[i + 2])
                    guard pixels[i + 3] == 255, let new = Self.spotColor(rgb, shiny: shiny) else { continue }
                    pixels[i] = UInt8(new >> 16); pixels[i + 1] = UInt8(new >> 8 & 0xFF); pixels[i + 2] = UInt8(new & 0xFF)
                }
            }
        }
    }

    /// The pixel sprite in `file` with the spots on it, cropped. Read straight from the file, so the colors stay the sprite's own.
    func image(from file: URL, shiny: Bool) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let sprite = CGImageSourceCreateImageAtIndex(source, 0, nil),
              sprite.width == 96, sprite.height == 96, let space = sprite.colorSpace else { return nil }
        let w = sprite.width, h = sprite.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        return pixels.withUnsafeMutableBytes { raw -> CGImage? in
            guard let context = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: space.model == .indexed ? space.baseColorSpace ?? space : space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.draw(sprite, in: CGRect(x: 0, y: 0, width: w, height: h))
            var copy = Array(raw)
            paint(&copy, width: w, height: h, shiny: shiny)
            raw.copyBytes(from: copy)
            return context.makeImage()?.cropping(to: Self.crop)
        }
    }
}

extension CaughtRecord {
    /// Its spots, for a Spinda whose pattern was entered. "" is kept once it was taken out, so other devices take it out too.
    var spots: SpindaSpots? {
        get { pokemonID == SpindaSpots.pokemonID ? SpindaSpots(spotsRaw) : nil }
        set { if newValue != SpindaSpots(spotsRaw) { spotsRaw = newValue?.text ?? "" } }
    }
}
