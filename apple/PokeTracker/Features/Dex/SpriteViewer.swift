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
    /// Where the line is, as a part of the whole width.
    @State private var split = 0.5
    @State private var scroll = EntryScroll()
    @AppStorage("spriteCompare") private var prefersCompare = true
    @AppStorage("spriteCompareGenders") private var prefersGenders = false
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @AppStorage("spriteViewerMoving") private var moving = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opened = false
    @Environment(\.dismiss) private var dismiss
    private let shiny: Bool
    init(entry: PokemonEntry, shiny: Bool) {
        self.entry = entry
        self.shiny = shiny
        _choice = State(initialValue: SpriteChoice(entry: entry, shiny: shiny))
    }

    private typealias Sprite = (id: Int, shiny: Bool)

    var body: some View {
        GeometryReader { g in
            let sprites = choice.sprites, two = sprites.count == 2, x = two ? g.size.width * split : g.size.width
            ZStack {
                backdrop(x, g.size.width, two)
                VStack(spacing: 20) {
                    ZStack {
                        side(sprites[0], second: false, room: two ? x : nil).mask { cut(0, x) }
                        if two {
                            side(sprites[1], second: true, room: g.size.width - x).mask { cut(x, g.size.width) }
                                .accessibilityHidden(true)
                            handle(x, g.size.width)
                        }
                    }
                    tiles.padding(.horizontal, 20)
                }
                .padding(.vertical, 20)
            }
            .coordinateSpace(.named("viewer"))
        }
        .look(.dark)
        .onAppear {
            guard !opened else { return }
            opened = true
            choice = SpriteChoice(entry: entry, shiny: shiny, compare: prefersCompare, compareGenders: prefersGenders)
        }
    }

    // MARK: Behind the sprite

    /// The part of the width from `a` to `b`.
    private func cut(_ a: CGFloat, _ b: CGFloat) -> some View {
        Rectangle().frame(width: max(0, b - a)).offset(x: a).frame(maxWidth: .infinity, alignment: .leading).ignoresSafeArea()
    }

    @ViewBuilder private func backdrop(_ x: CGFloat, _ width: CGFloat, _ two: Bool) -> some View {
        let first = entry.types.first ?? "normal"
        ZStack {
            EntryBackground(types: [first], scroll: scroll)
            if two {
                (AppLook.shared.colored ? Color(white: 0.05).opacity(0.86) : .card).mask { cut(x, width) }
                Rectangle().fill(.tint).frame(width: 3).offset(x: x - 1.5).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .ignoresSafeArea()
        // The colors end above the buttons.
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scroll.top = $0 * 0.85 - 16 }
    }

    // MARK: The sprite and its two sides

    /// Name, label and sprite of one side. Both sides are laid out the same, and the line cuts them.
    /// `room`: how wide the side is; nil when nothing is compared.
    private func side(_ s: Sprite, second: Bool, room: CGFloat?) -> some View {
        let onColor = !second && AppLook.shared.colored && PokemonType.isBright(entry.types.first ?? "normal")
        return column {
            header
        } label: {
            if let room { label(second: second, room: room) }
        } stage: {
            LargeSprite(id: s.id, shiny: s.shiny, style: moving ? style : style.still)
        }
        .look(onColor ? .light : .dark)
        .foregroundStyle(onColor ? .black : Color.ink)
    }

    private func column<H: View, L: View, S: View>(@ViewBuilder header: () -> H, @ViewBuilder label: () -> L, @ViewBuilder stage: () -> S) -> some View {
        VStack(spacing: 14) {
            header().padding(.horizontal, 20)
            Spacer(minLength: 0)
            label().frame(maxWidth: .infinity).frame(height: 36)
            Color.clear.aspectRatio(1, contentMode: .fit).overlay { stage() }.padding(.horizontal, 20)
            Color.clear.frame(height: 44)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack {
            Text((choice.pair.flatMap { Pokedex.shared.entry($0.male) } ?? entry).displayName)
                .font(.largeTitle.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(.primary.opacity(0.14), in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Done")
        }
    }

    /// Says what a side of the line shows; gone once the side is too narrow for it.
    @ViewBuilder private func label(second: Bool, room: CGFloat) -> some View {
        let genders = choice.compared == .genders
        let text = genders ? (second ? "Female ♀" : "♂ Male") : (second ? "Shiny ✨" : "Normal")
        Text(text)
            .font(.title2.bold())
            .foregroundStyle(second ? (genders ? Gender.female.color : Color.gold) : .primary)
            .fixedSize()
            .opacity(room > 120 ? 1 : 0)
            .frame(width: max(room, 0))
            .frame(maxWidth: .infinity, alignment: second ? .trailing : .leading)
    }

    /// What moves the line: the sprite and the handle below it.
    private func handle(_ x: CGFloat, _ width: CGFloat) -> some View {
        let genders = choice.compared == .genders
        return VStack(spacing: 14) {
            header.hidden().padding(.horizontal, 20)
            Spacer(minLength: 0)
            Color.clear.frame(height: 36)
            VStack(spacing: 14) {
                Color.clear.aspectRatio(1, contentMode: .fit).padding(.horizontal, 20)
                Color.clear.frame(height: 44)
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottomLeading) {
                Image(systemName: "arrow.left.and.right")
                    .font(.headline)
                    .foregroundStyle(.black)
                    .frame(width: 44, height: 44)
                    .background(.tint, in: .circle)
                    .offset(x: x - 22)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("viewer"))
                .onChanged { split = min(max($0.location.x / max(width, 1), 0), 1) })
            .accessibilityElement()
            .accessibilityLabel(genders ? "Male and Female" : "Normal and Shiny")
            .accessibilityValue("\(Int(split * 100)) % \(genders ? "male" : "normal")")
            .accessibilityAdjustableAction { split = min(max(split + ($0 == .increment ? 0.1 : -0.1), 0), 1) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Buttons

    /// Always in the same place. What is being compared can't be switched, so its button is dimmed.
    private var tiles: some View {
        HStack(spacing: 8) {
            toggle("Shiny", .symbol("sparkles"), on: choice.color == .second, off: choice.compared == .colors) {
                change { $0.setColor($0.color == .second ? .first : .second) }
            }
            if choice.pair != nil {
                toggle("Female", .text("♀"), on: choice.gender == .second, off: choice.compared == .genders) {
                    change { $0.setGender($0.gender == .second ? .first : .second) }
                }
            }
            compareButton
            if style == .blackWhiteMoving, !reduceMotion {
                toggle(moving ? "Pause" : "Play", .symbol(moving ? "pause.fill" : "play.fill"), on: false, off: false) { moving.toggle() }
            }
        }
    }

    private func toggle(_ title: String, _ icon: EntryFact.Icon, on: Bool, off: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { tile(title, icon, on: on) }
            .buttonStyle(.plain)
            .disabled(off)
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func tile(_ title: String, _ icon: EntryFact.Icon, on: Bool) -> some View {
        VStack(spacing: 6) {
            Group {
                switch icon {
                case .symbol(let name): Image(systemName: name).font(.title3)
                case .text(let sign): Text(verbatim: sign).font(.title2)
                }
            }
            .frame(height: 24)
            Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(on ? AnyShapeStyle(.black) : AnyShapeStyle(.tint))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(on ? AnyShapeStyle(.tint) : AnyShapeStyle(AppLook.shared.colored ? Color(white: 0.11) : .card), in: RoundedRectangle(cornerRadius: 14))
        .contentShape(.rect)
    }

    /// Asks which pair only when there are two.
    @ViewBuilder private var compareButton: some View {
        let label = tile("Compare", .symbol("square.split.2x1"), on: choice.compared != nil)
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
                .menuStyle(.button)
                .menuIndicator(.hidden)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choice.compared == nil ? [] : .isSelected)
    }

    /// Remembers how it was left. Without two genders there's nothing to learn about comparing them.
    private func change(_ edit: (inout SpriteChoice) -> Void) {
        edit(&choice)
        prefersCompare = choice.compared != nil
        if let pair = choice.compared, choice.pair != nil { prefersGenders = pair == .genders }
    }

    private var style: SpriteStyle { SpriteStyle(rawValue: styleRaw) ?? .home }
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
