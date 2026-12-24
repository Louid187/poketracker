import SwiftUI

/// Color or No Color, for the whole app and per device (user, 2026-12-24). Color: the types' colors behind everything, dark
/// below them. No Color: the same layouts in the system's own colors, light or dark like the device.
@Observable final class AppLook {
    static let shared = AppLook()
    static let storageKey = "colorLook"

    var colored: Bool {
        didSet { if colored != oldValue { AppData.defaults.set(colored, forKey: Self.storageKey) } }
    }

    init(defaults: UserDefaults = AppData.defaults) { colored = Self.stored(in: defaults) }

    static func stored(in defaults: UserDefaults) -> Bool { defaults.object(forKey: storageKey) as? Bool ?? true }

    /// Test mode has its own settings.
    func reload() { colored = Self.stored(in: AppData.defaults) }
}

/// What the screens draw with. Every view that uses one follows the switch by itself.
extension Color {
    private static var colored: Bool { AppLook.shared.colored }

    /// Text and symbols on tiles and cards.
    static var ink: Color { colored ? .white : .primary }
    /// A card or a field; from 0.1 on it also stands out on a card.
    static func box(_ strength: Double) -> Color {
        colored ? .white.opacity(strength) : strength < 0.1 ? .card : Color(.tertiarySystemFill)
    }
    /// Lines and the empty part of bars and rings.
    static func track(_ strength: Double) -> Color { colored ? .white.opacity(strength) : Color(.systemFill) }
    /// Behind something that stands on a colored tile.
    static func dim(_ strength: Double) -> Color { colored ? .black.opacity(strength) : Color(.tertiarySystemFill) }
    /// Behind the button that is on, with black text.
    static var chosen: Color { colored ? .white : .accentColor }
    /// The border of what is chosen.
    static var mark: Color { colored ? .white : .accentColor }
    /// Yellow that can be read, on white too.
    static var gold: Color { colored ? .yellow : .accentColor }
    /// Behind everything.
    static var page: Color { colored ? Color(white: 0.035) : Color(.systemGroupedBackground) }
    /// A card in a color of its own; plain without colors.
    static func wash(_ color: Color, _ strength: Double) -> Color { colored ? color.opacity(strength) : .card }
    static var card: Color { Color(.secondarySystemGroupedBackground) }
}

extension View {
    /// The scheme a colored page needs for its text; without colors the device's own stays.
    func look(_ scheme: ColorScheme) -> some View {
        let colored = AppLook.shared.colored
        return transformEnvironment(\.colorScheme) { if colored { $0 = scheme } }
    }
}

/// The darker or second color in the corner of a colored tile.
struct CornerFill: View {
    let color: Color
    init(_ color: Color) { self.color = color }
    var body: some View { if AppLook.shared.colored { TileCorner().fill(color) } }
}
