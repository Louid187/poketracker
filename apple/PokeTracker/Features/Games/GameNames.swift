import SwiftUI

/// Game names are shown in their game's color wherever the app draws them itself (menus and titles can't).
extension Game {
    var color: Color { Color.readable(hex: OddsTable.game(self).color) }

    var nameText: Text { Text(name).foregroundStyle(color) }

    private var hex: UInt32 { OddsTable.game(self).color.flatMap { UInt32($0.dropFirst(), radix: 16) } ?? 0x888888 }
    /// `color` as numbers, for the widgets.
    var readableHex: (light: UInt32, dark: UInt32) {
        func number(_ c: [Double]) -> UInt32 { c.reduce(0) { $0 << 8 | UInt32(($1 * 255).rounded()) } }
        return (number(ReadableColor.mixed(hex, dark: false)), number(ReadableColor.mixed(hex, dark: true)))
    }
    /// A filled badge in the game's color, and the text on it.
    var badgeColor: Color {
        let c = ReadableColor.components(hex)
        return Color(red: c[0], green: c[1], blue: c[2])
    }
    var badgeTextColor: Color { ReadableColor.luminance(ReadableColor.components(hex)) > 0.35 ? .black : .white }

    /// The name in color if the text is exactly a game's name, otherwise the plain text.
    static func coloredName(_ text: String) -> Text {
        allCases.first { $0.name == text }?.nameText ?? Text(text)
    }
}

extension Sequence where Element == Game {
    /// "X · Y", each in its color.
    func namesText(separator: String = " · ") -> Text {
        let names = map(\.nameText)
        guard let first = names.first else { return Text(verbatim: "") }
        return names.dropFirst().reduce(first) { Text("\($0)\(separator)\($1)") }
    }
}

extension Location {
    var nameText: Text {
        switch self {
        case .game(let g): g.nameText
        case .home: Text(name)
        }
    }
}

extension CaughtRecord {
    /// `gameLabel` in color.
    var gameText: Text {
        guard let moved = currentlyIn else { return game.nameText }
        return Text("\(game.nameText) → \(moved.nameText)")
    }
}

extension GameProfile {
    /// The save file's name, in the game's color while it's just the game's name.
    var nameText: Text { displayName == game.name ? game.nameText : Text(displayName) }
}

extension Color {
    /// The color, lightened on dark backgrounds or darkened on light ones until text in it can be read.
    static func readable(hex: String?) -> Color {
        guard let hex, let value = UInt32(hex.dropFirst(), radix: 16) else { return .secondary }
        #if os(macOS)
        return Color(NSColor(name: nil) { ReadableColor.adjusted(value, dark: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua) })
        #else
        return Color(UIColor { ReadableColor.adjusted(value, dark: $0.userInterfaceStyle == .dark) })
        #endif
    }
}

enum ReadableColor {
    /// Contrast text needs against its background.
    static let contrast = 4.5

    static func adjusted(_ hex: UInt32, dark: Bool) -> UIColor {
        let c = mixed(hex, dark: dark)
        return UIColor(red: CGFloat(c[0]), green: CGFloat(c[1]), blue: CGFloat(c[2]), alpha: 1)
    }

    static func mixed(_ hex: UInt32, dark: Bool) -> [Double] {
        let base = components(hex)
        // The lightest dark row and the darkest light background the app uses.
        let background = luminance(components(dark ? 0x2C2C2E : 0xF2F2F7))
        let target: Double = dark ? 1 : 0
        for step in 0...20 {
            let c = base.map { $0 + (target - $0) * Double(step) / 20 }
            if ratio(luminance(c), background) >= contrast { return c }
        }
        return [target, target, target]
    }

    static func components(_ hex: UInt32) -> [Double] {
        [hex >> 16 & 0xFF, hex >> 8 & 0xFF, hex & 0xFF].map { Double($0) / 255 }
    }

    static func luminance(_ c: [Double]) -> Double {
        let l = c.map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
    }

    static func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
}

struct TypeBadge: View {
    let type: String
    /// Bigger, for the weaknesses on a Pokémon's page.
    var large = false

    var body: some View {
        Text(Terms.type(type))
            .font(large ? .subheadline.bold() : .caption.bold())
            .foregroundStyle(PokemonType.textColor(type))
            .padding(.horizontal, large ? 11 : 8)
            .padding(.vertical, large ? 0 : 2)
            .frame(minHeight: large ? 28 : nil)
            .background(Capsule().fill(PokemonType.color(type)))
    }
}

extension PokemonType {
    /// Black on the type colors where it reads better than white; white stays on Fighting, Poison, Ghost, Dragon and Dark.
    static func textColor(_ type: String) -> Color { isBright(type) ? .black : .white }

    static func isBright(_ type: String) -> Bool {
        ReadableColor.luminance(ReadableColor.components(hex(type))) > 0.18
    }
}

/// A game or Any.
struct OptionalGamePicker: View {
    @Binding var raw: String?

    var body: some View {
        Picker(selection: $raw) {
            Text("Any").tag(String?.none)
            ForEach(Game.allCases) { Text($0.name).tag(Optional($0.rawValue)) }
        } label: {
            Text("Game")
        } currentValueLabel: {
            raw.flatMap(Game.init(rawValue:))?.nameText ?? Text("Any")
        }
        .tint(raw.flatMap(Game.init(rawValue:))?.color)
        .id(raw)
    }
}
