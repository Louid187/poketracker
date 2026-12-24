import SwiftData
import SwiftUI

/// A year's shinies as a story, with a poster to share.
struct YearRecapView: View {
    @Query private var records: [CaughtRecord]
    @State private var year: Int?
    @State private var sharing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let years = YearRecap.years(records)
        let chosen = year ?? years.first ?? Calendar.current.component(.year, from: Date())
        let r = YearRecap(year: chosen, records: records)
        NavigationStack {
            OpenPage(title: "Year in Shinies", types: ["dragon", "psychic"], leading: AnyView(Button("Close", systemImage: "xmark") { dismiss() })) {
                top(r, years)
            } content: {
                Color.clear.frame(height: 12)
                if !r.shinies.isEmpty { story(r) }
            } actions: {
                if !r.shinies.isEmpty { Button("Share", systemImage: "square.and.arrow.up") { sharing = true } }
            }
            .navigationDestination(for: CaughtRecord.self) { RecordDetailView(record: $0) }
            .appSheet(isPresented: $sharing) { YearPosterView(recap: r) }
        }
    }

    private func top(_ r: YearRecap, _ years: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if years.count > 1 {
                OpenChoice(options: years.map { (id: $0, name: String($0), count: nil) }, shown: r.year) { y in withAnimation(.snappy) { year = y } }
                    .environment(\.entryTint, Color.ink)
            }
            VStack(alignment: .leading, spacing: -10) {
                Text(Format.number(r.shinies.count)).font(.system(size: 112, weight: .black)).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                Text(r.shinies.count == 1 ? "Shiny in \(String(r.year))" : "Shinies in \(String(r.year))").font(.title2.bold())
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: -8) {
                ForEach(r.shinies.suffix(6).reversed()) { SpriteView(record: $0).frame(maxWidth: .infinity).frame(height: 72) }
            }
            .frame(maxWidth: CGFloat(min(r.shinies.count, 6)) * 64, alignment: .leading)
            .padding(.top, 8)
            .accessibilityHidden(true)
        }
        .padding(.bottom, 34)
    }

    @ViewBuilder private func story(_ r: YearRecap) -> some View {
        VStack(spacing: 8) {
            if let l = r.luckiest, let luck = Luck.value(l).map(StatsLook.luck) { card("Luckiest Find", l, luck.value, luck.title) }
            if let l = r.longest { card("Longest Hunt", l, Format.number(l.encounters), l.encounters == 1 ? "Encounter" : "Encounters") }
            HStack(spacing: 8) {
                if let g = r.topGame { FactTile(title: Text(g.0.name), value: Format.number(g.1), symbol: "gamecontroller.fill", color: StatsLook.green) }
                if let b = r.bestMonth {
                    FactTile(title: Text(Calendar.current.standaloneMonthSymbols[b.0 - 1]), value: Format.number(b.1), symbol: "calendar", color: StatsLook.blue)
                }
            }
            HStack(spacing: 8) {
                if let m = r.topMethod { FactTile(title: Text(m.0), value: Format.number(m.1), symbol: "scope", color: StatsLook.purple) }
                FactTile(title: Text(r.phases == 1 ? "Phase" : "Phases"), value: Format.number(r.phases), symbol: "moon.stars.fill", color: Color(white: 0.24))
            }
            HStack(spacing: 8) { ForEach(YearPoster.numbers(r), id: \.title) { OpenBlock(value: $0.value, title: $0.title) } }
        }
        .padding(.bottom, 8)
        DexHeading(title: Text("By Month"))
        MonthBars(counts: r.perMonth()).padding(.bottom, 12)
        VStack(spacing: 8) {
            if let first = r.shinies.first { card("First", first, Format.date(first.date), first.game.name) }
            if let last = r.shinies.last, r.shinies.count > 1 { card("Latest", last, Format.date(last.date), last.game.name) }
        }
        .padding(.bottom, 8)
        DexHeading(title: Text("All Shinies"), count: r.shinies.count)
        CatchTiles(records: r.shinies)
    }

    private func card(_ title: String, _ r: CaughtRecord, _ value: String, _ unit: String) -> some View {
        PaneLink(value: r) { PokemonFactCard(title, record: r, value: value, unit: unit) }.buttonStyle(OpenRowStyle())
    }
}

/// Shinies per month; the best month stands out.
private struct MonthBars: View {
    let counts: [Int]
    var body: some View {
        let most = max(counts.max() ?? 1, 1), names = Calendar.current.veryShortStandaloneMonthSymbols
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(counts.indices, id: \.self) { i in
                VStack(spacing: 4) {
                    if counts[i] > 0 { Text("\(counts[i])").font(.caption.bold().monospacedDigit()).minimumScaleFactor(0.6) }
                    UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6).fill(.yellow.opacity(counts[i] == most ? 1 : 0.45))
                        .frame(height: max(3, 110 * Double(counts[i]) / Double(most)))
                    Text(names[i]).font(.caption.bold()).foregroundStyle(.secondary)
                }
                .lineLimit(1).frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Calendar.current.standaloneMonthSymbols[i]), \(counts[i])")
            }
        }
        .frame(height: 150, alignment: .bottom)
    }
}

/// All shinies of a year on one picture.
struct YearPoster: View {
    let recap: YearRecap
    /// Of `shown(recap)`, in its order.
    let sprites: [UIImage?]
    let pixel: Bool

    static let width: CGFloat = 360
    static let most = 96
    static func shown(_ r: YearRecap) -> [CaughtRecord] { Array(r.shinies.suffix(most)) }
    /// More shinies, smaller tiles.
    static func columns(_ count: Int) -> Int { count <= 4 ? 2 : count <= 9 ? 3 : count <= 16 ? 4 : count <= 30 ? 5 : count <= 48 ? 6 : count <= 70 ? 7 : 8 }

    /// Encounters, time and luck, as far as they are known.
    static func numbers(_ r: YearRecap) -> [(value: String, title: String)] {
        var out: [(value: String, title: String)] = [(Format.number(r.uniquePokemon), "Unique")]
        if r.encounters > 0 { out.append((Format.number(r.encounters), "Encounters")) }
        if r.seconds > 0 { out.append((Format.duration(r.seconds), "Time")) }
        if let luck = r.luck.map(StatsLook.luck) { out.append((luck.value, luck.title)) }
        return out
    }

    var body: some View {
        let list = Self.shown(recap), columns = Self.columns(list.count), space: CGFloat = 6
        let side = (Self.width - 36 - space * CGFloat(columns - 1)) / CGFloat(columns), height = min(side, 92)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(String(recap.year))
                Spacer(minLength: 0)
                Text(Format.number(recap.shinies.count))
                Image(systemName: "sparkles").font(.title)
            }
            .font(.system(size: 56, weight: .black))
            VStack(alignment: .leading, spacing: space) {
                ForEach(Array(stride(from: 0, to: list.count, by: columns)), id: \.self) { row in
                    HStack(spacing: space) {
                        ForEach(row..<min(row + columns, list.count), id: \.self) { i in
                            ZStack {
                                TypeFill(pokemonID: list[i].pokemonID, always: true)
                                if sprites.indices.contains(i), let image = sprites[i] {
                                    Image(uiImage: image).resizable().interpolation(pixel || list[i].spots != nil ? .none : .high).scaledToFit().padding(height * 0.08)
                                }
                            }
                            .frame(width: side, height: height)
                            .clipShape(.rect(cornerRadius: height * 0.18))
                        }
                    }
                }
            }
            HStack(spacing: 6) { ForEach(Self.numbers(recap), id: \.title) { OpenBlock(value: $0.value, title: $0.title) } }
            Text([recap.topGame?.0.name, recap.topMethod?.0, recap.bestMonth.map { Calendar.current.standaloneMonthSymbols[$0.0 - 1] }].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline.bold()).opacity(0.8).minimumScaleFactor(0.7)
        }
        .lineLimit(1)
        .padding(18)
        .frame(width: Self.width)
        .background(alignment: .top) {
            let range = EntryFacets.range(darkText: false)
            ZStack(alignment: .top) {
                Color(red: 0.05, green: 0.045, blue: 0.08)
                EntryFacets(first: TypeShade.color("dragon", .dark, luminance: range.first), last: TypeShade.color("psychic", .dark, luminance: range.second), darkText: false)
                    .frame(height: 330)
            }
        }
        .clipped()
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

/// Preview of the poster with a Share button.
private struct YearPosterView: View {
    let recap: YearRecap
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @State private var sprites: [UIImage?] = []
    @State private var file: URL?

    var body: some View {
        let style = SpriteStyle(rawValue: styleRaw) ?? .home
        NavigationStack {
            ScrollView {
                YearPoster(recap: recap, sprites: sprites, pixel: style.isPixel)
                    .clipShape(.rect(cornerRadius: 26))
                    .shadow(color: .black.opacity(0.6), radius: 18)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            }
            .safeAreaInset(edge: .bottom) {
                Group {
                    if let file {
                        ShareLink(item: file) { ShinyButton("Share", systemImage: "square.and.arrow.up") }.buttonStyle(OpenRowStyle())
                    } else {
                        ProgressView().frame(height: 54)
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 8)
            }
            .background { Color.page.ignoresSafeArea() }
            .look(.dark)
            #if os(iOS)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
            .sheetBar(title: "Share \(String(recap.year))", scrolled: true)
            .pageTitle("Share \(String(recap.year))")
            .navigationBarTitleDisplayMode(.inline)
            .sheetButton { Button("Close", systemImage: "xmark") { dismiss() } }
            .task {
                var loaded: [UIImage?] = []
                for r in YearPoster.shown(recap) { loaded.append(await ShareCard.sprite(r, style: style)) }
                guard !Task.isCancelled else { return }
                sprites = loaded
                file = ShareCard.file(YearPoster(recap: recap, sprites: loaded, pixel: style.isPixel), name: "Shinies \(recap.year)")
            }
        }
    }
}
