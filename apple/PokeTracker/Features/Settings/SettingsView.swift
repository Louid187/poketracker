import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(SyncService.self) private var sync
    @AppStorage(UpdateCheck.enabledKey) private var checkForUpdates = true
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var hunts: [Hunt]
    @Query private var records: [CaughtRecord]
    @Query private var plans: [RoutePlan]
    @Query private var profiles: [GameProfile]
    @Query private var wishes: [Wish]
    @Query private var bingoCards: [BingoCard]

    @State private var exportDoc: BackupDocument?
    @State private var showingExport = false
    @State private var showingImport = false
    @State private var message: String?
    @AppStorage(HuntMilestone.enabledKey) private var milestones = true
    @Query private var huntDays: [HuntDay]
    @Query private var trash: [TrashItem]
    @Query(filter: #Predicate<SyncMeta> { $0.pending != nil }) private var conflicts: [SyncMeta]
    @AppStorage(EventReminder.key) private var eventReminders = false
    @AppStorage(GameLogos.enabledKey) private var gameLogos = true
    #if os(macOS)
    @AppStorage(MacSettings.menuBarKey, store: .standard) private var menuBar = true
    #endif
    @AppStorage(HuntTheme.storageKey) private var huntTheme = HuntTheme.standard.rawValue

    @AppStorage(AppTheme.storageKey) private var appTheme = AppTheme.standard.rawValue


    /// A theme's row: a filled dot in its colour, or a half dot for the ones that follow something.
    private func themeLabel(_ name: String, _ color: Color?) -> some View {
        Label {
            Text(name)
        } icon: {
            Image(systemName: color == nil ? "circle.lefthalf.filled" : "circle.fill")
                .foregroundStyle(color ?? .secondary)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                SpriteSettingsSection()
                EncounterDataSection()
                Section("Names and Pictures") {
                    Picker("Pokémon Names", selection: Binding(get: { PokemonNames.shared.code }, set: { PokemonNames.shared.code = $0 })) {
                        Text("English").tag(PokemonNames.english)
                        ForEach(PokemonNames.shared.languages, id: \.code) { Text($0.name).tag($0.code) }
                    }
                    Toggle("Game Logos", isOn: $gameLogos)
                }
                Section("Theme") {
                    Picker("App", selection: $appTheme) {
                        ForEach(AppTheme.allCases) { t in
                            themeLabel(t.name, HuntTheme(rawValue: t.rawValue)?.fixedColor).tag(t.rawValue)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    Picker("Hunt Screen", selection: $huntTheme) {
                        ForEach(HuntTheme.allCases) { t in themeLabel(t.name, t.fixedColor).tag(t.rawValue) }
                    }
                    .pickerStyle(.navigationLink)
                }
                Section("Hunt Screen") {
                    Toggle("Milestones", isOn: $milestones)
                }
                Section("Events") {
                    Toggle("Remind Me Before They End", isOn: $eventReminders)
                        .onChange(of: eventReminders) { _, on in
                            guard on else { return }
                            Task {
                                guard await !EventReminder.allow() else { return }
                                eventReminders = false
                                message = "Allow notifications for PokeTracker in your device's settings first."
                            }
                        }
                }
                #if os(macOS)
                Section("Mac") {
                    Toggle("Menu Bar Counter", isOn: $menuBar)
                }
                #endif
                Section("Stats") {
                    NavigationLink {
                        RandomShinyGamesView()
                    } label: {
                        Label("\(CaughtRecord.chanceName) Games", systemImage: "sparkles")
                    }
                }
                Section {
                    NavigationLink {
                        AppIconPicker()
                    } label: {
                        Label("App Icon", systemImage: "app.badge")
                    }
                }
                Section {
                    NavigationLink { SyncSettings() } label: {
                        Label("Sync", systemImage: "arrow.triangle.2.circlepath").badge(conflicts.count)
                    }
                }
                Section {
                    NavigationLink { TrashView() } label: {
                        LabeledContent { Text(Format.number(trash.count)) } label: { Label("Trash", systemImage: "trash") }
                    }
                }
                Section("Backup") {
                    Button("Export Backup", systemImage: "square.and.arrow.up") { export() }
                    Button("Import Backup", systemImage: "square.and.arrow.down") { showingImport = true }
                }
                TestModeSection(sync: sync) { dismiss() }
                Section("About") {
                    LabeledContent("Version", value: Self.version)
                    Toggle("Check for Updates", isOn: $checkForUpdates)
                    LabeledContent("Sprites", value: "PokeAPI")
                }
            }
            .themed()
            .pageTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .fileExporter(isPresented: $showingExport, document: exportDoc, contentType: .json,
                          defaultFilename: "PokeTracker-\(TestMode.shared.isOn ? "Test-" : "")\(Self.fileDay(Date()))") { result in
                if case .failure(let error) = result { message = error.localizedDescription }
            }
            .fileImporter(isPresented: $showingImport, allowedContentTypes: [.json]) { result in
                importBackup(result)
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            }
        }
        .onAppear { sync.settingsVisible = true }
        .onDisappear { sync.settingsVisible = false }
        .modifier(PairPrompt(sync: sync, settings: true))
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

    private func export() {
        do {
            exportDoc = BackupDocument(data: try Backup(hunts: hunts, shinies: records, plans: plans, profiles: profiles,
                                                         wishes: wishes, bingoCards: bingoCards, huntDays: huntDays).data())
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

/// Sprite style and offline download.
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

struct RandomShinyGamesView: View {
    @AppStorage(RandomShinyGames.storageKey) private var excludedRaw = ""

    var body: some View {
        let excluded = RandomShinyGames.excluded(from: excludedRaw)
        List {
            Section {
                Button("Include All") { excludedRaw = "" }
                    .disabled(excluded.isEmpty)
                Button("Include None") { excludedRaw = RandomShinyGames.raw(Set(Game.allCases)) }
                    .disabled(excluded.count == Game.allCases.count)
            }
            ForEach(Game.byGeneration, id: \.generation) { group in
                Section("Generation \(group.generation)") {
                    ForEach(group.games, id: \.self) { game in
                        Button {
                            var set = excluded
                            if set.contains(game) { set.remove(game) } else { set.insert(game) }
                            excludedRaw = RandomShinyGames.raw(set)
                        } label: {
                            HStack {
                                game.nameText
                                Spacer()
                                if !excluded.contains(game) {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }
            }
        }
        .themed()
        .pageTitle("\(CaughtRecord.chanceName) Games")
    }
}

struct SpriteSettingsSection: View {
    @AppStorage(SpriteStyle.storageKey) private var styleRaw = SpriteStyle.home.rawValue
    @State private var downloader = SpriteDownloader.shared
    @State private var downloaded = 0
    @State private var confirmingDelete = false

    private var style: SpriteStyle { SpriteStyle(rawValue: styleRaw) ?? .home }
    /// Files, so forms that share a sprite count once.
    private var total: Int { Set(FormList.shared.allSlots.map { FormList.shared.sprite($0, style: style).file }).count * 2 }

    var body: some View {
        Section("Sprites") {
            Picker("Style", selection: $styleRaw) {
                ForEach(SpriteStyle.allCases) { Text($0.name).tag($0.rawValue) }
            }
            .disabled(downloader.isRunning)
            if let running = downloader.runningStyle {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: Double(downloader.done), total: Double(max(downloader.total, 1)))
                    Text("\(running.name): \(Format.number(downloader.done)) / \(Format.number(downloader.total))")
                        .font(.subheadline.monospacedDigit())
                }
                Button("Stop Download", role: .cancel) { downloader.cancel() }
            } else {
                LabeledContent("Downloaded", value: "\(Format.number(downloaded)) / \(Format.number(total))")
                if downloaded < total {
                    Button("Download All", systemImage: "arrow.down.circle") { downloader.start(style: style) }
                }
                if downloaded > 0 {
                    Button("Delete Downloaded Sprites", role: .destructive) { confirmingDelete = true }
                }
            }
        }
        .task(id: "\(styleRaw)-\(downloader.isRunning)") { refresh() }
        .confirmationDialog("Delete all downloaded \(style.name) sprites?", isPresented: $confirmingDelete,
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                SpriteStore.shared.deleteAll(style: style)
                refresh()
            }
        }
    }

    private func refresh() { downloaded = SpriteStore.shared.downloadedCount(style: style) }
}

/// Encounters, moves and item places for the Dex (downloaded per game from the repo).
struct EncounterDataSection: View {
    private let store = EncounterStore.shared
    private let data = GameDataStore.shared
    @State private var confirmingDelete = false
    @State private var refresh = 0
    @State private var outcome: DataUpdater.Outcome?
    private let updater = DataUpdater.shared

    /// "22 Dec 2026"
    static func date(_ files: DataFiles = .shared) -> String {
        (try? Date(files.active.date, strategy: .iso8601.year().month().day())).map {
            $0.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
        } ?? files.active.date
    }

    var body: some View {
        let count = store.downloadedCount + data.downloadedCount
        let total = EncounterStore.games.count + GameDataStore.allPaths.count
        let downloading = store.downloadingAll || data.downloadingAll
        Section("Game Data") {
            LabeledContent("Data From", value: Self.date())
            if updater.checking {
                HStack { ProgressView(); Text("Checking…") }
            } else {
                Button("Check Now", systemImage: "arrow.clockwise") { Task { outcome = await updater.check() } }
            }
            LabeledContent("Encounters", value: "\(store.downloadedCount) / \(EncounterStore.games.count)")
            LabeledContent("Moves and Items", value: "\(data.downloadedCount) / \(GameDataStore.allPaths.count)")
            if downloading {
                HStack { ProgressView(); Text("Downloading…") }
            } else if count < total {
                Button("Download All", systemImage: "arrow.down.circle") {
                    Task { await store.downloadAll(); await data.downloadAll(); refresh += 1 }
                }
            }
            if count > 0 && !downloading {
                Button("Delete Game Data", role: .destructive) { confirmingDelete = true }
            }
        }
        .id(refresh)
        .alert(outcome?.message ?? "", isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } })) {
            Button("OK") { outcome = nil }
        }
        .confirmationDialog("Delete all downloaded game data?", isPresented: $confirmingDelete,
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) { store.deleteAll(); data.deleteAll(); refresh += 1 }
        }
    }
}

/// Alternate app icons bundled in the asset catalog (AppIcon-<pokemon id>).
struct AppIconPicker: View {
    static let iconPokemon = [130, 6, 25, 94, 133, 149, 150, 151, 197, 249, 384, 445, 448, 658, 700, 1007, 1008]
    /// The primary icon (shiny Gyarados).
    static let defaultPokemon = 130

    #if os(macOS)
    @State private var current: String? = MacIcon.current.map { "AppIcon-\($0)" }
    #else
    @State private var current: String? = UIApplication.shared.alternateIconName
    #endif
    @State private var error: String?

    private let columns = [GridItem(.adaptive(minimum: 90), spacing: 16)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(Self.iconPokemon, id: \.self) { id in
                    let name = id == Self.defaultPokemon ? nil : "AppIcon-\(id)"
                    Button { set(name, id) } label: {
                        VStack(spacing: 6) {
                            IconPreview(pokemonID: id)
                                .frame(width: 80, height: 80)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18)
                                        .stroke(current == name ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3)
                                }
                            Text(Pokedex.shared.name(id))
                                .font(.caption)
                                .lineLimit(1)
                                .foregroundStyle(.primary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .themed()
        .pageTitle("App Icon")
        .navigationBarTitleDisplayMode(.inline)
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        }
    }

    private func set(_ name: String?, _ id: Int) {
        guard name != current else { return }
        #if os(macOS)
        MacIcon.set(name == nil ? nil : id)
        current = name
        #else
        UIApplication.shared.setAlternateIconName(name) { err in
            Task { @MainActor in
                if let err { error = err.localizedDescription } else { current = name }
            }
        }
        #endif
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
