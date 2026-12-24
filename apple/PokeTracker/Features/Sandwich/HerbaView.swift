import SwiftUI

/// Tera Raids that can give Herba Mystica (0.8.7).
struct HerbaView: View {
    var game: Game?
    @State private var kind: Int?
    @State private var stars = 6
    @State private var area: String?

    var body: some View {
        let herba = Herba.shared
        let raids = herba.raids(kind: kind, stars: stars, area: area, game: game)
        OpenPage(title: "Herba Mystica", types: ["grass"]) {
            VStack(alignment: .leading, spacing: 8) {
                OpenTitle("Herba Mystica")
                OpenChip { Text("\(herba.chance(stars: stars).formatted()) % per Kind").monospacedDigit() }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            VStack(alignment: .leading, spacing: 10) {
                OpenSegments(options: [(5, "5 Stars"), (6, "6 Stars")], shown: $stars)
                OpenChoice(options: [(id: Int?.none, name: "Any", count: nil)] + herba.kinds.enumerated().map { (id: Optional($0), name: $1.replacingOccurrences(of: " Herba Mystica", with: ""), count: nil) },
                           shown: kind, wraps: true) { kind = $0 }
                OpenChoice(options: [(id: String?.none, name: "Everywhere", count: nil), (id: "paldea", name: "Paldea", count: nil),
                                     (id: "kitakami", name: "Kitakami", count: nil), (id: "terarium", name: "Blueberry Academy", count: nil)],
                           shown: area, wraps: true) { area = $0 }
            }
            DexHeading(title: Text("Tera Raids"), count: raids.count)
            ForEach(raids, id: \.self) { r in
                HStack(spacing: 12) {
                    SpriteView(id: r.p, shiny: false).frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Pokedex.shared.name(r.p)).font(.headline)
                        Text(r.k.count == herba.kinds.count ? "All five" : r.k.map { herba.kinds[$0] }.joined(separator: " · ")).font(.subheadline)
                        HStack(spacing: 4) {
                            Text(r.area)
                            if let g = r.game { Text("·"); g.nameText }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .openRow()
                .accessibilityElement(children: .combine)
            }
        } actions: { EmptyView() }
    }
}
