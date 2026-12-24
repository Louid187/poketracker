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

/// Drag the four spots until they match the game.
struct SpotsEditor: View {
    @Binding var spots: SpindaSpots?
    let shiny: Bool
    let game: Game
    /// The spot being dragged and where it was.
    @State private var held: (spot: Int, x: Int, y: Int)?
    /// The spot the arrows move.
    @State private var chosen = 0
    @State private var number = ""
    static let names = ["Left Ear", "Right Ear", "Left Face", "Right Face"]
    @FocusState private var typing: Bool

    private var shown: SpindaSpots { spots ?? .centered }

    var body: some View {
        OpenPage(title: "Spots", types: ["normal"]) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Spinda").font(.headline).opacity(0.75)
                OpenTitle("Spots")
                canvas.frame(maxWidth: .infinity)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 8)
            OpenSegments(options: Self.names.enumerated().map { (id: $0.offset, name: $0.element) }, shown: $chosen)
            // Like a D-pad: one cross.
            VStack(spacing: 0) {
                arrow("arrowtriangle.up.fill", "Up", 0, -1, corners: .init(topLeading: 14, topTrailing: 14))
                HStack(spacing: 0) {
                    arrow("arrowtriangle.left.fill", "Left", -1, 0, corners: .init(topLeading: 14, bottomLeading: 14))
                    Rectangle().fill(Color.track(0.14)).frame(width: 58, height: 58)
                    arrow("arrowtriangle.right.fill", "Right", 1, 0, corners: .init(bottomTrailing: 14, topTrailing: 14))
                }
                arrow("arrowtriangle.down.fill", "Down", 0, 1, corners: .init(bottomLeading: 14, bottomTrailing: 14))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            OpenFact(title: "Number") {
                TextField("Number", text: $number, prompt: Text("8 Digits, 0–F"))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($typing)
                    .openField(width: 160)
            }
            if spots != nil {
                Button { withAnimation(.snappy) { spots = nil } } label: {
                    Label("Remove Spots", systemImage: "trash").font(.headline).foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 48).background(Color.box(0.08), in: .capsule)
                }
                .buttonStyle(OpenRowStyle())
                .padding(.top, 10)
            }
        } actions: {}
        // A spot goes with the finger, not the page.
        .scrollDisabled(held != nil)
        .keyboardDismissable()
        .sensoryFeedback(.selection, trigger: held.map { _ in shown })
        .onChange(of: spots, initial: true) { if !typing { number = spots?.number(in: game) ?? "" } }
        .onChange(of: typing) { if !typing { number = spots?.number(in: game) ?? "" } }
        .onChange(of: number) {
            guard typing, let new = SpindaSpots(number: number.trimmingCharacters(in: .whitespaces), in: game) else { return }
            spots = new
        }
    }

    /// Moves the chosen spot by one pixel; it repeats while held.
    private func arrow(_ icon: String, _ name: String, _ dx: Int, _ dy: Int, corners: RectangleCornerRadii) -> some View {
        let o = shown.offset(chosen), x = o.x + dx, y = o.y + dy
        let fits = 0...15 ~= x && 0...15 ~= y
        return Button {
            typing = false
            var new = shown
            new.move(chosen, toX: x, y: y)
            spots = new
        } label: {
            Image(systemName: icon).font(.title3).foregroundStyle(Color.ink.opacity(fits ? 1 : 0.3))
                .frame(width: 58, height: 58).background(Color.box(0.14), in: .rect(cornerRadii: corners))
        }
        .buttonStyle(OpenRowStyle())
        .buttonRepeatBehavior(.enabled)
        .disabled(!fits)
        .accessibilityLabel(name)
    }

    private var canvas: some View {
        GeometryReader { g in
            let pixel = g.size.width / SpindaSpots.crop.width
            ZStack(alignment: .topLeading) {
                SpindaView(spots: shown, shiny: shiny).frame(width: g.size.width, height: g.size.width)
                ForEach(0..<SpindaSpots.count, id: \.self) { i in
                    let f = shown.frame(i)
                    Ellipse()
                        .strokeBorder(chosen == i ? .white : .black.opacity(0.6), style: StrokeStyle(lineWidth: chosen == i ? 4 : 2, dash: chosen == i ? [] : [6, 4]))
                        .frame(width: f.width * pixel, height: f.height * pixel)
                        .offset(x: (f.minX - SpindaSpots.crop.minX) * pixel, y: (f.minY - SpindaSpots.crop.minY) * pixel)
                        .accessibilityElement()
                        .accessibilityLabel(Self.names[i])
                }
            }
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { drag($0, pixel: pixel) }.onEnded { _ in held = nil })
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 350)
    }

    /// Takes the nearest spot, and moves it as far as the finger, so the finger needn't cover it.
    private func drag(_ v: DragGesture.Value, pixel: CGFloat) {
        typing = false
        if held == nil {
            let p = CGPoint(x: v.startLocation.x / pixel + SpindaSpots.crop.minX, y: v.startLocation.y / pixel + SpindaSpots.crop.minY)
            let near = (0..<SpindaSpots.count).min { distance(p, shown.frame($0)) < distance(p, shown.frame($1)) } ?? 0
            let o = shown.offset(near)
            held = (near, o.x, o.y)
            chosen = near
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
            EntrySection("Your Patterns") {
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
