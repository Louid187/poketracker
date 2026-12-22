import SwiftData
import SwiftUI

/// Releases only ever happen on GitHub: the app checks the latest release there.
enum UpdateCheck {
    static let enabledKey = "checkForUpdates"
    static let lastSeenVersionKey = "lastSeenVersion"
    static let latestURL = URL(string: "https://api.github.com/repos/Louid187/poketracker/releases/latest")!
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
    static func announce(_ r: Release, current: String) -> Release? {
        guard r.draft != true, r.prerelease != true,
              isNewer(r.version, than: current),
              r.assets.contains(where: { isOurs($0.name) }) else { return nil }
        return r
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
        let isUpdate = lastSeenVersion.isEmpty ? hasData() : UpdateCheck.isNewer(current, than: lastSeenVersion)
        let news = isUpdate ? Changelog.news(since: lastSeenVersion, current: current, in: Changelog.bundled()) : []
        lastSeenVersion = current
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
    let blocks: [Changelog.Block]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(blocks) { block in
                        switch block.kind {
                        case .version:
                            Text(block.text).font(.title2.bold()).padding(.top, 16)
                        case .heading:
                            Text(block.text).font(.headline).padding(.top, 8)
                        case .bullet:
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•")
                                Text(markdown(block.text))
                            }
                        case .text:
                            Text(markdown(block.text))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .themed()
            .pageTitle("What's New in \(version)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s)) ?? AttributedString(s)
    }
}

extension View {
    func updatePrompts() -> some View { modifier(UpdatePrompts()) }
}
