import SwiftUI

/// The parts the Stats pages share (0.9.0).
enum StatsLook {
    static let types = ["electric", "fire"]
    static let calendar = ["grass", "electric"]
    static let green = Color(red: 0.08, green: 0.42, blue: 0.25)
    static let blue = Color(red: 0.12, green: 0.32, blue: 0.62)
    static let gold = Color(red: 0.55, green: 0.38, blue: 0.05)
    static let purple = Color(red: 0.4, green: 0.2, blue: 0.6)
    static let gray = Color(white: 0.17)

    /// How busy a day was, 0 to 4.
    static func heat(_ level: Int) -> Color { level == 0 ? Color.box(0.1) : .green.opacity([0.3, 0.5, 0.75, 1][min(level, 4) - 1]) }

    /// "61 %" and what it says.
    static func luck(_ v: Double) -> (value: String, title: String) {
        v >= 0.5 ? (Format.percent(v), "Luckier Than") : (Format.percent(1 - v), "Unluckier Than")
    }
}

/// One color with a darker corner, behind white text.
struct ColorFill: View {
    let color: Color
    var body: some View {
        ZStack {
            Color.wash(color, 1)
            CornerFill(.black.opacity(0.18))
        }
    }
}

/// A number on the colors at the top of a page.
struct TopNumber: View {
    let value: String
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.title2.bold().monospacedDigit()).contentTransition(.numericText())
            Text(title).font(.caption.bold()).opacity(0.7)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A tile that already shows what is behind it.
struct LiveTile<Content: View>: View {
    let title: String
    let color: Color
    var height: CGFloat = 126
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.bold()).opacity(0.85)
            Spacer(minLength: 0)
            content
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(Color.ink)
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
        .background { ColorFill(color: color) }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A small tile with a symbol, a number and a name.
struct FactTile: View {
    let title: Text
    let value: String
    let symbol: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Image(systemName: symbol).font(.title3.bold())
                Spacer()
                Text(value).font(.title3.bold().monospacedDigit())
            }
            .frame(minHeight: 28)
            title.font(.headline)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(Color.ink)
        .padding(13).frame(maxWidth: .infinity, alignment: .leading)
        .background { ColorFill(color: color) }
        .clipShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// A Pokémon with a number, on its colors.
struct PokemonFactCard: View {
    let pokemonID: Int
    var shiny = false
    var record: CaughtRecord?
    let title: String
    let name: String
    let value: String
    let unit: String

    init(_ title: String, record r: CaughtRecord, value: String, unit: String) {
        self.title = title; record = r; pokemonID = r.pokemonID; name = r.displayName; self.value = value; self.unit = unit
    }

    init(_ title: String, pokemonID: Int, name: String, value: String, unit: String) {
        self.title = title; self.pokemonID = pokemonID; self.name = name; self.value = value; self.unit = unit
    }

    var body: some View {
        HStack(spacing: 10) {
            Group { if let record { SpriteView(record: record) } else { SpriteView(id: pokemonID, shiny: false) } }
                .frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption.bold()).opacity(0.75)
                Text(name).font(.title3.bold())
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(value).font(.title2.bold().monospacedDigit())
                Text(unit).font(.caption).opacity(0.75)
            }
            .layoutPriority(1)
        }
        .lineLimit(1).minimumScaleFactor(0.65)
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 12).padding(.vertical, 5)
        .background { TypeFill(pokemonID: pokemonID) }
        .clipShape(.rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// Catches as small tiles; each opens its page.
struct CatchTiles: View {
    let records: [CaughtRecord]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
            ForEach(records) { r in
                PaneLink(value: r) {
                    SpriteView(record: r).padding(4).frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                        .background { TypeFill(pokemonID: r.pokemonID) }
                        .clipShape(.rect(cornerRadius: 11))
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(r.displayName)
            }
        }
    }
}
