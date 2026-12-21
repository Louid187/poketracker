import SwiftData
import SwiftUI

/// Colour of the whole app, per device (0.6.3). The hunt screen follows it unless it has its own theme.
enum AppTheme: String, CaseIterable, Identifiable {
    case standard, currentHunt, red, orange, yellow, green, teal, blue, purple, pink
    static let storageKey = "appTheme"
    var id: String { rawValue }

    var name: String {
        switch self {
        case .standard: "Default"
        case .currentHunt: "Current Hunt's Type"
        default: rawValue.capitalized
        }
    }

    /// The app's colour, or nil for the default look.
    func color(hunts: [Hunt]) -> Color? {
        switch self {
        case .standard: nil
        case .currentHunt: Self.currentHunt(in: hunts).flatMap(HuntTheme.typeColor)
        default: HuntTheme(rawValue: rawValue)?.fixedColor
        }
    }

    /// The hunt being worked on: a running timer first, then the one counted last. Never one on hold or completed.
    static func currentHunt(in hunts: [Hunt]) -> Hunt? {
        let open = hunts.filter { $0.isActive && !$0.isOnHold }
        let running = open.filter(\.isTimerRunning)
        return (running.isEmpty ? open : running)
            .max { ($0.lastEncounterAt ?? $0.startedAt) < ($1.lastEncounterAt ?? $1.startedAt) }
    }
}

extension EnvironmentValues {
    /// The app theme's colour; nil = default look.
    @Entry var themeColor: Color? = nil
}

/// Sets the app's tint and hands the theme colour to every screen and sheet.
struct AppThemeModifier: ViewModifier {
    @AppStorage(AppTheme.storageKey) private var raw = AppTheme.standard.rawValue
    @Query(filter: #Predicate<Hunt> { $0.completedAt == nil }) private var hunts: [Hunt]

    func body(content: Content) -> some View {
        let color = (AppTheme(rawValue: raw) ?? .standard).color(hunts: hunts)
        content.tint(color).environment(\.themeColor, color)
    }
}

private struct ThemedScreen: ViewModifier {
    @Environment(\.themeColor) private var color

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(color == nil ? .automatic : .hidden)
            .background { if let color { ThemeBackground(color: color) } }
    }
}

/// The soft gradient behind a themed screen.
struct ThemeBackground: View {
    let color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
            LinearGradient(colors: [color.opacity(scheme == .dark ? 0.32 : 0.2), color.opacity(0.06)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }
}

private struct ThemedRow: ViewModifier {
    @Environment(\.themeColor) private var color
    func body(content: Content) -> some View {
        content.listRowBackground(color == nil ? nil : Color.clear)
    }
}

extension View {
    /// Puts the app theme behind a screen. Every screen and sheet needs it, next to its title.
    func themed() -> some View { modifier(ThemedScreen()) }
    /// Lets the theme show through the rows of a plain list.
    func themedPlainRow() -> some View { modifier(ThemedRow()) }
}
