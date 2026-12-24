import SwiftUI
import WidgetKit

@main struct PokeTrackerWidgets: WidgetBundle {
    var body: some Widget {
        HomeHuntWidget()
        NumberHuntWidget()
        RingHuntWidget()
        WideHuntWidget()
        ThreeHuntsWidget()
        LockHuntWidget()
        LockChanceWidget()
    }
}

struct HuntEntry: TimelineEntry {
    let date = Date()
    var file: WidgetFile?
}

/// The app reloads the widgets when something changed, so an entry never runs out.
struct HuntProvider: TimelineProvider {
    func placeholder(in context: Context) -> HuntEntry { HuntEntry(file: nil) }
    func getSnapshot(in context: Context, completion: @escaping (HuntEntry) -> Void) { completion(HuntEntry(file: .read())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HuntEntry>) -> Void) {
        completion(Timeline(entries: [HuntEntry(file: .read())], policy: .never))
    }
}

// Certificates that sideload the app don't start widgets with a choice of their own (AppIntentConfiguration): the hunt is
// chosen in the app, and every look is a widget of its own. Never change a kind: widgets already placed would go blank.

struct HomeHuntWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HomeHunt", provider: HuntProvider()) { entry in
            HuntCanvas(hunt: entry.file?.home) { FullColorView(hunt: $0) }
        }
        .configurationDisplayName("Hunt").supportedFamilies([.systemSmall])
    }
}

struct NumberHuntWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HuntNumber", provider: HuntProvider()) { entry in
            HuntCanvas(hunt: entry.file?.home) { BigNumberView(hunt: $0) }
        }
        .configurationDisplayName("Big Number").supportedFamilies([.systemSmall])
    }
}

struct RingHuntWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HuntRing", provider: HuntProvider()) { entry in
            HuntCanvas(hunt: entry.file?.home) { ChanceRingView(hunt: $0) }
        }
        .configurationDisplayName("Chance").supportedFamilies([.systemSmall])
    }
}

struct WideHuntWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HuntWide", provider: HuntProvider()) { entry in
            HuntCanvas(hunt: entry.file?.home) { WideHuntView(hunt: $0) }
        }
        .configurationDisplayName("Hunt").supportedFamilies([.systemMedium])
    }
}

struct ThreeHuntsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HuntThree", provider: HuntProvider()) { ThreeHuntsView(hunts: $0.file?.hunts ?? []) }
            .configurationDisplayName("Three Hunts").supportedFamilies([.systemMedium])
            .contentMarginsDisabled()
    }
}

struct LockHuntWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockHunt", provider: HuntProvider()) { LockHuntView(hunt: $0.file?.lock) }
            .configurationDisplayName("Current Hunt").supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

struct LockChanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockChance", provider: HuntProvider()) { LockHuntView(hunt: $0.file?.lock, ring: true) }
            .configurationDisplayName("Current Hunt, Chance").supportedFamilies([.accessoryCircular])
    }
}

// MARK: Home Screen

private extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

/// The second type's color in the corner, as on the app's tiles.
private struct Corner: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.addLines([CGPoint(x: r.maxX, y: r.height * 0.25), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.width * 0.3, y: r.maxY)])
            p.closeSubpath()
        }
    }
}

/// The types' colors; without colors the system's background.
private struct HuntFill: View {
    let hunt: WidgetFile.Shown

    var body: some View {
        if let colors = hunt.colors, let first = colors.first {
            ZStack {
                Color(rgb: first)
                Corner().fill(colors.count > 1 ? Color(rgb: colors[1]) : .black.opacity(0.18))
            }
        } else {
            Rectangle().fill(.background)
        }
    }
}

private struct HuntCanvas<Content: View>: View {
    let hunt: WidgetFile.Shown?
    @ViewBuilder let content: (WidgetFile.Shown) -> Content

    var body: some View {
        Group {
            if let hunt { content(hunt).foregroundStyle(hunt.colors == nil ? Color.primary : .white) } else { NoHunt() }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .containerBackground(for: .widget) { if let hunt { HuntFill(hunt: hunt) } else { Rectangle().fill(.background) } }
        .widgetURL(hunt?.url)
    }
}

private struct NoHunt: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "scope").font(.largeTitle)
            Text("No Hunt").font(.headline)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Sprite: View {
    let hunt: WidgetFile.Shown

    var body: some View {
        if let image = hunt.sprite.flatMap(UIImage.init(data:)) {
            Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
        } else {
            Image(systemName: "scope").font(.largeTitle)
        }
    }
}

private struct Count: View {
    let hunt: WidgetFile.Shown
    let size: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            Text(hunt.encounters.formatted(.number)).font(.system(size: size, weight: .heavy, design: .rounded).monospacedDigit())
            if hunt.isCompleted { Image(systemName: "sparkles").font(.system(size: min(size * 0.5, 20), weight: .bold)).foregroundStyle(.yellow) }
        }
    }
}

/// The game's name, in its color where the background has none.
private struct GameText: View {
    @Environment(\.colorScheme) private var scheme
    let hunt: WidgetFile.Shown

    var body: some View {
        Text(hunt.game).font(.caption.bold())
            .foregroundStyle(hunt.colors == nil ? Color(rgb: scheme == .dark ? hunt.darkColor : hunt.lightColor) : .white.opacity(0.9))
    }
}

private extension Color {
    /// The app's accent color; the widget has no color assets of its own.
    static let appYellow = Color(uiColor: UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(red: 1, green: 0.78, blue: 0.24, alpha: 1) : UIColor(red: 0.91, green: 0.64, blue: 0.09, alpha: 1)
    })
}

private struct ChanceBar: View {
    let share: Double
    var height: CGFloat = 6
    var fill: Color = .white

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(fill.opacity(0.25))
                Capsule().fill(fill).frame(width: max(g.size.width * share, height))
            }
        }
        .frame(height: height)
    }
}

private struct ChanceRing: View {
    let share: Double
    let width: CGFloat
    var fill: Color = .white

    var body: some View {
        ZStack {
            Circle().stroke(fill.opacity(0.25), lineWidth: width)
            Circle().trim(from: 0, to: max(share, 0.004)).stroke(fill, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(width / 2)
    }
}

private struct FullColorView: View {
    let hunt: WidgetFile.Shown

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(hunt.name ?? "").font(.subheadline.bold())
            Sprite(hunt: hunt).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            Count(hunt: hunt, size: 34)
            GameText(hunt: hunt)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BigNumberView: View {
    let hunt: WidgetFile.Shown

    var body: some View {
        VStack(spacing: 4) {
            Count(hunt: hunt, size: 62).frame(maxHeight: .infinity)
            HStack(spacing: 6) {
                Sprite(hunt: hunt).frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 0) {
                    Text(hunt.chanceText ?? "").font(.subheadline.bold().monospacedDigit())
                    Text(hunt.odds ?? "").font(.caption.monospacedDigit()).opacity(0.85)
                    GameText(hunt: hunt)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ChanceRingView: View {
    let hunt: WidgetFile.Shown

    var body: some View {
        ZStack {
            ChanceRing(share: hunt.chance ?? 0, width: 9, fill: hunt.colors == nil ? .appYellow : .white)
            VStack(spacing: 0) {
                Sprite(hunt: hunt).frame(width: 62, height: 54)
                Count(hunt: hunt, size: 20).frame(maxWidth: 80)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(hunt.name ?? ""), \(hunt.encounters), \(hunt.chanceText ?? "")")
    }
}

private struct WideHuntView: View {
    @Environment(\.widgetRenderingMode) private var mode
    let hunt: WidgetFile.Shown

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(hunt.name ?? "").font(.headline)
                HStack(spacing: 4) {
                    GameText(hunt: hunt)
                    if let method = hunt.method { Text("· \(method)").font(.caption.bold()).opacity(0.9) }
                }
                Count(hunt: hunt, size: 40).frame(maxHeight: .infinity)
                HStack(spacing: 6) {
                    if let odds = hunt.odds { fact(odds, "Odds") }
                    if let chance = hunt.chanceText { fact(chance, "by Now") }
                    if let left = hunt.left { fact(left, "to 90 %") }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Sprite(hunt: hunt).frame(width: 100, height: 100)
        }
    }

    private func fact(_ value: String, _ title: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.subheadline.bold().monospacedDigit())
            Text(title).font(.caption2).opacity(0.85)
        }
        // A fixed height: a long number shrinks, its block doesn't.
        .padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: 38)
        // A tinted Home Screen draws every filled shape in one color.
        .background(hunt.colors == nil || mode != .fullColor ? Color.primary.opacity(0.1) : .black.opacity(0.35), in: .rect(cornerRadius: 10))
    }
}

struct ThreeHuntsView: View {
    @Environment(\.widgetRenderingMode) private var mode
    let hunts: [WidgetFile.Shown]

    var body: some View {
        Group {
            if hunts.isEmpty {
                NoHunt()
            } else {
                VStack(spacing: 4) {
                    ForEach(hunts, id: \.id) { hunt in Link(destination: hunt.url) { row(hunt) } }
                }
                .padding(8)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .containerBackground(for: .widget) {
            if hunts.first?.colors != nil { Color(white: 0.07) } else { Rectangle().fill(.background) }
        }
        .widgetURL(hunts.first?.url)
    }

    private func row(_ hunt: WidgetFile.Shown) -> some View {
        let plain = hunt.colors == nil || mode != .fullColor
        return HStack(spacing: 10) {
            Sprite(hunt: hunt).frame(width: 40, height: 40)
            Text(hunt.name ?? "").font(.subheadline.bold()).frame(maxWidth: 100, alignment: .leading)
            ChanceBar(share: hunt.chance ?? 0, fill: hunt.colors == nil ? .appYellow : .white)
            Text(hunt.encounters.formatted(.number)).font(.system(.headline, design: .rounded, weight: .heavy).monospacedDigit())
                .frame(minWidth: 50, alignment: .trailing)
        }
        .foregroundStyle(hunt.colors == nil ? Color.primary : .white)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { if plain { Color.primary.opacity(0.08) } else { HuntFill(hunt: hunt) } }
        // Round like the widget itself, less the space around.
        .clipShape(.rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

// MARK: Lock Screen

struct LockHuntView: View {
    @Environment(\.widgetFamily) private var family
    let hunt: WidgetFile.Shown?
    /// With a ring for the chance by now.
    var ring = false

    var body: some View {
        Group {
            if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    if ring, let hunt { ChanceRing(share: hunt.chance ?? 0, width: 5).widgetAccentable() }
                    VStack(spacing: -1) {
                        outline.frame(height: ring ? 25 : 30)
                        if hunt != nil { count.font(.system(size: ring ? 12 : 14, weight: .bold)) }
                    }
                    .padding(ring ? 9 : 5)
                }
                .clipShape(.circle)
            } else {
                HStack(spacing: 8) {
                    outline
                    VStack(alignment: .leading, spacing: 2) {
                        if let hunt {
                            count.font(.title2.bold())
                            ChanceBar(share: hunt.chance ?? 0, height: 5)
                            Text([hunt.chanceText, hunt.game].compactMap { $0 }.joined(separator: " · ")).font(.caption)
                        } else {
                            Text("No Hunt").font(.headline)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .containerBackground(.clear, for: .widget)
        .widgetURL(hunt?.url)
    }

    private var count: some View { Text((hunt?.encounters ?? 0).formatted(.number)).monospacedDigit() }

    @ViewBuilder private var outline: some View {
        if let image = hunt?.outline.flatMap(UIImage.init(data:)) {
            Image(uiImage: image).renderingMode(.template).resizable().scaledToFit()
        } else {
            Image(systemName: "scope").font(.title2)
        }
    }
}
