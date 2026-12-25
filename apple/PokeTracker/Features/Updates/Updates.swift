import SwiftData
import SwiftUI

/// Releases only ever happen on GitHub: the app checks the latest release there.
enum UpdateCheck {
    static let enabledKey = "checkForUpdates"
    static let lastSeenVersionKey = "lastSeenVersion"
    /// The last version seen by a real build. Debug builds carry the number of the version they lead to and leave this alone.
    static let lastReleaseKey = "lastSeenRelease"
    #if DEBUG
    static let isDebug = true
    #else
    static let isDebug = false
    #endif
    static let latestURL = URL(string: "https://api.github.com/repos/Louid187/poketracker/releases/latest")!
    /// The page of the newest release.
    static let releasePage = URL(string: "https://github.com/Louid187/poketracker/releases/latest")!
    /// File this platform ships as on a release.
    static func isOurs(_ name: String) -> Bool {
        #if os(macOS)
        name.lowercased().hasPrefix("poketracker-macos-") && name.lowercased().hasSuffix(".zip")
        #else
        name.lowercased().hasSuffix(".ipa")
        #endif
    }

    struct Release: Decodable, Equatable {
        struct Asset: Decodable, Equatable { let name: String }
        let tag_name: String
        let html_url: URL
        let draft: Bool?
        let prerelease: Bool?
        let assets: [Asset]

        var version: String { UpdateCheck.version(fromTag: tag_name) }
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// "v0.3.3" → "0.3.3"; "v0.3.2-windows-preview.1" → "0.3.2-windows-preview.1".
    static func version(fromTag tag: String) -> String {
        tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    }

    /// Numeric parts of a version, ignoring anything after "-".
    static func parts(_ v: String) -> [Int] {
        (v.split(separator: "-").first ?? "").split(separator: ".").map { Int($0) ?? 0 }
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// The release to announce, or nil: it must be a full release, newer than this app, with our file.
    /// A debug build also hears of the finished version with its own number.
    static func announce(_ r: Release, current: String, debug: Bool = isDebug) -> Release? {
        guard r.draft != true, r.prerelease != true,
              debug ? !isNewer(current, than: r.version) : isNewer(r.version, than: current),
              r.assets.contains(where: { isOurs($0.name) }) else { return nil }
        return r
    }

    /// Whether to show What's New. After debug builds of the same version, its first real build shows it too.
    static func hasNews(current: String, lastSeen: String, lastRelease: String, hasData: Bool, debug: Bool = isDebug) -> Bool {
        if lastSeen.isEmpty { return hasData }
        return isNewer(current, than: lastSeen) || (!debug && lastSeen == current && lastRelease != current)
    }

    static func fetchLatest() async -> Release? {
        var request = URLRequest(url: latestURL, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Release.self, from: data)
    }
}

/// A version's section of CHANGELOG.md (bundled in the app).
enum Changelog {
    struct Block: Identifiable, Equatable {
        enum Kind: Equatable { case version, heading, bullet, text }
        let id: Int
        let kind: Kind
        let text: String
    }

    static func bundled() -> String {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"),
              let s = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return s
    }

    /// The lines under "## [version]" up to the next "## [".
    static func section(for version: String, in changelog: String) -> String? {
        let lines = changelog.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.hasPrefix("## [\(version)]") }) else { return nil }
        var body: [String] = []
        for line in lines[(start + 1)...] {
            if line.hasPrefix("## [") { break }
            body.append(line)
        }
        let text = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// What's new since `last`: every version after it up to `current`, newest first, each under its number when
    /// there are several.
    static func news(since last: String, current: String, in changelog: String) -> [Block] {
        let versions = changelog.components(separatedBy: "\n").compactMap { line -> String? in
            guard line.hasPrefix("## ["), let end = line.firstIndex(of: "]") else { return nil }
            let v = String(line[line.index(line.startIndex, offsetBy: 4)..<end])
            guard v == current || (!last.isEmpty && UpdateCheck.isNewer(v, than: last) && UpdateCheck.isNewer(current, than: v))
            else { return nil }
            return section(for: v, in: changelog) == nil ? nil : v
        }
        let parts = versions.flatMap { v -> [Block] in
            let body = blocks(section(for: v, in: changelog) ?? "")
            return versions.count == 1 ? body : [Block(id: 0, kind: .version, text: v)] + body
        }
        return parts.enumerated().map { Block(id: $0.offset, kind: $0.element.kind, text: $0.element.text) }
    }

    /// "### Added" → heading, "- …" (with indented continuation lines) → bullet, the rest → text.
    static func blocks(_ section: String) -> [Block] {
        var out: [(Block.Kind, String)] = []
        for raw in section.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("### ") {
                out.append((.heading, String(line.dropFirst(4))))
            } else if line.hasPrefix("- ") {
                out.append((.bullet, String(line.dropFirst(2))))
            } else if raw.hasPrefix(" "), let last = out.last, last.0 == .bullet {
                out[out.count - 1].1 += " " + line
            } else {
                out.append((.text, line))
            }
        }
        return out.enumerated().map { Block(id: $0.offset, kind: $0.element.0, text: $0.element.1) }
    }
}

/// Shows What's New after an update, then (if switched on) tells about a newer release on GitHub.
struct UpdatePrompts: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @AppStorage(UpdateCheck.enabledKey) private var checkEnabled = true
    @AppStorage(UpdateCheck.lastSeenVersionKey) private var lastSeenVersion = ""
    @AppStorage(UpdateCheck.lastReleaseKey) private var lastRelease = ""
    @State private var whatsNew: WhatsNew?
    @State private var available: UpdateCheck.Release?
    @State private var checked = false

    struct WhatsNew: Identifiable { let id: String; let blocks: [Changelog.Block] }

    func body(content: Content) -> some View {
        content
            .task { await start() }
            .appSheet(item: $whatsNew, onDismiss: { Task { await checkForUpdate() } }) { item in
                WhatsNewView(version: item.id, blocks: item.blocks)
            }
            .alert("Update Available", isPresented: Binding(get: { available != nil },
                                                            set: { if !$0 { available = nil } })) {
                Button("Open Release") {
                    if let url = available?.html_url { openURL(url) }
                    available = nil
                }
                Button("Later", role: .cancel) { available = nil }
            } message: {
                Text("PokeTracker \(available?.version ?? "") is available on GitHub.")
            }
    }

    private func start() async {
        let current = UpdateCheck.appVersion
        // A fresh install has no data and nothing to report; an update from a version before 0.3.3
        // has data but no lastSeenVersion yet.
        let isUpdate = UpdateCheck.hasNews(current: current, lastSeen: lastSeenVersion, lastRelease: lastRelease, hasData: hasData())
        let news = isUpdate ? Changelog.news(since: lastSeenVersion, current: current, in: Changelog.bundled()) : []
        lastSeenVersion = current
        if !UpdateCheck.isDebug { lastRelease = current }
        if !news.isEmpty {
            whatsNew = WhatsNew(id: current, blocks: news)
        } else {
            await checkForUpdate()
        }
    }

    private func checkForUpdate() async {
        guard checkEnabled, !checked else { return }
        checked = true
        guard let latest = await UpdateCheck.fetchLatest() else { return }
        available = UpdateCheck.announce(latest, current: UpdateCheck.appVersion)
    }

    private func hasData() -> Bool {
        let hunts = (try? context.fetchCount(FetchDescriptor<Hunt>())) ?? 0
        let records = (try? context.fetchCount(FetchDescriptor<CaughtRecord>())) ?? 0
        return hunts + records > 0
    }
}

struct WhatsNewView: View {
    let version: String
    var blocks: [Changelog.Block]
    /// Opened from Settings: every version is there too.
    var showsOlder = false
    @State private var all: [Changelog.Block]?
    @Environment(\.dismiss) private var dismiss

    /// The block's kind of change, from the heading above it.
    private var rows: [(block: Changelog.Block, heading: String)] {
        var heading = ""
        let blocks = all ?? blocks
        // The newest version already stands big at the top.
        let shown = blocks.first?.kind == .version && blocks.first?.text == version ? blocks.dropFirst() : blocks[...]
        return shown.map { b in
            if b.kind == .heading { heading = b.text }
            return (b, heading)
        }
    }

    var body: some View {
        NavigationStack {
            OpenPage(title: "What's New", types: ["electric", "fire"]) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("What's New").font(.title3.bold())
                        Text(version).font(.system(size: 60, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SpriteView(id: 25).frame(width: 116, height: 116)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 6)
                LazyVStack(alignment: .leading, spacing: 0) { ForEach(rows, id: \.block.id) { row in
                    switch row.block.kind {
                    case .version:
                        Text(row.block.text).font(.title.bold()).padding(.top, 22)
                    case .heading:
                        DexHeading(title: Text(row.block.text))
                    case .bullet:
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            icon(row.heading).font(.headline).frame(width: 24).accessibilityHidden(true)
                            Text(markdown(row.block.text)).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 6)
                    case .text:
                        Text(markdown(row.block.text)).padding(.vertical, 6)
                    }
                } }
                if showsOlder, all == nil {
                    Button("Older Versions") { all = Changelog.news(since: "0", current: version, in: Changelog.bundled()) }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.box(0.1), in: .rect(cornerRadius: 14)).padding(.top, 20)
                }
            } actions: {
                Button("Done", systemImage: "xmark") { dismiss() }
            }
        }
    }

    private func icon(_ heading: String) -> some View {
        switch heading {
        case "Added": Image(systemName: "plus.circle.fill").foregroundStyle(Color.green)
        case "Fixed": Image(systemName: "wrench.and.screwdriver.fill").foregroundStyle(Color.cyan)
        default: Image(systemName: "sparkles").foregroundStyle(Color.gold)
        }
    }

    private func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s)) ?? AttributedString(s)
    }
}

extension View {
    func updatePrompts() -> some View { modifier(UpdatePrompts()) }
}
