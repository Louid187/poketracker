import SwiftUI

/// How the stats grow in when they appear, and move when another form is picked.
enum StatMotion {
    /// The bars follow each other; the wait lets the page slide in first.
    static func grow(_ stat: Int = 0) -> Animation { .spring(duration: 0.7, bounce: 0.2).delay(0.2 + Double(stat) * 0.06) }
    static let change = Animation.spring(duration: 0.5, bounce: 0.15)
}

/// The base stats as a hexagon, placed as in the games (user, 2026-12-23): HP at the top, then clockwise
/// Attack, Defense, Speed, Sp. Def and Sp. Atk.
struct StatHexagon: View {
    let stats: [Int]
    /// What reaches the edge; higher for the own stats of a trained Pokémon.
    var full = Self.full
    var label = "Base Stats"

    /// Places in `Facts.statNames`, clockwise from the top.
    static let order = [0, 1, 2, 5, 4, 3]
    /// The same for every type (user, 2026-12-23), and none of the stat colors.
    static let color = Color.primary
    /// What reaches the edge. Few stats are higher; those stop there, and their number tells the rest.
    static let full = 180.0
    fileprivate static let radius: CGFloat = 92

    /// How far a stat reaches from the center, 0 to 1.
    static func reach(_ value: Int, full: Double = full) -> Double { min(max(Double(value) / full, 0.03), 1) }

    /// The edge for own stats: what a base stat of 130 becomes fully trained.
    static func full(level: Int) -> Double { Double(354 * level / 100 + 5) }

    /// The point of a corner, seen from the center.
    static func point(_ corner: Int, _ distance: CGFloat) -> CGPoint {
        let a = Double(corner) * .pi / 3
        return CGPoint(x: sin(a) * distance, y: -cos(a) * distance)
    }

    var body: some View {
        let reach = Self.order.map { Self.reach(stats[$0], full: full) }
        VStack(spacing: 6) {
            ZStack {
                Hexagon(reach: Array(repeating: 1, count: 6)).fill(.fill.quaternary)
                Path { p in
                    for i in 0..<3 {
                        for corner in [i, i + 3] {
                            let e = Self.point(corner, Self.radius)
                            p.move(to: CGPoint(x: Self.radius, y: Self.radius))
                            p.addLine(to: CGPoint(x: Self.radius + e.x, y: Self.radius + e.y))
                        }
                    }
                }
                .stroke(.quaternary, lineWidth: 1)
                ForEach([1.0 / 3, 2.0 / 3, 1], id: \.self) { ring in
                    Hexagon(reach: Array(repeating: ring, count: 6)).stroke(.tertiary, lineWidth: 1)
                }
                // Grows again for another form.
                Plot(reach: reach).id(reach)
            }
            .frame(width: Self.radius * 2, height: Self.radius * 2)
            .padding(.vertical, 44)
            .frame(maxWidth: .infinity)
            .overlay {
                ForEach(0..<6, id: \.self) { i in
                    let stat = Self.order[i], p = Self.point(i, Self.radius)
                    VStack(spacing: 0) {
                        StatColor.name(stat).font(.subheadline.weight(.semibold))
                        Text("\(stats[stat])").font(.headline).monospacedDigit()
                    }
                    .fixedSize()
                    // Above and below the hexagon, or beside its corner.
                    .offset(x: p.x + (i % 3 == 0 ? 0 : p.x > 0 ? 38 : -38), y: p.y + (i == 0 ? -24 : i == 3 ? 24 : 0))
                }
            }
            HStack(spacing: 6) {
                Text("Total").font(.subheadline.weight(.semibold))
                Text("\(stats.reduce(0, +))").fontWeight(.semibold).monospacedDigit()
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(stats.indices.map { "\(Facts.statNames[$0]) \(stats[$0])" }.joined(separator: ", ") + ", Total \(stats.reduce(0, +))")
    }

    /// The filled shape and its dots, growing from the center. Scaled, not redrawn: inside a list, a changing shape jumps to its end.
    private struct Plot: View {
        /// Per corner, 0 to 1.
        let reach: [Double]
        @State private var grown = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let shape = Hexagon(reach: reach)
            ZStack {
                shape.fill(StatHexagon.color.opacity(0.28))
                shape.stroke(StatHexagon.color, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                ForEach(0..<6, id: \.self) { i in
                    let p = StatHexagon.point(i, StatHexagon.radius * reach[i])
                    Circle().fill(StatColor.bar(StatHexagon.order[i])).frame(width: 9, height: 9).offset(x: p.x, y: p.y)
                }
            }
            .scaleEffect(grown ? 1 : 0.01)
            .onAppear { withAnimation(reduceMotion ? nil : StatMotion.grow()) { grown = true } }
        }
    }

    fileprivate struct Hexagon: Shape {
        /// Per corner, 0 to 1.
        let reach: [Double]
        func path(in r: CGRect) -> Path {
            Path { p in
                p.addLines(reach.indices.map { i in
                    let at = StatHexagon.point(i, r.width / 2 * reach[i])
                    return CGPoint(x: r.midX + at.x, y: r.midY + at.y)
                })
                p.closeSubpath()
            }
        }
    }
}

/// The IVs that still fit as a hexagon: bright up to the lowest, faint up to the highest.
struct IVHexagon: View {
    let check: IVCheck

    /// Per corner how far the stat reaches, 0 to 1.
    static func reach(_ check: IVCheck, highest: Bool) -> [Double] {
        StatHexagon.order.map { Double((highest ? check.ivs[$0].last : check.ivs[$0].first) ?? 0) / Double(check.maxIV) }
    }

    var body: some View {
        let low = Self.reach(check, highest: false), high = Self.reach(check, highest: true)
        let radius = StatHexagon.radius * 0.9
        ZStack {
            ForEach([1.0 / 3, 2.0 / 3, 1], id: \.self) { ring in
                StatHexagon.Hexagon(reach: Array(repeating: ring, count: 6)).stroke(.tertiary, lineWidth: 1)
            }
            StatHexagon.Hexagon(reach: high).fill(StatHexagon.color.opacity(0.14))
            StatHexagon.Hexagon(reach: low).fill(StatHexagon.color.opacity(0.2))
            StatHexagon.Hexagon(reach: low).stroke(StatHexagon.color, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
        }
        .frame(width: radius * 2, height: radius * 2)
        .overlay {
            ForEach(0..<6, id: \.self) { i in
                let p = StatHexagon.point(i, radius)
                StatColor.name(StatHexagon.order[i]).font(.subheadline.weight(.semibold)).fixedSize()
                    .offset(x: p.x + (i % 3 == 0 ? 0 : p.x > 0 ? 38 : -38), y: p.y + (i == 0 ? -14 : i == 3 ? 14 : 0))
            }
        }
        .padding(.top, 26).padding(.bottom, 34)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity)
        // The lines below say the same.
        .accessibilityHidden(true)
    }
}
