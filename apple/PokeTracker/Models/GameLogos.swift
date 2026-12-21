import SwiftUI
import UIKit

/// Game logos from Wikimedia Commons, where a freely licensed file exists (shared/data/game-logos.json).
/// Downloaded on demand like the sprites; the other games show their box-art Pokémon.
final class GameLogos {
    static let shared = GameLogos()
    static let enabledKey = "gameLogos"

    private struct File: Decodable {
        struct Logo: Decodable { let file: String }
        let width: Int
        let logos: [String: Logo]
    }
    private let file: File?
    private let memory = NSCache<NSString, UIImage>()

    init(data: Data? = nil) {
        let url = Bundle.main.url(forResource: "game-logos", withExtension: "json")
        file = (data ?? url.flatMap { try? Data(contentsOf: $0) }).flatMap { try? JSONDecoder().decode(File.self, from: $0) }
    }

    func remoteURL(_ game: Game) -> URL? {
        guard let file, let logo = file.logos[game.rawValue] else { return nil }
        return URL(string: "https://commons.wikimedia.org/wiki/Special:FilePath/")?
            .appendingPathComponent(logo.file).appending(queryItems: [URLQueryItem(name: "width", value: String(file.width))])
    }

    private var folder: URL { SpriteStore.shared.root.appendingPathComponent("logos", isDirectory: true) }

    func cached(_ game: Game) -> UIImage? { memory.object(forKey: game.rawValue as NSString) }

    func image(_ game: Game) async -> UIImage? {
        if let img = cached(game) { return img }
        guard let url = remoteURL(game) else { return nil }
        let dest = folder.appendingPathComponent("\(game.rawValue).png")
        if UIImage(contentsOfFile: dest.path) == nil {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200, UIImage(data: data) != nil else { return nil }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: dest, options: .atomic)
        }
        guard let img = UIImage(contentsOfFile: dest.path) else { return nil }
        memory.setObject(img, forKey: game.rawValue as NSString)
        return img
    }

    /// Downloads every logo, one after the other (used with Settings → Sprites → Download All).
    func downloadAll() async {
        for game in Game.allCases where !Task.isCancelled { _ = await image(game) }
    }
}

/// A game's picture: its logo if there is one and logos are on, otherwise its box-art Pokémon.
struct GameImage: View {
    let game: Game
    @AppStorage(GameLogos.enabledKey) private var logos = true
    @State private var logo: UIImage?

    var body: some View {
        Group {
            if logos, let logo = logo ?? GameLogos.shared.cached(game) {
                Image(uiImage: logo).resizable().interpolation(.high).scaledToFit()
            } else if let id = game.mascot {
                SpriteView(id: id, shiny: false)
            } else {
                Image(systemName: "gamecontroller.fill").foregroundStyle(.secondary)
            }
        }
        .task(id: "\(game.rawValue)-\(logos)") {
            logo = nil
            if logos { logo = await GameLogos.shared.image(game) }
        }
    }
}
