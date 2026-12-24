import SwiftUI

/// A sprite art style from github.com/PokeAPI/sprites.
enum SpriteStyle: String, CaseIterable, Identifiable {
    case home, pixel, blackWhite, blackWhiteMoving

    var id: String { rawValue }

    var name: String {
        switch self {
        case .home: "Pokémon HOME"
        case .pixel: "Pixel"
        case .blackWhite: "Black/White"
        case .blackWhiteMoving: "Black/White (Moving)"
        }
    }

    /// Folder in the sprites repo.
    func remoteFolder(shiny: Bool) -> String {
        switch self {
        case .home: shiny ? "sprites/pokemon/other/home/shiny" : "sprites/pokemon/other/home"
        case .pixel: shiny ? "sprites/pokemon/shiny" : "sprites/pokemon"
        case .blackWhite: Self.blackWhiteFolder + (shiny ? "/shiny" : "")
        case .blackWhiteMoving: Self.blackWhiteFolder + (shiny ? "/animated/shiny" : "/animated")
        }
    }
    private static let blackWhiteFolder = "sprites/pokemon/versions/generation-v/black-white"

    var fileExtension: String { self == .blackWhiteMoving ? "gif" : "png" }
    /// Drawn pixel by pixel, so it stays sharp when enlarged.
    var isPixel: Bool { self != .home }
    /// Where nothing can move: share card, widgets, Pokémon not caught yet.
    var still: SpriteStyle { self == .blackWhiteMoving ? .blackWhite : self }
    /// What belongs to the style: the moving one also needs the still sprites.
    var parts: [SpriteStyle] { self == .blackWhiteMoving ? [.blackWhite, .blackWhiteMoving] : [self] }

    /// Files of the style for every Pokémon and form, normal and shiny.
    var fileCount: Int { parts.reduce(0) { $0 + $1.ownFileCount } }
    /// Without the still sprites the moving ones also need.
    var ownFileCount: Int { ownFiles.count * 2 }
    /// The names of its files, the same for normal and shiny.
    var ownFiles: Set<String> { Self.files[self] ?? [] }
    private static let files = Dictionary(uniqueKeysWithValues: allCases.map { style in
        (style, Set(FormList.shared.allSlots.filter { FormList.shared.hasSprite($0, style: style) }
            .map { "\(FormList.shared.sprite($0, style: style).file).\(style.fileExtension)" }))
    })

    func remoteURL(id: Int, shiny: Bool) -> URL {
        let folder = (self == .home && FormList.usesPixel(id, shiny: shiny) ? .pixel : self).remoteFolder(shiny: shiny)
        return URL(string: "https://raw.githubusercontent.com/PokeAPI/sprites/master/\(folder)/\(FormList.shared.sprite(id, style: self).path).\(fileExtension)")!
    }

    /// HOME renders are 512 px; they're stored at this size to save space. Pixel sprites are kept as they are.
    var storedSize: CGFloat? { self == .home ? 256 : nil }

    static let storageKey = "spriteStyle"
}

/// Downloads sprites on demand and keeps them in Application Support/Sprites/<style>/<normal|shiny>/<id>.png.
final class SpriteStore {
    static let shared = SpriteStore()

    private let memory = NSCache<NSString, UIImage>()
    private let animations = NSCache<NSString, SpriteAnimation>()
    private let inFlight = InFlight()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.httpMaximumConnectionsPerHost = 8
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    let root: URL = {
        let base = Platform.supportFolder
        return base.appendingPathComponent("Sprites", isDirectory: true)
    }()

    init() {
        memory.countLimit = 600
        // About 80 sprites: several screens full of them.
        animations.totalCostLimit = 160_000_000
    }

    func folder(style: SpriteStyle, shiny: Bool) -> URL {
        root.appendingPathComponent(style.rawValue, isDirectory: true)
            .appendingPathComponent(shiny ? "shiny" : "normal", isDirectory: true)
    }

    func localURL(id: Int, shiny: Bool, style: SpriteStyle) -> URL {
        folder(style: style, shiny: shiny).appendingPathComponent("\(FormList.shared.sprite(id, style: style).file).\(style.fileExtension)")
    }

    private func key(_ id: Int, _ shiny: Bool, _ style: SpriteStyle) -> NSString {
        "\(style.rawValue)-\(shiny ? "s" : "n")-\(id)" as NSString
    }

    /// The sprite if it's in memory already (no disk or network).
    func cached(id: Int, shiny: Bool, style: SpriteStyle) -> UIImage? {
        memory.object(forKey: key(id, shiny, style.still))
    }

    /// The moving sprite if it's in memory already.
    func cachedAnimation(id: Int, shiny: Bool) -> SpriteAnimation? {
        animations.object(forKey: key(id, shiny, .blackWhiteMoving))
    }

    /// The moving sprite, or nil when there is none.
    func animation(id: Int, shiny: Bool) async -> SpriteAnimation? {
        let style = SpriteStyle.blackWhiteMoving, key = key(id, shiny, style)
        if let a = animations.object(forKey: key) { return a }
        guard FormList.shared.hasSprite(id, style: style), !(shiny && FormList.stillShinies.contains(id)), (try? await download(id: id, shiny: shiny, style: style)) == true, !Task.isCancelled,
              let data = try? Data(contentsOf: localURL(id: id, shiny: shiny, style: style)), let a = SpriteAnimation(data: data) else { return nil }
        animations.setObject(a, forKey: key, cost: a.cost)
        return a
    }

    func isDownloaded(id: Int, shiny: Bool, style: SpriteStyle) -> Bool {
        FileManager.default.fileExists(atPath: localURL(id: id, shiny: shiny, style: style).path)
    }

    /// Loads from disk, or downloads and stores the sprite first.
    func image(id: Int, shiny: Bool, style: SpriteStyle) async -> UIImage? {
        let style = style.still
        if let img = cached(id: id, shiny: shiny, style: style) { return img }
        let url = localURL(id: id, shiny: shiny, style: style)
        if let img = UIImage(contentsOfFile: url.path) {
            memory.setObject(img, forKey: key(id, shiny, style))
            return img
        }
        guard (try? await download(id: id, shiny: shiny, style: style)) == true,
              let img = UIImage(contentsOfFile: url.path) else { return nil }
        memory.setObject(img, forKey: key(id, shiny, style))
        return img
    }

    /// Spinda with its spots, drawn on the pixel sprite.
    func spinda(_ spots: SpindaSpots, shiny: Bool) async -> UIImage? {
        let key = "spinda-\(spots.text)-\(shiny)" as NSString, id = SpindaSpots.pokemonID
        if let img = memory.object(forKey: key) { return img }
        guard (try? await download(id: id, shiny: shiny, style: .pixel)) == true,
              let drawn = spots.image(from: localURL(id: id, shiny: shiny, style: .pixel), shiny: shiny) else { return nil }
        let img = UIImage(cgImage: drawn)
        memory.setObject(img, forKey: key)
        return img
    }

    /// The sprite in the size of the source, for the large view; not kept on disk. Nil when the stored one is that size already.
    func largeImage(id: Int, shiny: Bool, style: SpriteStyle) async -> UIImage? {
        guard style.storedSize != nil else { return nil }
        let key = "large-\(key(id, shiny, style))" as NSString
        if let img = memory.object(forKey: key) { return img }
        guard let (data, response) = try? await session.data(from: style.remoteURL(id: id, shiny: shiny)),
              (response as? HTTPURLResponse)?.statusCode == 200, let img = UIImage(data: data) else { return nil }
        memory.setObject(img, forKey: key)
        return img
    }

    /// Downloads one sprite to disk unless it's there already. Returns true when the file exists afterwards.
    @discardableResult
    func download(id: Int, shiny: Bool, style: SpriteStyle) async throws -> Bool {
        let dest = localURL(id: id, shiny: shiny, style: style)
        if FileManager.default.fileExists(atPath: dest.path) { return true }
        let name = dest.path
        return try await inFlight.run(name) { [session] in
            let (data, response) = try await session.data(from: style.remoteURL(id: id, shiny: shiny))
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return false }
            let stored = Self.prepare(data, style: style) ?? data
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try stored.write(to: dest, options: .atomic)
            return true
        }
    }

    /// Shrinks large sprites before storing them.
    private static func prepare(_ data: Data, style: SpriteStyle) -> Data? {
        guard let size = style.storedSize, let img = UIImage(data: data), img.size.width > size else { return nil }
        return Platform.resizedPNG(img, to: size)
    }

    /// Number of stored sprites for a style (normal + shiny).
    func downloadedCount(style: SpriteStyle) -> Int {
        style.parts.reduce(0) { $0 + ownDownloadedCount(style: $1) }
    }

    /// Only files that belong to the style now, not ones left from an earlier version.
    func ownDownloadedCount(style: SpriteStyle) -> Int {
        [false, true].reduce(0) { n, shiny in
            n + style.ownFiles.intersection((try? FileManager.default.contentsOfDirectory(atPath: folder(style: style, shiny: shiny).path)) ?? []).count
        }
    }

    /// Only the style's own files: the still sprites stay when the moving ones go.
    func deleteAll(style: SpriteStyle) {
        try? FileManager.default.removeItem(at: root.appendingPathComponent(style.rawValue))
        memory.removeAllObjects()
        animations.removeAllObjects()
    }

    /// Runs at most one download per file at a time.
    private actor InFlight {
        private var tasks: [String: Task<Bool, Error>] = [:]

        func run(_ key: String, _ work: @escaping @Sendable () async throws -> Bool) async throws -> Bool {
            if let t = tasks[key] { return try await t.value }
            let t = Task { try await work() }
            tasks[key] = t
            defer { tasks[key] = nil }
            return try await t.value
        }
    }
}

/// Downloads every sprite of a style for offline use, one style after the other.
@MainActor @Observable
final class SpriteDownloader {
    static let shared = SpriteDownloader()

    private(set) var runningStyle: SpriteStyle?
    private(set) var waiting: [SpriteStyle] = []
    private(set) var done = 0
    private(set) var total = 0
    private(set) var failed = 0
    private var task: Task<Void, Never>?

    var isRunning: Bool { runningStyle != nil }

    func start(style: SpriteStyle) {
        guard runningStyle == nil else {
            if runningStyle != style && !waiting.contains(style) { waiting.append(style) }
            return
        }
        let store = SpriteStore.shared
        let jobs = style.parts.flatMap { part in
            FormList.shared.allSlots.filter { FormList.shared.hasSprite($0, style: part) }.flatMap { [($0, false, part), ($0, true, part)] }
        }
        runningStyle = style
        total = jobs.count
        done = 0
        failed = 0
        task = Task {
            await withTaskGroup(of: Bool.self) { group in
                var iterator = jobs.makeIterator()
                func addNext() -> Bool {
                    guard let (id, shiny, part) = iterator.next() else { return false }
                    group.addTask { (try? await store.download(id: id, shiny: shiny, style: part)) == true }
                    return true
                }
                for _ in 0..<8 { _ = addNext() }
                for await ok in group {
                    if Task.isCancelled { group.cancelAll(); break }
                    done += 1
                    if !ok { failed += 1 }
                    _ = addNext()
                }
            }
            await BallImages.shared.downloadAll()
            await ItemImages.shared.downloadAll()
            await GameLogos.shared.downloadAll()
            runningStyle = nil
            task = nil
            if !waiting.isEmpty { start(style: waiting.removeFirst()) }
        }
    }

    /// Stops one style; those waiting go on.
    func cancel(_ style: SpriteStyle) {
        if style == runningStyle { task?.cancel() } else { waiting.removeAll { $0 == style } }
    }

    func cancel() {
        waiting = []
        task?.cancel()
    }
}

struct SpriteView: View {
    let id: Int
    var shiny = true
    /// Shows the sprite greyed out (for Pokémon not caught yet).
    var dimmed = false
    /// Forces a style instead of the one picked in Settings.
    var fixedStyle: SpriteStyle?
    /// Of a Spinda: shows it with these spots.
    var spots: SpindaSpots?

    @AppStorage(SpriteStyle.storageKey) private var styleSetting = SpriteStyle.home.rawValue
    @State private var loaded: UIImage?
    @State private var loadedKey = ""
    @State private var failed = false
    @State private var moving: SpriteAnimation?
    @State private var movingKey = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var moves: Bool { style == .blackWhiteMoving && !dimmed && !reduceMotion }
    private var style: SpriteStyle { fixedStyle ?? SpriteStyle(rawValue: styleSetting) ?? .home }
    private var key: String { "\(style.rawValue)-\(shiny)-\(id)" }

    var body: some View {
        if let spots { SpindaView(spots: spots, shiny: shiny) } else { sprite }
    }

    private var sprite: some View {
        let image = loadedKey == key ? loaded : SpriteStore.shared.cached(id: id, shiny: shiny, style: style)
        return Group {
            if moves, movingKey == key, let moving {
                Color.clear.aspectRatio(1, contentMode: .fit).contentShape(Rectangle())
                    .overlay { AnimatedSprite(animation: moving).allowsHitTesting(false) }
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(style.isPixel ? .none : .medium)
                    .scaledToFit()
            } else if failed {
                Image(systemName: "questionmark")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Color.clear
            }
        }
        .grayscale(dimmed ? 1 : 0)
        .opacity(dimmed ? 0.25 : 1)
        .task(id: key) {
            let k = key
            failed = false
            let img = await SpriteStore.shared.image(id: id, shiny: shiny, style: style)
            guard !Task.isCancelled else { return }
            loaded = img
            loadedKey = k
            failed = img == nil
        }
        .task(id: "\(key)-\(moves)") {
            guard moves else { return }
            // Not for sprites that only fly past while scrolling.
            if SpriteStore.shared.cachedAnimation(id: id, shiny: shiny) == nil {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
            }
            let k = key, a = await SpriteStore.shared.animation(id: id, shiny: shiny)
            guard !Task.isCancelled else { return }
            moving = a
            movingKey = k
        }
    }
}
