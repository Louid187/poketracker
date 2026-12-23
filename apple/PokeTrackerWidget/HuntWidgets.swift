import SwiftUI
import WidgetKit

@main struct PokeTrackerWidgets: WidgetBundle {
    var body: some Widget { HomeHuntWidget(); LockHuntWidget() }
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

// Certificates that sideload the app don't start widgets with a choice of their own (AppIntentConfiguration):
// the hunt is chosen in the app.
struct HomeHuntWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HomeHunt", provider: HuntProvider()) { HomeHuntView(hunt: $0.file?.home) }
            .configurationDisplayName("Hunt")
            .supportedFamilies([.systemSmall])
    }
}

struct LockHuntWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockHunt", provider: HuntProvider()) { LockHuntView(hunt: $0.file?.lock) }
            .configurationDisplayName("Current Hunt")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

struct HomeHuntView: View {
    @Environment(\.colorScheme) private var scheme
    let hunt: WidgetFile.Shown?

    var body: some View {
        VStack(spacing: 2) {
            if let hunt {
                if let image = hunt.sprite.flatMap(UIImage.init(data:)) {
                    Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(maxHeight: .infinity)
                } else {
                    Image(systemName: "scope").font(.largeTitle).frame(maxHeight: .infinity)
                }
                HStack(spacing: 4) {
                    Text(hunt.encounters.formatted(.number)).font(.title2.bold().monospacedDigit())
                    if hunt.isCompleted { Image(systemName: "sparkles").font(.headline).foregroundStyle(.yellow) }
                }
                Text(hunt.game).font(.caption.weight(.semibold)).foregroundStyle(gameColor(hunt))
            } else {
                Image(systemName: "scope").font(.largeTitle)
                Text("No Hunt").font(.headline)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .containerBackground(.background, for: .widget)
        .widgetURL(hunt?.url)
    }

    private func gameColor(_ hunt: WidgetFile.Shown) -> Color {
        let hex = scheme == .dark ? hunt.darkColor : hunt.lightColor
        return Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

struct LockHuntView: View {
    @Environment(\.widgetFamily) private var family
    let hunt: WidgetFile.Shown?

    var body: some View {
        Group {
            if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: -1) {
                        outline.frame(height: 30)
                        if hunt != nil { count.font(.system(size: 14, weight: .bold)) }
                    }
                    .padding(5)
                }
            } else {
                HStack(spacing: 8) {
                    outline
                    VStack(alignment: .leading) {
                        if let hunt {
                            count.font(.title2.bold())
                            Text(hunt.game).font(.caption)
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
