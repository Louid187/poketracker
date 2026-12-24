import SwiftUI

/// One box of a game profile: 30 places in the game's own Dex order. Each part of the Dex starts a new box.
struct ProfileBox: Identifiable, Equatable {
    let number: Int
    /// The part's name when the Dex has several (e.g. Isle of Armor), else empty.
    let part: String
    /// National dex numbers in regional order.
    let species: [Int]
    /// Regional numbers of the first and last place.
    let first: Int
    let last: Int

    var id: Int { number }
    var range: String {
        let numbers = String(format: "%03d – %03d", first, last)
        return part.isEmpty ? numbers : "\(part) \(numbers)"
    }

    static func boxes(_ dex: RegionalDex) -> [ProfileBox] {
        var seen = Set<Int>()
        var out: [ProfileBox] = []
        for section in dex.sections {
            // A species in two parts keeps its place in the first one, like in the grid.
            let places = section.species.enumerated().filter { seen.insert($0.element).inserted }
            for start in stride(from: 0, to: places.count, by: DexBox.size) {
                let part = places[start..<min(start + DexBox.size, places.count)]
                out.append(ProfileBox(number: out.count + 1, part: dex.sections.count > 1 ? section.name : "",
                                      species: part.map(\.element),
                                      first: part.first.map { section.number(of: $0.element) } ?? 1,
                                      last: part.last.map { section.number(of: $0.element) } ?? 1))
            }
        }
        return out
    }

    /// Owned / all places. Only what is in the save fills a box.
    func count(_ progress: ProfileProgress) -> (have: Int, total: Int) {
        (species.filter { progress.state($0) == .owned }.count, species.count)
    }
}

/// The layout of the profile screens, kept per device. Until one is chosen, boxes follow the collection's layout.
enum ProfileLayout {
    static let key = "profileLayout"
    static let choices: [CollectionLayout] = [.grid, .boxes]

    static func resolve(_ raw: String, collection: String) -> CollectionLayout {
        if let own = CollectionLayout(rawValue: raw), choices.contains(own) { return own }
        return collection == CollectionLayout.boxes.rawValue ? .boxes : .grid
    }
}
