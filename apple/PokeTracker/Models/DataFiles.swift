import CryptoKit
import Foundation
import Observation

/// The game data that comes with the app, or a newer copy downloaded from the repo (0.7.8).
/// shared/data/versions.json lists the current version of every file; tools/build_versions.py writes it.
struct DataFiles {
    struct Manifest: Codable, Equatable {
        /// Goes up when older apps can't read the files any more: they then keep what they have.
        let format: Int
        /// Goes up with every change.
        let revision: Int
        let date: String
        /// Path in shared/data → SHA-256.
        let files: [String: String]
    }

    static let format = 1
    /// Files built into the app. The rest (encounters, learnsets, item places) is downloaded per game.
    static let bundledNames = ["pokedex", "odds", "regional-dexes", "shiny-locks", "dex-goals", "evolutions", "availability", "balls",
                               "facts", "items", "terms", "prices", "ability-kinds", "donuts", "names", "eggs", "sandwiches", "game-logos", "natures", "ribbons",
                               "catching", "safari", "herba", "events", "forms", "dex-forms", "running"]
    /// Read once: newer files are used from the next start on, so nothing changes while the app is open.
    static let shared = DataFiles()
    static func url(_ name: String) -> URL? { shared.url(name) }

    let folder: URL
    let bundled: Manifest
    /// The version in use.
    let active: Manifest

    init(folder: URL? = nil, bundled: Manifest? = nil) {
        let folder = folder ?? Platform.supportFolder.appending(path: "Data", directoryHint: .isDirectory)
        let own = bundled ?? Bundle.main.url(forResource: "versions", withExtension: "json").flatMap(Self.manifest)
            ?? Manifest(format: Self.format, revision: 0, date: "", files: [:])
        self.folder = folder
        self.bundled = own
        let saved = Self.manifest(folder.appending(path: "versions.json"))
        // An app update brings newer files than the ones downloaded before.
        active = saved.flatMap { $0.format == Self.format && $0.revision > own.revision ? $0 : nil } ?? own
    }

    static func manifest(_ url: URL) -> Manifest? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Manifest.self, from: $0) }
    }

    static func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    /// Where a downloaded version of a built-in file is kept.
    func file(_ name: String, _ hash: String) -> URL { folder.appending(path: "\(name)-\(hash.prefix(16)).json") }

    func url(_ name: String) -> URL? {
        let own = Bundle.main.url(forResource: name, withExtension: "json")
        guard let hash = active.files["\(name).json"], hash != bundled.files["\(name).json"] else { return own }
        let newer = file(name, hash)
        return FileManager.default.fileExists(atPath: newer.path) ? newer : own
    }

    /// Deletes downloaded files that aren't used any more.
    func clean() {
        let used = Set(active.files.map { file(String($0.key.dropLast(5)), $0.value).lastPathComponent })
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        where f.lastPathComponent != "versions.json" && !used.contains(f.lastPathComponent) {
            try? FileManager.default.removeItem(at: f)
        }
    }

    /// Whether the app can read a new version of a built-in file.
    static func isReadable(_ name: String, _ data: Data) -> Bool {
        let decoder = JSONDecoder()
        switch name {
        case "odds":
            guard let table = try? decoder.decode(OddsTable.self, from: data) else { return false }
            return Set(Game.allCases.map(\.rawValue)).isSubset(of: table.games.map(\.id))
                && Set(HuntMethod.allCases.map(\.rawValue)).isSubset(of: table.methods.map(\.id))
        case "pokedex":
            return (try? decoder.decode([PokemonEntry].self, from: data))?.isEmpty == false
        case "facts": return !Facts(data: data).groups.isEmpty
        case "items": return !Items(data: data).all.isEmpty
        case "ability-kinds": return !AbilityKind.read(data).isEmpty
        case "donuts": return (try? decoder.decode(DonutBook.self, from: data))?.berries.isEmpty == false
        case "prices": return !Prices(data: data).isEmpty
        case "events": return !EventList(data: data).all.isEmpty
        case "running": return (try? JSONSerialization.jsonObject(with: data)) != nil && !RunningEvents(data: data).all.isEmpty
        case "safari": return (try? decoder.decode(SafariBook.self, from: data))?.games.isEmpty == false
        case "herba": return !Herba(data: data).raids.isEmpty
        default: return (try? JSONSerialization.jsonObject(with: data)) != nil
        }
    }
}

/// Looks for newer game data once a day and downloads what changed.
@MainActor @Observable
final class DataUpdater {
    static let shared = DataUpdater()
    static let checkedKey = "gameDataChecked"

    enum Outcome: Equatable {
        case current, updated, nextStart, failed
        var message: String {
            switch self {
            case .current: "Your game data is up to date."
            case .updated: "Your game data was updated."
            case .nextStart: "New game data was downloaded. PokeTracker uses it from the next start on."
            case .failed: "The game data couldn't be checked. Try again later."
            }
        }
    }

    private(set) var checking = false
    private let files: DataFiles
    private let fetch: (URL) async throws -> Data
    private let encounters: EncounterStore
    private let gameData: GameDataStore
    private let maps: MapStore

    init(files: DataFiles = .shared, encounters: EncounterStore? = nil, gameData: GameDataStore? = nil, maps: MapStore? = nil,
         fetch: @escaping (URL) async throws -> Data = DataUpdater.fresh) {
        self.files = files
        self.fetch = fetch
        self.encounters = encounters ?? .shared
        self.gameData = gameData ?? .shared
        self.maps = maps ?? .shared
    }

    /// Past the device's own cache, which could still have the version from before.
    nonisolated static func fresh(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    /// The daily check. Also runs right after an app update, for the files downloaded before it.
    func checkDaily(defaults: UserDefaults, now: Date = Date()) async {
        guard defaults.object(forKey: UpdateCheck.enabledKey) as? Bool ?? true else { return }
        let key = Self.checkedKey, version = "\(files.bundled.revision)"
        let last = defaults.dictionary(forKey: key)
        if last?["version"] as? String == version, let day = last?["date"] as? Date, abs(now.timeIntervalSince(day)) < 86_400 { return }
        files.clean()
        if await check() != .failed { defaults.set(["version": version, "date": now], forKey: key) }
    }

    func check() async -> Outcome {
        guard !checking else { return .current }
        checking = true
        defer { checking = false }
        do {
            let data = try await fetch(GameDataStore.baseURL.appending(path: "versions.json"))
            var latest = try JSONDecoder().decode(DataFiles.Manifest.self, from: data)
            guard latest.format == DataFiles.format else { return .current }
            let saved = DataFiles.manifest(files.folder.appending(path: "versions.json"))
            if latest.revision < files.active.revision {
                // The app is ahead of the repo (a build before its release): files that aren't there yet stay as they are.
                let there = latest.files
                latest = .init(format: files.active.format, revision: files.active.revision, date: files.active.date,
                               files: files.active.files.filter { there[$0.key] == $0.value })
            }
            var waiting = false
            if latest.revision > max(files.active.revision, saved?.revision ?? 0) {
                try await downloadBundled(latest)
                try FileManager.default.createDirectory(at: files.folder, withIntermediateDirectories: true)
                // Last: only now the new files count.
                try data.write(to: files.folder.appending(path: "versions.json"), options: .atomic)
            }
            for name in DataFiles.bundledNames {
                if let hash = latest.files["\(name).json"], hash != files.active.files["\(name).json"] { waiting = true }
            }
            let first = try await encounters.refresh(latest.files), second = try await gameData.refresh(latest.files)
            // From a repo of their own: if that can't be reached, the rest still counts.
            let third = (try? await maps.refresh()) ?? false
            return waiting ? .nextStart : first || second || third ? .updated : .current
        } catch {
            return .failed
        }
    }

    private func downloadBundled(_ latest: DataFiles.Manifest) async throws {
        try FileManager.default.createDirectory(at: files.folder, withIntermediateDirectories: true)
        for name in DataFiles.bundledNames {
            guard let hash = latest.files["\(name).json"], hash != files.bundled.files["\(name).json"] else { continue }
            let target = files.file(name, hash)
            if FileManager.default.fileExists(atPath: target.path) { continue }
            let data = try await fetch(GameDataStore.baseURL.appending(path: "\(name).json"))
            guard DataFiles.hash(data) == hash, DataFiles.isReadable(name, data) else { throw URLError(.cannotParseResponse) }
            try data.write(to: target, options: .atomic)
        }
    }
}
