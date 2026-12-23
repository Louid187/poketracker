import SwiftUI

/// A Pokémon's sprite as large as it gets: normal, shiny, or both with a line to drag between them (0.8.8).
struct SpriteViewer: View {
    let entry: PokemonEntry
    @State private var mode: Mode
    @State private var split = 0.5
    @AppStorage("spriteCompare") private var prefersCompare = true
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @State private var opened = false
    @Environment(\.dismiss) private var dismiss

    enum Mode: String, CaseIterable, Identifiable {
        case normal, compare, shiny
        var id: String { rawValue }
        var name: String { rawValue.capitalized }
    }

    init(entry: PokemonEntry, shiny: Bool) {
        self.entry = entry
        _mode = State(initialValue: shiny ? .shiny : .normal)
    }

    private var canBeShiny: Bool { !ShinyLocks.shared.neverShiny(entry.id) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer(minLength: 0)
                switch mode {
                case .normal: sprite(false).aspectRatio(1, contentMode: .fit)
                case .shiny: sprite(true).aspectRatio(1, contentMode: .fit)
                case .compare: compare
                }
                Spacer(minLength: 0)
                if canBeShiny {
                    Picker("Sprite", selection: $mode) { ForEach(Mode.allCases) { Text($0.name).tag($0) } }
                        .segmented()
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .pageTitle(entry.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear {
                guard !opened else { return }
                opened = true
                if canBeShiny && prefersCompare { mode = .compare }
            }
            .onChange(of: mode) { if opened { prefersCompare = mode == .compare } }
        }
    }

    private func sprite(_ shiny: Bool) -> some View {
        LargeSprite(id: entry.id, shiny: shiny, style: SpriteStyle(rawValue: styleRaw) ?? .home)
    }

    private var compare: some View {
        GeometryReader { g in
            let x = g.size.width * split
            ZStack(alignment: .topLeading) {
                sprite(false).mask(alignment: .leading) { Rectangle().frame(width: x) }
                sprite(true).mask(alignment: .trailing) { Rectangle().frame(width: g.size.width - x) }
                Rectangle().fill(.tint).frame(width: 2).offset(x: x - 1)
                Image(systemName: "arrow.left.and.right.circle.fill")
                    .font(.largeTitle)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .tint)
                    .position(x: x, y: g.size.height - 18)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { split = min(max($0.location.x / max(g.size.width, 1), 0), 1) })
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Normal and Shiny")
        .accessibilityValue("\(Int(split * 100)) % normal")
        .accessibilityAdjustableAction { split = min(max(split + ($0 == .increment ? 0.1 : -0.1), 0), 1) }
    }
}

/// The stored sprite at once, then the full-size one.
private struct LargeSprite: View {
    let id: Int
    let shiny: Bool
    let style: SpriteStyle
    @State private var large: UIImage?

    var body: some View {
        Group {
            if let large {
                Image(uiImage: large).resizable().interpolation(.high).scaledToFit()
            } else {
                SpriteView(id: id, shiny: shiny)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: "\(style.rawValue)-\(id)-\(shiny)") { large = await SpriteStore.shared.largeImage(id: id, shiny: shiny, style: style) }
    }
}
