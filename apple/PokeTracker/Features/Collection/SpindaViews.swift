import SwiftUI

/// Spinda with its own spots, always from the pixel sprite.
struct SpindaView: View {
    let spots: SpindaSpots
    var shiny = false
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().interpolation(.none).scaledToFit()
            } else {
                Color.clear.aspectRatio(1, contentMode: .fit)
            }
        }
        .task(id: Look(spots: spots, shiny: shiny)) { image = await SpriteStore.shared.spinda(spots, shiny: shiny) }
    }

    private struct Look: Equatable { let spots: SpindaSpots, shiny: Bool }
}

extension SpriteView {
    /// How a catch looks now, with the spots of a Spinda.
    init(record r: CaughtRecord) { self.init(id: r.spriteID, shiny: r.isShiny, spots: r.spots) }
}

/// The row of a form that opens the spots; only for Spinda.
struct SpotsPicker: View {
    let pokemonID: Int?
    @Binding var spots: SpindaSpots?
    var shiny = true
    let game: Game

    var body: some View {
        if pokemonID == SpindaSpots.pokemonID {
            NavigationLink {
                SpotsEditor(spots: $spots, shiny: shiny, game: game)
            } label: {
                LabeledContent("Spots") {
                    if let spots { SpindaView(spots: spots, shiny: shiny).frame(width: 44, height: 44) } else { Text("None") }
                }
            }
        }
    }
}

/// Drag the four spots until they match the game.
private struct SpotsEditor: View {
    @Binding var spots: SpindaSpots?
    let shiny: Bool
    let game: Game
    /// The spot being dragged and where it was.
    @State private var held: (spot: Int, x: Int, y: Int)?
    @State private var number = ""
    @FocusState private var typing: Bool

    private var shown: SpindaSpots { spots ?? .centered }

    var body: some View {
        VStack(spacing: 20) {
            canvas
            VStack(spacing: 12) {
                LabeledContent("Number") {
                    TextField("8 Digits, 0–F", text: $number)
                        .multilineTextAlignment(.trailing)
                        .monospaced()
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($typing)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                Button("Remove Spots", role: .destructive) { spots = nil }
                    .disabled(spots == nil)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themed()
        .pageTitle("Spots")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: held.map { _ in shown })
        .onChange(of: spots, initial: true) { if !typing { number = spots?.number(in: game) ?? "" } }
        .onChange(of: typing) { if !typing { number = spots?.number(in: game) ?? "" } }
        .onChange(of: number) {
            guard typing, let new = SpindaSpots(number: number.trimmingCharacters(in: .whitespaces), in: game) else { return }
            spots = new
        }
    }

    private var canvas: some View {
        GeometryReader { g in
            let pixel = g.size.width / SpindaSpots.crop.width
            ZStack(alignment: .topLeading) {
                SpindaView(spots: shown, shiny: shiny).frame(width: g.size.width, height: g.size.width)
                ForEach(0..<SpindaSpots.count, id: \.self) { i in
                    let f = shown.frame(i)
                    Ellipse()
                        .strokeBorder(.tint, style: StrokeStyle(lineWidth: held?.spot == i ? 4 : 2, dash: held?.spot == i ? [] : [6, 4]))
                        .frame(width: f.width * pixel, height: f.height * pixel)
                        .offset(x: (f.minX - SpindaSpots.crop.minX) * pixel, y: (f.minY - SpindaSpots.crop.minY) * pixel)
                        .accessibilityElement()
                        .accessibilityLabel("Spot \(i + 1)")
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag($0, pixel: pixel) }.onEnded { _ in held = nil })
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 420)
    }

    /// Takes the nearest spot, and moves it as far as the finger, so the finger needn't cover it.
    private func drag(_ v: DragGesture.Value, pixel: CGFloat) {
        typing = false
        if held == nil {
            let p = CGPoint(x: v.startLocation.x / pixel + SpindaSpots.crop.minX, y: v.startLocation.y / pixel + SpindaSpots.crop.minY)
            let near = (0..<SpindaSpots.count).min { distance(p, shown.frame($0)) < distance(p, shown.frame($1)) } ?? 0
            let o = shown.offset(near)
            held = (near, o.x, o.y)
        }
        guard let held else { return }
        let dx = Int((v.translation.width / pixel).rounded()), dy = Int((v.translation.height / pixel).rounded())
        guard spots != nil || dx != 0 || dy != 0 else { return }
        var new = shown
        new.move(held.spot, toX: held.x + dx, y: held.y + dy)
        if new != spots { spots = new }
    }

    private func distance(_ p: CGPoint, _ f: CGRect) -> CGFloat { hypot(p.x - f.midX, p.y - f.midY) }
}

/// The caught patterns, on Spinda's page.
struct SpotsGallery: View {
    let records: [CaughtRecord]

    var body: some View {
        let mine = records.filter { $0.spots != nil }.sorted { $0.date > $1.date }
        if !mine.isEmpty {
            Section("Your Patterns") {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(mine) { r in
                            PaneLink(value: r) {
                                VStack(spacing: 2) {
                                    SpriteView(record: r).frame(width: 84, height: 84)
                                    Text(r.displayName).font(.caption).lineLimit(1)
                                }
                                .frame(width: 92)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(height: 108)
                }
            }
        }
    }
}
