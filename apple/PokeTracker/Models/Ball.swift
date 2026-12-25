import Foundation
import SwiftUI

/// A catch's gender (stored as its raw value on CaughtRecord).
enum Gender: String, CaseIterable, Identifiable, Codable {
    case male, female, genderless
    var id: String { rawValue }
    var name: String {
        switch self {
        case .male: "Male"
        case .female: "Female"
        case .genderless: "Genderless"
        }
    }
    var symbol: String {
        switch self {
        case .male: "♂"
        case .female: "♀"
        case .genderless: "–"
        }
    }
    var color: Color {
        switch self {
        case .male: .blue
        case .female: .pink
        case .genderless: .secondary
        }
    }
}

/// A Poké Ball from shared/data/balls.json.
struct Ball: Decodable, Identifiable, Hashable {
    let id: String
    let english: String
    var name: String { Terms.current?.balls[id] ?? english }
    /// Path of its image in github.com/PokeAPI/sprites.
    let sprite: String
    private enum CodingKeys: String, CodingKey { case id, english = "name", sprite }

    var remoteURL: URL { URL(string: "https://raw.githubusercontent.com/PokeAPI/sprites/master/\(sprite)")! }

    static let all: [Ball] = {
        struct File: Decodable { let balls: [Ball] }
        let url = DataFiles.url("balls")
        let data = url.flatMap { try? Data(contentsOf: $0) } ?? Data()
        return (try? JSONDecoder().decode(File.self, from: data))?.balls ?? []
    }()

    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    static func named(_ id: String?) -> Ball? { id.flatMap { byID[$0] } }

    /// Name for a stored id; unknown ids show as they are.
    static func name(_ id: String) -> String { byID[id]?.name ?? id }
}

/// Ball images, downloaded like the sprites into Application Support/Sprites/balls/.
final class BallImages {
    static let shared = BallImages()
    private let memory = NSCache<NSString, UIImage>()

    var folder: URL { SpriteStore.shared.root.appendingPathComponent("balls", isDirectory: true) }

    func cached(_ ball: Ball) -> UIImage? { memory.object(forKey: ball.id as NSString) }

    func image(_ ball: Ball) async -> UIImage? {
        if let img = cached(ball) { return img }
        let dest = folder.appendingPathComponent("\(ball.id).png")
        if UIImage(contentsOfFile: dest.path) == nil {
            guard let (data, response) = try? await URLSession.shared.data(from: ball.remoteURL),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: dest, options: .atomic)
        }
        guard let img = UIImage(contentsOfFile: dest.path) else { return nil }
        memory.setObject(img, forKey: ball.id as NSString)
        return img
    }

    /// Downloads every ball image (used with Settings → Sprites → Download).
    func downloadAll() async {
        await withTaskGroup(of: Void.self) { group in
            for ball in Ball.all { group.addTask { _ = await self.image(ball) } }
        }
    }
}

struct BallImage: View {
    let ball: Ball
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image = image ?? BallImages.shared.cached(ball) {
                Image(uiImage: image).resizable().interpolation(.none).scaledToFit()
            } else {
                Image(systemName: "circle.circle").resizable().scaledToFit().foregroundStyle(.secondary)
            }
        }
        .task(id: ball.id) { image = await BallImages.shared.image(ball) }
        .accessibilityLabel(ball.name)
    }
}
