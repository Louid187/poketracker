import SwiftData
import SwiftUI

/// The first encounter at a place, or both halves of a pair (user's ideas 10 and 11). Adding and editing show the same fields.
struct EncounterForm: View {
    let profile: GameProfile
    /// nil = a new one.
    let id: UUID?
    let place: String?
    /// Opens another form in place of this one.
    let open: (RunSheet) -> Void

    private enum Half { case own, partner }
    private struct Values: Equatable {
        var place = ""
        var own = Run.Side()
        var other = Run.Side()
        var gender: Gender?
        var shiny = false
        var inTeam = true
        var existing = false
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @State private var values = Values()
    @State private var start = Values()
    @State private var loaded = false
    @State private var half = Half.own
    @State private var way: String?
    @State private var deleting = false

    var body: some View {
        let run = profile.run ?? .new(.nuzlocke)
        NavigationStack {
            OpenPage(title: id == nil ? (run.isSoulLink ? "New Pair" : "New Encounter") : "Edit", types: types(run), pullsSearch: false) {
                top(run)
            } content: {
                Color.clear.frame(height: 14)
                if run.isSoulLink { pair(run) }
                let side = half == .own ? $values.own : $values.other
                OpenSegments(options: Run.Result.allCases.map { (id: $0, name: $0.name) }, shown: side.result.animation(.snappy))
                    .padding(.bottom, 6)
                // Who lives here matters most for a new one, the details for one that is there.
                let living = side.wrappedValue.result != .none
                if living, id == nil { self.living(run, side) }
                if side.wrappedValue.result == .caught { details(run, side) }
                if let id { rest(run, id) }
                if living, id != nil { self.living(run, side).padding(.top, 14) }
            } actions: {
                if id != nil { Button("Done") { save(run) }.disabled(!isReady) }
            }
            .modifier(AddButton(title: id == nil ? (run.isSoulLink ? "Add Pair" : "Add Encounter") : nil, ready: isReady) { save(run) })
            .keyboardDismissable()
            .interactiveDismissDisabled(values != start)
            .sheetButton { CancelButton(changed: values != start, isSymbol: true) { dismiss() } }
            .onAppear { load(run) }
            .onChange(of: values.place) { way = nil }
            .onChange(of: half) { way = nil }
            .task(id: half) { if let game = game(run), EncounterStore.hasData(game) { await EncounterStore.shared.load(game) } }
        }
    }

    // MARK: Values

    private func record(_ run: Run) -> CaughtRecord? {
        id.flatMap(run.encounter)?.record.flatMap { r in allRecords.first { $0.id == r } }
    }

    private func load(_ run: Run) {
        guard !loaded else { return }
        loaded = true
        if let id, let e = run.encounter(id) {
            let r = record(run)
            values.place = e.place
            values.own = Run.Side(result: e.result, pokemon: e.pokemon, nickname: r.flatMap { $0.nickname.isEmpty ? nil : $0.nickname }, level: r?.level)
            values.other = e.partner ?? Run.Side()
            values.gender = r?.gender
            values.shiny = r?.isShiny ?? false
            values.inTeam = run.team.contains(id)
        } else {
            values.place = place ?? ""
            values.inTeam = run.inTeam.count < Run.teamSize
        }
        start = values
    }

    private var isReady: Bool {
        !values.place.isEmpty && (values.own.result != .caught || values.own.pokemon != nil)
    }

    private func game(_ run: Run) -> Game? { half == .own ? profile.game : run.partnerGame }

    private func types(_ run: Run) -> [String] {
        let own = values.own.pokemon.flatMap(Pokedex.shared.entry)?.types ?? ["flying"]
        guard run.isSoulLink else { return own }
        return [own[0], values.other.pokemon.flatMap(Pokedex.shared.entry)?.types.first ?? "water"]
    }

    /// A catch of this Pokémon that is in the save file already and not part of the run.
    private func existing(_ run: Run) -> CaughtRecord? {
        guard id == nil, let mon = values.own.pokemon else { return nil }
        let used = Set(run.encounters.compactMap(\.record))
        return allRecords.filter { $0.profileID == profile.id && $0.pokemonID == mon && $0.currentlyIn == nil && !used.contains($0.id) }.max { $0.date < $1.date }
    }

    // MARK: Parts

    private func top(_ run: Run) -> some View {
        let names = EncounterStore.shared.file(profile.game)?.locations.map(\.name) ?? []
        return VStack(alignment: .leading, spacing: 0) {
            Text(id != nil ? run.name : run.isSoulLink ? "New Pair" : "First Encounter").font(.headline).opacity(0.75)
            NavigationLink {
                RunPlacePicker(names: names, done: run.places, place: $values.place)
            } label: {
                HStack(spacing: 8) {
                    OpenTitle(values.place.isEmpty ? "Choose a Place" : Terms.place(values.place))
                    Image(systemName: "chevron.down").font(.title3.bold())
                }
            }
            .buttonStyle(OpenRowStyle())
        }
        .padding(.bottom, 34)
    }

    private func pair(_ run: Run) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                halfCard("You", profile.game, values.own)
                halfCard(run.partnerName, run.partnerGame, values.other)
            }
            .overlay { Image(systemName: "link").font(.headline).foregroundStyle(.white).frame(width: 40, height: 40).background(.black.opacity(0.8), in: .circle) }
            .accessibilityHidden(true)
            OpenSegments(options: [(id: Half.own, name: "You"), (id: .partner, name: run.partnerName)], shown: $half.animation(.snappy))
        }
        .padding(.bottom, 14)
    }

    private func halfCard(_ name: String, _ game: Game?, _ side: Run.Side) -> some View {
        let mon = RunMon(side)
        return VStack(spacing: 2) {
            Text(name).font(.headline)
            game?.nameText.font(.caption.weight(.semibold)).padding(.horizontal, 7).padding(.vertical, 1).background(Color.dim(0.6), in: .capsule)
            Group {
                if let id = mon.id { SpriteView(id: id, shiny: false) } else { Image(systemName: "questionmark").font(.largeTitle.bold()).opacity(0.5) }
            }
            .frame(width: 96, height: 90).grayscale(side.result == .caught ? 0 : 1)
            Text(side.result == .caught ? (mon.id == nil ? " " : mon.name) : side.result.name).font(.headline)
        }
        .foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.vertical, 12).padding(.horizontal, 6).frame(maxWidth: .infinity)
        .background { if let id = mon.id, side.result == .caught { TypeFill(pokemonID: id) } else { ColorFill(color: Color(white: 0.2)) } }
        .clipShape(.rect(cornerRadius: 18))
    }

    @ViewBuilder private func living(_ run: Run, _ side: Binding<Run.Side>) -> some View {
        let game = game(run), file = game.flatMap { EncounterStore.shared.file($0) }
        let ways = values.place.isEmpty ? [] : file?.ways(at: values.place) ?? []
        let shown = ways.first { $0.id == way } ?? ways.first
        // The one being edited isn't its own duplicate.
        let others = run.encounters.filter { $0.id != id }
        let had = !run.has(.duplicates) ? [] : Run.families(of: half == .own
            ? others.filter { $0.result == .caught }.compactMap(\.pokemon) : others.compactMap { $0.partner?.result == .caught ? $0.partner?.pokemon : nil })
        let chosen = side.wrappedValue.pokemon
        HStack(alignment: .firstTextBaseline) {
            DexHeading(title: Text(ways.isEmpty ? "Pokémon" : "Lives Here"))
            if let shown, ways.count > 1 {
                Menu {
                    Picker("Method", selection: Binding(get: { shown.id }, set: { way = $0 })) { ForEach(ways) { Text($0.name).tag($0.id) } }.pickerStyle(.inline)
                } label: {
                    HStack(spacing: 5) {
                        Text(shown.name)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2.bold())
                    }
                    .font(.headline).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain).fixedSize()
            } else if let shown {
                Text(shown.name).font(.headline).foregroundStyle(.secondary).fixedSize()
            }
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            let mons = shown?.pokemon ?? []
            if let chosen, !mons.contains(where: { $0.id == chosen }) {
                LivingTile(pokemonID: chosen, detail: " ", on: true, had: false)
            }
            ForEach(mons) { mon in
                let has = Pokedex.shared.entry(mon.id).map { had.contains($0.dex) } ?? false
                Button { withAnimation(.snappy) { side.wrappedValue.pokemon = mon.id == chosen ? nil : mon.id } } label: {
                    LivingTile(pokemonID: mon.id, detail: has ? "Have It" : mon.rate.map { "\(Format.number(Int($0.rounded()))) %" } ?? " ", on: mon.id == chosen, had: has)
                }
                .accessibilityAddTraits(mon.id == chosen ? .isSelected : [])
            }
            NavigationLink { PokemonPickerView(selection: side.pokemon) } label: {
                VStack(spacing: 0) {
                    Image(systemName: "magnifyingglass").font(.title.bold()).frame(height: 62)
                    Text("Other").font(.subheadline.bold())
                    Text(" ").font(.caption.weight(.semibold).monospacedDigit()).accessibilityHidden(true)
                }
                .foregroundStyle(Color.ink).padding(8).frame(maxWidth: .infinity)
                .background(Color.box(0.09), in: .rect(cornerRadius: 16))
            }
        }
        .buttonStyle(OpenRowStyle())
        .padding(.bottom, 8)
    }

    @ViewBuilder private func details(_ run: Run, _ side: Binding<Run.Side>) -> some View {
        let old = half == .own ? existing(run) : nil
        if let old {
            Toggle(isOn: $values.existing) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Use My Catch").font(.headline)
                    Text([old.nickname, old.level.map { "Lv. \($0)" } ?? "", old.date.formatted(date: .abbreviated, time: .omitted)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .rowSwitch().openRow()
        }
        if old == nil || !values.existing {
            OpenFact(title: "Nickname") {
                TextField("Nickname", text: Binding(get: { side.wrappedValue.nickname ?? "" }, set: { side.wrappedValue.nickname = $0.isEmpty ? nil : $0 }), prompt: Text("–"))
                    .autocorrectionDisabled().openField(width: 190)
            }
            OpenFact(title: "Level") { OpenNumber(title: "Level", value: side.level, width: 80) }
            if half == .own {
                if values.own.pokemon.flatMap(Pokedex.shared.entry).map({ $0.gender == nil }) ?? true {
                    OpenFact(title: "Gender") {
                        HStack(spacing: 8) { ForEach([Gender.male, .female]) { gender($0) } }
                    }
                }
                Toggle("Shiny", isOn: $values.shiny).font(.headline).rowSwitch().openRow()
            }
        }
        if half == .own, start.inTeam || run.inTeam.count < Run.teamSize {
            Toggle("In the Team", isOn: $values.inTeam).font(.headline).rowSwitch().openRow()
        }
    }

    private func gender(_ g: Gender) -> some View {
        let on = values.gender == g
        return Button { values.gender = on ? nil : g } label: {
            Text(g.symbol).font(.title3.bold()).foregroundStyle(on ? .black : Color.ink)
                .frame(width: 48, height: 38).background(on ? Color.chosen : .box(0.13), in: .rect(cornerRadius: 10))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel(g.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Lost, the catch itself, and Delete.
    @ViewBuilder private func rest(_ run: Run, _ id: UUID) -> some View {
        let e = run.encounter(id)
        VStack(spacing: 0) {
            if let r = record(run) {
                NavigationLink { RecordDetailView(record: r) } label: { OpenFact(title: "Catch Details") { OpenArrow() } }
            }
            if e?.result == .caught {
                Button {
                    if values != start, isReady { save(run, close: false) }
                    open(.lost(id))
                } label: { OpenFact(title: e?.lost == nil ? "Lost" : "How It Was Lost") { OpenArrow() } }
            }
            Button { deleting = true } label: { OpenFact(title: "Delete") { Image(systemName: "trash") }.foregroundStyle(.red) }
                .confirmationDialog("Delete this encounter?", isPresented: $deleting, titleVisibility: .visible) {
                    Button("Delete Encounter", role: .destructive) { delete(id, with: nil) }
                    if let r = record(run) { Button("Delete Encounter and Catch", role: .destructive) { delete(id, with: r) } }
                }
        }
        .buttonStyle(OpenRowStyle())
        .padding(.top, 14)
    }

    // MARK: Saving

    private func delete(_ id: UUID, with record: CaughtRecord?) {
        dismiss()
        let kept = record.flatMap { Trash.keep($0, in: context) }
        if let record { context.delete(record) }
        RunActions.change(profile, "Encounter deleted", in: context, also: { if let kept { try? Trash.restore([kept], in: context) } }) { $0.remove(id) }
    }

    private func save(_ run: Run, close: Bool = true) {
        var e = id.flatMap(run.encounter) ?? Run.Encounter(place: values.place)
        e.place = values.place
        e.result = values.own.result
        e.pokemon = values.own.result == .none ? nil : values.own.pokemon
        if run.isSoulLink {
            var side = values.other
            if side.result == .none { side.pokemon = nil }
            if side.result != .caught { side.nickname = nil; side.level = nil }
            side.level = side.level.map { min(max($0, 1), 100) }
            // Nothing typed in yet.
            e.partner = side == Run.Side() ? nil : side
        }
        if e.result != .caught { e.lost = nil }
        var added: CaughtRecord?
        if e.result == .caught, let mon = e.pokemon {
            if let r = record(run) {
                if r.pokemonID != mon { r.pokemonID = mon; r.evolvedToPokemonID = nil }
                write(to: r)
            } else if values.existing, let old = existing(run) {
                e.record = old.id
            } else {
                let r = CaughtRecord(pokemonID: mon, isShiny: values.shiny, game: profile.game, method: nil)
                r.profileID = profile.id
                r.foundByChance = values.shiny
                r.collector.place = values.place
                write(to: r)
                e.record = r.id
                added = r
            }
        } else {
            e.record = nil
        }
        let team = values.inTeam
        if close { dismiss() }
        guard id == nil else {
            RunActions.change(profile, in: context) { $0.save(e, inTeam: team) }
            return
        }
        // Undo takes both back: the catch and the encounter.
        var undo: (() -> Void)?
        if let added {
            CatchActions.add([added], in: context)
            undo = TrashUndo.shared.added?.undo
        }
        RunActions.change(profile, "\(Terms.place(e.place)) added", in: context, also: undo) { $0.save(e, inTeam: team) }
    }

    private func write(to r: CaughtRecord) {
        r.nickname = (values.own.nickname ?? "").trimmingCharacters(in: .whitespaces)
        if r.level != values.own.level { r.level = values.own.level.map { min(max($0, 1), 100) } }
        if r.gender != values.gender { r.genderRaw = values.gender?.rawValue }
        if r.isShiny != values.shiny { r.isShiny = values.shiny }
    }
}

/// The yellow button of a new one.
private struct AddButton: ViewModifier {
    let title: String?
    let ready: Bool
    let action: () -> Void
    func body(content: Content) -> some View {
        if let title {
            content.bottomButton { Button(action: action) { ShinyButton(title, systemImage: "plus") }.disabled(!ready).opacity(ready ? 1 : 0.4) }
        } else {
            content
        }
    }
}

private struct LivingTile: View {
    let pokemonID: Int
    let detail: String
    let on: Bool
    let had: Bool
    var body: some View {
        VStack(spacing: 0) {
            SpriteView(id: pokemonID, shiny: false).frame(width: 70, height: 62).grayscale(had ? 1 : 0).opacity(had ? 0.6 : 1)
            Text(Pokedex.shared.name(pokemonID)).font(.subheadline.bold())
            Text(detail).font(.caption.weight(.semibold).monospacedDigit()).opacity(0.85)
        }
        .foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(8).frame(maxWidth: .infinity)
        .background { if had { ColorFill(color: Color(white: 0.17)) } else { TypeFill(pokemonID: pokemonID) } }
        .clipShape(.rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// The game's places, those without an encounter first; anything else can be typed.
private struct RunPlacePicker: View {
    let names: [String]
    let done: Set<String>
    @Binding var place: String
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @FocusState private var searching: Bool

    var body: some View {
        let typed = search.trimmingCharacters(in: .whitespaces)
        let shown = names.filter { typed.isEmpty || $0.matchesSearch(typed) || Terms.place($0).matchesSearch(typed) }
            .sorted { a, b in
                done.contains(a) != done.contains(b) ? done.contains(b) : Terms.place(a).localizedStandardCompare(Terms.place(b)) == .orderedAscending
            }
        OpenPage(title: "Places", types: ["grass"], pullsSearch: false) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle("Places")
                OpenSearch(prompt: "Place", text: $search, type: "grass", focus: $searching)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 10)
            if !typed.isEmpty, !shown.contains(where: { Terms.place($0).localizedCaseInsensitiveCompare(typed) == .orderedSame }) {
                row(typed, "plus") { choose(typed) }
            }
            ForEach(shown, id: \.self) { name in
                row(Terms.place(name), name == place ? "checkmark" : done.contains(name) ? "checkmark.circle.fill" : nil, dim: done.contains(name)) { choose(name) }
            }
        } actions: { EmptyView() }
    }

    private func choose(_ name: String) {
        place = name
        dismiss()
    }

    private func row(_ name: String, _ symbol: String?, dim: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(name).font(.headline).opacity(dim ? 0.6 : 1)
                Spacer(minLength: 0)
                if let symbol { Image(systemName: symbol).foregroundStyle(.secondary) }
            }
            .frame(minHeight: 46)
        }
        .buttonStyle(OpenRowStyle())
    }
}

/// How one was lost (user's idea 12); its partner goes with it.
struct LostForm: View {
    let profile: GameProfile
    let id: UUID
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @State private var loss = Run.Loss()
    @State private var start = Run.Loss()
    @State private var loaded = false

    var body: some View {
        let run = profile.run ?? .new(.nuzlocke), e = run.encounter(id)
        let mon = e.map { RunMon($0, allRecords) }, isLost = e?.lost != nil
        let partner = run.isSoulLink ? e?.partner.flatMap { $0.pokemon == nil ? nil : RunMon($0) } : nil
        NavigationStack {
            OpenPage(title: "Lost", types: ["ghost"], pullsSearch: false) {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Lost").font(.headline).opacity(0.75)
                        OpenTitle(mon?.name ?? "")
                        Text([mon?.id.map(Pokedex.shared.name).flatMap { $0 == mon?.name ? nil : $0 }, e.map { Terms.place($0.place) }].compactMap { $0 }.joined(separator: " · ")).font(.headline).opacity(0.75)
                    }
                    Spacer(minLength: 8)
                    if let id = mon?.id { SpriteView(id: id, shiny: mon?.shiny ?? false).frame(width: 124, height: 112).grayscale(1).opacity(0.8).accessibilityHidden(true) }
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                if let partner, let id = partner.id {
                    HStack(spacing: 12) {
                        SpriteView(id: id, shiny: false).frame(width: 56, height: 56).grayscale(1).opacity(0.7)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(partner.name) is lost too").font(.headline)
                            Text("\(run.partnerName) · \(Pokedex.shared.name(id))").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "link").accessibilityHidden(true)
                    }
                    .padding(12).background(Color.box(0.09), in: .rect(cornerRadius: 18))
                    .accessibilityElement(children: .combine)
                }
                DexHeading(title: Text("Lost To"))
                OpenSegments(options: Run.Cause.allCases.map { (id: $0, name: $0.name) }, shown: $loss.to).padding(.bottom, 6)
                text("Name", $loss.name)
                OpenFact(title: "Level") { OpenNumber(title: "Level", value: $loss.level, width: 80) }
                text("Place", $loss.place)
                text("Note", $loss.note)
                if isLost {
                    Button { save(nil, "\(mon?.name ?? "") is back") } label: { OpenFact(title: "Bring Back") { Image(systemName: "heart.fill") } }
                        .buttonStyle(OpenRowStyle()).padding(.top, 14)
                }
            } actions: {
                if isLost { Button("Done") { save(loss, nil) } }
            }
            .modifier(GraveButton(title: isLost ? nil : partner == nil ? "Move to Graveyard" : "Move Both to Graveyard") { save(loss, "\(mon?.name ?? "") lost") })
            .keyboardDismissable()
            .interactiveDismissDisabled(loss != start)
            .sheetButton { CancelButton(changed: loss != start, isSymbol: true) { dismiss() } }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                loss = e?.lost ?? Run.Loss(level: mon?.level)
                start = loss
            }
        }
    }

    private func text(_ title: String, _ value: Binding<String?>) -> some View {
        OpenFact(title: title) {
            TextField(title, text: Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0.isEmpty ? nil : $0 }), prompt: Text("–")).openField(width: 220)
        }
    }

    private func save(_ loss: Run.Loss?, _ title: String?) {
        dismiss()
        withAnimation { RunActions.change(profile, title, in: context) { $0.lose(id, loss) } }
    }
}

private struct GraveButton: ViewModifier {
    let title: String?
    let action: () -> Void
    func body(content: Content) -> some View {
        if let title {
            content.bottomButton {
                Button(action: action) {
                    Text(title).font(.title3.bold()).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 54).background(Color.chosen, in: .capsule)
                }
            }
        } else {
            content
        }
    }
}

/// Starts a run, or changes its rules, level cap and partner.
struct RunSettingsView: View {
    let profile: GameProfile
    /// Of a new run; nil = the one there is.
    let kind: Run.Kind?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var run = Run.new(.nuzlocke)
    @State private var start = Run.new(.nuzlocke)
    @State private var loaded = false

    private var game: Binding<Game> {
        Binding(get: { run.partnerGame ?? profile.game.counterparts.first ?? profile.game }, set: { set($0) })
    }
    private func set(_ g: Game) { run.partner = Run.Partner(name: run.partner?.name ?? "", game: g.rawValue) }

    var body: some View {
        let isNew = profile.run == nil
        NavigationStack {
            OpenPage(title: isNew ? "New Run" : "Rules", types: run.isSoulLink ? ["fighting", "water"] : ["fighting"], pullsSearch: false) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(profile.displayName).font(.headline).opacity(0.75)
                    OpenTitle(isNew ? "New Run" : "Rules")
                    FillSegments(options: [(id: Run.Kind.nuzlocke, name: "Nuzlocke"), (id: .soulLink, name: "Soul Link")],
                                 shown: Binding(get: { run.kind ?? .nuzlocke }, set: { change(to: $0) }))
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                if run.isSoulLink {
                    DexHeading(title: Text("Partner"))
                    OpenFact(title: "Name") {
                        TextField("Name", text: Binding(get: { run.partner?.name ?? "" }, set: { run.partner?.name = $0 }), prompt: Text("Partner")).openField(width: 190)
                    }
                    OpenFact(title: "Game") { OpenGameMenu(game: game) { $0.generation == profile.game.generation } }
                }
                DexHeading(title: Text("Rules"))
                ForEach(Run.Rule.all(run.kind ?? .nuzlocke)) { rule in
                    Toggle(rule.name, isOn: Binding(get: { run.has(rule) }, set: { on in withAnimation { run.set(rule, on) } })).font(.headline).rowSwitch().openRow()
                    if rule == .levelCap, run.has(.levelCap) {
                        OpenFact(title: "Highest Level") { OpenNumber(title: "Highest Level", value: $run.cap, width: 80) }.padding(.leading, 16)
                    }
                }
            } actions: {
                if !isNew { Button("Done") { save() } }
            }
            .modifier(AddButton(title: isNew ? "Start \(run.name)" : nil, ready: true) { save() })
            .keyboardDismissable()
            .interactiveDismissDisabled(run != start)
            .sheetButton { CancelButton(changed: run != start, isSymbol: true) { dismiss() } }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                run = profile.run ?? .new(kind ?? .nuzlocke)
                if run.isSoulLink, run.partner == nil { set(game.wrappedValue) }
                start = run
            }
        }
    }

    private func change(to kind: Run.Kind) {
        run.kind = kind
        if kind == .soulLink, run.partner == nil { set(game.wrappedValue) }
    }

    private func save() {
        run.partner?.name = run.partner?.name.trimmingCharacters(in: .whitespaces) ?? ""
        run.cap = run.cap.map { min(max($0, 1), 100) }
        profile.run = run
        try? context.save()
        dismiss()
    }
}
