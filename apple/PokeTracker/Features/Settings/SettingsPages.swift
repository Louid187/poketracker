import SwiftData
import SwiftUI

// The pages behind the tiles of Settings (0.9.0).

private struct PageName: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View { Text(name).font(.system(size: 48, weight: .black)).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader) }
}

// MARK: Look

struct LookPage: View {
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @AppStorage(GameLogos.enabledKey) private var gameLogos = true
    private let look = AppLook.shared
    private let downloader = SpriteDownloader.shared
    private let names = PokemonNames.shared

    var body: some View {
        OpenPage(title: "Look", types: ["poison", "psychic"]) {
            HStack(alignment: .bottom) {
                PageName("Look")
                Spacer(minLength: 8)
                SpriteView(id: 448, shiny: true).frame(width: 110, height: 100).accessibilityHidden(true)
            }
            .padding(.bottom, 34)
        } content: {
            OpenSegments(options: [(id: true, name: "Color"), (id: false, name: "No Color")],
                         shown: Binding(get: { look.colored }, set: { on in withAnimation { look.colored = on } }))
                .padding(.top, 14)
            DexHeading(title: Text("Sprites"))
            HStack(spacing: 8) { ForEach(SpriteStyle.allCases) { tile($0) } }
                .disabled(downloader.isRunning).opacity(downloader.isRunning ? 0.5 : 1)
            DexHeading(title: Text("App Icon"))
            AppIconGrid()
            DexHeading(title: Text("Names"))
            WrapLayout(spacing: 6) {
                language("English", PokemonNames.english)
                ForEach(names.languages, id: \.code) { language($0.name, $0.code) }
            }
            SettingSwitch("Game Logos", isOn: $gameLogos).padding(.top, 14)
        } actions: {}
    }

    private func tile(_ s: SpriteStyle) -> some View {
        let on = s.rawValue == styleRaw
        return Button { styleRaw = s.rawValue } label: {
            VStack(spacing: 2) {
                SpriteView(id: 6, shiny: true, fixedStyle: s).frame(height: 62)
                Text(s.shortName).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(Color.ink)
            .padding(8).frame(maxWidth: .infinity)
            .background { TypeFill(pokemonID: 6) }
            .clipShape(.rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel(s.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func language(_ name: String, _ code: String) -> some View {
        let on = names.code == code
        return Button { names.code = code } label: {
            Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : Color.ink)
                .padding(.horizontal, 13).frame(minHeight: 36)
                .background(on ? Color.chosen : .box(0.12), in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension SpriteStyle {
    /// For the small tiles in Look.
    var shortName: String {
        switch self {
        case .home: "HOME"
        case .pixel: "Pixel"
        case .blackWhite: "B/W"
        case .blackWhiteMoving: "Moving"
        }
    }
}

extension PokemonNames {
    var languageName: String { languages.first { $0.code == code }?.name ?? "English" }
}

/// Alternate app icons bundled in the asset catalog (AppIcon-<pokemon id>).
enum AppIcon {
    static let pokemon = [130, 6, 25, 94, 133, 149, 150, 151, 197, 249, 384, 445, 448, 658, 700,
                          718, 10181, 10120, 10301, 1007, 1008]
    /// The primary icon (shiny Gyarados).
    static let standard = 130

    @MainActor static var current: Int {
        #if os(macOS)
        MacIcon.current ?? standard
        #else
        UIApplication.shared.alternateIconName.flatMap { Int($0.dropFirst("AppIcon-".count)) } ?? standard
        #endif
    }
}

private struct AppIconGrid: View {
    @State private var current = AppIcon.current
    @State private var error: String?

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
            ForEach(AppIcon.pokemon, id: \.self) { id in
                Button { set(id) } label: {
                    IconPreview(pokemonID: id).aspectRatio(1, contentMode: .fit)
                        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.mark, lineWidth: id == current ? 3 : 0) }
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(Pokedex.shared.name(id))
                .accessibilityAddTraits(id == current ? .isSelected : [])
            }
        }
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        }
    }

    private func set(_ id: Int) {
        guard id != current else { return }
        #if os(macOS)
        MacIcon.set(id == AppIcon.standard ? nil : id)
        current = id
        #else
        UIApplication.shared.setAlternateIconName(id == AppIcon.standard ? nil : "AppIcon-\(id)") { err in
            Task { @MainActor in
                if let err { error = err.localizedDescription } else { current = id }
            }
        }
        #endif
    }
}

// MARK: Hunting

struct HuntingSettings: View {
    @AppStorage(HuntMilestone.enabledKey) private var milestones = true
    @AppStorage(RandomShinyGames.storageKey) private var excludedRaw = ""

    var body: some View {
        let excluded = RandomShinyGames.excluded(from: excludedRaw)
        OpenPage(title: "Hunting", types: ["grass", "bug"]) {
            HStack(alignment: .bottom) {
                PageName("Hunting")
                Spacer(minLength: 8)
                Image(systemName: "scope").font(.system(size: 60, weight: .bold)).accessibilityHidden(true)
            }
            .padding(.bottom, 34)
        } content: {
            SettingSwitch("Milestones", isOn: $milestones).padding(.top, 10)
            DexHeading(title: Text("\(CaughtRecord.chanceName) Games in Stats"), count: Game.allCases.count - excluded.count)
            HStack(spacing: 8) {
                all("Include All", off: excluded.isEmpty) { excludedRaw = "" }
                all("Include None", off: excluded.count == Game.allCases.count) { excludedRaw = RandomShinyGames.raw(Set(Game.allCases)) }
            }
            ForEach(Game.byGeneration, id: \.generation) { group in
                VStack(alignment: .leading, spacing: 0) {
                    Text("Generation \(group.generation)").font(.headline).padding(.top, 14).padding(.bottom, 8)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(group.games) { game in
                            MascotTile(game: game, on: !excluded.contains(game)) {
                                excludedRaw = RandomShinyGames.raw(excluded.symmetricDifference([game]))
                            }
                        }
                    }
                }
            }
        } actions: {}
    }

    private func all(_ title: String, off: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, minHeight: 40).background(Color.box(0.12), in: .capsule)
        }
        .buttonStyle(OpenRowStyle()).disabled(off).opacity(off ? 0.5 : 1)
    }
}

// MARK: Backup

struct BackupPage: View {
    @Environment(SyncService.self) private var sync
    @Environment(\.modelContext) private var context
    @Query private var hunts: [Hunt]
    @Query private var records: [CaughtRecord]
    @Query private var plans: [RoutePlan]
    @Query private var profiles: [GameProfile]
    @Query private var wishes: [Wish]
    @Query private var bingoCards: [BingoCard]
    @Query private var huntDays: [HuntDay]
    @Query private var teams: [Team]
    @State private var exportDoc: BackupDocument?
    @State private var showingExport = false
    @State private var showingImport = false
    @State private var message: String?

    var body: some View {
        OpenPage(title: "Backup", types: ["water", "grass"]) {
            HStack(alignment: .bottom) {
                PageName("Backup")
                Spacer(minLength: 8)
                Image(systemName: "externaldrive.fill").font(.system(size: 56, weight: .bold)).accessibilityHidden(true)
            }
            .padding(.bottom, 34)
        } content: {
            HStack(spacing: 8) {
                Button { export() } label: {
                    SettingsTile("Export Backup", "Saves a File", color: Color(red: 0.05, green: 0.4, blue: 0.45)) { Image(systemName: "square.and.arrow.up").font(.title.bold()).frame(height: 40) }
                }
                Button { showingImport = true } label: {
                    SettingsTile("Import Backup", "Opens a File", color: StatsLook.blue) { Image(systemName: "square.and.arrow.down").font(.title.bold()).frame(height: 40) }
                }
            }
            .buttonStyle(OpenRowStyle()).padding(.top, 14)
            DexHeading(title: Text("In the Backup"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                OpenBlock(value: Format.number(records.count), title: "Catches")
                OpenBlock(value: Format.number(hunts.count), title: "Hunts")
                OpenBlock(value: Format.number(profiles.count), title: "Save Files")
                OpenBlock(value: Format.number(plans.count), title: "Route Plans")
                OpenBlock(value: Format.number(wishes.count), title: "Wishes")
                OpenBlock(value: Format.number(bingoCards.count), title: "Bingo Cards")
                if !teams.isEmpty { OpenBlock(value: Format.number(teams.count), title: "Teams") }
            }
        } actions: {}
        .fileExporter(isPresented: $showingExport, document: exportDoc, contentType: .json,
                      defaultFilename: "PokeTracker-\(TestMode.shared.isOn ? "Test-" : "")\(SettingsView.fileDay(Date()))") { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .fileImporter(isPresented: $showingImport, allowedContentTypes: [.json]) { importBackup($0) }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        }
    }

    private func export() {
        do {
            exportDoc = BackupDocument(data: try Backup(hunts: hunts, shinies: records, plans: plans, profiles: profiles,
                                                         wishes: wishes, bingoCards: bingoCards, huntDays: huntDays, teams: teams).data())
            showingExport = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func importBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let added = try Backup.load(Data(contentsOf: url)).restore(into: context)
            // Achievements in the backup were already celebrated.
            _ = Achievements.newlyReached(AchievementPrompts.current(context), defaults: sync.defaults)
            message = added == 0 ? "Nothing new to import." : "Imported \(added) items."
        } catch {
            message = "Import failed: \(error.localizedDescription)"
        }
    }
}

// MARK: Downloads

struct DownloadsPage: View {
    /// Files on this device and in all, per style.
    @State private var have: [SpriteStyle: Int] = [:]
    @State private var totals: [SpriteStyle: Int] = [:]
    @State private var refresh = 0
    @State private var deletingSprites: SpriteStyle?
    @State private var deletingData = false
    @State private var outcome: DataUpdater.Outcome?
    private let sprites = SpriteDownloader.shared
    private let encounters = EncounterStore.shared
    private let data = GameDataStore.shared
    private let updater = DataUpdater.shared
    private let maps = MapStore.shared

    private func missing(_ style: SpriteStyle) -> Bool { have[style, default: 0] < totals[style, default: 0] }

    var body: some View {
        let open = SpriteStyle.allCases.filter(missing)
        OpenPage(title: "Downloads", types: ["fire", "ground"]) {
            HStack(alignment: .bottom) {
                PageName("Downloads")
                Spacer(minLength: 8)
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 56, weight: .bold)).accessibilityHidden(true)
            }
            .padding(.bottom, 34)
        } content: {
            DexHeading(title: Text("Sprites"))
            // Files, so forms that share a sprite count once.
            ForEach(SpriteStyle.allCases) { row($0) }
            if sprites.isRunning {
                button("Stop Download", "stop.fill") { sprites.cancel() }
            } else if !open.isEmpty {
                OpenButton("Download All", systemImage: "arrow.down.circle") { for s in open { sprites.start(style: s) } }.padding(.top, 10)
            }
            gameData
        } actions: {}
        .task(id: sprites.runningStyle) {
            if totals.isEmpty { totals = Dictionary(uniqueKeysWithValues: SpriteStyle.allCases.map { ($0, $0.ownFileCount) }) }
            count()
            while sprites.isRunning, (try? await Task.sleep(for: .seconds(1))) != nil { count() }
        }
        .alert(outcome?.message ?? "", isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } })) {
            Button("OK") { outcome = nil }
        }
    }

    @ViewBuilder private var gameData: some View {
        let loading = encounters.downloadingAll || data.downloadingAll
        let have = encounters.downloadedCount + data.downloadedCount + (maps.isDownloaded ? 1 : 0)
        VStack(alignment: .leading, spacing: 0) {
            DexHeading(title: Text("Game Data")).padding(.top, 12)
            line("Encounters", encounters.downloadedCount, EncounterStore.games.count)
            line("Moves and Items", data.downloadedCount, GameDataStore.allPaths.count)
            line("Maps", maps.isDownloaded ? 1 : 0, 1)
            HStack {
                Text("Data From").font(.headline)
                Spacer()
                Text(Self.date()).foregroundStyle(.secondary)
                Button { Task { outcome = await updater.check() } } label: {
                    Group { if updater.checking { ProgressView() } else { Text("Check Now") } }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                        .frame(width: 104, height: 34).background(Color.box(0.12), in: .capsule)
                }
                .buttonStyle(OpenRowStyle()).disabled(updater.checking)
            }
            .frame(minHeight: 44)
            if loading {
                HStack(spacing: 8) { ProgressView(); Text("Downloading…").font(.headline) }.frame(maxWidth: .infinity, minHeight: 46).padding(.top, 10)
            } else {
                if have < EncounterStore.games.count + GameDataStore.allPaths.count + 1 {
                    OpenButton("Download All", systemImage: "arrow.down.circle") {
                        Task { await maps.load(); await encounters.downloadAll(); await data.downloadAll(); refresh += 1 }
                    }
                    .padding(.top, 10)
                }
                if have > 0 || DexEntryStore.shared.hasFiles || GameTexts.shared.hasFiles { button("Delete Game Data", "trash", red: true) { deletingData = true } }
            }
        }
        .id(refresh)
        .confirmationDialog("Delete all downloaded game data?", isPresented: $deletingData, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { encounters.deleteAll(); data.deleteAll(); maps.deleteAll(); GameTexts.shared.deleteAll(); DexEntryStore.shared.deleteAll(); refresh += 1 }
        }
        .background {
            Color.clear.confirmationDialog("Delete all downloaded \(deletingSprites?.name ?? "") sprites?", isPresented: Binding(
                get: { deletingSprites != nil }, set: { if !$0 { deletingSprites = nil } }
            ), titleVisibility: .visible, presenting: deletingSprites) { style in
                Button("Delete", role: .destructive) { SpriteStore.shared.deleteAll(style: style); count() }
            }
        }
    }

    private func count() { have = Dictionary(uniqueKeysWithValues: SpriteStyle.allCases.map { ($0, SpriteStore.shared.ownDownloadedCount(style: $0)) }) }

    /// A style with its progress, its download and its delete button.
    private func row(_ style: SpriteStyle) -> some View {
        let busy = sprites.runningStyle == style, waits = sprites.waiting.contains(style)
        return HStack(spacing: 8) {
            SpriteView(id: 6, fixedStyle: style).frame(width: 46, height: 46).accessibilityHidden(true)
            line(style.name, have[style, default: 0], totals[style, default: 0])
            if busy || waits {
                round(busy ? "stop.fill" : "clock", busy ? "Stop \(style.name)" : "\(style.name) Waits, Cancel") { sprites.cancel(style) }
            } else if missing(style) {
                round("arrow.down", "Download \(style.name)") { sprites.start(style: style) }
            } else {
                Image(systemName: "checkmark").font(.headline).foregroundStyle(.green).frame(width: 40, height: 40).accessibilityLabel("Downloaded")
            }
            round("trash", "Delete \(style.name)", red: true) { deletingSprites = style }
                .disabled(busy || waits || have[style, default: 0] == 0)
                .opacity(busy || waits || have[style, default: 0] == 0 ? 0.35 : 1)
        }
    }

    private func round(_ symbol: String, _ label: String, red: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.headline).foregroundStyle(red ? .red : Color.ink)
                .frame(width: 40, height: 40).background(Color.box(0.12), in: .circle).contentShape(.circle)
        }
        .buttonStyle(OpenRowStyle()).accessibilityLabel(label)
    }

    private func line(_ title: String, _ have: Int, _ total: Int) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 6)
                Text("\(Format.number(have)) / \(Format.number(total))").font(.subheadline.weight(.semibold).monospacedDigit()).lineLimit(1).fixedSize()
            }
            OpenBar(share: Double(have) / Double(max(total, 1)), color: have >= total ? .green : .gold)
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }

    private func button(_ title: String, _ symbol: String, red: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(role: red ? .destructive : nil, action: action) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(red ? .red : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 46).background(Color.box(0.12), in: .capsule)
        }
        .buttonStyle(OpenRowStyle()).padding(.top, 10)
    }

    /// "22 Dec 2026"
    static func date(_ files: DataFiles = .shared) -> String {
        (try? Date(files.active.date, strategy: .iso8601.year().month().day())).map {
            $0.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
        } ?? files.active.date
    }
}
