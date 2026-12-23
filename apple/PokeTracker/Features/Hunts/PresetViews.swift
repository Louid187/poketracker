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

/// The saved presets. In New Hunt a tap fills one in; on its own a tap edits it.
struct PresetListView: View {
    var apply: ((HuntPreset) -> Void)?
    @AppStorage(HuntPreset.key) private var presetsRaw = ""
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @Environment(\.dismiss) private var dismiss
    @State private var editing: HuntPreset?

    var body: some View {
        let presets = HuntPreset.list(presetsRaw)
        List(presets) { p in
            Button {
                if let apply {
                    apply(p)
                    dismiss()
                } else {
                    editing = p
                }
            } label: {
                HStack(spacing: 12) {
                    GameImage(game: p.game).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.headline).foregroundStyle(Color.primary)
                        Text("\(p.game.nameText) · \(p.method.name(in: p.game))")
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            .rowButton()
            .swipeActions { actions(p) }
            .contextMenu { actions(p) }
        }
        .themed()
        .overlay { if presets.isEmpty { ContentUnavailableView("No Presets", systemImage: "square.stack") } }
        .pageTitle("Presets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    let game = Game(rawValue: lastGameRaw) ?? .scarlet
                    editing = HuntPreset(name: "", game: game, method: game.methods[0], settings: HuntSettings())
                } label: {
                    Label("New Preset", systemImage: "plus")
                }
            }
        }
        .appSheet(item: $editing) { PresetEditView(preset: $0) }
    }

    @ViewBuilder private func actions(_ p: HuntPreset) -> some View {
        Button("Delete", systemImage: "trash", role: .destructive) { presetsRaw = HuntPreset.removing(p.id, from: presetsRaw) }
        Button("Edit", systemImage: "pencil") { editing = p }
    }
}

/// Everything a preset keeps; a new one is added to the list.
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

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField(suggested, text: $preset.name).labelsHidden()
                }
                Section {
                    GamePicker(game: $preset.game)
                    Picker("Method", selection: $preset.method) {
                        ForEach(preset.game.methods) { Text($0.name(in: preset.game)).tag($0) }
                    }
                }
                HuntSettingsEditor(game: preset.game, method: preset.method, settings: $preset.settings)
                if HuntPreset.list(presetsRaw).contains(where: { $0.id == preset.id }) {
                    Section {
                        Button("Delete", role: .destructive) { confirmingDelete = true }
                            .confirmationDialog("Delete this preset? Hunts started from it stay.", isPresented: $confirmingDelete,
                                                titleVisibility: .visible) {
                                Button("Delete Preset", role: .destructive) {
                                    presetsRaw = HuntPreset.removing(preset.id, from: presetsRaw)
                                    dismiss()
                                }
                            }
                    }
                }
            }
            .keyboardDismissable()
            .themed()
            .pageTitle(original.name.isEmpty ? "New Preset" : "Edit Preset")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(changed)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton(changed: changed) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        let name = preset.name.trimmingCharacters(in: .whitespaces)
                        var saved = preset
                        saved.name = name.isEmpty ? suggested : name
                        presetsRaw = HuntPreset.saving(saved, in: presetsRaw)
                        dismiss()
                    }
                }
            }
            .onChange(of: preset.game) { _, game in
                if !game.methods.contains(preset.method) { preset.method = game.methods[0] }
                if !game.hasShinyCharm { preset.settings.shinyCharm = false }
            }
        }
    }
}
