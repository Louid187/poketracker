import SwiftUI

/// What the large view shows: normal or shiny, male or female, or two of them to compare. Only one pair is compared at a time.
struct SpriteChoice: Equatable {
    enum Side: Hashable { case first, compare, second }

    /// The male's and the female's sprite, when they look different.
    let pair: (male: Int, female: Int)?
    let id: Int
    /// Normal, both, shiny.
    private(set) var color: Side
    /// Male, both, female.
    private(set) var gender: Side
    /// Where a switch goes back to when the other one starts comparing.
    private var lastColor: Side
    private var lastGender: Side

    init(entry: PokemonEntry, shiny: Bool, compare: Bool = false, compareGenders: Bool = false) {
        id = entry.id
        pair = Self.pair(of: entry)
        color = shiny ? .second : .first
        gender = entry.id == pair?.female ? .second : .first
        lastColor = color
        lastGender = gender
        if compare { compared = compareGenders && pair != nil ? .genders : .colors }
    }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.color == b.color && a.gender == b.gender }

    /// Most females are a slot of their Pokémon; Meowstic, Indeedee, Basculegion and Oinkologne have entries of their own.
    static func pair(of entry: PokemonEntry) -> (male: Int, female: Int)? {
        let source = entry.sourceID
        if FormList.shared.genders.contains(source) { return (source, FormList.shared.slot(source, form: nil, gender: .female)) }
        let family = Pokedex.shared.entries.filter { $0.dex == entry.dex }
        guard let female = family.first(where: { $0.form == "Female" }), let male = family.first(where: { $0.form == nil }),
              [male.id, female.id].contains(source) else { return nil }
        return (male.id, female.id)
    }

    mutating func setColor(_ side: Side) {
        color = side
        if side != .compare { lastColor = side } else if gender == .compare { gender = lastGender }
    }

    mutating func setGender(_ side: Side) {
        gender = side
        if side != .compare { lastGender = side } else if color == .compare { color = lastColor }
    }

    enum Pair: Hashable { case colors, genders }

    /// Which pair is compared; nil = only one sprite. Turning it off goes back to what was shown before.
    var compared: Pair? {
        get { color == .compare ? .colors : gender == .compare ? .genders : nil }
        set {
            switch newValue {
            case .colors: setColor(.compare)
            case .genders: if pair != nil { setGender(.compare) }
            case nil:
                setColor(lastColor)
                setGender(lastGender)
            }
        }
    }

    /// The sprites to show: one, or the two sides of the line.
    var sprites: [(id: Int, shiny: Bool)] {
        let ids: [Int] = pair.map { p in
            switch gender {
            case .first: [p.male]
            case .second: [p.female]
            case .compare: [p.male, p.female]
            }
        } ?? [id]
        let shinies: [Bool] = switch color {
        case .first: [false]
        case .second: [true]
        case .compare: [false, true]
        }
        return ids.flatMap { id in shinies.map { (id, $0) } }
    }
}

/// A Pokémon's sprite as large as it gets, with a line to drag between normal and shiny or male and female.
struct SpriteViewer: View {
    let entry: PokemonEntry
    @State private var choice: SpriteChoice
    @State private var split = 0.5
    @AppStorage("spriteCompare") private var prefersCompare = true
    @AppStorage("spriteCompareGenders") private var prefersGenders = false
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @AppStorage("spriteViewerMoving") private var moving = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var opened = false
    @Environment(\.dismiss) private var dismiss
    private let shiny: Bool

    init(entry: PokemonEntry, shiny: Bool) {
        self.entry = entry
        self.shiny = shiny
        _choice = State(initialValue: SpriteChoice(entry: entry, shiny: shiny))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer(minLength: 0)
                let sprites = choice.sprites
                if sprites.count == 2 {
                    compare(sprites[0], sprites[1])
                } else {
                    sprite(sprites[0]).aspectRatio(1, contentMode: .fit)
                }
                Spacer(minLength: 0)
                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        if choice.pair != nil, choice.compared != .genders {
                            sides("Gender", "Male", "Female", Binding { choice.gender } set: { side in change { $0.setGender(side) } })
                        }
                        if choice.compared != .colors {
                            sides("Sprite", "Normal", "Shiny", Binding { choice.color } set: { side in change { $0.setColor(side) } })
                        }
                    }
                    .frame(minHeight: 32)
                    HStack(spacing: 12) {
                        compareButton
                        if style == .blackWhiteMoving, !reduceMotion {
                            Button { moving.toggle() } label: { Label("Moving", systemImage: moving ? "pause.fill" : "play.fill") }
                                .buttonStyle(.bordered)
                                .tint(moving ? .accentColor : .primary)
                                .fixedSize()
                                .accessibilityAddTraits(moving ? .isSelected : [])
                        }
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .pageTitle((choice.pair.flatMap { Pokedex.shared.entry($0.male) } ?? entry).displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear {
                guard !opened else { return }
                opened = true
                choice = SpriteChoice(entry: entry, shiny: shiny, compare: prefersCompare, compareGenders: prefersGenders)
            }
        }
    }

    /// Remembers how it was left. Without two genders there's nothing to learn about comparing them.
    private func change(_ edit: (inout SpriteChoice) -> Void) {
        edit(&choice)
        prefersCompare = choice.compared != nil
        if let pair = choice.compared, choice.pair != nil { prefersGenders = pair == .genders }
    }

    /// Asks which pair only when there are two.
    @ViewBuilder private var compareButton: some View {
        let label = Label("Compare", systemImage: "square.split.2x1")
        Group {
            if choice.pair == nil {
                Button { change { $0.compared = $0.compared == nil ? .colors : nil } } label: { label }
            } else {
                Menu {
                    Picker("Compare", selection: Binding { choice.compared } set: { pair in change { $0.compared = pair } }) {
                        Text("Off").tag(SpriteChoice.Pair?.none)
                        Text("Normal and Shiny").tag(SpriteChoice.Pair?.some(.colors))
                        Text("Male and Female").tag(SpriteChoice.Pair?.some(.genders))
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: { label }
            }
        }
        .buttonStyle(.bordered)
        .tint(choice.compared == nil ? .primary : .accentColor)
        .fixedSize()
        .accessibilityAddTraits(choice.compared == nil ? [] : .isSelected)
    }

    private func sides(_ title: String, _ first: String, _ second: String, _ side: Binding<SpriteChoice.Side>) -> some View {
        Picker(title, selection: side) {
            Text(first).tag(SpriteChoice.Side.first)
            Text(second).tag(SpriteChoice.Side.second)
        }
        .segmented()
    }

    private var style: SpriteStyle { SpriteStyle(rawValue: styleRaw) ?? .home }

    private func sprite(_ s: (id: Int, shiny: Bool)) -> some View {
        LargeSprite(id: s.id, shiny: s.shiny, style: moving ? style : style.still)
    }

    /// Says what a side of the line shows; fades once that side is dragged away.
    private func tag(_ text: String, _ color: Color, shown: Bool) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(color.opacity(0.18), in: .capsule)
            .opacity(shown ? 1 : 0.25)
    }

    private func compare(_ left: (id: Int, shiny: Bool), _ right: (id: Int, shiny: Bool)) -> some View {
        let genders = choice.gender == .compare
        return VStack(spacing: 12) {
            HStack {
                if genders {
                    tag("♂ Male", Gender.male.color, shown: split > 0.05)
                    Spacer()
                    tag("Female ♀", Gender.female.color, shown: split < 0.95)
                } else {
                    tag("Normal", .primary, shown: split > 0.05)
                    Spacer()
                    tag("Shiny ✨", scheme == .dark ? .yellow : .orange, shown: split < 0.95)
                }
            }
            .accessibilityHidden(true)
            slider(left, right, genders)
        }
    }

    private func slider(_ left: (id: Int, shiny: Bool), _ right: (id: Int, shiny: Bool), _ genders: Bool) -> some View {
        GeometryReader { g in
            let x = g.size.width * split
            ZStack(alignment: .topLeading) {
                sprite(left).mask(alignment: .leading) { Rectangle().frame(width: x) }
                sprite(right).mask(alignment: .trailing) { Rectangle().frame(width: g.size.width - x) }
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
        .accessibilityLabel(genders ? "Male and Female" : "Normal and Shiny")
        .accessibilityValue("\(Int(split * 100)) % \(genders ? "male" : "normal")")
        .accessibilityAdjustableAction { split = min(max(split + ($0 == .increment ? 0.1 : -0.1), 0), 1) }
    }
}

/// The stored sprite at once, then the full-size one.
private struct LargeSprite: View {
    let id: Int
    let shiny: Bool
    let style: SpriteStyle
    @State private var large: UIImage?
    @State private var largeKey = ""

    private var key: String { "\(style.rawValue)-\(id)-\(shiny)" }

    var body: some View {
        Group {
            if let large, largeKey == key {
                Image(uiImage: large).resizable().interpolation(.high).scaledToFit()
            } else {
                SpriteView(id: id, shiny: shiny, fixedStyle: style)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: key) {
            let k = key, image = await SpriteStore.shared.largeImage(id: id, shiny: shiny, style: style)
            guard !Task.isCancelled else { return }
            large = image
            largeKey = k
        }
    }
}
