import SwiftData
import SwiftUI

/// Creates a game profile; then offers to bring in the global catches from that game.
struct NewProfileView: View {
    var onCreated: (GameProfile) -> Void
    var body: some View { ProfileForm(profile: nil, onCreated: onCreated) }
}

/// A profile's settings, and Delete at the bottom.
struct ProfileEditView: View {
    let profile: GameProfile
    let onDelete: () -> Void
    var body: some View { ProfileForm(profile: profile, onDelete: onDelete) }
}

/// New Profile and Edit Profile: the top shows the save file as it will be (user, 2026-12-24: idea 7 with the games of 8).
private struct ProfileForm: View {
    let profile: GameProfile?
    var onCreated: (GameProfile) -> Void = { _ in }
    var onDelete: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var values = ProfileValues()
    @State private var start = ProfileValues()
    @State private var loaded = false
    @State private var created: GameProfile?
    @State private var confirming = false
    /// How far each goal is.
    @State private var progress: [DexGoal: (done: Int, total: Int)] = [:]

    /// The save file's catches, or those that can come into a new one.
    private var records: [CaughtRecord] {
        if let id = profile?.id { return allRecords.filter { $0.profileID == id } }
        return allRecords.filter { $0.profileID == nil && $0.game == values.game }
    }

    var body: some View {
        let importable = profile == nil ? records : []
        NavigationStack {
            OpenPage(title: profile == nil ? "New Profile" : "Edit Profile", types: values.cover.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]) {
                top
            } content: {
                Color.clear.frame(height: 14)
                if profile == nil {
                    DexHeading(title: Text("Game"))
                    MascotGameTiles(game: $values.game, all: RegionalDexes.shared.games)
                }
                if let region = GameProfile.region(of: values.game) {
                    DexHeading(title: Text("Show As"))
                    HStack(spacing: 8) {
                        showAs(values.game.name, false)
                        showAs(region.name, true)
                    }
                }
                OpenFact(title: "Name") {
                    TextField("Name", text: $values.name, prompt: Text(values.plainName)).openField(width: 190)
                }
                .padding(.top, 8)
                let goals = DexGoal.choices(for: values.game)
                if goals.count > 1 {
                    DexHeading(title: Text("Goal"))
                    VStack(spacing: 8) { ForEach(goals, id: \.self) { goal($0) } }
                }
                DexHeading(title: Text("Trainer"))
                trainer
                if let profile { delete(profile) }
            } actions: {
                if profile != nil { Button("Done") { save() } }
            }
            .modifier(CreateButton(shown: profile == nil) { save() })
            .keyboardDismissable()
            .interactiveDismissDisabled(values != start)
            .sheetButton { CancelButton(changed: values != start, isSymbol: true) { dismiss() } }
            .alert("Add your \(importable.count) catches from \(values.game.name) to this profile?",
                   isPresented: Binding(get: { created != nil }, set: { if !$0 { created = nil } }),
                   presenting: created) { p in
                Button("Add") {
                    importable.forEach { $0.profileID = p.id }
                    try? context.save()
                    finish(p)
                }
                Button("Not Now", role: .cancel) { finish(p) }
            }
            .onAppear(perform: load)
            .onChange(of: values.game) { _, new in
                if !DexGoal.choices(for: new).contains(values.goal) { values.goal = .regional }
                count()
            }
        }
    }

    private var top: some View {
        let done = progress[values.goal]
        return VStack(alignment: .leading, spacing: 10) {
            OpenChip { Label(values.displayName, systemImage: "gamecontroller.fill") }
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if values.displayName != values.game.name { Text(values.game.name).font(.headline).opacity(0.75) }
                    OpenTitle(values.goal.title(in: values.game))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(done?.done ?? 0)").font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText())
                        Text("of \(done?.total ?? 0)").font(.title3.bold()).opacity(0.75)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 8)
                if let cover = values.cover { SpriteView(id: cover, shiny: false).frame(width: 140, height: 124).accessibilityHidden(true) }
            }
            HStack(spacing: 8) {
                NavigationLink {
                    PokemonPickerView(selection: Binding(get: { values.cover }, set: { values.ownCover = $0 }))
                } label: {
                    OpenChip { Label("Change Pokémon", systemImage: "magnifyingglass") }
                }
                if values.ownCover != nil {
                    Button { withAnimation(.snappy) { values.ownCover = nil } } label: {
                        OpenChip { Label("Reset", systemImage: "arrow.uturn.backward") }
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 34)
    }

    private func showAs(_ name: String, _ region: Bool) -> some View {
        let on = values.asRegion == region
        let id = GameProfile.usualCover(values.game, asRegion: region)
        return Button { withAnimation(.snappy) { values.asRegion = region } } label: {
            HStack(spacing: 6) {
                if let id { SpriteView(id: id, shiny: false).frame(width: 56, height: 50) }
                Text(name).font(.headline).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.ink.opacity(on ? 1 : 0.75))
            .padding(8).frame(maxHeight: .infinity)
            .background { TypeFill(pokemonID: id ?? 0).opacity(on ? 1 : 0.35) }
            .clipShape(.rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.mark, lineWidth: on ? 2 : 0) }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func goal(_ g: DexGoal) -> some View {
        let on = values.goal == g, p = progress[g]
        return Button { withAnimation(.snappy) { values.goal = g } } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                        .accessibilityHidden(true)
                    Text(g.name(in: values.game)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    if let p { Text("\(p.done) / \(p.total)").monospacedDigit() }
                }
                .font(.headline)
                OpenBar(share: p.map { Double($0.done) / Double(max($0.total, 1)) } ?? 0, color: on ? .green : Color.ink.opacity(0.5), height: 6)
            }
            .padding(12)
            .background(on ? Color.box(0.15) : .box(0.06), in: .rect(cornerRadius: 16))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var trainer: some View {
        OpenFact(title: "OT") {
            TextField("OT", text: Binding(get: { values.trainer.name ?? "" }, set: { values.trainer.name = $0.isEmpty ? nil : $0 }), prompt: Text("–"))
                .autocorrectionDisabled().openField(width: 190)
        }
        OpenFact(title: "ID No.") {
            TextField("ID No.", text: Binding(get: { values.trainer.id ?? "" }, set: { values.trainer.id = TrainerInfo.cleanID($0) }), prompt: Text("–"))
                .keyboardType(.numberPad).openField(width: 190)
        }
        OpenFact(title: "Language") {
            Picker("Language", selection: $values.trainer.language) {
                Text("None").tag(String?.none)
                ForEach(TrainerInfo.languages, id: \.id) { Text($0.name).tag(Optional($0.id)) }
            }
            .labelsHidden()
        }
    }

    private func delete(_ profile: GameProfile) -> some View {
        Button { confirming = true } label: {
            OpenFact(title: "Delete") { Image(systemName: "trash") }.foregroundStyle(.red)
        }
        .buttonStyle(OpenRowStyle())
        .padding(.top, 14)
        .confirmationDialog("Delete \(profile.displayName)? Its Pokémon stay in your collection.",
                            isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete Profile", role: .destructive) {
                dismiss()
                onDelete()
                ProfileActions.delete(profile, in: context)
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let profile {
            values = ProfileValues(profile)
        } else {
            let last = Game(rawValue: lastGameRaw) ?? .scarlet
            values.game = RegionalDexes.shared.dex(for: last) != nil ? last : .scarlet
        }
        start = values
        count()
    }

    private func count() {
        let records = records
        progress = Dictionary(uniqueKeysWithValues: DexGoal.choices(for: values.game).compactMap { g in
            DexGoals.shared.dex(for: values.game, goal: g).map {
                let p = ProfileProgress(dex: $0, records: records, manual: profile?.registered ?? [])
                return (g, (p.done, p.total))
            }
        })
    }

    private func save() {
        if let profile {
            values.apply(to: profile)
            try? context.save()
            dismiss()
        } else {
            let p = GameProfile(game: values.game, name: "")
            values.apply(to: p)
            let importable = !records.isEmpty
            context.insert(p)
            try? context.save()
            if importable { created = p } else { finish(p) }
        }
    }

    private func finish(_ p: GameProfile) {
        onCreated(p)
        dismiss()
    }
}

/// What the form changes.
struct ProfileValues: Equatable {
    var game = Game.scarlet
    var name = ""
    var goal = DexGoal.regional
    var asRegion = false
    /// nil = the usual one of the game or region.
    var ownCover: Int?
    var trainer = TrainerInfo()

    init() {}

    init(_ p: GameProfile) {
        game = p.game; name = p.name; goal = p.goal; asRegion = p.region != nil; ownCover = p.ownCover; trainer = p.trainer
    }

    var plainName: String { (asRegion ? GameProfile.region(of: game)?.name : nil) ?? game.name }
    var displayName: String {
        let own = name.trimmingCharacters(in: .whitespaces)
        return own.isEmpty ? plainName : own
    }
    var cover: Int? { ownCover ?? GameProfile.usualCover(game, asRegion: asRegion) }

    /// Fields never used stay out of the backup and sync.
    func apply(to p: GameProfile) {
        p.name = name.trimmingCharacters(in: .whitespaces)
        p.goal = goal
        if asRegion != (p.region != nil) { p.asRegionRaw = asRegion }
        if ownCover != p.ownCover { p.coverRaw = ownCover ?? 0 }
        if trainer != p.trainer { p.trainer = trainer }
    }
}

extension DexGoal {
    /// The Dex's name, or the goal's.
    func title(in game: Game) -> String {
        guard self == .regional, let dex = RegionalDexes.shared.dex(for: game), dex.sections.count == 1 else { return name(in: game) }
        return "\(dex.name) Dex"
    }
}

/// Done at the bottom of a new profile, as in New Hunt.
private struct CreateButton: ViewModifier {
    let shown: Bool
    let action: () -> Void
    func body(content: Content) -> some View {
        if shown {
            content.bottomButton { Button(action: action) { ShinyButton("Done", systemImage: "checkmark") } }
        } else {
            content
        }
    }
}

/// Three games to tap with their box art, and a menu with all that have a Dex.
/// Up to three games with their box-art Pokémon, and a menu with all of them.
struct MascotGameTiles: View {
    @Binding var game: Game
    let all: [Game]
    @Query(sort: \Hunt.startedAt, order: .reverse) private var hunts: [Hunt]
    @State private var shown: [Game] = []

    var body: some View {
        HStack(spacing: 8) {
            ForEach(shown) { g in
                Button { withAnimation(.snappy) { game = g } } label: {
                    VStack(spacing: 2) {
                        if let id = g.mascot { SpriteView(id: id, shiny: false).frame(height: 56) }
                        Text(g.name).font(.subheadline.bold()).multilineTextAlignment(.center)
                            .lineLimit(g.name.contains(" ") ? 2 : 1).minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(Color.ink.opacity(g == game ? 1 : 0.75))
                    .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { TypeFill(pokemonID: g.mascot ?? 0).opacity(g == game ? 1 : 0.35) }
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.mark, lineWidth: g == game ? 2 : 0) }
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityAddTraits(g == game ? .isSelected : [])
            }
            Menu {
                Picker("Game", selection: $game) {
                    ForEach(Game.byGeneration, id: \.generation) { group in
                        let games = group.games.filter(all.contains)
                        if !games.isEmpty { Section("Generation \(group.generation)") { ForEach(games) { Text($0.name).tag($0) } } }
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.ink).frame(width: 44).frame(maxHeight: .infinity)
                    .background(Color.box(0.07), in: .rect(cornerRadius: 16)).contentShape(.rect)
            }
            .buttonStyle(.plain).menuIndicator(.hidden)
            .accessibilityLabel("All Games")
        }
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: game, initial: true) { _, g in
            if !shown.contains(g) { shown = GameTiles.quick(g, last: (shown.isEmpty ? hunts.map(\.game) : shown).filter(all.contains)) }
        }
    }
}
