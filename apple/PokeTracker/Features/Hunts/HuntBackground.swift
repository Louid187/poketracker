import SwiftUI

extension PokemonType {
    /// The usual colour of each type.
    static func hex(_ type: String) -> UInt32 {
        switch type {
        case "normal": 0xA8A77A
        case "fire": 0xEE8130
        case "water": 0x6390F0
        case "grass": 0x7AC74C
        case "electric": 0xF7D02C
        case "ice": 0x96D9D6
        case "fighting": 0xC22E28
        case "poison": 0xA33EA1
        case "ground": 0xE2BF65
        case "flying": 0xA98FF3
        case "psychic": 0xF95587
        case "bug": 0xA6B91A
        case "rock": 0xB6A136
        case "ghost": 0x735797
        case "dragon": 0x6F35FC
        case "dark": 0x705746
        case "steel": 0xB7B7CE
        case "fairy": 0xD685AD
        // A page's own color.
        default: (type.hasPrefix("#") ? UInt32(type.dropFirst(), radix: 16) : nil) ?? 0x888888
        }
    }

    static func color(_ type: String) -> Color {
        let hex = hex(type)
        return Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                     blue: Double(hex & 0xFF) / 255)
    }
}

/// The angled shapes of a Pokémon's page over the whole hunt screen.
struct HuntBackground: View {
    let types: [String]

    /// Black text reads better on it.
    var isBright: Bool { AppLook.shared.colored && PokemonType.isBright(types.first ?? "normal") }

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                Color.page
                if AppLook.shared.colored {
                    let first = types.first ?? "normal", last = types.last ?? "normal"
                    let range = EntryFacets.range(darkText: isBright)
                    // Taller than the screen: the points at its end stay below it.
                    EntryFacets(first: TypeShade.color(first, .dark, luminance: range.first),
                                last: first != last ? TypeShade.color(last, .dark, luminance: range.second) : nil, darkText: isBright)
                        .frame(height: g.size.height * 1.7)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
