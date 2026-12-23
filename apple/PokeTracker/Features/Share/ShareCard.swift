import SwiftUI

/// The picture of a catch: sprite, encounters, odds, time and game.
struct ShareCard: View {
    let record: CaughtRecord
    let sprite: UIImage?
    let pixel: Bool
    var ball: UIImage?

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

    var body: some View {
        let types = Pokedex.shared.entry(record.pokemonID)?.types ?? []
        let colors = types.map(PokemonType.color)
        let stats = Self.stats(record)
        VStack(spacing: 10) {
            HStack {
                Text(record.game.name)
                Spacer()
                if !record.dateUnknown { Text(Format.date(record.date)) }
            }
            .font(.subheadline.weight(.semibold))
            .opacity(0.85)
            Group {
                if let sprite {
                    Image(uiImage: sprite).resizable().interpolation(pixel ? .none : .high).scaledToFit()
                } else {
                    Color.clear
                }
            }
            .frame(width: 210, height: 210)
            .shadow(color: .black.opacity(0.35), radius: 12, y: 8)
            VStack(spacing: 2) {
                HStack(spacing: 8) {
                    if record.isShiny { Image(systemName: "sparkles").foregroundStyle(.yellow) }
                    Text(record.displayName).font(.title.bold()).lineLimit(1).minimumScaleFactor(0.6)
                    if let ball { Image(uiImage: ball).resizable().interpolation(.none).scaledToFit().frame(width: 34, height: 34) }
                }
                let detail = [record.nickname.isEmpty ? nil : record.pokemonName, record.methodName].compactMap { $0 }
                if !detail.isEmpty { Text(detail.joined(separator: " · ")).font(.subheadline).opacity(0.85).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if !stats.isEmpty {
                HStack {
                    ForEach(stats, id: \.0) { title, value in
                        VStack(spacing: 2) {
                            Text(value).font(.title3.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
                            Text(title).font(.caption).opacity(0.8)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 12)
                .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            ZStack {
                Color(red: 0.09, green: 0.08, blue: 0.16)
                LinearGradient(colors: [(colors.first ?? .purple).opacity(0.85), (colors.last ?? .purple).opacity(0.3)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    /// Renders the card as a PNG file named after the Pokémon.
    @MainActor
    static func render(_ record: CaughtRecord, sprite: UIImage?, pixel: Bool, ball: UIImage? = nil) -> URL? {
        let renderer = ImageRenderer(content: ShareCard(record: record, sprite: sprite, pixel: pixel, ball: ball))
        renderer.scale = 3
        renderer.isOpaque = true
        #if os(macOS)
        // The NSImage of a renderer can lose the scale; the CGImage has all pixels.
        guard let data = renderer.cgImage.flatMap({ NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }) else { return nil }
        #else
        guard let data = renderer.uiImage?.pngData() else { return nil }
        #endif
        let name = record.pokemonName.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).png")
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }
}

/// Preview of the card with a Share button.
struct ShareCardView: View {
    let record: CaughtRecord
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @State private var sprite: UIImage?
    @State private var ball: UIImage?
    @State private var file: URL?

    var body: some View {
        let style = SpriteStyle(rawValue: styleRaw) ?? .home
        NavigationStack {
            VStack(spacing: 24) {
                ShareCard(record: record, sprite: sprite, pixel: style == .pixel || record.spots != nil, ball: ball)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                if let file {
                    ShareLink(item: file) {
                        Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.horizontal, 24)
                } else {
                    ProgressView()
                }
            }
            .frame(maxHeight: .infinity)
            .themed()
            .pageTitle("Share Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task {
                let drawn = record.spots
                let pixel = style == .pixel || drawn != nil
                sprite = if let drawn { await SpriteStore.shared.spinda(drawn, shiny: record.isShiny) } else { await SpriteStore.shared.image(id: record.evolvedToPokemonID == nil ? record.spriteID : record.pokemonID, shiny: record.isShiny, style: style) }
                if let b = Ball.named(record.ballRaw) { ball = await BallImages.shared.image(b) }
                file = ShareCard.render(record, sprite: sprite, pixel: pixel, ball: ball)
            }
        }
    }
}
