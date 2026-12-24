import SwiftUI

extension Items.Item {
    /// Names under which github.com/PokeAPI/sprites keeps a picture, where it isn't the item's own.
    private static let otherFiles = [
        "Feather Ball": "lafeather-ball", "Wing Ball": "lawing-ball", "Jet Ball": "lajet-ball", "Leaden Ball": "laleaden-ball",
        "Gigaton Ball": "lagigaton-ball", "Origin Ball": "laorigin-ball",
        "Health Feather": "health-wing", "Muscle Feather": "muscle-wing", "Resist Feather": "resist-wing", "Genius Feather": "genius-wing",
        "Clever Feather": "clever-wing", "Swift Feather": "swift-wing", "Pretty Feather": "pretty-wing",
        "Upgrade": "up-grade", "Leek": "stick", "Leaf Letter": "leaf-letter--pikachu",
    ]

    /// The picture's file name without ".png".
    var imageName: String {
        if let other = Self.otherFiles[name] { return other }
        let plain = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
            .filter { !"'’.".contains($0) }
        let slug = plain.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: "-")
        return kind == .z ? slug + "--held" : slug
    }
}

/// Item pictures, downloaded like the sprites into Application Support/Sprites/items/.
final class ItemImages {
    static let shared = ItemImages()
    private let memory = NSCache<NSString, UIImage>()

    private var folder: URL { SpriteStore.shared.root.appendingPathComponent("items", isDirectory: true) }

    func cached(_ name: String) -> UIImage? { memory.object(forKey: name as NSString) }

    func image(_ name: String) async -> UIImage? {
        if let img = cached(name) { return img }
        let dest = folder.appendingPathComponent("\(name).png")
        if UIImage(contentsOfFile: dest.path) == nil {
            guard let url = URL(string: "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/\(name).png"),
                  let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: dest, options: .atomic)
        }
        guard let img = UIImage(contentsOfFile: dest.path) else { return nil }
        memory.setObject(img, forKey: name as NSString)
        return img
    }

    /// Downloads every item picture, a few at a time (used with Settings → Sprites → Download).
    func downloadAll() async {
        await withTaskGroup(of: Void.self) { group in
            for (i, item) in Items.shared.all.enumerated() {
                if i >= 8 { await group.next() }
                let name = item.imageName
                group.addTask { _ = await self.image(name) }
            }
        }
    }
}

struct ItemImage: View {
    let item: Items.Item
    @State private var image: UIImage?

    var body: some View {
        let name = item.imageName
        Group {
            if let image = image ?? ItemImages.shared.cached(name) {
                Image(uiImage: image).resizable().interpolation(.none).scaledToFit()
            } else {
                Image(systemName: "bag").resizable().scaledToFit().padding(6).opacity(0.4)
            }
        }
        .task(id: name) { image = await ItemImages.shared.image(name) }
        .accessibilityHidden(true)
    }
}
