import SwiftData
import SwiftUI

/// Name, save file and game: the same for a new team, an imported one and an edited one.
private struct TeamFields: View {
    @Binding var name: String
    @Binding var profileID: UUID?
    @Binding var game: Game
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]

    var body: some View {
        OpenFact(title: "Name") {
            TextField("Name", text: $name, prompt: Text("Team")).autocorrectionDisabled().openField(width: 210)
        }
        if !profiles.isEmpty {
            OpenFact(title: "Save File") {
                Picker("Save File", selection: $profileID) {
                    Text("None").tag(UUID?.none)
                    ForEach(profiles) { Text($0.displayName).tag(Optional($0.id)) }
                }
                .labelsHidden()
            }
        }
        if profileID == nil {
            OpenFact(title: "Game") { OpenGameMenu(game: $game) { _ in true } }
        }
    }
}

/// The yellow button at the bottom of a new one.
private struct NewButton: ViewModifier {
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

/// A new team, or its name, save file and game.
struct TeamForm: View {
    let team: Team?
    /// The save file a new one starts with.
    let start: UUID?
    /// What a new one starts with, picked in the Collection.
    var members: [TeamMember] = []
    var from: Game?
    var onAdd: () -> Void = {}
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var teams: [Team]
    @Query private var profiles: [GameProfile]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var name = ""
    @State private var profileID: UUID?
    @State private var game = Game.scarlet
    @State private var loaded = false

    var body: some View {
        let title = team == nil ? "New Team" : "Edit Team"
        NavigationStack {
            OpenPage(title: title, types: team?.types ?? [DexTool.teams.type], pullsSearch: false) {
                OpenTitle(title).padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                if !members.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(Array(members.enumerated()), id: \.offset) { TeamTile(member: $1, owned: $1.record != nil) }
                    }
                    .padding(.bottom, 14)
                }
                TeamFields(name: $name, profileID: $profileID, game: $game)
                if let team {
                    Button {
                        dismiss()
                        Trash.delete([team], in: context)
                    } label: { OpenFact(title: "Delete") { Image(systemName: "trash") }.foregroundStyle(.red) }
                    .buttonStyle(OpenRowStyle()).padding(.top, 14)
                }
            } actions: {
                if team != nil { Button("Done", action: save) }
            }
            .modifier(NewButton(title: team == nil ? "Add Team" : nil, ready: true, action: save))
            .keyboardDismissable()
            .sheetButton { CancelButton(changed: changed, isSymbol: true) { dismiss() } }
            .interactiveDismissDisabled(changed)
            .onAppear {
                guard !loaded else { return }
                loaded = true
                name = team?.name ?? ""
                profileID = team == nil ? start : team?.profileID
                game = team?.game ?? from ?? Game(rawValue: lastGameRaw) ?? .scarlet
            }
        }
    }

    private var changed: Bool {
        guard loaded else { return false }
        return name != team?.name ?? "" || profileID != (team == nil ? start : team?.profileID) || (team.map { profileID == nil && $0.game != game } ?? false)
    }

    private func save() {
        let made = team ?? Team(name: "", game: game, members: members)
        made.name = name.trimmingCharacters(in: .whitespaces)
        made.link(profiles.first { $0.id == profileID }, in: teams)
        if profileID == nil { made.game = game }
        if team == nil { context.insert(made) }
        try? context.save()
        dismiss()
        if team == nil {
            onAdd()
            offerUndo(made, context)
        }
    }
}

@MainActor private func offerUndo(_ team: Team, _ context: ModelContext) {
    TrashUndo.shared.offerAdded("\(team.displayName) added") {
        context.delete(team)
        try? context.save()
    }
}

/// One Pokémon of a team (user's idea 4). Adding and editing show the same fields.
struct TeamMemberForm: View {
    let team: Team
    /// nil = a new one.
    let id: UUID?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var records: [CaughtRecord]
    @State private var values: TeamMember?
    @State private var start: TeamMember?
    @State private var loaded = false
    @State private var path: [Page] = []

    private enum Page: Hashable { case pokemon }

    var body: some View {
        let game = team.game
        NavigationStack(path: $path) {
            OpenPage(title: values?.name ?? "New Pokémon", types: values?.entry?.types ?? [DexTool.teams.type], pullsSearch: false) {
                top
            } content: {
                Color.clear.frame(height: 14)
                if let m = values { fields(m, game) }
            } actions: {
                if id != nil { Button("Done", action: save) }
            }
            .modifier(NewButton(title: id == nil ? "Add to Team" : nil, ready: values != nil, action: save))
            .keyboardDismissable()
            .sheetButton { CancelButton(changed: values != start, isSymbol: true) { dismiss() } }
            .navigationDestination(for: Page.self) { _ in
                PokemonPickerView(selection: Binding(get: { values?.pokemon }, set: { choose($0) }), choices: choices)
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                values = id.flatMap { id in team.members.first { $0.id == id } }
                start = values
                if id == nil { path = [.pokemon] }
            }
        }
        .interactiveDismissDisabled(values != start)
    }

    /// Those with moves in the game.
    private var choices: [PokemonEntry]? {
        guard let index = Facts.shared.groupIndex(team.game) else { return nil }
        let id = Facts.shared.groups[index].id
        let found = Pokedex.shared.entries.filter { $0.generation <= team.game.generation && Facts.shared.learnsetGroups($0).contains { $0.id == id } }
        return found.isEmpty ? nil : found
    }

    private func choose(_ pokemon: Int?) {
        guard let pokemon else { return }
        guard var m = values else { values = TeamMember(pokemon: pokemon); return }
        guard m.pokemon != pokemon else { return }
        m.pokemon = pokemon
        // What belongs to the Pokémon before.
        m.ability = nil
        m.moves = nil
        m.gender = nil
        m.record = nil
        values = m
    }

    private var top: some View {
        NavigationLink(value: Page.pokemon) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text([team.displayName, values?.level.map { "Lv. \($0)" }].compactMap { $0 }.joined(separator: " · ")).font(.headline).opacity(0.75)
                    HStack(spacing: 8) {
                        OpenTitle(values.map { Pokedex.shared.name($0.pokemon) } ?? "Choose a Pokémon")
                        Image(systemName: "chevron.down").font(.title3.bold())
                    }
                    if let entry = values?.entry {
                        HStack(spacing: 6) { ForEach(Facts.shared.types(entry, generation: team.game.generation), id: \.self) { TypeBadge(type: $0) } }
                    }
                }
                Spacer(minLength: 8)
                if let m = values { SpriteView(id: m.pokemon, shiny: m.isShiny).frame(width: 128, height: 114) }
            }
        }
        .buttonStyle(OpenRowStyle())
        .padding(.bottom, 34)
    }

    private var details: Binding<CatchDetails> {
        Binding(get: { values?.details ?? CatchDetails() }, set: { values?.details = $0 })
    }

    /// Catches of this Pokémon, those of the save file first.
    private func catches(_ m: TeamMember) -> [CaughtRecord] {
        records.filter { $0.currentPokemonID == m.pokemon && $0.currentlyIn == nil && (team.profileID == nil || $0.profileID == team.profileID) }
            .sorted { $0.date > $1.date }
    }

    @ViewBuilder private func fields(_ m: TeamMember, _ game: Game) -> some View {
        let own = catches(m)
        if own.count == 1 {
            Button { withAnimation { values?.fill(from: own[0]) } } label: { useCatch }.buttonStyle(OpenRowStyle())
        } else if !own.isEmpty {
            Menu {
                ForEach(own) { r in
                    Button { withAnimation { values?.fill(from: r) } } label: {
                        Text([r.nickname, r.isShiny ? "Shiny" : "", r.level.map { "Lv. \($0)" } ?? "", r.dateUnknown ? "" : r.date.formatted(date: .abbreviated, time: .omitted)]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                    }
                }
            } label: { useCatch }
            .buttonStyle(OpenRowStyle())
        }
        DexHeading(title: Text("Moves"))
        // Each block in a stack of its own: the lazy page mixes up rows with the same number.
        VStack(spacing: 8) { ForEach(0..<min((m.moves ?? []).count + 1, 4), id: \.self) { slot in move(slot, m, game) } }.padding(.bottom, 8)
        DexHeading(title: Text("Set"))
        set(m, game)
        if CatchDetails.hasEVs(game), game.generation > 2 { evs(m, game) }
        ivs(m, game)
        DexHeading(title: Text("Details"))
        OpenFact(title: "Nickname") {
            TextField("Nickname", text: Binding(get: { values?.nickname ?? "" }, set: { values?.nickname = $0.isEmpty ? nil : $0 }), prompt: Text("–"))
                .autocorrectionDisabled().openField(width: 190)
        }
        if m.entry?.gender == nil, game.generation > 1 {
            OpenFact(title: "Gender") { HStack(spacing: 8) { ForEach([Gender.male, .female]) { gender($0) } } }
        }
        Toggle("Shiny", isOn: Binding(get: { values?.isShiny ?? false }, set: { values?.isShiny = $0 })).font(.headline).rowSwitch().openRow()
        if id != nil {
            Button(action: remove) { OpenFact(title: "Remove from Team") { Image(systemName: "minus.circle") }.foregroundStyle(.red) }
                .buttonStyle(OpenRowStyle()).padding(.top, 14)
        }
    }

    private var useCatch: some View {
        Label("Use My Catch", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 52).background(Color.chosen, in: .capsule).contentShape(.capsule)
    }

    private func move(_ slot: Int, _ m: TeamMember, _ game: Game) -> some View {
        let id = (m.moves ?? []).indices.contains(slot) ? m.moves![slot] : nil
        let move = id.flatMap { Facts.shared.move($0, in: game) }
        return NavigationLink {
            CatchMovePicker(pokemonID: m.pokemon, game: game, taken: Set(m.moves ?? []), onlyOwn: true,
                            selection: Binding(get: { id }, set: { details.wrappedValue.setMove(slot, $0) }))
        } label: {
            HStack {
                if let move {
                    Text(move.name)
                    Spacer(minLength: 8)
                    if let power = move.power { Text("\(power)").monospacedDigit() } else { Text(move.kind.name).opacity(0.75) }
                } else {
                    Label("Add Move", systemImage: "plus").frame(maxWidth: .infinity)
                }
            }
            .font(.headline).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 14).frame(minHeight: 50)
            .background { if let move { TypeShade.tile(move.type) } else { Color.box(0.1) } }
            .clipShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(OpenRowStyle())
    }

    @ViewBuilder private func set(_ m: TeamMember, _ game: Game) -> some View {
        let types = m.entry?.types ?? ["normal"], facts = Facts.shared
        OpenFact(title: "Level") {
            OpenNumber(title: "Level", value: Binding(get: { values?.level }, set: { values?.level = $0.map { min(max($0, 1), 100) } }), width: 72)
        }
        let abilities = Facts.hasAbilities(game) ? facts.abilities(m.pokemon, generation: game.generation) : []
        if !abilities.isEmpty || m.ability != nil {
            OpenFact(title: "Ability") {
                Picker("Ability", selection: Binding(get: { values?.ability }, set: { values?.ability = $0 })) {
                    Text("None").tag(Int?.none)
                    if let a = m.ability, !abilities.contains(where: { $0.id == a }) { Text(facts.ability(a)?.n ?? "#\(a)").tag(Optional(a)) }
                    ForEach(abilities) { a in Text((facts.ability(a.id)?.n ?? "") + (a.hidden ? " (Hidden)" : "")).tag(Optional(a.id)) }
                }
                .labelsHidden()
            }
        }
        if CatchDetails.hasHeldItems(game) && game.generation > 1 || m.item != nil {
            NavigationLink { HeldItemPicker(game: game, types: types, selection: Binding(get: { values?.item }, set: { values?.item = $0 })) } label: {
                OpenFact(title: "Item") { HStack(spacing: 8) { Text(m.item.map { Items.shared.item($0)?.name ?? "#\($0)" } ?? "None"); OpenArrow() } }
            }
            .buttonStyle(OpenRowStyle())
        }
        if CatchDetails.hasNatures(game) || m.nature != nil {
            NavigationLink { NatureList(types: types, selection: Binding(get: { values?.nature }, set: { values?.nature = $0 })) } label: {
                OpenFact(title: "Nature") {
                    HStack(spacing: 8) {
                        let nature = Nature.named(m.nature)
                        if let nature, let effect = nature.effectText { Text("\(nature.name) \(effect)") } else { Text(nature?.name ?? "None") }
                        OpenArrow()
                    }
                }
            }
            .buttonStyle(OpenRowStyle())
        }
        if [.scarlet, .violet].contains(game) || m.tera != nil {
            OpenFact(title: "Tera Type") {
                Picker("Tera Type", selection: Binding(get: { values?.tera }, set: { values?.tera = $0 })) {
                    Text("None").tag(String?.none)
                    ForEach(CollectorDetails.teraTypes, id: \.self) { Text(PokemonType.name($0)).tag(Optional($0)) }
                }
                .labelsHidden()
            }
        }
    }

    /// Bars in the stat colors, and how much of the 510 is used.
    @ViewBuilder private func evs(_ m: TeamMember, _ game: Game) -> some View {
        let d = m.details, most = StatCheck.maxEV(game)
        let used = (0..<6).reduce(0) { $0 + (d.ev($1) ?? 0) }
        HStack(alignment: .firstTextBaseline) {
            DexHeading(title: Text("EVs"))
            Text("\(used) of 510").font(.headline.monospacedDigit()).foregroundStyle(used > 510 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary)).fixedSize()
        }
        VStack(spacing: 0) {
            ForEach(Facts.statNames.indices, id: \.self) { s in
                HStack(spacing: 10) {
                    StatColor.name(s).font(.headline).lineLimit(1).minimumScaleFactor(0.7).frame(width: 78, alignment: .leading)
                    OpenBar(share: Double(d.ev(s) ?? 0) / Double(most), color: StatColor.bar(s), height: 10)
                    OpenNumber(title: "\(Facts.statNames[s]) EV", value: Binding(get: { values?.details.ev(s) }, set: { details.wrappedValue.setEV(s, $0, max: most) }), width: 64)
                }
                .openRow(2)
            }
        }
    }

    @ViewBuilder private func ivs(_ m: TeamMember, _ game: Game) -> some View {
        let most = CatchDetails.maxIV(game), d = m.details
        HStack(alignment: .center) {
            DexHeading(title: Text("IVs"))
            Button { details.wrappedValue.ivs = d.ivs.isEmpty ? Array(repeating: most, count: 6) : [] } label: {
                Text(d.ivs.isEmpty ? "All \(most)" : "Clear").font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 34).background(Color.box(0.12), in: .capsule)
            }
            .buttonStyle(OpenRowStyle()).fixedSize()
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 8) {
            ForEach(Facts.statNames.indices, id: \.self) { s in
                VStack(spacing: 3) {
                    StatColor.name(s).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    OpenNumber(title: "\(Facts.statNames[s]) IV", value: Binding(get: { values?.details.iv(s) }, set: { details.wrappedValue.setIV(s, $0, max: most) }), width: 72)
                }
            }
        }
    }

    private func gender(_ g: Gender) -> some View {
        let on = values?.gender == g.rawValue
        return Button { values?.gender = on ? nil : g.rawValue } label: {
            Text(g.symbol).font(.title3.bold()).foregroundStyle(on ? .black : Color.ink)
                .frame(width: 48, height: 38).background(on ? Color.chosen : .box(0.13), in: .rect(cornerRadius: 10))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel(g.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func save() {
        guard let m = values else { return }
        dismiss()
        if id == nil {
            TeamActions.change(team, "\(m.name) added", in: context) { $0.append(m) }
        } else {
            TeamActions.change(team, in: context) { all in if let i = all.firstIndex(where: { $0.id == m.id }) { all[i] = m } }
        }
    }

    private func remove() {
        dismiss()
        TeamActions.change(team, "\(start?.name ?? "Pokémon") removed", in: context) { $0.removeAll { $0.id == id } }
    }
}

/// A team from Pokémon Showdown text (user's idea 5).
struct ShowdownImport: View {
    /// The save file it starts with.
    let start: UUID?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var teams: [Team]
    @Query private var profiles: [GameProfile]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var text = ""
    @State private var name = ""
    @State private var profileID: UUID?
    @State private var game = Game.scarlet
    @State private var loaded = false

    var body: some View {
        let into = profiles.first { $0.id == profileID }?.game ?? game
        let read = Showdown.read(text, game: into)
        NavigationStack {
            OpenPage(title: "Import", types: ["psychic", "dark"], pullsSearch: false) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Import").font(.headline).opacity(0.75)
                    OpenTitle("Showdown")
                    HStack {
                        if read.found > 0 {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(read.members.count)").font(.system(size: 50, weight: .heavy, design: .rounded).monospacedDigit())
                                Text("of \(read.found) recognized").font(.title3.bold()).opacity(0.75)
                            }
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .accessibilityElement(children: .combine)
                        }
                        Spacer(minLength: 8)
                        PasteButton(payloadType: String.self) { strings in text = strings.joined(separator: "\n") }
                            .buttonBorderShape(.capsule).tint(.black)
                    }
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                TextEditor(text: $text)
                    .font(.subheadline.monospaced()).autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .scrollContentBackground(.hidden)
                    .padding(10).frame(height: 210)
                    .background(Color.box(0.09), in: .rect(cornerRadius: 14))
                    .accessibilityLabel("Showdown Text")
                if !read.unknown.isEmpty {
                    Label("Not recognized: \(read.unknown.joined(separator: ", "))", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.bold()).foregroundStyle(.orange).padding(.top, 10)
                }
                if !read.members.isEmpty {
                    DexHeading(title: Text("Team"))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(Array(read.members.enumerated()), id: \.offset) { TeamTile(member: $1, owned: true) }
                    }
                }
                DexHeading(title: Text("Goes To"))
                TeamFields(name: $name, profileID: $profileID, game: $game)
            } actions: { EmptyView() }
            .modifier(NewButton(title: "Add Team", ready: !read.members.isEmpty) { save(read) })
            .keyboardDismissable()
            .sheetButton { CancelButton(changed: !text.isEmpty, isSymbol: true) { dismiss() } }
            .interactiveDismissDisabled(!text.isEmpty)
            .onAppear {
                guard !loaded else { return }
                loaded = true
                profileID = start
                game = Game(rawValue: lastGameRaw) ?? .scarlet
            }
            .onChange(of: text) { old, new in
                // The name in the text, unless you typed your own.
                if name.isEmpty || name == Showdown.read(old, game: into).name { name = Showdown.read(new, game: into).name ?? "" }
            }
        }
    }

    private func save(_ read: Showdown.Result) {
        let team = Team(name: name.trimmingCharacters(in: .whitespaces), game: game, members: read.members)
        team.link(profiles.first { $0.id == profileID }, in: teams)
        context.insert(team)
        try? context.save()
        dismiss()
        offerUndo(team, context)
    }
}

/// A team or one Pokémon as Showdown text, to copy or share.
struct ShowdownExport: View {
    let members: [TeamMember]
    let game: Game
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        let text = Showdown.text(members, game: game)
        NavigationStack {
            OpenPage(title: "Export", types: ["psychic", "dark"], pullsSearch: false) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Export").font(.headline).opacity(0.75)
                    OpenTitle("Showdown")
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                HStack(spacing: 8) {
                    Button {
                        Platform.copy(text)
                        withAnimation { copied = true }
                    } label: { label(copied ? "Copied" : "Copy", copied ? "checkmark" : "doc.on.doc", on: true) }
                    ShareLink(item: text) { label("Share", "square.and.arrow.up", on: false) }
                }
                .buttonStyle(OpenRowStyle())
                .padding(.bottom, 14)
                Text(text).font(.subheadline.monospaced()).textSelection(.enabled)
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.box(0.09), in: .rect(cornerRadius: 14))
            } actions: { EmptyView() }
            .sheetButton { CancelButton(changed: false, isSymbol: true) { dismiss() } }
        }
    }

    private func label(_ title: String, _ symbol: String, on: Bool) -> some View {
        Label(title, systemImage: symbol).font(.headline).foregroundStyle(on ? .black : Color.ink)
            .frame(maxWidth: .infinity, minHeight: 52).background(on ? Color.chosen : .box(0.12), in: .capsule).contentShape(.capsule)
    }
}
