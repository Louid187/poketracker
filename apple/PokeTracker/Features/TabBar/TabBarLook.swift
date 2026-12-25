#if os(iOS)
import SwiftUI
import UIKit

/// What the tab bar is drawn with, for the bar itself and its picture under Customize.
@MainActor
extension TabBarLayout {
    /// "+1" as an icon, since a plain plus reads as adding something.
    static let plusOne: UIImage = {
        let font = UIFont.systemFont(ofSize: 21, weight: .bold)
        let text = NSAttributedString(string: "+1", attributes: [.font: UIFont(descriptor: font.fontDescriptor.withDesign(.rounded) ?? font.fontDescriptor, size: 21)])
        return UIGraphicsImageRenderer(size: text.size()).image { _ in text.draw(at: .zero) }.withRenderingMode(.alwaysTemplate)
    }()

    /// `dark`: what the bar stands on.
    func uiColor(_ tab: BarTab, dark: Bool) -> UIColor { Self.uiColor(hex(tab), dark: dark) }

    static func uiColor(_ hex: String, dark: Bool) -> UIColor {
        guard let color = Color(hex: hex) else { return .label }
        if hex == plain { return dark ? .white : .black }
        guard !dark else { return UIColor(color) }
        // Yellow can't be read on white.
        let c = color.resolve(in: EnvironmentValues()), light = 0.2126 * c.linearRed + 0.7152 * c.linearGreen + 0.0722 * c.linearBlue
        guard light > 0.3 else { return UIColor(color) }
        let f = CGFloat(pow(0.3 / light, 1 / 2.2))
        return UIColor(red: CGFloat(c.red) * f, green: CGFloat(c.green) * f, blue: CGFloat(c.blue) * f, alpha: 1)
    }

    /// Kept, so the bar gets the same picture again as long as nothing changed.
    private static var images: [String: UIImage] = [:]

    /// The bar draws the chosen icon wherever its glass is, also while a finger slides it.
    func icon(_ tab: BarTab, chosen: Bool, dark: Bool) -> UIImage {
        let tinted = chosen ? icons != .color && icons != .lights : allColored && (icons == .standard || icons == .drawn)
        let key = "\(tab) \(icons) \(symbol(tab)) \(chosen) \(tinted ? hex(tab) : "") \(dark)"
        if let made = Self.images[key] { return made }
        var image: UIImage = switch icons {
        case .standard: Self.system(tab.icon, filled: chosen)
        case .drawn: symbol(tab).image(chosen ? .fill : .line)
        case .color: symbol(tab).image(.color)
        case .lights: symbol(tab).image(chosen ? .color : .line)
        }
        if tinted {
            // Drawn anew: SwiftUI ignores the color of a picture that is only marked with one.
            let colored = image.withTintColor(uiColor(tab, dark: dark), renderingMode: .alwaysOriginal)
            image = UIGraphicsImageRenderer(size: colored.size).image { _ in colored.draw(at: .zero) }.withRenderingMode(.alwaysOriginal)
        }
        Self.images[key] = image
        return image
    }

    private static func system(_ name: String, filled: Bool) -> UIImage {
        let config = UIImage.SymbolConfiguration(pointSize: 19, weight: .medium)
        let image = (filled ? UIImage(systemName: name + ".fill", withConfiguration: config) : nil) ?? UIImage(systemName: name, withConfiguration: config)
        return image?.withRenderingMode(.alwaysTemplate) ?? UIImage()
    }
}

extension Color {
    /// "#rrggbb"
    init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let v = Int(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    var hexText: String {
        let c = resolve(in: EnvironmentValues())
        return "#" + [c.red, c.green, c.blue].map { String(format: "%02x", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }
}

/// What this iPhone's system can do with its tab bar.
enum TabBarSupport {
    static var shrinks: Bool { if #available(iOS 26.0, *) { true } else { false } }
    static var strip: Bool { if #available(iOS 26.1, *) { true } else { false } }
    /// The tab under the finger is only known in the glass bar.
    static var holds: Bool { shrinks }
}
#endif
