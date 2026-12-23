import SwiftData
import SwiftUI

/// Filling boxes by tapping: what is marked so far. Nothing is saved until the user confirms.
struct BoxFill: Equatable {
    var active = false
    /// Pokémon ids in the collection, national dex numbers in a profile.
    var marked: Set<Int> = []

    mutating func toggle(_ id: Int) {
        if marked.remove(id) == nil { marked.insert(id) }
    }

    /// Marks all of a box's open places, or clears them when all are marked already.
    mutating func toggleAll(_ ids: [Int]) {
        if marked.isSuperset(of: ids) { marked.subtract(ids) } else { marked.formUnion(ids) }
    }

    /// Adds one catch per Pokémon. `date` nil = no date. Pokémon in `existing` are skipped. Returns how many were added.
    @MainActor @discardableResult
    static func add(_ pokemonIDs: [Int], isShiny: Bool, game: Game, date: Date?, profile: GameProfile? = nil,
                    existing: Set<Int>, in context: ModelContext) -> Int {
        let new = pokemonIDs.filter { !existing.contains($0) }
        var records: [CaughtRecord] = []
        for id in new {
            let record = CaughtRecord(pokemonID: id, isShiny: isShiny, game: game, method: nil)
            record.take(slot: id)
            record.foundByChance = isShiny
            record.profileID = profile?.id
            if let date { record.date = date } else { record.dateUnknown = true }
            context.insert(record)
            records.append(record)
        }
        let registered = profile?.registered
        if let profile {
            let species = Set(new.compactMap { Pokedex.shared.entry($0)?.dex })
            if !species.isDisjoint(with: profile.registered) {
                profile.registered = profile.registered.filter { !species.contains($0) }
            }
        }
        try? context.save()
        CatchActions.offerUndo(records, in: context) {
            if let profile, let registered { profile.registered = registered }
        }
        return new.count
    }
}

/// The bar at the bottom while filling boxes, and the sheet that saves.
struct BoxFillControls: ViewModifier {
    @Binding var fill: BoxFill
    let isShiny: Bool
    /// The profile's game; nil asks for one.
    var game: Game?
    let onSave: (Game, Date?) -> Void

    @State private var saving = false
    @State private var confirmingDiscard = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                if fill.active {
                    ToolbarItem(placement: .bottomBar) {
                        Button("Cancel") {
                            if fill.marked.isEmpty { fill = BoxFill() } else { confirmingDiscard = true }
                        }
                        .confirmationDialog("Discard \(fill.marked.count) marked Pokémon?", isPresented: $confirmingDiscard,
                                            titleVisibility: .visible) {
                            Button("Discard", role: .destructive) { fill = BoxFill() }
                        }
                    }
                    ToolbarItem(placement: .bottomBar) { Spacer() }
                    ToolbarItem(placement: .bottomBar) {
                        Button("Save \(fill.marked.count) Pokémon") { saving = true }
                            .fontWeight(.semibold)
                            .disabled(fill.marked.isEmpty)
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: fill.marked)
            .appSheet(isPresented: $saving) {
                BoxFillSaveView(count: fill.marked.count, isShiny: isShiny, fixedGame: game) { game, date in
                    onSave(game, date)
                    fill = BoxFill()
                }
                .presentationDetents([.medium, .large])
            }
    }
}

private struct BoxFillSaveView: View {
    let count: Int
    let isShiny: Bool
    let fixedGame: Game?
    let onSave: (Game, Date?) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @AppStorage("boxFillNoDate") private var noDate = true
    @State private var game: Game = .scarlet
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                if let fixedGame {
                    LabeledContent("Game") { fixedGame.nameText }
                } else {
                    GamePicker(game: $game)
                }
                Toggle("No Date", isOn: $noDate)
                if !noDate {
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                }
            }
            .themed()
            .pageTitle(isShiny ? "Add \(count) Shiny Pokémon" : "Add \(count) Pokémon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if fixedGame == nil { lastGameRaw = game.rawValue }
                        onSave(fixedGame ?? game, noDate ? nil : date)
                        dismiss()
                    }
                }
            }
            .onAppear { game = Game(rawValue: lastGameRaw) ?? .scarlet }
        }
    }
}

extension View {
    /// How a marked place looks while filling.
    func boxMark(_ on: Bool) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 2)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if on {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .tint)
                    .font(.callout)
                    .padding(2)
            }
        }
    }
}
