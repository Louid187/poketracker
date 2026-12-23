import SwiftUI

/// The Tera Raids that can give Herba Mystica (0.8.7).
struct HerbaView: View {
    var game: Game?
    @State private var kind: Int?
    @State private var stars = 6
    @State private var area: String?

    var body: some View {
        let herba = Herba.shared
        let raids = herba.raids(kind: kind, stars: stars, area: area, game: game)
        List {
            Section {
                Picker("Stars", selection: $stars) {
                    Text("5 Stars").tag(5)
                    Text("6 Stars").tag(6)
                }
                .segmented()
                Picker("Herba Mystica", selection: $kind) {
                    Text("Any").tag(Int?.none)
                    ForEach(herba.kinds.indices, id: \.self) { Text(herba.kinds[$0]).tag(Optional($0)) }
                }
                Picker("Area", selection: $area) {
                    Text("All").tag(String?.none)
                    Text("Paldea").tag(Optional("paldea"))
                    Text("Kitakami").tag(Optional("kitakami"))
                    Text("Blueberry Academy").tag(Optional("terarium"))
                }
                LabeledContent("Chance per Kind", value: "\(herba.chance(stars: stars).formatted()) %")
            }
            Section("Tera Raids (\(raids.count))") {
                ForEach(raids, id: \.self) { r in
                    HStack(spacing: 12) {
                        SpriteView(id: r.p, shiny: false).frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Pokedex.shared.name(r.p))
                            Text(r.k.count == herba.kinds.count ? "All five" : r.k.map { herba.kinds[$0] }.joined(separator: " · "))
                                .font(.subheadline)
                            HStack(spacing: 4) {
                                Text(r.area)
                                if let g = r.game { Text("·"); g.nameText }
                            }
                            .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .themed()
        .pageTitle("Herba Mystica")
        .navigationBarTitleDisplayMode(.inline)
    }
}
