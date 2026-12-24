import SwiftData
import SwiftUI

/// Mass edit actions that change records (kept apart from the view so they can be tested).
enum MassEdit {
    /// Marks every selected Pokémon caught in `game`: adds a record for those without one and moves
    /// the ones already caught to `game` too, so the game you pick always applies to all of them.
    @discardableResult
    static func markCaught(_ pokemonIDs: Set<Int>, isShiny: Bool, game: Game,
                           existing: [CaughtRecord], slots: FormSlots = FormSlots(), in context: ModelContext) -> [CaughtRecord] {
        let caughtIDs = Set(existing.map(slots.slot))
        let new = pokemonIDs.sorted().filter { !caughtIDs.contains($0) }.map { id in
            let r = CaughtRecord(pokemonID: id, isShiny: isShiny, game: game, method: nil)
            r.take(slot: id)
            r.foundByChance = isShiny
            context.insert(r)
            return r
        }
        move(existing, to: game)
        return new
    }

    /// A save file only holds catches of its game.
    static func move(_ records: [CaughtRecord], to game: Game) {
        for r in records where r.game != game {
            r.profileID = nil
            r.game = game
        }
    }
}

/// What mass edit changes; everything not set stays as it is.
struct MassChange: Equatable {
    /// A value to set, which can be "none".
    enum To<Value: Hashable>: Hashable { case keep, set(Value) }

    /// true also adds a catch for the missing ones, false deletes the catches.
    var caught: Bool?
    var game: Game?
    var ball: To<String?> = .keep
    /// A gender's raw value.
    var gender: To<String?> = .keep
    /// nil = No Date.
    var date: To<Date?> = .keep
    var profileID: To<UUID?> = .keep
    /// A `Location.raw`; nil = same as caught.
    var location: To<String?> = .keep
    var needsEvolution: Bool?
    var addedTags: [String] = []
    var removedTags: Set<String> = []

    var isEmpty: Bool { self == MassChange() }

    /// `profileGame` is the game of the chosen save file. Returns every catch it changed.
    @discardableResult
    func apply(to selected: [CaughtRecord], pokemonIDs: Set<Int>, isShiny: Bool, lastGame: Game, profileGame: Game? = nil,
               slots: FormSlots = FormSlots(), in context: ModelContext) -> [CaughtRecord] {
        var records = selected
        if caught == true {
            records += MassEdit.markCaught(pokemonIDs, isShiny: isShiny, game: game ?? lastGame, existing: selected, slots: slots, in: context)
        } else if let game {
            MassEdit.move(records, to: game)
        }
        let gone = Set(removedTags.map { $0.lowercased() })
        for r in records {
            if case .set(let id) = profileID, id == nil || r.game == profileGame { r.profileID = id }
            if case .set(let id) = ball { r.ballRaw = id }
            if case .set(let raw) = gender {
                // Pokémon that can't have the chosen gender keep theirs.
                let options = Pokedex.shared.entry(r.pokemonID)?.genders ?? [.male, .female]
                if raw == nil || options.contains(where: { $0.rawValue == raw }) { r.genderRaw = raw }
            }
            if case .set(let day) = date {
                r.dateUnknown = day == nil
                if let day { r.date = day }
            }
            if case .set(let raw) = location { r.currentlyInRaw = raw == r.game.rawValue ? nil : raw }
            if let needsEvolution {
                // Pokémon that can't evolve any further stay unmarked.
                r.needsEvolution = needsEvolution && Evolutions.shared.canEvolve(r.currentPokemonID, gender: r.gender)
                if !r.needsEvolution { r.evolutionTargetID = nil }
            }
            if !gone.isEmpty { r.tags = r.tags.filter { !gone.contains($0.lowercased()) } }
            if !addedTags.isEmpty { r.tags = Tags.normalize(r.tags + addedTags) }
        }
        return records
    }
}

/// Changes several things on many Pokémon in one go (user, 2026-12-24: idea 4).
struct MassEditView: View {
    let pokemonIDs: Set<Int>
    var isShiny = false
    /// Shiny and normal catches together (All).
    var both = false
    var slots = FormSlots()
    let types: [String]
    var onApply: () -> Void

    private enum Extra: String, CaseIterable {
        case date = "Date", addTags = "Add Tags", removeTags = "Remove Tags", profile = "Save File", location = "Currently In", needsEvolution = "Needs Evolution"
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var change = MassChange()
    @State private var confirming = false
    /// Stay while the page is open, so nothing moves.
    @State private var games: [Game] = []
    @State private var balls: [Ball] = []

    private var lastGame: Game { Game(rawValue: lastGameRaw) ?? .scarlet }
    private var profile: GameProfile? {
        if case .set(let id) = change.profileID { return profiles.first { $0.id == id } }
        return nil
    }

    var body: some View {
        let selected = allRecords.filter { (both || $0.isShiny == isShiny) && pokemonIDs.contains(slots.slot(of: $0)) }
        let missing = pokemonIDs.count - Set(selected.map(slots.slot)).count
        NavigationStack {
            OpenPage(title: "Edit \(pokemonIDs.count) Pokémon", types: types) {
                top(missing: missing)
            } content: {
                Color.clear.frame(height: 10)
                OpenSegments(options: [(Bool?.some(true), "Caught"), (Bool?.some(false), "Not Caught"), (Bool?.none, "Keep")], shown: Binding(
                    get: { change.caught },
                    set: { new in
                        withAnimation(.snappy) {
                            change.caught = new
                            // New catches need a game.
                            if new == true && change.game == nil { change.game = lastGame; show(lastGame) }
                        }
                    }))
                if change.caught != false { fields(selected) }
            } actions: { EmptyView() }
            .bottomButton { button(selected, missing: missing) }
            .keyboardDismissable()
            .sheetButton { CancelButton(changed: !change.isEmpty, isSymbol: true) { dismiss() } }
            .confirmationDialog(both ? "Delete \(selected.count) catches?" : "Delete \(selected.count) \(isShiny ? "shiny " : "")records?",
                                isPresented: $confirming, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Trash.delete(selected, in: context)
                    finish()
                }
            }
            .onAppear {
                guard games.isEmpty else { return }
                games = FilterSheet.quick(chosen: [], last: selected.sorted { $0.date > $1.date }.map(\.game) + [lastGame])
                balls = FoundShinyView.quickBalls(games.first ?? lastGame, wished: nil, records: allRecords)
            }
        }
        .preferredColorScheme(AppLook.shared.colored ? .dark : nil)
        .interactiveDismissDisabled(!change.isEmpty)
    }

    private func top(missing: Int) -> some View {
        let ids = pokemonIDs.sorted { (Pokedex.shared.entry($0)?.dex ?? 0, $0) < (Pokedex.shared.entry($1)?.dex ?? 0, $1) }
        // The last place says how many more there are.
        let shown = ids.count > 8 ? ids.prefix(7) : ids.prefix(8)
        return VStack(alignment: .leading, spacing: 8) {
            OpenTitle("\(ids.count) Pokémon")
            Text("\(ids.count - missing) caught · \(missing) missing").font(.headline).opacity(0.75)
            HStack(spacing: 0) {
                ForEach(shown, id: \.self) { SpriteView(id: $0, shiny: isShiny).frame(maxWidth: 48).frame(height: 44) }
                if ids.count > shown.count { Text("+\(ids.count - shown.count)").font(.headline).frame(maxWidth: .infinity) }
                Spacer(minLength: 0)
            }
            .accessibilityHidden(true)
        }
        .padding(.bottom, 34)
    }

    // MARK: Fields

    @ViewBuilder private func fields(_ selected: [CaughtRecord]) -> some View {
        DexHeading(title: Text("Game"))
        gameTiles
        DexHeading(title: Text("Ball"))
        ballRow
        DexHeading(title: Text("Gender"))
        VStack(spacing: 6) {
            OpenSegments(options: Gender.allCases.map { (.set($0.rawValue), "\($0.symbol) \($0.name)") }, shown: $change.gender.animation(.snappy))
            OpenSegments(options: [(.set(nil), "No Gender"), (.keep, "Keep")], shown: $change.gender.animation(.snappy))
        }
        if Extra.allCases.contains(where: isSet) { Color.clear.frame(height: 14) }
        ForEach(Extra.allCases.filter(isSet), id: \.self) { row($0, selected) }
        let rest = Extra.allCases.filter { !isSet($0) && isUseful($0, selected) }
        if !rest.isEmpty {
            DexHeading(title: Text("Change More"))
            WrapLayout(spacing: 8) { ForEach(rest, id: \.self) { add($0, selected) } }.buttonStyle(OpenRowStyle())
        }
    }

    private var gameTiles: some View {
        HStack(spacing: 8) {
            ForEach(games) { g in
                MascotTile(game: g, on: change.game == g) {
                    withAnimation(.snappy) { change.game = change.game == g && change.caught != true ? nil : g }
                }
            }
            Menu {
                Picker("Game", selection: Binding(get: { change.game }, set: { g in change.game = g; if let g { show(g) } })) {
                    if change.caught != true { Text("Keep").tag(Game?.none) }
                    ForEach(Game.byGeneration, id: \.generation) { group in
                        Section("Generation \(group.generation)") { ForEach(group.games) { Text($0.name).tag(Optional($0)) } }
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
    }

    private func show(_ g: Game) { if !games.contains(g) { games = [g] + games.prefix(2) } }

    private var ballRow: some View {
        let id: String? = if case .set(let id) = change.ball { id } else { nil }
        // One chosen from the whole list takes the last place.
        let row = Ball.named(id).map { c in balls.contains(c) ? balls : balls.dropLast() + [c] } ?? balls
        return HStack(spacing: 7) {
            ForEach(row) { b in
                Button { withAnimation(.snappy) { change.ball = id == b.id ? .keep : .set(b.id) } } label: {
                    tile(on: id == b.id) { BallImage(ball: b).frame(width: 34, height: 34) }
                }
                .accessibilityLabel(b.name)
                .accessibilityAddTraits(id == b.id ? .isSelected : [])
            }
            Button { withAnimation(.snappy) { change.ball = change.ball == .set(nil) ? .keep : .set(nil) } } label: {
                tile(on: change.ball == .set(nil)) { Image(systemName: "circle.slash").font(.headline) }
            }
            .accessibilityLabel("No Ball")
            .accessibilityAddTraits(change.ball == .set(nil) ? .isSelected : [])
            NavigationLink {
                BallGrid(ballID: Binding(get: { id }, set: { change.ball = $0.map { .set($0) } ?? .keep }), game: change.game, types: types)
            } label: { tile(on: false) { Image(systemName: "ellipsis").font(.headline) } }
                .accessibilityLabel("All Balls")
        }
        .buttonStyle(OpenRowStyle())
    }

    private func tile(on: Bool, @ViewBuilder _ content: () -> some View) -> some View {
        content().frame(maxWidth: .infinity).frame(height: 48)
            .background(on ? Color.box(0.3) : .box(0.1), in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.mark, lineWidth: on ? 2 : 0) }
            .contentShape(.rect)
    }

    // MARK: Change More

    private func isSet(_ e: Extra) -> Bool {
        switch e {
        case .date: change.date != .keep
        case .addTags: !change.addedTags.isEmpty
        case .removeTags: !change.removedTags.isEmpty
        case .profile: change.profileID != .keep
        case .location: change.location != .keep
        case .needsEvolution: change.needsEvolution != nil
        }
    }

    private func isUseful(_ e: Extra, _ selected: [CaughtRecord]) -> Bool {
        switch e {
        case .removeTags: selected.contains { !$0.tags.isEmpty }
        case .profile: !profiles.isEmpty
        default: true
        }
    }

    @ViewBuilder private func add(_ e: Extra, _ selected: [CaughtRecord]) -> some View {
        switch e {
        case .addTags, .removeTags: NavigationLink { page(e, selected) } label: { PlusChip(e.rawValue) }
        default:
            Button {
                withAnimation(.snappy) {
                    switch e {
                    case .date: change.date = .set(Date())
                    case .profile: change.profileID = .set((profiles.first { $0.game == change.game } ?? profiles.first)?.id)
                    case .location: change.location = .set(Location.homeRaw)
                    case .needsEvolution: change.needsEvolution = true
                    default: break
                    }
                }
            } label: { PlusChip(e.rawValue) }
        }
    }

    @ViewBuilder private func page(_ e: Extra, _ selected: [CaughtRecord]) -> some View {
        if e == .addTags {
            TagEditor(types: types, tags: $change.addedTags)
        } else {
            MultiChoicePage(title: "Remove Tags", types: types, selection: $change.removedTags, groups: [("", Tags.all(in: selected).map { ($0, $0) })])
        }
    }

    @ViewBuilder private func row(_ e: Extra, _ selected: [CaughtRecord]) -> some View {
        switch e {
        case .date:
            let day: Date? = if case .set(let day) = change.date { day } else { nil }
            line(e) {
                if let day {
                    DatePicker("Date", selection: Binding(get: { day }, set: { change.date = .set($0) }), displayedComponents: .date).labelsHidden()
                }
            }
            OpenToggle("No Date", isOn: Binding(get: { day == nil }, set: { off in withAnimation(.snappy) { change.date = .set(off ? nil : Date()) } })).padding(.vertical, 4)
        case .addTags: tags(e, change.addedTags, selected)
        case .removeTags: tags(e, change.removedTags.sorted(), selected)
        case .profile:
            line(e) {
                Picker("Save File", selection: Binding(get: { profile?.id }, set: { change.profileID = .set($0) })) {
                    Text("None").tag(UUID?.none)
                    ForEach(profiles) { Text("\($0.displayName) (\($0.game.name))").tag(Optional($0.id)) }
                }
                .labelsHidden()
            }
            if let p = profile {
                // Only catches from its game can join it.
                let fit = change.game.map { $0 == p.game ? selected.count : 0 } ?? selected.count { $0.game == p.game }
                OpenFact(title: "Catches from Its Game") { Text("\(fit) of \(selected.count)").foregroundStyle(fit == 0 ? .orange : .secondary) }
            }
        case .location:
            line(e) {
                LocationPicker(raw: Binding(get: { if case .set(let raw) = change.location { raw } else { nil } }, set: { change.location = .set($0) })).labelsHidden()
            }
        case .needsEvolution:
            line(e) { EmptyView() }
            OpenSegments(options: [(true, "Yes"), (false, "No")], shown: Binding(get: { change.needsEvolution ?? true }, set: { change.needsEvolution = $0 })).padding(.vertical, 4)
        }
    }

    private func line(_ e: Extra, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 10) {
            Text(e.rawValue).font(.headline)
            Spacer(minLength: 0)
            content()
            cross(e)
        }
        .openRow()
    }

    private func tags(_ e: Extra, _ names: [String], _ selected: [CaughtRecord]) -> some View {
        HStack(spacing: 10) {
            NavigationLink { page(e, selected) } label: {
                OpenFact(title: e.rawValue) { HStack(spacing: 8) { Text(names.joined(separator: ", ")).lineLimit(1); OpenArrow() } }
            }
            .buttonStyle(OpenRowStyle())
            cross(e)
        }
    }

    private func cross(_ e: Extra) -> some View {
        Button {
            withAnimation(.snappy) {
                switch e {
                case .date: change.date = .keep
                case .addTags: change.addedTags = []
                case .removeTags: change.removedTags = []
                case .profile: change.profileID = .keep
                case .location: change.location = .keep
                case .needsEvolution: change.needsEvolution = nil
                }
            }
        } label: {
            Image(systemName: "xmark").font(.footnote.bold()).foregroundStyle(.secondary).frame(width: 34, height: 34).background(Color.box(0.12), in: .circle)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel("Keep \(e.rawValue)")
    }

    // MARK: Done

    private func button(_ selected: [CaughtRecord], missing: Int) -> some View {
        let n = change.caught == true ? selected.count + missing : selected.count
        let enabled = !change.isEmpty && n > 0
        let verb = change.caught == false ? "Delete" : "Change"
        return Button {
            // Removing catches deletes their records: confirm first.
            if change.caught == false { confirming = true } else { apply(selected) }
        } label: {
            ShinyButton("\(verb) \(n) \(n == 1 ? "Catch" : "Catches")", systemImage: change.caught == false ? "trash" : "checkmark")
        }
        .disabled(!enabled).opacity(enabled ? 1 : 0.5)
    }

    private func apply(_ selected: [CaughtRecord]) {
        change.apply(to: selected, pokemonIDs: pokemonIDs, isShiny: isShiny, lastGame: lastGame, profileGame: profile?.game, slots: slots, in: context)
        if change.caught == true, let game = change.game { lastGameRaw = game.rawValue }
        try? context.save()
        finish()
    }

    private func finish() {
        dismiss()
        onApply()
    }
}
