import SwiftUI

/// Asks for a name and saves the preset.
struct PresetNamePrompt: ViewModifier {
    @Binding var isPresented: Bool
    let suggested: String
    let make: (String) -> HuntPreset
    @AppStorage(HuntPreset.key) private var presetsRaw = ""
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { if isPresented { name = suggested } }
            .alert("Save as Preset", isPresented: $isPresented) {
                TextField("Name", text: $name)
                Button("Save") {
                    let trimmed = name.trimmingCharacters(in: .whitespaces)
                    presetsRaw = HuntPreset.saving(make(trimmed.isEmpty ? suggested : trimmed), in: presetsRaw)
                }
                Button("Cancel", role: .cancel) {}
            }
    }
}

/// The saved presets, as cards or tiles in their games' colors. In New Hunt a tap fills one in; on its own a tap edits it.
struct PresetListView: View {
    var apply: ((HuntPreset) -> Void)?
    /// Closes the sheet it's in.
    var done: (() -> Void)?
    @AppStorage(HuntPreset.key) private var presetsRaw = ""
    @AppStorage("presetTiles") private var tiles = false
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @Environment(\.dismiss) private var dismiss
    @State private var editing: HuntPreset?

    var body: some View {
        let presets = HuntPreset.list(presetsRaw)
        let mascot = (presets.first?.game ?? lastGame).mascot
        OpenPage(title: "Presets", types: mascot.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    OpenTitle("Presets")
                    if !presets.isEmpty {
                        HStack(spacing: 10) {
                            OpenChip { Text("\(presets.count) saved") }
                            TilesButton(tiles: $tiles.animation(.snappy))
                        }
                    }
                }
                Spacer(minLength: 0)
                if let mascot { SpriteView(id: mascot).frame(width: 118, height: 104) }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            if presets.isEmpty {
                ContentUnavailableView("No Presets", systemImage: "square.stack").padding(.top, 40)
            } else if tiles {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(presets) { p in button(p) { PresetTile(preset: p) } }
                }
            } else {
                VStack(spacing: 10) { ForEach(presets) { p in button(p) { PresetCard(preset: p) } } }
            }
        } actions: {
            if let done { Button("Done", action: done) }
            Button("New Preset", systemImage: "plus") {
                editing = HuntPreset(name: "", game: lastGame, method: lastGame.methods[0], settings: HuntSettings())
            }
        }
        .appSheet(item: $editing) { PresetEditView(preset: $0) }
    }

    private var lastGame: Game { Game(rawValue: lastGameRaw) ?? .scarlet }

    private func button(_ p: HuntPreset, @ViewBuilder label: () -> some View) -> some View {
        Button {
            if let apply {
                apply(p)
                dismiss()
            } else {
                editing = p
            }
        } label: { label() }
        .buttonStyle(OpenRowStyle())
        #if os(iOS)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 18))
        #endif
        .contextMenu {
            Button("Edit", systemImage: "pencil") { editing = p }
            Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { presetsRaw = HuntPreset.removing(p.id, from: presetsRaw) } }
        }
        .accessibilityElement(children: .combine)
    }
}

struct PresetCard: View {
    let preset: HuntPreset
    /// In New Hunt: a tap shows its settings.
    var folded = false

    var body: some View {
        let game = preset.game, row = preset.odds
        HStack(spacing: 12) {
            GameImage(game: game).frame(width: 66, height: 66)
            VStack(alignment: .leading, spacing: 3) {
                Text(preset.name).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.75)
                game.nameText.font(.subheadline.bold())
                Text(([preset.method.name(in: game)] + preset.bonusNames).joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(row.start.label).font(.title3.bold())
                if let best = row.best { Text("to \(best.label)").font(.caption).foregroundStyle(.secondary) }
            }
            .monospacedDigit().fixedSize()
            if folded { Image(systemName: "chevron.down").font(.subheadline.bold()).foregroundStyle(.secondary) }
        }
        .multilineTextAlignment(.leading)
        .padding(10).background(Color.wash(game.color, 0.22), in: .rect(cornerRadius: 18))
    }
}

private struct PresetTile: View {
    let preset: HuntPreset

    var body: some View {
        let game = preset.game, row = preset.odds
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(row.start.label).font(.system(size: 26, weight: .heavy, design: .rounded))
                    if let best = row.best { Text("to \(best.label)").font(.caption.bold()).opacity(0.8) }
                }
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                GameImage(game: game).frame(width: 46, height: 46)
            }
            .frame(height: 50)
            Text(preset.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7).frame(height: 24)
            Text(game.name).font(.caption.weight(.semibold)).opacity(0.85).lineLimit(1)
        }
        .foregroundStyle(AppLook.shared.colored ? game.badgeTextColor : .primary)
        .padding(12)
        .background { ColorFill(color: game.badgeColor) }
        .clipShape(.rect(cornerRadius: 18))
    }
}

/// Everything a preset keeps, in the look of New Hunt; a new one is added to the list.
struct PresetEditView: View {
    @State var preset: HuntPreset
    @State private var original: HuntPreset
    @State private var confirmingDelete = false
    @AppStorage(HuntPreset.key) private var presetsRaw = ""
    @Environment(\.dismiss) private var dismiss

    init(preset: HuntPreset) {
        _preset = State(initialValue: preset)
        _original = State(initialValue: preset)
    }

    private var changed: Bool { preset != original }
    private var suggested: String { HuntPreset.suggestedName(game: preset.game, method: preset.method) }
    private var heading: String { original.name.isEmpty ? "New Preset" : "Edit Preset" }

    var body: some View {
        NavigationStack {
            OpenPage(title: heading, types: preset.game.mascot.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]) { top } content: {
                Color.clear.frame(height: 14)
                DexHeading(title: Text("Game"))
                GameTiles(game: $preset.game)
                OpenBonuses(game: preset.game, method: preset.method, settings: $preset.settings)
                DexHeading(title: Text("Method"))
                MethodList(game: preset.game, settings: preset.settings, method: $preset.method)
                if HuntPreset.list(presetsRaw).contains(where: { $0.id == preset.id }) {
                    Button { confirmingDelete = true } label: {
                        OpenFact(title: "Delete") { Image(systemName: "trash") }.foregroundStyle(.red)
                    }
                    .buttonStyle(OpenRowStyle())
                    .padding(.top, 14)
                    .confirmationDialog("Delete this preset? Hunts started from it stay.", isPresented: $confirmingDelete,
                                        titleVisibility: .visible) {
                        Button("Delete Preset", role: .destructive) {
                            presetsRaw = HuntPreset.removing(preset.id, from: presetsRaw)
                            dismiss()
                        }
                    }
                }
            } actions: { EmptyView() }
            .bottomButton {
                Button(action: save) { ShinyButton("Save", systemImage: "checkmark") }
            }
            .keyboardDismissable()
            .interactiveDismissDisabled(changed)
            .sheetButton { CancelButton(changed: changed, isSymbol: true) { dismiss() } }
            .onChange(of: preset.game) { _, game in
                if !game.methods.contains(preset.method) { preset.method = game.methods[0] }
                if !game.hasShinyCharm { preset.settings.shinyCharm = false }
            }
        }
    }

    private var top: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Text(heading).font(.headline).opacity(0.75)
                TextField("Name", text: $preset.name, prompt: Text(verbatim: ""), axis: .vertical)
                    .textFieldStyle(.plain).labelsHidden().font(.largeTitle.bold()).lineLimit(1...2).minimumScaleFactor(0.6)
                    // The system's own is too faint on the colors.
                    .overlay(alignment: .leading) {
                        if preset.name.isEmpty { Text("Name").font(.largeTitle.bold()).opacity(0.55).allowsHitTesting(false).accessibilityHidden(true) }
                    }
            }
            Spacer(minLength: 0)
            GameImage(game: preset.game).frame(width: 118, height: 104)
        }
        .padding(.bottom, 34)
    }

    private func save() {
        // The name can hold several lines while typing.
        let name = preset.name.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        var saved = preset
        saved.name = name.isEmpty ? suggested : name
        presetsRaw = HuntPreset.saving(saved, in: presetsRaw)
        dismiss()
    }
}

extension HuntPreset {
    /// The odds with its bonuses, and those of the longest chain.
    var odds: MethodList.Row {
        MethodList.rows(game: game, settings: settings).first { $0.method == method }
            ?? .init(method: method, start: OddsCalculator.odds(game: game, method: method, settings: settings, chain: 0), best: nil)
    }

    /// The bonuses that are on and count for its game and method.
    var bonusNames: [String] {
        let o = OddsCalculator.options(game: game, method: method), s = settings
        var out: [String] = []
        if game.hasShinyCharm && s.shinyCharm { out.append("Shiny Charm") }
        if o.contains(.lure) && s.lure { out.append("Lure") }
        if o.contains(.diglettBonus) && s.diglettBonus { out.append("Diglett Bonus") }
        if o.contains(.shinyParent) && s.shinyParent { out.append("Shiny Parent") }
        if o.contains(.sparklingPower) && s.sparklingPower > 0 { out.append("Sparkling Power Lv. \(s.sparklingPower)") }
        if o.contains(.researchLevel) && s.researchLevel != .none { out.append("Research: \(s.researchLevel.name)") }
        return out
    }
}
