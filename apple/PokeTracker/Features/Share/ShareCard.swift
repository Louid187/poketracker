import SwiftUI

/// The picture of a catch: sprite, encounters, odds, time and game.
struct ShareCard: View {
    let record: CaughtRecord
    let sprite: UIImage?
    let pixel: Bool
    var ball: UIImage?
    /// Encounters, odds and time.
    var huntStats = true

    static let size = CGSize(width: 360, height: 450)

    /// What the card lists; unknown values are left out.
    static func stats(_ r: CaughtRecord) -> [(String, String)] {
        guard r.isShiny, !r.isChance else { return [] }
        var out: [(String, String)] = []
        if r.encounters > 0 { out.append(("Encounters", Format.number(r.encounters))) }
        if !r.oddsLabel.isEmpty { out.append(("Odds", r.oddsText)) }
        if let t = r.knownDuration { out.append(("Time", Format.duration(t))) }
        return out
    }

    private var types: [String] { Pokedex.shared.entry(record.pokemonID)?.types ?? ["normal"] }
    private var counted: Bool { huntStats && record.isShiny && !record.isChance && record.encounters > 0 }

    var body: some View {
        // The number is the big one; the rest stands beside the Pokémon.
        let stats = huntStats ? Self.stats(record).filter { $0.0 != "Encounters" } : []
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(record.displayName).font(counted ? .title2.bold() : .system(size: 40, weight: .heavy)).minimumScaleFactor(0.5)
                if record.isShiny { Image(systemName: "sparkles").font(counted ? .title3 : .title2) }
                Spacer(minLength: 0)
                if let ball { Image(uiImage: ball).resizable().interpolation(.none).scaledToFit().frame(width: 36, height: 36) }
            }
            if !record.nickname.isEmpty { Text(record.pokemonName).font(.headline).opacity(0.75) }
            if counted {
                Text(Format.number(record.encounters)).font(.system(size: 92, weight: .black)).minimumScaleFactor(0.4).padding(.vertical, -6)
                Text(record.encounters == 1 ? "Encounter" : "Encounters").font(.title3.bold()).opacity(0.75)
            }
            Spacer(minLength: 0)
            ForEach(stats, id: \.0) { title, value in
                Text(value).font(.title2.bold().monospacedDigit())
                Text(title).font(.caption).opacity(0.75).padding(.bottom, 8)
            }
            HStack(spacing: 12) {
                Text([record.game.name, record.isShiny ? record.method?.name(in: record.game) : nil].compactMap { $0 }.joined(separator: " · "))
                Spacer(minLength: 0)
                if !record.dateUnknown { Text(Format.date(record.date)).layoutPriority(1) }
            }
            .font(.caption.bold()).opacity(0.75).minimumScaleFactor(0.7).padding(.top, 4)
        }
        .lineLimit(1)
        .background(alignment: counted ? .bottomTrailing : .center) {
            if let sprite {
                Image(uiImage: sprite).resizable().interpolation(pixel ? .none : .high).scaledToFit()
                    .frame(width: counted ? 200 : 260, height: counted ? 200 : 260, alignment: .bottom)
                    .padding(.bottom, counted ? 38 : 0)
            }
        }
        .padding(20)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(alignment: .top) { colors.frame(height: 576) }
        .clipped()
        .foregroundStyle(PokemonType.isBright(types[0]) ? .black : .white)
        .environment(\.colorScheme, .dark)
    }

    /// The same angled colors as on the Pokémon's page, over the whole card.
    private var colors: some View {
        let dark = PokemonType.isBright(types[0]), range = EntryFacets.range(darkText: dark)
        return EntryFacets(first: TypeShade.color(types[0], .dark, luminance: range.first),
                           last: types.count > 1 ? TypeShade.color(types[1], .dark, luminance: range.second) : nil, darkText: dark)
    }

    /// Renders the card as a PNG file named after the Pokémon.
    @MainActor
    static func render(_ record: CaughtRecord, sprite: UIImage?, pixel: Bool, ball: UIImage? = nil, huntStats: Bool = true) -> URL? {
        file(ShareCard(record: record, sprite: sprite, pixel: pixel, ball: ball, huntStats: huntStats), name: record.pokemonName)
    }

    /// A picture as a PNG file with that name.
    @MainActor
    static func file(_ picture: some View, name: String) -> URL? {
        let renderer = ImageRenderer(content: picture)
        renderer.scale = 3
        renderer.isOpaque = true
        #if os(macOS)
        // The NSImage of a renderer can lose the scale; the CGImage has all pixels.
        guard let data = renderer.cgImage.flatMap({ NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }) else { return nil }
        #else
        guard let data = renderer.uiImage?.pngData() else { return nil }
        #endif
        let clean = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(clean).png")
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }

    /// The Pokémon as it was caught, without empty space around it.
    static func sprite(_ record: CaughtRecord, style: SpriteStyle) async -> UIImage? {
        let image = if let drawn = record.spots { await SpriteStore.shared.spinda(drawn, shiny: record.isShiny) } else {
            await SpriteStore.shared.image(id: record.evolvedToPokemonID == nil ? record.spriteID : record.pokemonID, shiny: record.isShiny, style: style)
        }
        return image?.withoutMargins
    }
}

extension UIImage {
    /// Without the empty space around it: small Pokémon have a lot, and would be tiny on the card.
    var withoutMargins: UIImage {
        #if os(macOS)
        guard let image = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return self }
        #else
        guard let image = cgImage else { return self }
        #endif
        let w = image.width, h = image.height
        var alpha = [UInt8](repeating: 0, count: w * h)
        let drawn = alpha.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return self }
        let rows = (0..<h).filter { y in (0..<w).contains { alpha[y * w + $0] > 8 } }
        let columns = (0..<w).filter { x in (0..<h).contains { alpha[$0 * w + x] > 8 } }
        guard let top = rows.first, let bottom = rows.last, let left = columns.first, let right = columns.last,
              let cut = image.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)) else { return self }
        #if os(macOS)
        return UIImage(cgImage: cut, size: CGSize(width: cut.width, height: cut.height))
        #else
        return UIImage(cgImage: cut)
        #endif
    }
}

/// Preview of the card with a Share button.
struct ShareCardView: View {
    let record: CaughtRecord
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @AppStorage("shareHuntStats") private var huntStats = true
    @State private var sprite: UIImage?
    @State private var ball: UIImage?
    @State private var file: URL?

    var body: some View {
        let style = SpriteStyle(rawValue: styleRaw) ?? .home
        NavigationStack {
            VStack(spacing: 24) {
                ShareCard(record: record, sprite: sprite, pixel: style.isPixel || record.spots != nil, ball: ball, huntStats: huntStats)
                    .clipShape(.rect(cornerRadius: 26))
                    .shadow(color: .black.opacity(0.6), radius: 18)
                if !ShareCard.stats(record).isEmpty {
                    Toggle("Hunt Stats", isOn: $huntStats).rowSwitch()
                        .font(.headline)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(Color.box(0.12), in: .rect(cornerRadius: 18))
                        .padding(.horizontal, 24)
                }
                if let file {
                    ShareLink(item: file) { ShinyButton("Share", systemImage: "square.and.arrow.up") }
                        .buttonStyle(OpenRowStyle())
                        .padding(.horizontal, 24)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Color(white: 0.09).ignoresSafeArea() }
            .environment(\.colorScheme, .dark)
            #if os(iOS)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
            .sheetBar(title: "Share Card", scrolled: true)
            .pageTitle("Share Card")
            .navigationBarTitleDisplayMode(.inline)
            .sheetButton { Button("Close", systemImage: "xmark") { dismiss() } }
            .task {
                let pixel = style.isPixel || record.spots != nil
                sprite = await ShareCard.sprite(record, style: style)
                if let b = Ball.named(record.ballRaw) { ball = await BallImages.shared.image(b) }
                file = ShareCard.render(record, sprite: sprite, pixel: pixel, ball: ball, huntStats: huntStats)
            }
            .onChange(of: huntStats) {
                guard file != nil else { return }
                file = ShareCard.render(record, sprite: sprite, pixel: style.isPixel || record.spots != nil, ball: ball, huntStats: huntStats)
            }
        }
    }
}
