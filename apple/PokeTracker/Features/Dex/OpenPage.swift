import SwiftUI

/// A page like a Pokémon's: the types' colors behind the top, below them dark, without cards (user, 2026-12-23).
struct OpenPage<Top: View, Content: View, Actions: View>: View {
    let title: String
    let types: [String]
    /// In the bar once the big name is scrolled away; nil = the title.
    var barTitle: String?
    /// A big name in the bar itself.
    var bigTitle: String?
    /// Shows a search button in the bar while scrolled; it goes to the top and calls this.
    var find: (() -> Void)?
    /// At the left of the bar on the iPhone.
    var leading: AnyView?
    /// Pulling it down opens the global search, except in a sheet: there it closes the sheet.
    var pullsSearch = true
    @ViewBuilder let top: Top
    @ViewBuilder let content: Content
    /// The buttons in the bar.
    @ViewBuilder let actions: Actions
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.sheetPages) private var sheetPages
    @State private var scroll = EntryScroll()
    @State private var scrolled = false
    @State private var position = ScrollPosition()

    private var type: String { types.first ?? "normal" }

    var body: some View {
        let colored = AppLook.shared.colored
        let bright = colored && PokemonType.isBright(type)
        // No List: there several links in one row open together.
        ScrollView {
            VStack(spacing: 0) {
                topPart
                    .look(bright ? .light : .dark)
                    .padding(.vertical, 8)
                    // The room the points of the colors take.
                    .padding(.bottom, colored ? 0 : -26)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scroll.top = $0 }
                LazyVStack(alignment: .leading, spacing: 0) { content }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.immediately)
        .environment(\.entryTint, TypeShade.pageLabel(type))
        .look(.dark)
        #if os(iOS)
        .toolbarColorScheme(colored ? (bright && !scrolled ? .light : .dark) : nil, for: .navigationBar)
        // Set only where needed: it takes the color from the selected tab.
        .toolbarColorScheme(systemScheme == .dark || !colored ? nil : .dark, for: .tabBar)
        #endif
        .background { EntryBackground(types: types, scroll: scroll).look(.dark) }
        .onScrollGeometryChange(for: CGFloat.self) { min($0.contentOffset.y + $0.contentInsets.top, 1500) } action: { scroll.y = $1 }
        .modifier(SearchPull(on: pullsSearch, scroll: scroll))
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { scroll.bars = $1 }
        #if os(iOS)
        .toolbar { if let bigTitle { bigName(bigTitle, dark: bright && !scrolled) } }
        .toolbar { if let leading { ToolbarItem(placement: .topBarLeading) { leading.tint(bright && !scrolled ? .black : nil) } } }
        #endif
        .toolbar {
            // In a Mac sheet they are on the page itself.
            if sheetPages == nil {
                Group {
                    if let find, scrolled {
                        Button("Search", systemImage: "magnifyingglass") {
                            withAnimation { position.scrollTo(edge: .top) } completion: { find() }
                        }
                    }
                    actions
                }
                .tint(bright && !scrolled ? .black : nil)
                #if os(macOS)
                .foregroundStyle(bright && !scrolled ? Color.black : .primary)
                #endif
            }
        }
        .sheetBar(title: barTitle ?? title, scrolled: scrolled, dark: bright, leading: leading) { actions }
        // After the buttons, so Back and the title stand left of them on the Mac.
        .pageTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(CompactTop(title: barTitle ?? title, dark: bright, scrolled: $scrolled))
    }

    /// The Mac has the big name on the page.
    @ViewBuilder private var topPart: some View {
        #if os(macOS)
        if let bigTitle {
            VStack(alignment: .leading, spacing: 10) { OpenTitle(bigTitle); top }
        } else {
            top
        }
        #else
        top
        #endif
    }

    #if os(iOS)
    @ToolbarContentBuilder private func bigName(_ name: String, dark: Bool) -> some ToolbarContent {
        let label = Text(name).font(.largeTitle.bold()).foregroundStyle(dark ? .black : Color.ink).fixedSize().accessibilityAddTraits(.isHeader)
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) { label }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { label }
        }
    }
    #endif
}

/// A link that is a whole row or tile of an open page.
struct OpenRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rect).opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// The big name at the top of an open page.
struct OpenTitle: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// A row of an open page.
    func openRow(_ space: CGFloat = 4) -> some View {
        padding(.vertical, space).frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
    }
}

/// Buttons in a row, or on as many lines as they need; one is on.
struct OpenChoice<ID: Hashable>: View {
    let options: [(id: ID, name: String, count: Int?)]
    let shown: ID
    var wraps = false
    let choose: (ID) -> Void
    @Environment(\.entryTint) private var tint

    var body: some View {
        if wraps {
            WrapLayout(spacing: 8) { buttons }
        } else {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { buttons } }
                .scrollClipDisabled()
        }
    }

    private var buttons: some View {
        ForEach(options, id: \.id) { o in
            Button { choose(o.id) } label: {
                HStack(spacing: 5) {
                    Text(o.name)
                    if let count = o.count { Text("\(count)").monospacedDigit().opacity(0.65) }
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 13).frame(minHeight: 32)
                .foregroundStyle(o.id == shown ? Color.black : .primary)
                .background(o.id == shown ? tint ?? .accentColor : .box(0.12), in: .capsule)
            }
            .buttonStyle(.borderless)
            .accessibilityAddTraits(o.id == shown ? .isSelected : [])
        }
    }
}

/// Buttons for the ways to learn a move.
struct WayPicker: View {
    let ways: [Learnset.Way]
    let shown: Learnset.Way
    /// How many each has.
    var counts: [Int] = []
    let choose: (Learnset.Way) -> Void

    var body: some View {
        OpenChoice(options: ways.enumerated().map { (id: $1, name: $1.name, count: counts.indices.contains($0) ? counts[$0] : nil) },
                   shown: shown, choose: choose)
    }
}

/// A button on the colors of an open page. Dark on every type, so a game's name keeps its color.
struct OpenChip<Label: View>: View {
    @ViewBuilder let label: Label
    var body: some View {
        label.font(.subheadline.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 12).frame(minHeight: 32)
            .background(Color.dim(0.6), in: .capsule)
            .look(.dark)
            .foregroundStyle(Color.ink)
            .contentShape(.capsule)
    }
}

/// The game of an open page, to choose from those that fit.
struct OpenGameMenu: View {
    @Binding var game: Game
    let fits: (Game) -> Bool

    var body: some View {
        Menu {
            Picker("Game", selection: $game) {
                ForEach(Game.byGeneration, id: \.generation) { group in
                    let games = group.games.filter(fits)
                    if !games.isEmpty {
                        Section("Generation \(group.generation)") { ForEach(games) { Text($0.name).tag($0) } }
                    }
                }
            }
            .pickerStyle(.inline)
        } label: {
            OpenChip {
                HStack(spacing: 5) {
                    game.nameText
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Game")
        .accessibilityValue(game.name)
    }
}

/// A number to type in on an open page; it counts with every digit, and the whole box can be tapped.
struct OpenNumber: View {
    let title: String
    @Binding var value: Int?
    var prompt = "–"
    var width: CGFloat = 56
    @FocusState private var typing: Bool

    /// Five digits are enough for every stat and its experience.
    static func number(_ text: String) -> Int? { Int(text.filter { "0"..."9" ~= $0 }.prefix(5)) }

    var body: some View {
        TextField(title, text: Binding(get: { value.map(String.init) ?? "" }, set: { value = Self.number($0) }), prompt: Text(prompt))
            .textFieldStyle(.plain).labelsHidden()
            .keyboardType(.numberPad).multilineTextAlignment(.center)
            .font(.headline.monospacedDigit())
            .focused($typing)
            .frame(width: width, height: 38)
            .background(Color.box(0.13), in: .rect(cornerRadius: 10))
            .contentShape(.rect)
            .onTapGesture { typing = true }
    }
}

/// The level at the top of an open page, 1 to 100; it counts with every digit.
struct OpenLevel: View {
    @Binding var level: Int
    /// What's typed, also while it is empty.
    @State private var text: String?
    @FocusState private var typing: Bool

    static func level(_ text: String) -> Int? { OpenNumber.number(text).flatMap { $0 > 0 ? min($0, 100) : nil } }

    var body: some View {
        OpenChip {
            HStack(spacing: 4) {
                Text("Lv.")
                TextField("Level", text: Binding(get: { text ?? String(level) }, set: {
                    text = String($0.filter { "0"..."9" ~= $0 }.prefix(3))
                    if let n = Self.level($0) { level = n }
                }))
                .textFieldStyle(.plain).keyboardType(.numberPad).monospacedDigit().labelsHidden().frame(width: 30)
                .focused($typing)
            }
        }
        .onTapGesture { typing = true }
        .onChange(of: typing) { text = nil }
    }
}

/// Buttons that share the width, one is on. For names of up to two lines.
struct OpenSegments<ID: Hashable>: View {
    let options: [(id: ID, name: String)]
    @Binding var shown: ID

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.id) { o in
                Button { shown = o.id } label: {
                    Text(o.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                        .lineLimit(2).minimumScaleFactor(0.75)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .frame(maxWidth: .infinity, minHeight: 36, maxHeight: .infinity)
                        .foregroundStyle(o.id == shown ? Color.black : .primary)
                        .background(o.id == shown ? Color.chosen : .box(0.12), in: .rect(cornerRadius: 18))
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityAddTraits(o.id == shown ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A switch that is a button: white while it is on.
struct OpenToggle: View {
    let title: String
    @Binding var isOn: Bool
    init(_ title: String, isOn: Binding<Bool>) { self.title = title; _isOn = isOn }

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
                Text(title).lineLimit(1).minimumScaleFactor(0.75)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 36)
            .foregroundStyle(isOn ? Color.black : .primary)
            .background(isOn ? Color.chosen : .box(0.12), in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// A number in a box with what it is below.
struct OpenBlock: View {
    let value: String
    let title: String

    var body: some View {
        VStack(spacing: 2) {
            line(Text(value).font(.title3.bold().monospacedDigit())).contentTransition(.numericText())
            line(Text(title).font(.caption)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 11).padding(.horizontal, 4).frame(maxWidth: .infinity)
        .background(Color.box(0.09), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value), \(title)")
    }

    /// Text that shrinks to fit keeps the height of its font, so blocks in a row stay equally tall.
    private func line(_ text: Text) -> some View {
        text.lineLimit(1).hidden().frame(maxWidth: .infinity).overlay { text.lineLimit(1).minimumScaleFactor(0.6) }
    }
}

/// The main button of an open page, over the full width.
struct OpenButton: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @Environment(\.entryTint) private var tint
    init(_ title: String, systemImage: String, action: @escaping () -> Void) { self.title = title; symbol = systemImage; self.action = action }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(tint ?? .accentColor, in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
    }
}

/// A row with a name and what it is.
struct OpenFact<Value: View>: View {
    let title: String
    @ViewBuilder let value: Value

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(title).font(.headline)
            Spacer(minLength: 0)
            value.foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
        .openRow()
        .accessibilityElement(children: .contain)
    }
}

extension OpenFact where Value == Text {
    init(_ title: String, _ value: String) { self.init(title: title) { Text(value) } }
}

/// A bar for a share of the whole.
struct OpenBar: View {
    let share: Double
    let color: Color
    var height: CGFloat = 8

    var body: some View {
        Capsule().fill(Color.track(0.13))
            .overlay { GeometryReader { g in Capsule().fill(color).frame(width: share > 0 ? max(height, g.size.width * min(share, 1)) : 0) } }
            .frame(height: height)
            .animation(.snappy, value: share)
            .accessibilityHidden(true)
    }
}

