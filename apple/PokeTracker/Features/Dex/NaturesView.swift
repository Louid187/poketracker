import SwiftUI

/// All natures in one chart: the raised stat down the side, the lowered one along the top (user, 2026-12-24: idea 7, "Chart").
/// A tap on a stat picks out its row or column, a tap on a nature names both.
struct NaturesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var up: Int?
    @State private var down: Int?

    var body: some View {
        NavigationStack {
            OpenPage(title: "Natures", types: ["grass"]) {
                OpenTitle("Natures").padding(.bottom, 34)
            } content: {
                // Below the lowest point of the colors.
                Color.clear.frame(height: 14)
                let nature = up.flatMap { u in down.flatMap { NatureChart.nature(up: u, down: $0) } }
                NatureChart(up: $up, down: $down, chosen: Set([nature?.id].compactMap { $0 })) { u, d in
                    if up == u && down == d { up = nil; down = nil } else { up = u; down = d }
                }
                if let up, let down, let nature {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(nature.name).font(.title.bold())
                        if up == down {
                            Text("Neutral").font(.headline).foregroundStyle(.secondary)
                        } else {
                            HStack(spacing: 18) { Nature.upText(up); Nature.downText(down) }.font(.headline)
                        }
                    }
                    .padding(.top, 22)
                    .accessibilityElement(children: .combine)
                }
            } actions: {
                Button("Close", systemImage: "xmark") { dismiss() }
            }
        }
        .preferredColorScheme(AppLook.shared.colored ? .dark : nil)
    }
}

/// The chart itself; also to choose natures for a catch or a filter.
struct NatureChart: View {
    /// The stats whose row and column are picked out.
    @Binding var up: Int?
    @Binding var down: Int?
    let chosen: Set<String>
    let tap: (_ up: Int, _ down: Int) -> Void

    /// HP has no nature.
    private static let stats = Array(1...5)
    private static let short = ["HP", "Atk", "Def", "Sp. Atk", "Sp. Def", "Speed"]
    /// Those that change nothing, by the stat they'd raise and lower.
    private static let neutral = [1: "hardy", 2: "docile", 3: "bashful", 4: "quirky", 5: "serious"]

    static func nature(up: Int, down: Int) -> Nature? {
        up == down ? Nature.named(neutral[up]) : Nature.all.first { $0.up == up && $0.down == down }
    }

    var body: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                Color.clear.frame(width: 58, height: 1).accessibilityHidden(true)
                ForEach(Self.stats, id: \.self) { s in
                    Button { down = down == s ? nil : s } label: { stat("−", s).frame(maxWidth: .infinity, minHeight: 34) }
                        .opacity(down == nil || down == s ? 1 : 0.4)
                        .accessibilityLabel("Lowers \(Facts.statNames[s])")
                        .accessibilityAddTraits(down == s ? .isSelected : [])
                }
            }
            ForEach(Self.stats, id: \.self) { u in
                GridRow {
                    Button { up = up == u ? nil : u } label: { stat("+", u).frame(width: 58, height: 54, alignment: .leading) }
                        .opacity(up == nil || up == u ? 1 : 0.4)
                        .accessibilityLabel("Raises \(Facts.statNames[u])")
                        .accessibilityAddTraits(up == u ? .isSelected : [])
                    ForEach(Self.stats, id: \.self) { field(u, $0) }
                }
            }
        }
        .buttonStyle(OpenRowStyle())
    }

    private func stat(_ sign: String, _ s: Int) -> some View {
        Text(sign + Self.short[s]).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(StatColor.text(s))
    }

    @ViewBuilder private func field(_ u: Int, _ d: Int) -> some View {
        if let nature = Self.nature(up: u, down: d) {
            // Bright where a chosen stat's row or column runs; with both chosen, only where they meet.
            let on = (up ?? u) == u && (down ?? d) == d, chosen = chosen.contains(nature.id)
            Button { tap(u, d) } label: {
                Text(nature.name).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 2).frame(maxWidth: .infinity).frame(height: 54)
                    .foregroundStyle(u == d && !chosen ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.ink))
                    .background {
                        if u == d {
                            Color.box(0.06)
                        } else {
                            LinearGradient(colors: [StatColor.bar(u).opacity(0.5), StatColor.bar(d).opacity(0.28)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 9))
                    .overlay { if chosen { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.mark, lineWidth: 2) } }
            }
            .opacity(on ? 1 : 0.35)
            .accessibilityLabel(u == d ? "\(nature.name), Neutral" : "\(nature.name), \(nature.effect)")
            .accessibilityAddTraits(chosen ? .isSelected : [])
        }
    }
}
