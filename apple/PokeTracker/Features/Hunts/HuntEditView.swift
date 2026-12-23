import SwiftData
import SwiftUI

/// Edit a hunt's counts, step, bonuses and notes, or delete it.
struct HuntEditView: View {
    @Bindable var hunt: Hunt
    var onDelete: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    @State private var confirmingReset = false
    @Query private var records: [CaughtRecord]
    @State private var savingPreset = false
    #if os(iOS)
    @AppStorage(WidgetChoice.key) private var widgetHunt = ""
    #endif

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Game") { hunt.game.nameText }
                    ProfilePicker(game: hunt.game, profileID: $hunt.profileID)
                    Picker("Method", selection: $hunt.method) {
                        ForEach(hunt.game.methods) { Text($0.name(in: hunt.game)).tag($0) }
                    }
                }
                if hunt.isArea {
                    Section {
                        TextField("Area Name", text: $hunt.areaName)
                    }
                    AreaSlotsEditor(slots: Binding(
                        get: { hunt.slots },
                        set: { new in
                            // Count edits move the hunt total; other edits (stars, rates, add, remove) don't.
                            let old = hunt.slots
                            for slot in new {
                                if let before = old.first(where: { $0.pokemonID == slot.pokemonID }), before.count != slot.count {
                                    hunt.setCount(slot.count, for: slot.pokemonID)
                                }
                            }
                            var merged = new
                            for i in merged.indices {
                                merged[i].count = hunt.slots.first(where: { $0.pokemonID == merged[i].pokemonID })?.count ?? merged[i].count
                            }
                            hunt.slots = merged
                        }), showCounts: true)
                }
                Section("Counter") {
                    numberField("Encounters", value: $hunt.encounters)
                    DurationField(title: "Time", seconds: Binding(
                        get: { hunt.elapsed() }, set: { hunt.correctTime($0) }
                    ))
                    if let label = hunt.chainLabel {
                        numberField(label, value: Binding(get: { hunt.chain }, set: {
                            hunt.settleOdds()
                            hunt.chain = $0
                        }))
                    }
                    Stepper("Step: \(hunt.increment)", value: $hunt.increment, in: 1...100)
                }
                HuntSettingsEditor(game: hunt.game, method: hunt.method, settings: $hunt.settings)
                Section("Notes") {
                    TextField("Notes", text: $hunt.notes, axis: .vertical)
                }
                Section {
                    #if os(iOS)
                    Toggle("Show in Widget", isOn: widgetBinding(hunt, $widgetHunt, context))
                    #endif
                    Button("Save as Preset") { savingPreset = true }
                        .modifier(PresetNamePrompt(isPresented: $savingPreset, suggested: HuntPreset.suggestedName(game: hunt.game, method: hunt.method)) {
                            HuntPreset(name: $0, game: hunt.game, method: hunt.method, settings: hunt.settings)
                        })
                }
                Section {
                    // A resumed hunt goes back to Completed without logging its shiny again.
                    if let last = records.filter({ $0.huntID == hunt.id && $0.isShiny }).map(\.date).max(), hunt.isActive {
                        Button("Mark as Completed") {
                            hunt.complete(at: last)
                            try? context.save()
                            dismiss()
                        }
                    }
                    Button("Reset Counter") { confirmingReset = true }
                        .confirmationDialog("Reset encounters, chain and timer to zero?", isPresented: $confirmingReset,
                                            titleVisibility: .visible) {
                            Button("Reset", role: .destructive) {
                                hunt.encounters = 0
                                hunt.phaseStartEncounters = 0
                                hunt.chain = 0
                                hunt.elapsedSeconds = 0
                                hunt.timerStartedAt = nil
                                hunt.lastShinyElapsed = 0
                                var slots = hunt.slots
                                for i in slots.indices { slots[i].count = 0 }
                                if hunt.isArea { hunt.slots = slots }
                            }
                        }
                }
                Section {
                    Button("Delete", role: .destructive) { confirmingDelete = true }
                        .confirmationDialog("Delete this hunt? Shinies you caught in it stay in your collection.",
                                            isPresented: $confirmingDelete, titleVisibility: .visible) {
                            Button("Delete Hunt", role: .destructive) {
                                Trash.delete([hunt], in: context)
                                dismiss()
                                onDelete()
                            }
                        }
                }
            }
            .keyboardDismissable()
            .themed()
            .pageTitle("Edit Hunt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func numberField(_ title: String, value: Binding<Int>) -> some View {
        LabeledContent(title) {
            CountField(title: title, value: value)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
    }
}
