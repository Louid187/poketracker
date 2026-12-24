import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// What differs between iPhone and Mac, in one place. The Mac app (apple/PokeTrackerMac) shares every screen of the
// iPhone app; the Mac parts below give iPhone-only names a meaning there.

enum Platform {
    #if os(macOS)
    static let sync = "macos"
    static let deviceName = Host.current().localizedName ?? "Mac"
    static let thisDevice = "this Mac"
    /// Unlocking and Local Network access.
    static let settings = "System Settings › Privacy & Security"
    #else
    static let sync = "ios"
    static var deviceName: String { UIDevice.current.name }
    static let thisDevice = "this iPhone"
    static let settings = "iPhone Settings"
    #endif

    /// The app's own folder. On the Mac, Application Support is shared by all apps, so ours gets a folder there;
    /// debug builds and tests use another one and never open the real collection.
    static let supportFolder: URL = {
        #if os(macOS)
        let real = Bundle.main.bundleIdentifier == "app.louid.poketracker"
        let folder = URL.applicationSupportDirectory.appending(path: real ? "PokeTracker" : "PokeTracker Debug", directoryHint: .isDirectory)
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        catch { fatalError("Can't create the app's folder: \(error)") }
        return folder
        #else
        return URL.applicationSupportDirectory
        #endif
    }()

    @MainActor static func copy(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    /// PNG data of an image drawn into a square of this many pixels.
    static func resizedPNG(_ image: UIImage, to size: CGFloat) -> Data? {
        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        #if os(macOS)
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                            bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        image.draw(in: rect)
        return bitmap.representation(using: .png, properties: [:])
        #else
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: rect.size, format: format).pngData { _ in image.draw(in: rect) }
        #endif
    }
}

#if os(macOS)
/// The whole row reacts, empty parts included.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}
#endif

#if os(macOS)
/// A name and its switch at the end of the row; the Mac's own style is a checkbox.
private struct RowSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 12)
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch).labelsHidden()
        }
    }
}
#endif

extension View {
    /// A switch over the whole row, on the Mac too.
    @ViewBuilder func rowSwitch() -> some View {
        #if os(macOS)
        toggleStyle(RowSwitchStyle())
        #else
        self
        #endif
    }

    /// A sheet of the app: on the Mac it needs a size, and its links stay inside it.
    func appSheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) { content().sheetFrame().environment(\.inSheet, true) }
    }
    func appSheet<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil,
                                            @ViewBuilder content: @escaping (I) -> C) -> some View {
        sheet(item: item, onDismiss: onDismiss) { content($0).sheetFrame().environment(\.inSheet, true) }
    }

    @ViewBuilder private func sheetFrame() -> some View {
        #if os(macOS)
        frame(width: 520, height: 680).modifier(SheetFrame()).environment(\.paneOpener, nil).environment(\.sidePage, nil).formStyle(.grouped)
        #else
        background { SheetSwipe().accessibilityHidden(true) }
        #endif
    }

    /// Hides the iPhone's tab bar while `on`.
    @ViewBuilder func tabBarHidden(_ on: Bool = true, otherwise: Visibility = .automatic) -> some View {
        #if os(macOS)
        self
        #else
        toolbar(on ? .hidden : otherwise, for: .tabBar).background { if on { TabBarReturn().accessibilityHidden(true) } }
        #endif
    }

    /// A button that is a whole row of a list: no button frame around it on the Mac.
    @ViewBuilder func rowButton() -> some View {
        #if os(macOS)
        buttonStyle(RowButtonStyle())
        #else
        self
        #endif
    }

    /// Segments without a label in front, as on the iPhone.
    func segmented() -> some View { pickerStyle(.segmented).labelsHidden() }
}

#if os(macOS)
typealias UIImage = NSImage
typealias UIColor = NSColor

extension Image { init(uiImage: NSImage) { self.init(nsImage: uiImage) } }

extension NSImage { convenience init(cgImage: CGImage) { self.init(cgImage: cgImage, size: CGSize(width: cgImage.width, height: cgImage.height)) } }

extension NSImage {
    func pngData() -> Data? {
        tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(using: .png, properties: [:])
    }
}

extension NSColor {
    // As on the iPhone: the Mac's own two grays are the same in dark mode, so cards would vanish.
    static let systemGroupedBackground = gray(light: 0.95, dark: 0.11)
    static let secondarySystemGroupedBackground = gray(light: 1, dark: 0.17)

    private static func gray(light: CGFloat, dark: CGFloat) -> NSColor {
        NSColor(name: nil) { NSColor(white: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light, alpha: 1) }
    }
}

extension ToolbarItemPlacement {
    static var topBarLeading: ToolbarItemPlacement { .automatic }
    static var bottomBar: ToolbarItemPlacement { .automatic }
}

enum TitleDisplayMode { case inline, large, automatic }
enum KeyboardKind { case numberPad, decimalPad }
enum Autocapitalization { case never }

extension View {
    func navigationBarTitleDisplayMode(_ mode: TitleDisplayMode) -> some View { self }
    func keyboardType(_ kind: KeyboardKind) -> some View { self }
    func textInputAutocapitalization(_ kind: Autocapitalization) -> some View { self }
}

extension PickerStyle where Self == MenuPickerStyle {
    static var navigationLink: MenuPickerStyle { .init() }
}

/// Choosing several rows of the Collection's list.
enum EditMode {
    case inactive, active
    var isEditing: Bool { self == .active }
}
extension EnvironmentValues { @Entry var editMode: Binding<EditMode>? = nil }
#endif
