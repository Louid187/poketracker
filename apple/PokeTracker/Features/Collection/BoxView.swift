import SwiftUI

/// One box of the living Dex, like in Pokémon HOME: 30 places, 6 across.
struct DexBox: Identifiable, Equatable {
    static let size = 30
    let number: Int
    /// "Gen 3" or "Forms" when the boxes are split up, else empty.
    var part = ""
    let entries: [PokemonEntry]
    let have: Int

    var id: Int { number }
    var range: String {
        guard let first = entries.first, let last = entries.last else { return "" }
        let numbers = first.dex == last.dex ? first.dexLabel : "\(first.dexLabel) – \(last.dexLabel)"
        return part.isEmpty ? numbers : "\(part) \(numbers)"
    }

    /// Boxes in Dex order. `pool` decides the places, so they never move when something is caught.
    /// Optional: each generation starts a new box; forms get their own boxes after all species.
    static func boxes(_ pool: [PokemonEntry], byGeneration: Bool = false, formsApart: Bool = false, extrasAfter: Bool = false,
                      isFilled: (PokemonEntry) -> Bool) -> [DexBox] {
        let dex = Pokedex.shared
        let isForm = { (e: PokemonEntry) in dex.base(of: e.dex)?.id != e.id }
        let isApart = { (e: PokemonEntry) in formsApart ? isForm(e) : extrasAfter && FormList.isExtra(e.id) }
        let main = pool.filter { !isApart($0) }
        var runs: [(part: String, entries: [PokemonEntry])] = []
        if byGeneration {
            // A form beside its species counts to the species' generation, so Dex order stays whole.
            let groups = Dictionary(grouping: main) { dex.base(of: $0.dex)?.generation ?? $0.generation }
            runs = groups.keys.sorted().map { ("Gen \($0)", groups[$0] ?? []) }
        } else {
            runs = [("", main)]
        }
        if formsApart || extrasAfter { runs.append(("Forms", pool.filter(isApart))) }

        var out: [DexBox] = []
        for run in runs {
            for start in stride(from: 0, to: run.entries.count, by: size) {
                let places = Array(run.entries[start..<min(start + size, run.entries.count)])
                out.append(DexBox(number: out.count + 1, part: run.part, entries: places,
                                  have: places.filter(isFilled).count))
            }
        }
        return out
    }
}

/// What a box's title line and the Go to Box menu show.
struct BoxInfo: Identifiable {
    let number: Int
    let range: String
    let have: Int
    let total: Int
    var id: Int { number }
}

extension View {
    /// The golden border of a place that holds a shiny.
    func shinyBorder(_ on: Bool, radius: CGFloat = 8) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.45),
                                                          Color(red: 0.85, green: 0.6, blue: 0.1)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2.5)
            }
        }
    }
}
