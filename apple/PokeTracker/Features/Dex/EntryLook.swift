import SwiftUI

// The look of a Pokémon's page (user, 2026-12-23): the types' colors at the top, below them no cards,
// big headings, and labels in the type's color.

extension EnvironmentValues {
    /// The label color of the Pokémon page; nil = the usual cards.
    @Entry var entryTint: Color? = nil
}

/// A type's color, made lighter or darker until text in or on it can be read.
enum TypeShade {
    static func color(_ type: String, _ scheme: ColorScheme, luminance range: ClosedRange<Double>) -> Color {
        color(PokemonType.color(type), scheme, luminance: range, keepsColor: ["dark", "ghost"].contains(type))
    }

    static func color(_ color: Color, _ scheme: ColorScheme, luminance range: ClosedRange<Double>, keepsColor: Bool = false) -> Color {
        // Dark and Ghost turn gray with white; the others get too loud without it (user, 2026-12-23).
        let rgb = shade(linear(color, scheme), to: range, keepsColor: keepsColor)
        return Color(.sRGBLinear, red: rgb[0], green: rgb[1], blue: rgb[2])
    }

    /// Behind a tile, dark enough for white text.
    static func tile(_ type: String) -> Color { AppLook.shared.colored ? color(type, .dark, luminance: 0.03...0.16) : .card }

    /// A page's label color; without colors the app's own.
    static func pageLabel(_ type: String) -> Color { AppLook.shared.colored ? label(type, .dark) : .accentColor }

    private static func linear(_ color: Color, _ scheme: ColorScheme) -> [Double] {
        var env = EnvironmentValues()
        env.colorScheme = scheme
        let c = color.resolve(in: env)
        return [Double(c.linearRed), Double(c.linearGreen), Double(c.linearBlue)]
    }

    static func luminance(_ color: Color) -> Double { luminance(linear(color, .dark)) }

    /// Relative luminance of linear red, green and blue.
    static func luminance(_ c: [Double]) -> Double { 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] }

    /// `keepsColor`: gets brighter in its own color, not by mixing in white, as far as that goes.
    static func shade(_ c: [Double], to range: ClosedRange<Double>, keepsColor: Bool = false) -> [Double] {
        let l = luminance(c)
        if keepsColor, l > 0, l < range.lowerBound, let top = c.max(), top * range.lowerBound / l <= 1 {
            return c.map { $0 * range.lowerBound / l }
        }
        if l > range.upperBound { return c.map { $0 * range.upperBound / l } }
        if l < range.lowerBound { return c.map { $0 + (1 - $0) * (range.lowerBound - l) / (1 - l) } }
        return c
    }

    /// Labels and stat bars on the page below the colors.
    static func label(_ type: String, _ scheme: ColorScheme) -> Color {
        Color(ReadableColor.adjusted(PokemonType.hex(type), dark: scheme == .dark))
    }
}

/// How far the page is scrolled and how tall its top is; only the background reads it.
@Observable final class EntryScroll {
    var y: CGFloat = 0
    var top: CGFloat = 0
    /// The bars above the page.
    var bars: CGFloat = 0
}

/// Angled shapes in the types' colors behind the top of the page; they scroll away with it.
struct EntryBackground: View {
    let types: [String]
    let scroll: EntryScroll
    @Environment(\.colorScheme) private var scheme
    private var darkText: Bool { scheme != .dark || PokemonType.isBright(types.first ?? "normal") }

    var body: some View {
        if AppLook.shared.colored { colors } else { Color.page.ignoresSafeArea() }
    }

    private var colors: some View {
        let first = types.first ?? "normal", last = types.last ?? "normal"
        let range = EntryFacets.range(darkText: darkText)
        return GeometryReader { _ in
            let height = scroll.bars + (scroll.top > 0 ? scroll.top + 16 : 480) + max(0, -scroll.y)
            ZStack(alignment: .top) {
                scheme == .dark ? Color(white: 0.035) : Color(.systemGroupedBackground)
                PokemonType.color(first).opacity(scheme == .dark ? 0.06 : 0.08)
                EntryFacets(first: TypeShade.color(first, scheme, luminance: range.first),
                            last: first != last ? TypeShade.color(last, scheme, luminance: range.second) : nil, darkText: darkText)
                    .frame(height: height)
                    .offset(y: -max(0, scroll.y))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

}

/// The angled shapes in one or two colors.
struct EntryFacets: View {
    let first: Color
    var last: Color?
    let darkText: Bool

    /// How bright the colors are: white text on dark colors, black on bright ones. The second type covers the first almost
    /// fully, or the two mix to brown or gray; its limits keep small text readable on it.
    static func range(darkText: Bool) -> (first: ClosedRange<Double>, second: ClosedRange<Double>) {
        darkText ? (0.28...0.9, 0.2...0.9) : (0.0...0.27, 0.0...0.2)
    }

    var body: some View {
        ZStack {
            Facet([(0, 0), (1, 0), (1, 0.807), (0.682, 0.952), (0.295, 0.839), (0, 0.927)])
                .fill(first)
            Facet([(0, 0), (1, 0), (1, 0.807), (0.682, 0.952), (0.295, 0.839), (0, 0.927)])
                .fill(LinearGradient(colors: [.white.opacity(0.16), .black.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Facet([(0, 0), (0.568, 0), (0, 0.419)]).fill(.white.opacity(0.08))
            Facet([(1, 0.145), (1, 0.807), (0.682, 0.952), (0.477, 0.565)])
                .fill(last?.opacity(0.92) ?? .white.opacity(0.07))
            Facet([(0, 0.532), (0.477, 0.565), (0.682, 0.952), (0.295, 0.839), (0, 0.927)])
                .fill(.black.opacity(darkText ? 0.08 : 0.24))
            Facet([(0, 0.758), (0.295, 0.839), (0, 0.927)]).fill(.black.opacity(darkText ? 0.10 : 0.36))
            Facet([(0.682, 0.952), (1, 0.677), (1, 0.807)]).fill(.black.opacity(darkText ? 0.10 : 0.36))
        }
    }

    private struct Facet: Shape {
        let points: [(Double, Double)]
        init(_ points: [(Double, Double)]) { self.points = points }
        func path(in r: CGRect) -> Path {
            Path { p in
                p.addLines(points.map { CGPoint(x: r.minX + $0.0 * r.width, y: r.minY + $0.1 * r.height) })
                p.closeSubpath()
            }
        }
    }
}

/// A section of the page: open with a big heading, or a card where the page has no label color.
struct EntrySection<Content: View, Header: View>: View {
    @Environment(\.entryTint) private var tint
    @ViewBuilder let content: Content
    @ViewBuilder let header: Header

    var body: some View {
        if tint != nil {
            Section {
                Group { content }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 9, leading: 4, bottom: 9, trailing: 4))
            } header: {
                header
                    .font(.title2.bold())
                    .foregroundStyle(.primary)
                    .textCase(nil)
                    .listRowInsets(EdgeInsets(top: 12, leading: 4, bottom: 4, trailing: 4))
            }
        } else {
            Section { content } header: { header }
        }
    }
}

extension EntrySection where Header == Text {
    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { Text(title) })
    }
}

/// A smaller heading inside a section, in the type's color.
struct EntryLabel: View {
    let title: String
    @Environment(\.entryTint) private var tint
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(tint ?? .secondary)
    }
}

/// A fact with its icon: "Height", "1.7 m".
struct EntryFact: View {
    let title: String
    let icon: Icon
    /// nil = the type's color.
    let color: Color?
    let value: Text
    @Environment(\.entryTint) private var tint

    enum Icon { case symbol(String), text(String) }

    init(_ title: String, _ icon: Icon, color: Color? = nil, _ value: Text) {
        self.title = title
        self.icon = icon
        self.color = color
        self.value = value
    }

    init(_ title: String, _ icon: Icon, _ value: String) { self.init(title, icon, Text(value)) }

    var body: some View {
        HStack(spacing: 10) {
            Group {
                switch icon {
                case .symbol(let name): Image(systemName: name)
                case .text(let sign): Text(verbatim: sign).font(.title2)
                }
            }
            .foregroundStyle(color ?? tint ?? .secondary)
            .frame(width: 26)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                EntryLabel(title)
                value.font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Folds in place with the same gray arrow as the rows that open a page.
struct EntryFoldStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation { configuration.isExpanded.toggle() }
        } label: {
            HStack(spacing: 10) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
        if configuration.isExpanded { configuration.content }
    }
}

private struct EntryChild: ViewModifier {
    let indent: CGFloat
    @Environment(\.entryTint) private var tint
    func body(content: Content) -> some View {
        if tint != nil { content.font(.subheadline).padding(.leading, indent) } else { content }
    }
}

private struct EntryFold: ViewModifier {
    @Environment(\.entryTint) private var tint
    func body(content: Content) -> some View {
        if tint != nil { content.disclosureGroupStyle(EntryFoldStyle()) } else { content }
    }
}

extension View {
    /// The page's own arrow; the usual one in cards.
    func entryFold() -> some View { modifier(EntryFold()) }

    /// What belongs to the row or label above it: indented and smaller, so it never looks like a row beside it.
    func entryChild(_ indent: CGFloat = 16) -> some View { modifier(EntryChild(indent: indent)) }
}

/// A family without branches in one row, with the levels on the arrows.
struct EvolutionLine {
    struct Stage: Equatable { let dex: Int; let level: Int? }
    /// The stages in order; `level` is what leads to the stage.
    let stages: [Stage]
    /// Steps that need more words than a level.
    let rest: [Evolutions.Step]

    /// nil for families that branch or are longer than three.
    init?(_ steps: [Evolutions.Step], dexOf: (Int) -> Int?) {
        let pairs = steps.compactMap { s in dexOf(s.from).flatMap { from in dexOf(s.to).map { (from: from, to: $0, step: s) } } }
        guard pairs.count == steps.count, (1...2).contains(pairs.count),
              let start = pairs.first(where: { p in !pairs.contains { $0.to == p.from } }) else { return nil }
        var stages = [Stage(dex: start.from, level: nil)], at = start.from
        while let next = pairs.first(where: { $0.from == at }), stages.count <= pairs.count {
            stages.append(Stage(dex: next.to, level: Self.level(next.step)))
            at = next.to
        }
        guard Set(stages.map(\.dex)).count == pairs.count + 1 else { return nil }
        self.stages = stages
        rest = steps.filter { Self.level($0) == nil }
    }

    /// 16 for "Level 16" and nothing else.
    static func level(_ step: Evolutions.Step) -> Int? {
        guard step.ways.count == 1, let way = step.ways.first, way.games.isEmpty, way.how.hasPrefix("Level ") else { return nil }
        return Int(way.how.dropFirst("Level ".count))
    }
}

/// Puts its views beside each other and goes on in the next line when there is no room left.
struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, at) in zip(subviews, place(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + at.x, y: bounds.minY + at.y), proposal: .unspecified)
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0, points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            // The width comes back rounded; half a point too little is no reason for a new line.
            if x > 0, x + size.width > width + 1 { x = 0; y += line + spacing; line = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + line), points)
    }
}
