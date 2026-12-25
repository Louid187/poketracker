import SwiftUI

/// The color of the pages of donuts.
private let donutType = "psychic"
private let flavorColors: [Color] = [Color(red: 1, green: 0.55, blue: 0.85), .red, .yellow, .green, .cyan]

/// What a donut is made for.
enum DonutGoal: String, CaseIterable, Identifiable {
    case shinies, alphas, catching, berries, haul, mega, attack, defense, respawn
    var id: String { rawValue }

    var name: String {
        switch self {
        case .shinies: "Shinies"
        case .alphas: "Alphas"
        case .catching: "Catching"
        case .berries: "Berries"
        case .haul: "More Items"
        case .mega: "Mega Power"
        case .attack: "Attack"
        case .defense: "Defense"
        case .respawn: "Respawn"
        }
    }
    var symbol: String {
        switch self {
        case .shinies: "sparkles"
        case .alphas: "a.circle.fill"
        case .catching: "circle.circle.fill"
        case .berries: "leaf.fill"
        case .haul: "shippingbox.fill"
        case .mega: "bolt.circle.fill"
        case .attack: "burst.fill"
        case .defense: "shield.fill"
        case .respawn: "arrow.clockwise"
        }
    }
    var power: DonutPower {
        switch self {
        case .shinies: .sparkling
        case .alphas: .alpha
        case .catching: .catching
        case .berries: .berries
        case .haul: .bigHaul
        case .mega: .charging
        case .attack: .attack
        case .defense: .defense
        case .respawn: .encounter
        }
    }
}

/// Donuts for Legends: Z-A: pick what you want and get the best recipe, or put one together (user, 2026-12-24).
struct DonutsView: View {
    @AppStorage("donutGoal") private var goalRaw = DonutGoal.shinies.rawValue
    @AppStorage("donutBerries") private var size = DonutBook.sizes.upperBound
    @AppStorage(DonutMixView.key) private var saved = ""
    @State private var charm = true

    var body: some View {
        let goal = DonutGoal(rawValue: goalRaw) ?? .shinies, book = DonutBook.shared
        let recipe = book.recipe(for: goal.power, berries: size)
        OpenPage(title: "Donuts", types: [donutType]) {
            VStack(alignment: .leading, spacing: 8) {
                OpenTitle("Donuts")
                OpenChip { Game.legendsZA.nameText }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(DonutGoal.allCases) { g in
                    Button { goalRaw = g.rawValue } label: { tile(g, on: g == goal) }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityAddTraits(g == goal ? .isSelected : [])
                }
            }
            Text("Berries").font(.headline).padding(.top, 16).padding(.bottom, 8)
            OpenSegments(options: DonutBook.sizes.map { ($0, "\($0)") }, shown: $size)
            DexHeading(title: Text("Best Recipe"))
            if let recipe {
                PaneLink(value: FactRoute.donutMix(recipe)) { card(recipe) }.buttonStyle(OpenRowStyle())
                DonutChances(power: goal.power, chances: recipe.chances[goal.power] ?? [0, 0, 0])
                if goal == .shinies {
                    DexHeading(title: Text("Odds"))
                    ForEach([3, 2, 1], id: \.self) { OddsChange(title: "Sparkling Power Lv. \($0)", before: odds(0), after: odds($0)) }
                    OpenToggle("Shiny Charm", isOn: $charm).padding(.top, 4)
                }
            } else if let least = DonutBook.sizes.first(where: { book.recipe(for: goal.power, berries: $0) != nil }) {
                Button("Needs \(least) Berries") { size = least }.buttonStyle(.borderless).font(.headline).openRow()
            }
            DexHeading(title: Text("Your Own Mix"))
            PaneLink(value: FactRoute.donutMix(DonutMix(raw: saved))) { mine(DonutMix(raw: saved)) }.buttonStyle(OpenRowStyle())
        } actions: { EmptyView() }
    }

    private func odds(_ power: Int) -> String {
        OddsCalculator.odds(game: .legendsZA, method: .hyperspace, settings: HuntSettings(shinyCharm: charm, sparklingPower: power), chain: 0).label
    }

    private func tile(_ g: DonutGoal, on: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: g.symbol).font(.title3).frame(height: 24).accessibilityHidden(true)
            Text(g.name).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 62)
        .foregroundStyle(on ? .black : Color.ink)
        .background(on ? AnyShapeStyle(Color.chosen) : AnyShapeStyle(flavorColors[g.power.flavor].opacity(0.26)), in: .rect(cornerRadius: 14))
    }

    private func card(_ mix: DonutMix) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(mix.lines, id: \.berry) { l in
                    HStack(spacing: 10) {
                        BerryImage(berry: l.berry).frame(width: 34, height: 34)
                        Text("\(l.count)×").monospacedDigit().foregroundStyle(Color.gold)
                        Text(l.berry.name).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(.headline)
                }
                HStack(spacing: 8) {
                    DonutStars(count: mix.stars)
                    Text("+\(mix.levels) levels · \(Format.number(mix.calories)) cal").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Spacer(minLength: 0)
            OpenArrow()
        }
        .padding(14)
        .background(.pink.opacity(0.17), in: .rect(cornerRadius: 18))
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func mine(_ mix: DonutMix) -> some View {
        HStack(spacing: 6) {
            if mix.berries.isEmpty {
                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.tint)
                Text("New Donut").font(.headline)
            } else {
                ForEach(mix.lines.prefix(5), id: \.berry) { l in
                    BerryImage(berry: l.berry).frame(width: 34, height: 34)
                    Text("\(l.count)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            OpenArrow()
        }
        .openRow(6)
        .accessibilityElement(children: .combine)
    }
}

/// One power's chance, level by level.
struct DonutChances: View {
    let power: DonutPower
    let chances: [Double]

    var body: some View {
        let sum = chances.reduce(0, +)
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(power.name).font(.title3.bold())
                Spacer(minLength: 8)
                Text(Format.percent(sum)).font(.title3.bold().monospacedDigit()).foregroundStyle(CatchChanceView.color(sum))
            }
            .padding(.top, 12).padding(.bottom, 4)
            ForEach([3, 2, 1], id: \.self) { level in
                HStack(spacing: 10) {
                    Text("Lv. \(level)").font(.headline).frame(width: 46, alignment: .leading)
                    Text(power.effect(level)).font(.subheadline).foregroundStyle(.secondary).frame(width: 92, alignment: .leading)
                    OpenBar(share: chances[level - 1], color: level == 3 ? .green : level == 2 ? Color.gold : .orange)
                    Text(Format.percent(chances[level - 1])).font(.subheadline.bold()).frame(width: 58, alignment: .trailing)
                }
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .frame(minHeight: 32)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct DonutStars: View {
    let count: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { Image(systemName: $0 <= count ? "star.fill" : "star").foregroundStyle($0 <= count ? Color.gold : .gray) }
        }
        .font(.footnote)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "1 star" : "\(count) stars")
    }
}

struct BerryImage: View {
    let berry: DonutBook.Berry
    private static let items = Dictionary(Items.shared.all.map { ($0.english, $0) }, uniquingKeysWith: { a, _ in a })

    var body: some View {
        if let item = Self.items[berry.pictureName] { ItemImage(item: item) } else { Image(systemName: "leaf.fill").accessibilityHidden(true) }
    }
}

/// A donut put together berry by berry, with the table of all berries.
struct DonutMixView: View {
    static let key = "donutMix"
    private enum Part { case berries, powers }
    @AppStorage(key) private var saved = ""
    @State private var mix: DonutMix
    @State private var part: Part
    @State private var hyper = true
    /// The flavor the table is sorted by; nil = the game's order.
    @State private var flavor: Int?

    init(start: DonutMix) {
        _mix = State(initialValue: start)
        _part = State(initialValue: start.berries.isEmpty ? .berries : .powers)
    }

    var body: some View {
        OpenPage(title: "Your Own Mix", types: [donutType]) {
            VStack(alignment: .leading, spacing: 8) {
                OpenTitle("Your Own Mix")
                OpenChip { Text("\(mix.berries.count) of \(DonutBook.sizes.upperBound) Berries").monospacedDigit() }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            donut
            HStack(spacing: 8) {
                OpenBlock(value: "+\(mix.levels)", title: "Levels")
                OpenBlock(value: Format.number(mix.calories), title: "Calories")
                OpenBlock(value: Format.number(mix.score), title: "Flavor")
            }
            .animation(.snappy, value: mix)
            .padding(.bottom, 12)
            OpenSegments(options: [(Part.berries, "Berries"), (.powers, "Powers")], shown: $part)
            if part == .berries { table } else { powers }
        } actions: {
            if !mix.berries.isEmpty { Button("Clear") { withAnimation { mix = DonutMix() }; part = .berries } }
        }
        .onChange(of: mix) { saved = mix.raw }
    }

    private var donut: some View {
        ZStack {
            Circle().stroke(Color(red: 0.75, green: 0.5, blue: 0.28), lineWidth: 58)
            Circle().stroke(glaze, lineWidth: 44)
            ForEach(Array(mix.list.enumerated()), id: \.offset) { i, berry in
                let angle = Angle.degrees(Double(i) * 45 - 90)
                Button { withAnimation(.snappy) { _ = mix.berries.remove(at: i) } } label: {
                    BerryImage(berry: berry).frame(width: 42, height: 42).contentShape(.circle)
                }
                .buttonStyle(OpenRowStyle())
                .offset(x: cos(angle.radians) * 84, y: sin(angle.radians) * 84)
                .accessibilityLabel("Remove \(berry.name)")
            }
            VStack(spacing: 0) {
                Text("\(mix.stars)").font(.title.bold().monospacedDigit())
                Image(systemName: "star.fill").font(.caption).foregroundStyle(Color.gold)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(mix.stars) stars")
        }
        .frame(width: 168, height: 168)
        .frame(maxWidth: .infinity).frame(height: 240)
    }

    /// The color of its strongest flavor.
    private var glaze: Color {
        let f = mix.flavors, top = f.max() ?? 0
        return top == 0 ? Color(red: 0.55, green: 0.42, blue: 0.33) : flavorColors[f.firstIndex(of: top) ?? 0].opacity(0.75)
    }

    // MARK: Powers

    @ViewBuilder private var powers: some View {
        let flavors = mix.flavors, chances = mix.chances
        let list = DonutPower.allCases.compactMap { p in chances[p].map { (power: p, sum: $0.reduce(0, +), levels: $0) } }.sorted { $0.sum > $1.sum }
        let most = Double(max(flavors.max() ?? 0, 1))
        VStack(spacing: 4) {
            ForEach(DonutBook.shared.flavors.indices, id: \.self) { i in
                HStack(spacing: 10) {
                    Text(DonutBook.shared.flavors[i]).font(.headline).frame(width: 60, alignment: .leading)
                    OpenBar(share: Double(flavors[i]) / most, color: flavorColors[i], height: 9)
                    Text("\(flavors[i])").font(.headline.monospacedDigit()).frame(width: 42, alignment: .trailing)
                }
                .frame(height: 28)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 14)
        if list.isEmpty { ContentUnavailableView("No Powers", systemImage: "sparkles") }
        ForEach(list, id: \.power) { p in DonutChances(power: p.power, chances: p.levels) }
    }

    // MARK: Berries

    @ViewBuilder private var table: some View {
        let counts = Dictionary(mix.lines.map { ($0.berry, $0.count) }, uniquingKeysWith: +)
        let all = DonutBook.shared.berries.filter { $0.isHyper == hyper }
        let shown = flavor.map { f in all.enumerated().sorted { ($1.element.f[f], $0.offset) < ($0.element.f[f], $1.offset) }.map(\.element) } ?? all
        HStack(spacing: 8) {
            OpenChoice(options: [(id: true, name: "Hyper", count: nil), (id: false, name: "Normal", count: nil)], shown: hyper) { hyper = $0 }
        }
        .padding(.top, 14)
        HStack(spacing: 4) {
            Spacer(minLength: 0)
            ForEach(flavorColors.indices, id: \.self) { i in
                Button { flavor = flavor == i ? nil : i } label: {
                    VStack(spacing: 1) {
                        Text(DonutBook.shared.flavors.indices.contains(i) ? DonutBook.shared.flavors[i] : "").font(.caption.bold())
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .heavy)).opacity(flavor == i ? 1 : 0)
                    }
                    .foregroundStyle(flavorColors[i]).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 41, height: 36)
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel("Sort by \(DonutBook.shared.flavors.indices.contains(i) ? DonutBook.shared.flavors[i] : "")")
                .accessibilityAddTraits(flavor == i ? .isSelected : [])
            }
        }
        .padding(.top, 6)
        ForEach(shown) { b in
            Button { withAnimation(.snappy) { mix.berries.append(b.n) } } label: { row(b, counts[b] ?? 0) }
                .buttonStyle(OpenRowStyle())
                .disabled(mix.isFull)
                .accessibilityHint("Add")
        }
    }

    private func row(_ b: DonutBook.Berry, _ count: Int) -> some View {
        HStack(spacing: 4) {
            BerryImage(berry: b).frame(width: 34, height: 34)
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text("\(count)").font(.caption2.bold().monospacedDigit()).foregroundStyle(.black).frame(width: 17, height: 17).background(.yellow, in: .circle).offset(x: 4, y: -3)
                    }
                }
            VStack(alignment: .leading, spacing: 0) {
                Text(b.short).font(.headline)
                Text("+\(b.l) · \(b.c) cal").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.7).padding(.leading, 4)
            Spacer(minLength: 0)
            ForEach(b.f.indices, id: \.self) { i in
                Text(b.f[i] == 0 ? "–" : "\(b.f[i])").font(.subheadline.bold().monospacedDigit())
                    .foregroundStyle(b.f[i] == 0 ? .secondary : .primary)
                    .frame(width: 41, height: 32)
                    // Normal berries have a quarter of the flavor.
                    .background(flavorColors[i].opacity(min(Double(b.f[i]) / (b.isHyper ? 140 : 40), 0.7)), in: .rect(cornerRadius: 7))
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
