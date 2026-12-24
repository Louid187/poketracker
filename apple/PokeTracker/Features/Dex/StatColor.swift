import SwiftUI

/// One color per stat, the same everywhere in the app (user, 2026-12-23):
/// HP green, Attack yellow, Defense orange, Sp. Atk turquoise, Sp. Def blue, Speed purple.
enum StatColor {
    static let hex: [UInt32] = [0x4DCC59, 0xFAD133, 0xF58C2E, 0x33D1CC, 0x4585F5, 0xA866ED]

    /// For bars and other surfaces.
    static func bar(_ stat: Int) -> Color {
        let h = hex[stat]
        return Color(red: Double(h >> 16 & 0xFF) / 255, green: Double(h >> 8 & 0xFF) / 255, blue: Double(h & 0xFF) / 255)
    }

    /// For text, readable in light and dark mode.
    static func text(_ stat: Int) -> Color { .readable(hex: String(format: "#%06X", hex[stat])) }

    /// The stat's name in its color.
    static func name(_ stat: Int) -> Text { Text(Facts.statNames[stat]).foregroundStyle(text(stat)) }

    /// "3 Sp. Atk · 1 Speed", each in its color.
    static func effort(_ list: [(stat: Int, points: Int)], separator: String) -> Text {
        list.enumerated().reduce(Text(verbatim: "")) { all, e in
            let one = Text("\(e.element.points) \(Facts.statNames[e.element.stat])").foregroundStyle(text(e.element.stat))
            return e.offset == 0 ? one : all + Text(verbatim: separator) + one
        }
    }
}
