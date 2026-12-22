import SwiftUI

/// Colour of the hunt screen, per device (0.6.0). `standard` follows the app theme (`AppTheme`).
enum HuntTheme: String, CaseIterable, Identifiable {
    case standard, targetType, red, orange, yellow, green, teal, blue, purple, pink
    static let storageKey = "huntTheme"
    var id: String { rawValue }

    var name: String {
        switch self {
        case .standard: "Same as App"
        case .targetType: "Target's Type"
        default: rawValue.capitalized
        }
    }

    /// The colour for a hunt, or nil for the default look.
    func color(for hunt: Hunt) -> Color? {
        switch self {
        case .standard: return nil
        case .targetType: return Self.typeColor(hunt)
        default: return fixedColor
        }
    }

    /// The colour the hunt screen shows. With the app on "Current Hunt's Type", the open hunt's own type wins.
    func screenColor(for hunt: Hunt, app: AppTheme, appColor: Color?) -> Color? {
        guard self == .standard else { return color(for: hunt) }
        return app == .currentHunt ? Self.typeColor(hunt) : appColor
    }

    /// The colour of the target's first type.
    static func typeColor(_ hunt: Hunt) -> Color? {
        let id = hunt.isArea ? (hunt.slots.first(where: \.isTarget) ?? hunt.slots.first)?.pokemonID ?? hunt.pokemonID
                             : hunt.pokemonID
        return Pokedex.shared.entry(id)?.types.first.map(PokemonType.color)
    }

    /// The colour of the fixed themes.
    var fixedColor: Color? {
        switch self {
        case .standard, .targetType: nil
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .teal: .teal
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        }
    }
}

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
        default: 0x888888
        }
    }

    static func color(_ type: String) -> Color {
        let hex = hex(type)
        return Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                     blue: Double(hex & 0xFF) / 255)
    }
}

/// Tints the hunt screen and gives it a soft gradient in the theme's colour.
struct HuntThemeModifier: ViewModifier {
    let color: Color?

    func body(content: Content) -> some View {
        if let color {
            content
                .tint(color)
                .background {
                    LinearGradient(colors: [color.opacity(0.38), color.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                }
        } else {
            content
        }
    }
}
