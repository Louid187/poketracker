import SwiftData
import SwiftUI

/// Six tiles that show what is behind them, the most used switches below (user, 2026-12-24).
struct SettingsView: View {
    @Environment(SyncService.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @AppStorage(UpdateCheck.enabledKey) private var checkForUpdates = true
    @AppStorage(SearchPull.key) private var pullForSearch = true
    @AppStorage(HuntMilestone.enabledKey) private var milestones = true
    @AppStorage(EventReminder.key) private var eventReminders = false
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @Query(sort: \TrashItem.deletedAt, order: .reverse) private var trash: [TrashItem]
    @Query(filter: #Predicate<SyncMeta> { $0.pending != nil }) private var conflicts: [SyncMeta]
    @State private var downloaded = 0
    @State private var message: String?
    @State private var showsNews = false
    #if os(iOS)
    @AppStorage(TabBarLayout.key) private var tabBarRaw = ""
    #endif
    #if os(macOS)
    @AppStorage(MacSettings.menuBarKey, store: .standard) private var menuBar = true
    #endif

    private var style: SpriteStyle { SpriteStyle(rawValue: styleRaw) ?? .home }

    var body: some View {
        NavigationStack {
            OpenPage(title: "Settings", types: ["steel", "water"]) {
                HStack(alignment: .bottom) {
                    Text("Settings").font(.system(size: 48, weight: .black)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    IconPreview(pokemonID: AppIcon.current).frame(width: 74, height: 74).accessibilityHidden(true)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 10)
                #if os(iOS)
                NavigationLink { CustomizePage() } label: {
                    SettingsTile("Customize", "Tab Bar, Shortcuts, Pages and Hunts", color: Color(red: 0.55, green: 0.12, blue: 0.4)) { TabIcons(layout: TabBarLayout(raw: tabBarRaw)).frame(height: 40) }
                }
                .buttonStyle(OpenRowStyle()).padding(.bottom, 8)
                #endif
                tiles
                VStack(spacing: 2) {
                    SettingSwitch("Pull Down for Global Search", isOn: $pullForSearch)
                    SettingSwitch("Remind Me Before Events End", isOn: $eventReminders)
                        .onChange(of: eventReminders) { _, on in
                            guard on else { return }
                            Task {
                                guard await !EventReminder.allow() else { return }
                                eventReminders = false
                                message = "Allow notifications for PokeTracker in your device's settings first."
                            }
                        }
                    SettingSwitch("Check for Updates", isOn: $checkForUpdates)
                    #if os(macOS)
                    SettingSwitch("Menu Bar Counter", isOn: $menuBar)
                    #endif
                    TestModeSwitch(sync: sync) { dismiss() }
                }
                .padding(.top, 14)
                Button { showsNews = true } label: {
                    HStack { Text("What's New"); Spacer(); Image(systemName: "chevron.right").font(.subheadline.bold()).opacity(0.5) }
                        .font(.headline).frame(minHeight: 42).contentShape(.rect)
                }
                .buttonStyle(OpenRowStyle())
                Link(destination: UpdateCheck.releasePage) {
                    HStack { Text("Newest Release on GitHub"); Spacer(); Image(systemName: "arrow.up.right").font(.subheadline.bold()).opacity(0.5) }
                        .font(.headline).frame(minHeight: 42).contentShape(.rect)
                }
                .buttonStyle(OpenRowStyle())
                HStack {
                    Text("PokeTracker \(Self.version)")
                    Spacer()
                    Text("Sprites: PokeAPI")
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 18)
            } actions: {
                Button("Done", systemImage: "xmark") { dismiss() }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            }
            .appSheet(isPresented: $showsNews) {
                let v = UpdateCheck.appVersion
                WhatsNewView(version: v, blocks: Changelog.blocks(Changelog.section(for: v, in: Changelog.bundled()) ?? ""), showsOlder: true)
            }
            .onAppear { downloaded = SpriteStore.shared.downloadedCount(style: style) }
        }
        .onAppear { sync.settingsVisible = true }
        .onDisappear { sync.settingsVisible = false }
        .modifier(PairPrompt(sync: sync, settings: true))
    }

    private var tiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
            NavigationLink { LookPage() } label: {
                SettingsTile("Look", "\(style.name) · \(PokemonNames.shared.languageName)", color: StatsLook.purple) { sprites([(6, true), (448, true), (700, true)]) }
            }
            NavigationLink { HuntingSettings() } label: {
                SettingsTile("Hunting", "Milestones \(milestones ? "On" : "Off")", color: StatsLook.green) { symbol("scope") }
            }
            NavigationLink { SyncSettings() } label: {
                SettingsTile("Sync", syncStatus, color: StatsLook.blue) {
                    DeviceSymbols(names: [SyncMember.thisDevice] + (sync.others.isEmpty ? ["arrow.triangle.2.circlepath"] : sync.others.prefix(3).map(\.symbol)))
                }
                .overlay(alignment: .topTrailing) {
                    if !conflicts.isEmpty {
                        Text("\(conflicts.count)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(.black)
                            .padding(.horizontal, 8).frame(minWidth: 26, minHeight: 26).background(.yellow, in: .capsule).padding(10)
                            .accessibilityLabel("\(conflicts.count) Conflicts")
                    }
                }
            }
            NavigationLink { BackupPage() } label: {
                SettingsTile("Backup", "Export or Import", color: Color(red: 0.05, green: 0.4, blue: 0.45)) { symbol("externaldrive.fill") }
            }
            NavigationLink { DownloadsPage() } label: {
                SettingsTile("Downloads", "\(Format.number(downloaded)) / \(Format.number(style.fileCount)) Sprites", color: Color(red: 0.62, green: 0.28, blue: 0.05)) {
                    VStack(alignment: .leading, spacing: 8) {
                        symbol("arrow.down.circle.fill")
                        OpenBar(share: Double(downloaded) / Double(max(style.fileCount, 1)), color: .ink, height: 6)
                    }
                }
            }
            NavigationLink { TrashView() } label: {
                SettingsTile("Trash", trash.count == 1 ? "1 Item" : "\(trash.count) Items", color: Color(red: 0.5, green: 0.12, blue: 0.16)) {
                    let shown = trash.filter { $0.pokemonID > 0 }.prefix(3).map { ($0.pokemonID, $0.isShiny) }
                    if shown.isEmpty { symbol("trash.fill") } else { sprites(shown) }
                }
            }
        }
        .buttonStyle(OpenRowStyle())
    }

    private var syncStatus: String {
        let count = sync.others.count
        guard count > 0 else { return "Not Linked" }
        return "\(count == 1 ? "1 Device" : "\(count) Devices") · \(sync.others.contains { sync.online.contains($0.id) } ? "Connected" : "Offline")"
    }

    private func symbol(_ name: String) -> some View { Image(systemName: name).font(.title.bold()).frame(height: 40) }

    private func sprites(_ list: [(id: Int, shiny: Bool)]) -> some View {
        HStack(spacing: 0) {
            ForEach(list.indices, id: \.self) { SpriteView(id: list[$0].id, shiny: list[$0].shiny).frame(width: 48, height: 44) }
        }
    }


    /// The day in the device's time zone (the plain ISO style uses UTC, which is yesterday just after midnight).
    static func fileDay(_ date: Date, timeZone: TimeZone = .current) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
    }

    static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}


/// A tile that shows what is behind it, its name and state below.
struct SettingsTile<Content: View>: View {
    let title: String
    let state: String
    let color: Color
    @ViewBuilder let content: Content
    init(_ title: String, _ state: String, color: Color, @ViewBuilder content: () -> Content) {
        self.title = title; self.state = state; self.color = color; self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            content.accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(title).font(.headline)
            Text(state).font(.caption.bold()).opacity(0.8)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(Color.ink)
        // Never wider than its half, whatever is in it.
        .padding(13).frame(minWidth: 0, maxWidth: .infinity, alignment: .leading).frame(height: 122)
        .background { ColorFill(color: color) }
        .clipShape(.rect(cornerRadius: 18)).contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// Up to four devices beside each other; they get smaller instead of making the tile wider.
struct DeviceSymbols: View {
    let names: [String]
    var body: some View {
        HStack(spacing: 10) {
            ForEach(names.indices, id: \.self) {
                Image(systemName: names[$0]).resizable().fontWeight(.bold).scaledToFit().frame(maxHeight: 28)
            }
        }
        .frame(height: 40)
    }
}

/// A switch on an open page.
struct SettingSwitch: View {
    let title: String
    @Binding var isOn: Bool
    init(_ title: String, isOn: Binding<Bool>) { self.title = title; _isOn = isOn }
    var body: some View { Toggle(title, isOn: $isOn).rowSwitch().font(.headline).tint(.green).frame(minHeight: 42) }
}

/// Games whose chance finds count in Stats → By Method. Stored as the excluded games,
/// so new games count by default.
enum RandomShinyGames {
    static let storageKey = "randomShinyExcludedGames"

    static func excluded(from raw: String) -> Set<Game> {
        Set(raw.split(separator: ",").compactMap { Game(rawValue: String($0)) })
    }

    static func raw(_ excluded: Set<Game>) -> String {
        excluded.map(\.rawValue).sorted().joined(separator: ",")
    }
}

/// Looks like the bundled icon: the shiny sprite on the dark purple background.
struct IconPreview: View {
    let pokemonID: Int

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.20, green: 0.14, blue: 0.40), Color(red: 0.04, green: 0.04, blue: 0.10)],
                           center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 60)
            SpriteView(id: pokemonID, shiny: true, fixedStyle: .home)
                .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}
