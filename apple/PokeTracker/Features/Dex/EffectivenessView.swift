import SwiftUI

/// The whole type chart: attacks down the side, targets along the top. A tap on a type or a field picks out its row and column.
struct EffectivenessView: View {
    @Environment(\.dismiss) private var dismiss
    /// The key of the former Type Check, so the choice stays.
    @AppStorage("typeCheckGeneration") private var generation = Facts.newestGeneration
    @State private var attack: String?
    @State private var target: String?
    @State private var width: CGFloat = 0

    private static let side: CGFloat = 54, top: CGFloat = 60, gap: CGFloat = 1.5

    var body: some View {
        let types = Facts.shared.types(generation: generation)
        let cell = min(34, max(8, (width - Self.side) / CGFloat(types.count) - Self.gap))
        NavigationStack {
            OpenPage(title: "Effectiveness", types: ["psychic", "fairy"]) {
                VStack(alignment: .leading, spacing: 10) {
                    OpenTitle("Effectiveness")
                    Menu {
                        Picker("Generation", selection: $generation) {
                            ForEach(2...Facts.newestGeneration, id: \.self) { Text("Generation \($0)").tag($0) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        OpenChip {
                            HStack(spacing: 5) {
                                Text("Generation \(generation)")
                                Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: Self.gap) {
                        HStack(alignment: .bottom, spacing: Self.gap) {
                            VStack(alignment: .trailing) {
                                Label("Target", systemImage: "arrow.right").labelStyle(TrailingIcon())
                                Spacer(minLength: 0)
                                Label("Attack", systemImage: "arrow.down").labelStyle(TrailingIcon())
                            }
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                            .frame(width: Self.side - Self.gap, height: Self.top, alignment: .trailing)
                            ForEach(types, id: \.self) { t in
                                Button { target = target == t ? nil : t } label: {
                                    name(t).fixedSize().rotationEffect(.degrees(-90))
                                        .frame(width: cell, height: Self.top)
                                        .background(PokemonType.color(t), in: .rect(cornerRadius: 4))
                                }
                                .opacity(target == nil || target == t ? 1 : 0.35)
                                .accessibilityLabel("Target \(Terms.type(t))")
                                .accessibilityAddTraits(target == t ? .isSelected : [])
                            }
                        }
                        ForEach(types, id: \.self) { a in
                            HStack(spacing: Self.gap) {
                                Button { attack = attack == a ? nil : a } label: {
                                    name(a).frame(width: Self.side - Self.gap, height: cell)
                                        .background(PokemonType.color(a), in: .rect(cornerRadius: 4))
                                }
                                .opacity(attack == nil || attack == a ? 1 : 0.35)
                                .accessibilityLabel("\(Terms.type(a)) Attack")
                                .accessibilityAddTraits(attack == a ? .isSelected : [])
                                ForEach(types, id: \.self) { t in field(a, t, cell) }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                    if let attack, let target {
                        HStack(spacing: 10) {
                            TypeBadge(type: attack, large: true)
                            Image(systemName: "arrow.right").font(.footnote.bold()).foregroundStyle(.secondary)
                            TypeBadge(type: target, large: true)
                            Spacer()
                            let f = Facts.shared.damage(attack, on: [target], generation: generation)
                            if f == 1 { Text("1×").font(.subheadline.weight(.heavy)).frame(width: 42) } else { FactorTag(factor: f) }
                        }
                        .padding(.horizontal, 8)
                    }
                }
                // The chart needs the width.
                .padding(.horizontal, -16)
            } actions: {
                Button("Done", systemImage: "xmark") { dismiss() }
            }
            .onChange(of: generation) { _, new in
                let there = Facts.shared.types(generation: new)
                if let attack, !there.contains(attack) { self.attack = nil }
                if let target, !there.contains(target) { self.target = nil }
            }
        }
    }

    private func name(_ t: String) -> some View {
        Text(Terms.type(t)).font(.system(size: 10.5, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(PokemonType.textColor(t))
    }

    private func field(_ a: String, _ t: String, _ size: CGFloat) -> some View {
        let f = Facts.shared.damage(a, on: [t], generation: generation)
        // Bright where a chosen type's row or column runs; with both chosen, only where they meet.
        let on = attack != nil && target != nil ? attack == a && target == t : (attack ?? a) == a && (target ?? t) == t
        // The colors of the factors everywhere else.
        let color: Color = f == 1 ? .primary.opacity(0.08) : f == 0 ? .white : f > 1 ? Color(red: 0.93, green: 0.27, blue: 0.25) : Color(red: 0.27, green: 0.78, blue: 0.40)
        return Button {
            if attack == a, target == t { attack = nil; target = nil } else { attack = a; target = t }
        } label: {
            Text(f == 1 ? "" : f == 0.5 ? "½" : "\(Int(f))")
                .font(.system(size: size * 0.62, weight: .heavy))
                .foregroundStyle(f > 1 ? .white : .black)
                .frame(width: size, height: size)
                .background(color, in: .rect(cornerRadius: 4))
                .overlay { if f == 0 { RoundedRectangle(cornerRadius: 4).strokeBorder(.gray.opacity(0.5), lineWidth: 0.5) } }
                .contentShape(.rect)
        }
        .opacity(on ? 1 : 0.22)
        .accessibilityLabel("\(Terms.type(a)) on \(Terms.type(t)), \(Facts.factorLabel(f))")
    }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) { configuration.title; configuration.icon.imageScale(.small) }
    }
}
