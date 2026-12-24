import SwiftData
import SwiftUI

/// Something a filter was set to, with the way to take it out.
struct FilterChip: Identifiable {
    let id: String
    let name: String
    let remove: (inout CollectionFilter) -> Void
}

extension CollectionFilter {
    /// Everything set, apart from Caught and Missing, which are buttons. More than three of a kind are one chip.
    func chips(profiles: [String: String] = [:]) -> [FilterChip] {
        var out: [FilterChip] = []
        func add(_ id: String, _ name: String, _ remove: @escaping (inout CollectionFilter) -> Void) { out.append(FilterChip(id: id, name: name, remove: remove)) }
        func set<T: Hashable & Comparable>(_ path: WritableKeyPath<CollectionFilter, Set<T>>, _ kind: String, _ many: String, _ name: (T) -> String) {
            let values = self[keyPath: path]
            if values.count > 3 { return add(kind, "\(values.count) \(many)") { $0[keyPath: path] = [] } }
            for v in values.sorted() {
                add("\(kind).\(v)", v as? String == Self.notSet ? "No \(kind)" : name(v)) { $0[keyPath: path].remove(v) }
            }
        }
        func range(_ id: String, _ min: Int?, _ max: Int?, _ unit: (String) -> String, _ remove: @escaping (inout CollectionFilter) -> Void) {
            switch (min.map(Format.number), max.map(Format.number)) {
            case (nil, nil): break
            case (let a?, let b?): add(id, unit("\(a)–\(b)"), remove)
            case (let a?, nil): add(id, unit("\(a)+"), remove)
            case (nil, let b?): add(id, unit("≤ \(b)"), remove)
            }
        }
        func on(_ path: WritableKeyPath<CollectionFilter, Bool>, _ name: String) { if self[keyPath: path] { add(name, name) { $0[keyPath: path] = false } } }

        if status == .needsEvolution || status == .evolved { add("status", status.name) { $0.status = .all } }
        set(\.types, "Type", "Types", PokemonType.name)
        set(\.generations, "Generation", "Generations") { "Generation \($0)" }
        set(\.caughtIn, "Game", "Games") { Game(rawValue: $0)?.name ?? $0 }
        set(\.eggGroups, "Egg Group", "Egg Groups") { id in Facts.shared.eggGroups.first { $0.id == id }?.name ?? "#\(id)" }
        if !includeForms { add("forms", "No Forms") { $0.includeForms = true } }
        set(\.currentlyIn, "Currently In", "Currently In") { "In \(Location(raw: $0)?.name ?? $0)" }
        set(\.profiles, "Save File", "Save Files") { profiles[$0] ?? "Save File" }
        if foundBy != .any { add("foundBy", foundBy.name) { $0.foundBy = .any } }
        set(\.methods, "Method", "Methods") { HuntMethod(rawValue: $0)?.name ?? $0 }
        set(\.balls, "Ball", "Balls") { Ball.named($0)?.name ?? $0 }
        set(\.genders, "Gender", "Genders") { Gender(rawValue: $0)?.name ?? $0 }
        set(\.tags, "Tags", "Tags") { $0 }
        if dateFrom != nil || dateTo != nil {
            let from = dateFrom.map { $0.formatted(date: .abbreviated, time: .omitted) }, to = dateTo.map { $0.formatted(date: .abbreviated, time: .omitted) }
            let name = from.map { f in to.map { "\(f) – \($0)" } ?? "From \(f)" } ?? "Until \(to ?? "")"
            add("date", name) { $0.dateFrom = nil; $0.dateTo = nil }
        }
        range("encounters", minEncounters, maxEncounters, { "\($0) Encounters" }) { $0.minEncounters = nil; $0.maxEncounters = nil }
        range("time", minMinutes, maxMinutes, { "\($0) min" }) { $0.minMinutes = nil; $0.maxMinutes = nil }
        for flag in Flag.allCases where flags.contains(flag) { add("flag.\(flag.rawValue)", flag.name) { $0.flags.remove(flag) } }
        on(\.hasNotes, "Has Notes")
        on(\.isEvent, "Event")
        range("level", minLevel, maxLevel, { "Lv. \($0)" }) { $0.minLevel = nil; $0.maxLevel = nil }
        set(\.natures, "Nature", "Natures") { Nature.named($0)?.name ?? $0 }
        set(\.abilities, "Ability", "Abilities") { Int($0).flatMap(Facts.shared.ability)?.n ?? "#\($0)" }
        set(\.heldItems, "Held Item", "Held Items") { Int($0).flatMap(Items.shared.item)?.name ?? "#\($0)" }
        set(\.moves, "Move", "Moves") { Int($0).flatMap { Facts.shared.move($0) }?.name ?? "#\($0)" }
        if let n = perfectIVs { add("ivs", n == 6 ? "6 Perfect IVs" : "\(n)+ Perfect IVs") { $0.perfectIVs = nil } }
        set(\.teraTypes, "Tera Type", "Tera Types") { "\(PokemonType.name($0)) Tera" }
        set(\.sizes, "Size", "Sizes") { $0 }
        set(\.marks, "Mark", "Marks", Ribbons.shared.markName)
        set(\.ribbons, "Ribbon", "Ribbons", Ribbons.shared.ribbonName)
        on(\.isAlpha, "Alpha")
        return out
    }
}

/// The filter of the Collection and of a save file: what's chosen and the saved filters first, then type, generation and game to tap,
/// the rest under Add Filter (user, 2026-12-24: idea 1 with the top of 3).
struct FilterSheet: View {
    /// The stored filter; the sheet edits its own copy and writes every change back.
    @Binding var stored: CollectionFilter
    let mode: CollectionMode
    let inSaveFile: Bool
    let types: [String]
    /// How many Pokémon a filter shows.
    let count: (CollectionFilter) -> Int
    @State private var filter: CollectionFilter
    @AppStorage(FilterStore.savedKey) private var savedRaw = ""
    @Query private var allRecords: [CaughtRecord]
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @Environment(\.dismiss) private var dismiss
    @State private var naming = false
    @State private var newName = ""
    /// Stays while the page is open, so nothing moves when one is chosen.
    @State private var games: [Game] = []

    init(filter: Binding<CollectionFilter>, mode: CollectionMode, inSaveFile: Bool = false, types: [String], count: @escaping (CollectionFilter) -> Int) {
        _stored = filter
        self.mode = mode
        self.inSaveFile = inSaveFile
        self.types = types
        self.count = count
        _filter = State(initialValue: filter.wrappedValue)
    }

    private var saved: [SavedFilter] { FilterStore.decode(savedRaw, as: [SavedFilter].self) ?? [] }

    var body: some View {
        NavigationStack {
            OpenPage(title: "Filter", types: types) {
                VStack(alignment: .leading, spacing: 12) {
                    OpenTitle("Filter")
                    FillSegments(options: [.all, .caught, .missing].map { ($0, $0.name) }, shown: $filter.status)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 10)
                chosen
                savedFilters
                DexHeading(title: Text("Type"))
                TypeGrid(isOn: filter.types.contains) { filter.types.formSymmetricDifference([$0]) }
                DexHeading(title: Text("Generation"))
                generations
                DexHeading(title: Text("Caught In"))
                gameTiles
                DexHeading(title: Text("Add Filter"))
                more
            } actions: {
                Button("Close", systemImage: "xmark") { dismiss() }
            }
            .bottomButton {
                let n = count(filter)
                Button { dismiss() } label: { ShinyButton(n == 0 ? "No Pokémon" : "Show \(n.formatted()) Pokémon", systemImage: "checkmark") }
            }
            .sheetButton {
                Button("Reset") { withAnimation(.snappy) { filter = CollectionFilter() } }.disabled(filter.isEmpty).tint(.primary)
            }
            .alert("Save Filter", isPresented: $naming) {
                TextField("Name", text: $newName)
                Button("Save") {
                    let name = newName.trimmingCharacters(in: .whitespaces)
                    guard !name.isEmpty else { return }
                    savedRaw = FilterStore.encode(saved + [SavedFilter(name: name, filter: filter)])
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .preferredColorScheme(AppLook.shared.colored ? .dark : nil)
        .onChange(of: filter) { _, new in stored = new }
        .onAppear(perform: fillGames)
    }

    // MARK: Chosen and saved

    /// Both rows keep their height, so the buttons below never move under your finger.
    private var chosen: some View {
        let chips = filter.chips(profiles: Dictionary(profiles.map { ($0.id.uuidString, $0.displayName) }, uniquingKeysWith: { a, _ in a }))
        return line {
            if chips.isEmpty { Text("Nothing Chosen").font(.headline).foregroundStyle(.secondary) }
            ForEach(chips) { c in ChosenChip(c.name) { c.remove(&filter) } }
        }
    }

    private var savedFilters: some View {
        line {
            Button { newName = ""; naming = true } label: {
                Label("Save", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Color.gold)
                    .padding(.horizontal, 12).frame(minHeight: 36).background(Color.box(0.12), in: .capsule)
            }
            .disabled(filter.isEmpty).opacity(filter.isEmpty ? 0.45 : 1)
            ForEach(saved) { s in
                let on = s.filter == filter
                Button { withAnimation(.snappy) { filter = s.filter } } label: {
                    Label(s.name, systemImage: "bookmark.fill").font(.subheadline.weight(.semibold)).lineLimit(1)
                        .foregroundStyle(on ? .black : Color.ink)
                        .padding(.horizontal, 12).frame(minHeight: 36).background(on ? Color.chosen : .box(0.18), in: .capsule)
                }
                .accessibilityAddTraits(on ? .isSelected : [])
                .contextMenu {
                    Button("Delete", systemImage: "trash", role: .destructive) { savedRaw = FilterStore.encode(saved.filter { $0.id != s.id }) }
                }
            }
        }
        .buttonStyle(OpenRowStyle())
    }

    private func line(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { content() }.frame(height: 36) }
            .scrollClipDisabled().padding(.vertical, 4)
    }

    // MARK: To tap

    private var generations: some View {
        HStack(spacing: 6) {
            ForEach(Pokedex.generations, id: \.self) { g in
                let on = filter.generations.contains(g)
                Button { filter.generations.formSymmetricDifference([g]) } label: {
                    Text("\(g)").font(.headline).frame(maxWidth: .infinity).frame(height: 40)
                        .foregroundStyle(on ? .black : Color.ink)
                        .background(on ? Color.chosen : .box(0.12), in: .rect(cornerRadius: 11))
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel("Generation \(g)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var gameTiles: some View {
        HStack(spacing: 8) {
            ForEach(games) { g in
                MascotTile(game: g, on: filter.caughtIn.contains(g.rawValue)) { filter.caughtIn.formSymmetricDifference([g.rawValue]) }
            }
            NavigationLink {
                MultiChoicePage(title: "Caught In", types: types, selection: $filter.caughtIn, groups: Self.gameGroups).onDisappear(perform: fillGames)
            } label: {
                Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.ink).frame(width: 44).frame(maxHeight: .infinity)
                    .background(Color.box(0.07), in: .rect(cornerRadius: 16)).contentShape(.rect)
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel("All Games")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The chosen ones, then those of the last catches.
    private func fillGames() {
        let on = Game.allCases.filter { filter.caughtIn.contains($0.rawValue) }
        guard games.isEmpty || !on.prefix(3).allSatisfy(games.contains) else { return }
        games = Self.quick(chosen: on, last: allRecords.sorted { $0.date > $1.date }.map(\.game))
    }

    static func quick(chosen: [Game], last: [Game]) -> [Game] {
        var out: [Game] = []
        for g in chosen + last + [.scarlet, .violet, .legendsZA] where !out.contains(g) {
            out.append(g)
            if out.count == 3 { break }
        }
        return out
    }

    // MARK: Add Filter

    private var more: some View {
        WrapLayout(spacing: 8) {
            if mode.isShiny {
                page("Method") { choice("Method", $filter.methods, [(CollectionFilter.noMethod, "None")] + HuntMethod.allCases.map { ($0.rawValue, $0.name) }, search: true) }
                Menu {
                    Picker("Found By", selection: $filter.foundBy) { ForEach(CollectionFilter.FoundBy.allCases) { Text($0.name).tag($0) } }.pickerStyle(.inline)
                } label: { PlusChip("Found By") }
                .buttonStyle(.plain)
            }
            page("Ball") { choice("Ball", $filter.balls, [(CollectionFilter.notSet, "None")] + Ball.all.map { ($0.id, $0.name) }, search: true) }
            page("Gender") { choice("Gender", $filter.genders, Gender.allCases.map { ($0.rawValue, "\($0.symbol) \($0.name)") } + [(CollectionFilter.notSet, "Not Set")]) }
            page("Tags") {
                let tags = Tags.normalize(Tags.all(in: allRecords) + filter.tags.filter { $0 != CollectionFilter.notSet })
                choice("Tags", $filter.tags, [(CollectionFilter.notSet, "No Tags")] + tags.map { ($0, $0) })
            }
            if !inSaveFile && !(profiles.isEmpty && filter.profiles.isEmpty) {
                page("Save File") { choice("Save File", $filter.profiles, [(CollectionFilter.notSet, "None")] + profiles.map { ($0.id.uuidString, $0.displayName) }) }
            }
            page("Currently In") {
                MultiChoicePage(title: "Currently In", types: types, selection: $filter.currentlyIn, groups: [("", [(Location.homeRaw, Location.home.name)])] + Self.gameGroups)
            }
            page("Date") { DateFilterPage(filter: $filter, types: types) }
            if mode.isShiny { page("Encounters") { EncounterFilterPage(filter: $filter, types: types) } }
            page("Egg Group") {
                choice("Egg Group", Binding(get: { Set(filter.eggGroups.map(String.init)) }, set: { filter.eggGroups = Set($0.compactMap { Int($0) }) }),
                       Facts.shared.eggGroups.map { (String($0.id), $0.name) })
            }
            page("Battle Details") { BattleFilterPage(filter: $filter, types: types, records: allRecords) }
            page("Collector Details") { CollectorFilterPage(filter: $filter, types: types) }
            page("Flags") { FlagFilterPage(filter: $filter, types: types, isShiny: mode.isShiny) }
            if filter.status != .needsEvolution { Button { withAnimation(.snappy) { filter.status = .needsEvolution } } label: { PlusChip("Needs Evolution") } }
            if filter.status != .evolved { Button { withAnimation(.snappy) { filter.status = .evolved } } label: { PlusChip("Evolved") } }
            if !inSaveFile && filter.includeForms { Button { withAnimation(.snappy) { filter.includeForms = false } } label: { PlusChip("No Forms") } }
        }
        .buttonStyle(OpenRowStyle())
    }

    private func page(_ title: String, @ViewBuilder _ page: @escaping () -> some View) -> some View {
        NavigationLink { page() } label: { PlusChip(title) }
    }

    private func choice(_ title: String, _ selection: Binding<Set<String>>, _ options: [(id: String, name: String)], search: Bool = false) -> some View {
        MultiChoicePage(title: title, types: types, selection: selection, groups: [("", options)], searchable: search)
    }

    static var gameGroups: [MultiChoicePage.Group] {
        Game.byGeneration.map { ("Generation \($0.generation)", $0.games.map { ($0.rawValue, $0.name) }) }
    }
}

/// A game with its box-art Pokémon to tap; several can be on.
struct MascotTile: View {
    let game: Game
    /// nil = nothing is chosen here, a tap does it right away.
    let on: Bool?
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 2) {
                if let id = game.mascot { SpriteView(id: id, shiny: false).frame(height: 56) }
                Text(game.name).font(.subheadline.bold()).multilineTextAlignment(.center)
                    .lineLimit(game.name.contains(" ") ? 2 : 1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(Color.ink.opacity(on == false ? 0.75 : 1))
            .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { TypeFill(pokemonID: game.mascot ?? 0).opacity(on == false ? 0.35 : 1) }
            .clipShape(.rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.mark, lineWidth: on == true ? 2 : 0) }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on == true ? .isSelected : [])
    }
}

/// From and to, both optional.
private struct RangeRow: View {
    let title: String
    @Binding var min: Int?
    @Binding var max: Int?

    var body: some View {
        OpenFact(title: title) {
            HStack(spacing: 8) {
                OpenNumber(title: "\(title) at Least", value: $min, prompt: "Min", width: 80)
                Text("–")
                OpenNumber(title: "\(title) at Most", value: $max, prompt: "Max", width: 80)
            }
        }
    }
}

private struct DateFilterPage: View {
    @Binding var filter: CollectionFilter
    let types: [String]

    var body: some View {
        ChoicePage(title: "Date", types: types) {
            row("From", $filter.dateFrom)
            row("To", $filter.dateTo)
        } actions: {
            Button("Clear") { filter.dateFrom = nil; filter.dateTo = nil }.disabled(filter.dateFrom == nil && filter.dateTo == nil)
        }
    }

    private func row(_ title: String, _ date: Binding<Date?>) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.headline)
            Spacer(minLength: 0)
            if let value = date.wrappedValue {
                DatePicker(title, selection: Binding(get: { value }, set: { date.wrappedValue = $0 }), displayedComponents: .date).labelsHidden()
                Button { date.wrappedValue = nil } label: { Image(systemName: "xmark").font(.footnote.bold()).foregroundStyle(.secondary).frame(width: 34, height: 34).background(Color.box(0.12), in: .circle) }
                    .buttonStyle(OpenRowStyle()).accessibilityLabel("Clear \(title)")
            } else {
                Button { date.wrappedValue = Date() } label: { PlusChip("Add Date") }.buttonStyle(OpenRowStyle())
            }
        }
        .openRow()
    }
}

private struct EncounterFilterPage: View {
    @Binding var filter: CollectionFilter
    let types: [String]

    var body: some View {
        ChoicePage(title: "Encounters", types: types) {
            RangeRow(title: "Encounters", min: $filter.minEncounters, max: $filter.maxEncounters)
            RangeRow(title: "Minutes", min: $filter.minMinutes, max: $filter.maxMinutes)
        }
    }
}

private struct FlagFilterPage: View {
    @Binding var filter: CollectionFilter
    let types: [String]
    let isShiny: Bool

    var body: some View {
        ChoicePage(title: "Flags", types: types) {
            ForEach(CollectionFilter.Flag.allCases.filter { isShiny || ($0 != .phase && $0 != .shinyCharm && $0 != .noDuration) }) { flag in
                ChoiceRow(on: filter.flags.contains(flag)) { filter.flags.formSymmetricDifference([flag]) } label: { Text(flag.name).font(.headline) }
            }
            ChoiceRow(on: filter.hasNotes) { filter.hasNotes.toggle() } label: { Text("Has Notes").font(.headline) }
            ChoiceRow(on: filter.isEvent) { filter.isEvent.toggle() } label: { Text("Event").font(.headline) }
        }
    }
}

/// A row that opens a list and shows what's chosen there.
private struct FilterLink<Page: View>: View {
    let title: String
    let chosen: [String]
    @ViewBuilder let page: () -> Page

    var body: some View {
        NavigationLink { page() } label: {
            OpenFact(title: title) {
                HStack(spacing: 8) {
                    Text(chosen.isEmpty ? "Any" : chosen.count > 2 ? "\(chosen.count) chosen" : chosen.joined(separator: ", ")).lineLimit(1)
                    OpenArrow()
                }
            }
        }
        .buttonStyle(OpenRowStyle())
    }
}

private struct BattleFilterPage: View {
    @Binding var filter: CollectionFilter
    let types: [String]
    let records: [CaughtRecord]

    var body: some View {
        ChoicePage(title: "Battle Details", types: types) {
            RangeRow(title: "Level", min: $filter.minLevel, max: $filter.maxLevel)
            FilterLink(title: "Nature", chosen: filter.natures.sorted().map { Nature.named($0)?.name ?? "Not Set" }) { NatureChoice(types: types, selection: $filter.natures) }
            link("Ability", $filter.abilities, records.compactMap(\.abilityID), none: "Not Set") { Facts.shared.ability($0)?.n }
            link("Held Item", $filter.heldItems, records.compactMap(\.heldItemID), none: "None") { Items.shared.item($0)?.name }
            link("Moves", $filter.moves, records.flatMap(\.moveIDs)) { Facts.shared.move($0)?.name }
            DexHeading(title: Text("Perfect IVs"))
            OpenChoice(options: (1...6).map { (id: $0, name: $0 == 6 ? "6" : "\($0)+", count: nil) }, shown: filter.perfectIVs ?? 0, wraps: true) {
                filter.perfectIVs = filter.perfectIVs == $0 ? nil : $0
            }
        }
    }

    /// The abilities, items or moves your catches have, by name, with the chosen ones.
    private func link(_ title: String, _ selection: Binding<Set<String>>, _ ids: [Int], none: String? = nil, name: (Int) -> String?) -> some View {
        let all = Set(ids).union(selection.wrappedValue.compactMap { Int($0) })
        let options: [(id: String, name: String)] = (none.map { [(CollectionFilter.notSet, $0)] } ?? [])
            + all.map { (String($0), name($0) ?? "#\($0)") }.sorted { $0.1 < $1.1 }
        return FilterLink(title: title, chosen: options.filter { selection.wrappedValue.contains($0.id) }.map(\.name)) {
            MultiChoicePage(title: title, types: types, selection: selection, groups: [("", options)], searchable: true)
        }
    }
}

private struct CollectorFilterPage: View {
    @Binding var filter: CollectionFilter
    let types: [String]

    var body: some View {
        ChoicePage(title: "Collector Details", types: types) {
            DexHeading(title: Text("Tera Type"))
            TypeGrid(all: CollectorDetails.teraTypes, isOn: filter.teraTypes.contains) { filter.teraTypes.formSymmetricDifference([$0]) }
            OpenToggle("No Tera Type", isOn: none(\.teraTypes)).padding(.top, 8)
            DexHeading(title: Text("Size"))
            SizeButtons(sizes: CollectorDetails.sizes, isOn: filter.sizes.contains) { filter.sizes.formSymmetricDifference([$0]) }
            OpenToggle("No Size", isOn: none(\.sizes)).padding(.vertical, 8)
            FilterLink(title: "Marks", chosen: filter.marks.sorted().map { $0 == CollectionFilter.notSet ? "None" : Ribbons.shared.markName($0) }) {
                MultiChoicePage(title: "Marks", types: types, selection: $filter.marks,
                                groups: [("", [(CollectionFilter.notSet, "None")] + Ribbons.shared.marks.map { ($0.id, $0.name) })], searchable: true)
            }
            FilterLink(title: "Ribbons", chosen: filter.ribbons.sorted().map { $0 == CollectionFilter.notSet ? "None" : Ribbons.shared.ribbonName($0) }) {
                MultiChoicePage(title: "Ribbons", types: types, selection: $filter.ribbons,
                                groups: [("", [(CollectionFilter.notSet, "None")])]
                                    + Dictionary(grouping: Ribbons.shared.ribbons, by: \.generation).sorted { $0.key > $1.key }
                                    .map { ("Generation \($0.key)", $0.value.map { ($0.id, $0.name) }) }, searchable: true)
            }
            OpenToggle("Alpha", isOn: $filter.isAlpha).padding(.top, 8)
        }
    }

    private func none(_ path: WritableKeyPath<CollectionFilter, Set<String>>) -> Binding<Bool> {
        Binding(get: { filter[keyPath: path].contains(CollectionFilter.notSet) }, set: { _ in filter[keyPath: path].formSymmetricDifference([CollectionFilter.notSet]) })
    }
}
