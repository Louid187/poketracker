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
            OpenPage(title: "Edit Hunt", types: Pokedex.shared.entry(hunt.pokemonID)?.types ?? ["normal"]) { top } content: {
                Color.clear.frame(height: 14)
                if hunt.isArea { OpenSlots(slots: slots, showsCounts: true) }
                DexHeading(title: Text("Counter"))
                counter
                OpenBonuses(game: hunt.game, method: hunt.method, settings: $hunt.settings)
                DexHeading(title: Text("Method"))
                MethodList(game: hunt.game, settings: hunt.settings, method: $hunt.method)
                DexHeading(title: Text("Notes"))
                TextField("Notes", text: $hunt.notes, prompt: Text("None"), axis: .vertical)
                    .textFieldStyle(.plain).labelsHidden().lineLimit(1...8)
                    .padding(12).background(Color.box(0.09), in: .rect(cornerRadius: 14))
                DexHeading(title: Text("More"))
                more
            } actions: {
                Button("Done") { dismiss() }
            }
            .keyboardDismissable()
        }
    }

    private var top: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Edit Hunt").font(.headline).opacity(0.75)
                if hunt.isArea {
                    TextField("Area Name", text: $hunt.areaName, prompt: Text("Area Name"), axis: .vertical)
                        .textFieldStyle(.plain).font(.largeTitle.bold()).lineLimit(1...2)
                } else {
                    OpenTitle(hunt.title)
                }
                OpenChip { hunt.game.nameText }
            }
            Spacer(minLength: 0)
            SpriteView(id: hunt.pokemonID).frame(width: 118, height: 104)
        }
        .padding(.bottom, 34)
    }

    private var slots: Binding<[AreaSlot]> {
        Binding(get: { hunt.slots }, set: { new in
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
        })
    }

    @ViewBuilder private var counter: some View {
        OpenCount("Encounters", value: $hunt.encounters)
        OpenDuration(title: "Time", seconds: Binding(get: { hunt.elapsed() }, set: { hunt.correctTime($0) }))
        if let label = hunt.chainLabel {
            OpenCount(label, value: Binding(get: { hunt.chain }, set: {
                hunt.settleOdds()
                hunt.chain = $0
            }))
        }
        Stepper(value: $hunt.increment, in: 1...100) { Text("Step: \(hunt.increment)").font(.headline).monospacedDigit() }.openRow()
    }

    @ViewBuilder private var more: some View {
        OpenProfile(game: hunt.game, profileID: $hunt.profileID)
        #if os(iOS)
        Toggle(isOn: widgetBinding(hunt, $widgetHunt, context)) { Text("Show in Widget").font(.headline) }.openRow()
        #endif
        action("Save as Preset", "plus") { savingPreset = true }
            .modifier(PresetNamePrompt(isPresented: $savingPreset, suggested: HuntPreset.suggestedName(game: hunt.game, method: hunt.method)) {
                HuntPreset(name: $0, game: hunt.game, method: hunt.method, settings: hunt.settings)
            })
        // A resumed hunt goes back to Completed without logging its shiny again.
        if let last = records.filter({ $0.huntID == hunt.id && $0.isShiny }).map(\.date).max(), hunt.isActive {
            action("Mark as Completed", "checkmark") {
                hunt.complete(at: last)
                try? context.save()
                dismiss()
            }
        }
        action("Reset Counter", "arrow.counterclockwise") { confirmingReset = true }
            .confirmationDialog("Reset encounters, chain and timer to zero?", isPresented: $confirmingReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive, action: reset)
            }
        action("Delete", "trash") { confirmingDelete = true }
            .foregroundStyle(.red)
            .confirmationDialog("Delete this hunt? Shinies you caught in it stay in your collection.",
                                isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete Hunt", role: .destructive) {
                    Trash.delete([hunt], in: context)
                    dismiss()
                    onDelete()
                }
            }
    }

    private func action(_ title: String, _ symbol: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack {
                Text(title).font(.headline)
                Spacer(minLength: 0)
                Image(systemName: symbol).opacity(0.6).accessibilityHidden(true)
            }
            .openRow()
        }
        .buttonStyle(OpenRowStyle())
    }

    private func reset() {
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
