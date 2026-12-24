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

/// The bar at the bottom while filling boxes: game, date and the button that adds them (0.9.0).
struct BoxFillControls: ViewModifier {
    @Binding var fill: BoxFill
    let isShiny: Bool
    /// The profile's game; nil lets you choose one.
    var game: Game?
    let onSave: (Game, Date?) -> Void

    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @AppStorage("boxFillNoDate") private var noDate = true
    @State private var chosen: Game = .scarlet
    @State private var date = Date()
    @State private var confirmingDiscard = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) { if fill.active { bar } }
            .sensoryFeedback(.selection, trigger: fill.marked)
            .onChange(of: fill.active, initial: true) {
                guard fill.active else { return }
                chosen = Game(rawValue: lastGameRaw) ?? .scarlet
                date = Date()
            }
    }

    private var bar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                if game == nil { games }
                dates
            }
            HStack(spacing: 8) {
                Button { if fill.marked.isEmpty { stop() } else { confirmingDiscard = true } } label: {
                    Image(systemName: "xmark").font(.title3.bold()).frame(width: 54, height: 54).background(Color.box(0.14), in: .circle)
                }
                .accessibilityLabel("Cancel")
                .confirmationDialog("Discard \(fill.marked.count) marked Pokémon?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                    Button("Discard", role: .destructive) { stop() }
                }
                Button {
                    if game == nil { lastGameRaw = chosen.rawValue }
                    onSave(game ?? chosen, noDate ? nil : date)
                    stop()
                } label: {
                    ShinyButton(isShiny ? "Add \(fill.marked.count) Shiny Pokémon" : "Add \(fill.marked.count) Pokémon", systemImage: "checkmark")
                }
                .disabled(fill.marked.isEmpty)
                .opacity(fill.marked.isEmpty ? 0.4 : 1)
            }
            .buttonStyle(OpenRowStyle())
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 6)
        .background { Color.page.ignoresSafeArea() }
        .look(.dark)
    }

    private func stop() { withAnimation(.snappy) { fill = BoxFill() } }

    private var games: some View {
        Menu {
            Picker("Game", selection: $chosen) {
                ForEach(Game.byGeneration, id: \.generation) { group in
                    Section("Generation \(group.generation)") { ForEach(group.games) { Text($0.name).tag($0) } }
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 6) {
                if let id = chosen.mascot { SpriteView(id: id, shiny: false).frame(width: 34, height: 34) }
                Text(chosen.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.footnote.bold())
            }
            .padding(.horizontal, 12).frame(height: 46)
            .background { TypeFill(pokemonID: chosen.mascot ?? 0) }
            .clipShape(.capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Game")
        .accessibilityValue(chosen.name)
    }

    /// No date until it is tapped; the ✕ takes it out again.
    private var dates: some View {
        HStack(spacing: 8) {
            if noDate {
                Button { withAnimation(.snappy) { noDate = false } } label: {
                    Label("No Date", systemImage: "calendar").font(.headline).padding(.horizontal, 16)
                        .frame(maxWidth: game == nil ? nil : .infinity, minHeight: 46).contentShape(.capsule)
                }
            } else {
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date).labelsHidden().padding(.leading, 6)
                if game != nil { Spacer(minLength: 0) }
                Button { withAnimation(.snappy) { noDate = true } } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).padding(.trailing, 12).frame(height: 46).contentShape(.rect)
                }
                .accessibilityLabel("No Date")
            }
        }
        .buttonStyle(OpenRowStyle())
        .fixedSize(horizontal: game == nil, vertical: true)
        .frame(minHeight: 46)
        .background(Color.box(0.14), in: .capsule)
    }
}

/// The top of a page while filling its boxes.
struct BoxFillTop: View {
    let count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Fill Boxes").font(.headline).opacity(0.75)
            OpenTitle("\(count) Marked").contentTransition(.numericText())
        }
        .padding(.bottom, 34)
    }
}

extension View {
    /// How a marked place looks while filling.
    func boxMark(_ on: Bool, radius: CGFloat = 8, color: Color = .accentColor, at corner: Alignment = .bottomTrailing) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: radius).strokeBorder(color, lineWidth: 2)
            }
        }
        .overlay(alignment: corner) {
            if on {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(color == Color.ink ? .black : Color.ink, color)
                    .font(.callout)
                    .padding(2)
            }
        }
    }
}
