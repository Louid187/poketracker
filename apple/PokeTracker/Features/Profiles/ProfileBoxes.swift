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

/// One place in a profile's box.
struct ProfileBoxSlot: View {
    let species: Int
    let pokemonID: Int
    let state: ProfileProgress.State
    let shiny: Bool
    var mythical = false
    /// The game doesn't have it at all.
    var outside = false
    var marked = false
    /// Catches waiting to become it, while it isn't owned.
    var waiting: [CaughtRecord] = []
    var exclusiveTo: [Game] = []

    var body: some View {
        let entry = Pokedex.shared.entry(pokemonID)
        let coming = state != .owned && !waiting.isEmpty
        SpriteView(id: pokemonID, shiny: state == .owned ? shiny : waiting.contains(where: \.isShiny), dimmed: state != .owned && !coming)
            .opacity(state == .owned || coming ? 1 : 0.5)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .background(background, in: RoundedRectangle(cornerRadius: 8))
            .waitingBorder(coming)
            .overlay(alignment: .topTrailing) {
                if coming {
                } else if state == .registered {
                    Image(systemName: "book.closed.fill").font(.caption2).foregroundStyle(.blue).padding(3)
                } else if outside {
                    Image(systemName: "nosign").font(.caption2).foregroundStyle(.secondary).padding(3)
                } else if mythical {
                    Image(systemName: "sparkle").font(.caption2).foregroundStyle(.purple).padding(3)
                }
            }
            .overlay(alignment: .bottom) {
                if state == .missing, !coming, let first = exclusiveTo.first {
                    Text(first.name)
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .background(Capsule().fill(first.badgeColor))
                        .foregroundStyle(first.badgeTextColor)
                        .padding(2)
                }
            }
            .shinyBorder(shiny && state == .owned && !marked)
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(entry?.displayName ?? "#\(species)"), \(stateName)")
    }

    private var stateName: String {
        if state != .owned && !waiting.isEmpty { return "waiting to evolve" }
        return switch state {
        case .owned: shiny ? "shiny" : "owned"
        case .registered: "registered"
        case .missing: outside ? "missing, not in this game" : "missing"
        }
    }

    private var background: AnyShapeStyle {
        switch state {
        case .owned: AnyShapeStyle((shiny ? Color.yellow : Color.green).opacity(0.18))
        case .registered: AnyShapeStyle(Color.blue.opacity(0.12))
        case .missing: AnyShapeStyle(.fill.quaternary)
        }
    }
}
