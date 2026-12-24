import Foundation

/// What the iPhone's widgets show. The app writes it, the widgets only read it (0.8.8).
struct WidgetFile: Codable, Equatable {
    struct Shown: Codable, Equatable {
        var id: UUID
        var encounters: Int
        var game: String
        /// 0xRRGGBB for light and dark backgrounds.
        var lightColor: UInt32
        var darkColor: UInt32
        var isCompleted: Bool
        /// PNGs: the shiny sprite, and its outline in white.
        var sprite: Data?
        var outline: Data?
        // Since 0.9.0; nil in a file an older version wrote.
        var name: String?
        var method: String?
        var odds: String?
        /// The chance by now, 0...1, and as text.
        var chance: Double?
        var chanceText: String?
        /// Hunting time to 90 % at the pace so far.
        var left: String?
        /// The one or two colors of its types, 0xRRGGBB; nil = No Color.
        var colors: [UInt32]?

        var url: URL { URL(string: "\(WidgetFile.scheme)://hunt/\(id.uuidString)")! }
    }

    /// The hunt chosen in the app, or the current one.
    var home: Shown?
    /// The current hunt.
    var lock: Shown?
    /// Up to three: the chosen one first, then the current ones.
    var hunts: [Shown]?

    static let scheme = "poketracker"

    /// The hunt a widget's link opens.
    static func huntID(from url: URL) -> UUID? {
        guard url.scheme == scheme, url.host() == "hunt" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    // MARK: The folder the app and its widgets share

    static let ownGroup = "group.app.louid.poketracker"

    /// A signing certificate can bring app groups of its own in place of ours; they are named in the profile it adds to the app.
    private static let places: [URL] = {
        let bundle = Bundle.main.bundleURL
        let profiles = [bundle, bundle.deletingLastPathComponent().deletingLastPathComponent()].compactMap {
            try? Data(contentsOf: $0.appendingPathComponent("embedded.mobileprovision"))
        }
        let names = [ownGroup] + (profiles.first.map(groups(inProfile:)) ?? [])
        // Other apps with the same certificate see this folder too, so the file carries the app's name.
        return names.compactMap {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)?.appendingPathComponent("poketracker-widget.json")
        }
    }()

    static func groups(inProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return [] }
        return (entitlements["com.apple.security.application-groups"] as? [String] ?? []).filter { !$0.contains("*") }
    }

    static func read() -> WidgetFile? {
        for url in places {
            if let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(WidgetFile.self, from: data) { return file }
        }
        return nil
    }

    /// Whether the widgets can read it.
    func write() -> Bool {
        guard let data = try? JSONEncoder().encode(self) else { return false }
        return Self.places.contains { (try? data.write(to: $0, options: .atomic)) != nil }
    }
}
