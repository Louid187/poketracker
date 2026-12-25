import SwiftData
import SwiftUI

/// A foldable part of a save file's grid: a part of the Dex, a region of the National Dex, or 50 numbers.
struct DexPart: Identifiable, Equatable {
    let id: String
    let name: String
    /// Three Pokémon ids that stand for it.
    let faces: [Int]
    /// What the search and filter show.
    let places: [Int]
    let have: Int
    let total: Int

    static let size = 50

    static func parts(_ dex: RegionalDex, shows: (Int) -> Bool, has: (Int) -> Bool, pokedex: Pokedex = .shared) -> [DexPart] {
        var placed = Set<Int>(), out: [DexPart] = []
        let several = dex.sections.filter { $0.id != "forms" }.count > 1
        func add(_ id: String, _ name: String, _ all: [Int], faces: [Int]? = nil) {
            guard !all.isEmpty else { return }
            out.append(DexPart(id: id, name: name, faces: faces ?? all.prefix(3).map(dex.pokemonID), places: all.filter(shows),
                               have: all.filter(has).count, total: all.count))
        }
        for s in dex.sections {
            // A species in two parts keeps its place in the first one, as in the boxes.
            let all = s.species.filter { placed.insert($0).inserted }
            if s.id == "national" {
                let regions = Dictionary(grouping: all) { pokedex.base(of: pokedex.species(of: $0))?.generation ?? 0 }
                for g in regions.keys.sorted() { add("region\(g)", DexRegion.name(g), regions[g]!, faces: DexRegion.faces(g)) }
            } else if several || s.id == "forms" {
                add(s.id, s.name, all)
            } else {
                for start in stride(from: 0, to: all.count, by: size) {
                    let part = Array(all[start..<min(start + size, all.count)])
                    add("\(start)", String(format: "%03d – %03d", s.number(of: part[0]), s.number(of: part[part.count - 1])), part)
                }
            }
        }
        return out.filter { !$0.places.isEmpty }
    }
}

/// A save file: its Dex with progress, as a grid in parts or one box at a time.
struct ProfileDexView: View {
    let profile: GameProfile
    /// The path of the screen's navigation stack, to open Pokémon.
    @Binding var path: NavigationPath
    /// Shows the boxes at this species' place, without filters.
    var target: Int?
    /// The menu of the save files, in place of the name.
    var scope: AnyView?
    var onDelete: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("profileMissingOnly") private var missingOnly = false
    @AppStorage(ProfileLayout.key) private var layoutRaw = ""
    @AppStorage("collectionLayout") private var collectionLayoutRaw = CollectionLayout.grid.rawValue
    @AppStorage("collectionMode") private var modeRaw = CollectionMode.shiny.rawValue
    @AppStorage("boxesCombined") private var boxesCombined = true
    @AppStorage("filter.profile") private var filterRaw = ""
    /// The parts that aren't as they start: the first is open, the others are folded.
    @AppStorage("profileParts") private var turnedParts = ""
    @State private var showingFilter = false
    @State private var editing = false
    @State private var newRun: Run.Kind?
    @Query private var teams: [Team]
    @State private var search = ""
    @FocusState private var searching: Bool
    @State private var fill = BoxFill()
    @State private var pick = TeamPick()
    /// Marking Pokémon: nothing else can be changed.
    private var busy: Bool { fill.active || pick.active }
    /// The box on screen.
    @State private var box: Int?
    @Environment(\.paneOpener) private var opener
    private let store = GameDataStore.shared
    private let slotSettings = FormSlotSettings()
    private var slots: FormSlots { slotSettings.value }

    var body: some View {
        let own = allRecords.filter { $0.profileID == profile.id }
        let records = only.map { mode in own.filter { $0.isShiny == mode.isShiny } } ?? own
        if let full = profile.dex {
            // Never-shiny Pokémon aren't missing shinies.
            let dex = only == .shiny ? full.shinyOnly(keeping: Set(records.compactMap { Pokedex.shared.entry($0.currentPokemonID)?.dex })) : full
            let progress = ProfileProgress(dex: dex, records: own, manual: profile.registered, only: only)
            let places = dex.adding(slots, generation: profile.game.generation)
            let shown = slots.on ? ProfileProgress(progress, dex: places, slots: slots, records: records) : progress
            let bySpecies = group(records, places)
            if target != nil {
                placeBoxes(dex: places, progress: shown, bySpecies: bySpecies)
            } else {
                page(dex: places, progress: shown, total: progress, bySpecies: bySpecies)
            }
        } else {
            ContentUnavailableView("No Regional Dex", systemImage: "book.closed",
                                   description: profile.game.nameText)
        }
    }

    private func group(_ records: [CaughtRecord], _ dex: RegionalDex) -> [Int: [CaughtRecord]] {
        let places = Set(dex.species)
        return Dictionary(grouping: records) { r in
            let slot = slots.slot(of: r)
            return places.contains(slot) && FormList.isExtra(slot) ? slot : Pokedex.shared.entry(r.currentPokemonID)?.dex ?? 0
        }
    }

    /// All shows shiny and normal together, and Fill Boxes adds normal catches there.
    private var combined: Bool { boxesCombined || target != nil }
    private var mode: CollectionMode { combined ? .normal : CollectionMode(rawValue: modeRaw) ?? .shiny }
    /// The one kind shown, nil for both.
    private var only: CollectionMode? { combined ? nil : mode }
    private var layout: CollectionLayout { ProfileLayout.resolve(layoutRaw, collection: collectionLayoutRaw) }

    // MARK: The page

    private func page(dex: RegionalDex, progress: ProfileProgress, total: ProfileProgress, bySpecies: [Int: [CaughtRecord]]) -> some View {
        let to = waiting(bySpecies)
        // Places that already have a catch of this kind (shiny or normal) can't be marked.
        let taken = Set(bySpecies.filter { $0.value.contains { $0.isShiny == mode.isShiny && $0.currentlyIn == nil } }.keys)
        return ScrollViewReader { proxy in OpenPage(title: profile.displayName, types: profile.cover.flatMap(Pokedex.shared.entry)?.types ?? ["normal"], find: { searching = true }, pullsSearch: !fill.active) {
            if fill.active { BoxFillTop(count: fill.marked.count) } else { top(total, forms: progress, bySpecies: bySpecies, waiting: to) }
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            if !busy {
                if let run = profile.run {
                    PaneLink(value: RunRoute(profileID: profile.id)) {
                        tile(run.name, "\(run.alive.count) alive · \(run.graveyard.count) lost", run.isSoulLink ? "link" : "heart.fill", .red)
                    }
                    .buttonStyle(OpenRowStyle()).padding(.bottom, 8)
                }
                if let team = Team.current(of: profile.id, in: teams) {
                    PaneLink(value: TeamRoute.save(profile.id)) {
                        let there = TeamProgress.owners(team, allRecords).count
                        tile(team.displayName, "\(there) of \(team.members.count) in your team", "person.3.fill", .cyan)
                    }
                    .buttonStyle(OpenRowStyle()).padding(.bottom, 8)
                }
                tools(total)
            }
            controls
            if layout == .boxes {
                pager(dex: dex, progress: progress, bySpecies: bySpecies, waiting: to, taken: taken, proxy)
            } else {
                grid(dex: dex, progress: progress, bySpecies: bySpecies, waiting: to)
            }
        } actions: {
            if !busy {
                Menu {
                    let goals = DexGoal.choices(for: profile.game)
                    if goals.count > 1 {
                        Picker("Goal", systemImage: "target", selection: Binding(get: { profile.goal }, set: {
                            profile.goal = $0
                            try? context.save()
                        })) {
                            ForEach(goals, id: \.self) { Text($0.name(in: profile.game)).tag($0) }
                        }
                        .pickerStyle(.menu)
                    }
                    if let region = GameProfile.region(of: profile.game) {
                        Picker("Show As", systemImage: "map", selection: Binding(get: { profile.region != nil }, set: {
                            profile.asRegionRaw = $0
                            try? context.save()
                        })) {
                            Text(profile.game.name).tag(false)
                            Text(region.name).tag(true)
                        }
                        .pickerStyle(.menu)
                    }
                    Toggle("Missing Only", systemImage: "circle.dashed", isOn: $missingOnly)
                    if profile.run == nil {
                        Button("New Run", systemImage: "heart") { newRun = .nuzlocke }
                    }
                    Button("New Team", systemImage: "person.3") { withAnimation(.snappy) { pick.active = true } }
                    Button("Edit Profile", systemImage: "slider.horizontal.3") { editing = true }
                } label: {
                    Label("Profile", systemImage: "ellipsis")
                }
            }
        } }
        .modifier(BoxFillControls(fill: $fill, isShiny: mode.isShiny, game: profile.game) { game, date in
            let ids = dex.species.filter { fill.marked.contains($0) && !taken.contains($0) }.map { dex.pokemonID($0) }
            BoxFill.add(ids, isShiny: mode.isShiny, game: game, date: date, profile: profile, existing: [], in: context)
        })
        .modifier(TeamPickControls(pick: $pick, profileID: profile.id) {
            TeamPick.members($0, pokemonID: { FormList.source(dex.pokemonID($0)) }) { s in
                // Shiny or normal, whichever there is; the shown kind first.
                let own = group(allRecords.filter { $0.profileID == profile.id && $0.currentlyIn == nil }, dex)[s] ?? []
                let shown = own.filter { r in only.map { r.isShiny == $0.isShiny } ?? true }
                return shown.isEmpty ? own : shown
            }
        })
        .tabBarHidden(busy)
        .navigationBarBackButtonHidden(busy)
        .appSheet(isPresented: $showingFilter) { 
            FilterSheet(filter: filter, mode: mode, inSaveFile: true, types: profile.cover.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]) { f in
                dex.species.count { visible($0, progress, bySpecies, dex, f) }
            }
        }
        .appSheet(isPresented: $editing) { ProfileEditView(profile: profile, onDelete: onDelete) }
        .appSheet(item: $newRun) { RunSettingsView(profile: profile, kind: $0) }
        .modifier(QuickActionHost())
        .onChange(of: profile.id) { _, _ in
            fill = BoxFill()
            pick = TeamPick()
            box = nil
            search = ""
        }
    }

    private func top(_ p: ProfileProgress, forms: ProfileProgress, bySpecies: [Int: [CaughtRecord]], waiting to: [Int: [CaughtRecord]]) -> some View {
        let evolve = p.dex.species.filter { p.state($0) != .owned && to[$0] != nil }.count
        let extras = slots.on ? forms.dex.species.filter(FormList.isExtra) : []
        let shinies = combined ? p.dex.species.filter { bySpecies[$0]?.contains { $0.isShiny && $0.currentlyIn == nil } ?? false }.count : 0
        return VStack(alignment: .leading, spacing: 10) {
            if let scope {
                scope.disabled(busy)
            } else {
                OpenChip { Label(profile.displayName, systemImage: "gamecontroller.fill") }
            }
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if profile.displayName != profile.game.name { Text(profile.game.name).font(.headline).opacity(0.75) }
                    OpenTitle(profile.goal.title(in: profile.game))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(p.done)").font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                        Text("of \(p.total)").font(.title3.bold()).opacity(0.75)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 8)
                if let cover = profile.cover { SpriteView(id: cover, shiny: false).frame(width: 140, height: 124).accessibilityHidden(true) }
            }
            OpenBar(share: Double(p.done) / Double(max(p.total, 1)), color: .primary, height: 10)
            WrapLayout(spacing: 8) {
                OpenChip { Label("\(p.ownedCount) Owned", systemImage: "checkmark.circle.fill") }
                if p.done > p.ownedCount { count(p.done - p.ownedCount, "Registered", "book.closed.fill") }
                if shinies > 0 { count(shinies, "Shiny", "sparkles") }
                if !extras.isEmpty {
                    OpenChip { Label("\(extras.filter(forms.owned.contains).count) / \(extras.count)", systemImage: "square.on.square") }
                        .accessibilityElement()
                        .accessibilityLabel("\(extras.filter(forms.owned.contains).count) of \(extras.count) Forms")
                }
                evolveChip(evolve)
            }
            FillSegments(options: [(id: "all", name: "All")] + CollectionMode.allCases.map { (id: $0.rawValue, name: $0.name) }, shown: Binding(
                get: { boxesCombined ? "all" : modeRaw },
                set: {
                    boxesCombined = $0 == "all"
                    if $0 != "all" { modeRaw = $0 }
                }))
                .disabled(busy)
        }
        .padding(.bottom, 34)
    }

    private func count(_ n: Int, _ name: String, _ icon: String) -> some View {
        OpenChip { Label("\(n)", systemImage: icon) }.accessibilityElement().accessibilityLabel("\(n) \(name)")
    }

    /// Shows only the catches waiting to evolve, as in the Collection.
    @ViewBuilder private func evolveChip(_ n: Int) -> some View {
        let on = filter.wrappedValue.status == .needsEvolution
        if n > 0 || on {
            Button { withAnimation { filter.wrappedValue.status = on ? .all : .needsEvolution } } label: {
                OpenChip {
                    HStack(spacing: 6) {
                        EvolveMark()
                        Text("\(n) to Evolve")
                        if on { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    /// What's Missing and the TMs.
    private func tools(_ p: ProfileProgress) -> some View {
        HStack(spacing: 8) {
            if p.done < p.total {
                PaneLink(value: MissingRoute(profileID: profile.id, only: only)) {
                    tile("What's Missing", "\(p.total - p.done) Pokémon", "map.fill", .green)
                }
            }
            if profile.game != .legendsArceus {
                PaneLink(value: FactRoute.machines(profile.id)) {
                    let names = store.items(profile.game)?.machineNames ?? []
                    tile("TMs", names.isEmpty ? nil : "\(names.filter(profile.machines.contains).count) / \(names.count)", "opticaldisc.fill", .orange)
                }
            }
        }
        .buttonStyle(OpenRowStyle())
        .disabled(busy)
        .padding(.bottom, 10)
    }

    private func tile(_ name: String, _ detail: String?, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.title2).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.headline)
                if let detail { Text(detail).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxHeight: .infinity)
        .background(Color.box(0.08), in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    /// Search, filter and layout.
    private var controls: some View {
        let active = filter.wrappedValue.activeCount
        return HStack(spacing: 8) {
            OpenSearch(prompt: "Name or number", text: $search, type: "dark", focus: $searching)
            Button { showingFilter = true } label: { RoundIcon(name: "line.3.horizontal.decrease", on: active > 0) }
                .buttonStyle(.plain)
                .accessibilityLabel(active > 0 ? "Filter (\(active))" : "Filter")
                .disabled(fill.active)
            Menu {
                Picker("Layout", selection: Binding(get: { layout.rawValue }, set: { layoutRaw = $0 })) {
                    ForEach(ProfileLayout.choices, id: \.self) {
                        Label($0.name, systemImage: $0.icon).tag($0.rawValue)
                    }
                }
                FormSlotMenu()
                if layout == .boxes { OneBoxToggle() }
            } label: {
                RoundIcon(name: layout.icon)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("View")
            .disabled(busy)
        }
        .padding(.bottom, 10)
    }

    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    // MARK: Places

    private func tile(_ s: Int, _ dex: RegionalDex, _ progress: ProfileProgress, _ bySpecies: [Int: [CaughtRecord]], _ to: [Int: [CaughtRecord]],
                      taken: Set<Int> = [], number: Int? = nil) -> some View {
        let id = dex.pokemonID(s)
        let state = progress.state(s), here = (bySpecies[s] ?? []).filter { $0.currentlyIn == nil }
        let coming = state == .owned ? [] : to[s] ?? []
        let marked = pick.active ? pick.places.contains(s) : fill.active && !taken.contains(s) && fill.marked.contains(s)
        let missing = state == .missing && coming.isEmpty && !marked
        let exclusive = missing ? Availability.shared.exclusiveTo(species: Pokedex.shared.species(of: s), missingFrom: profile.game) : []
        let outside = missing && profile.isOutside(s)
        return Group {
            if let entry = Pokedex.shared.entry(id) {
                CollectionTile(entry: entry, state: DexState(
                    caught: state == .owned,
                    // Only a shiny that is still in the save.
                    shiny: marked ? mode.isShiny : (state == .owned ? here : coming).contains(where: \.isShiny),
                    waiting: !coming.isEmpty, evolves: here.contains(where: \.isWaitingToEvolve), marked: marked,
                    registered: state == .registered && coming.isEmpty),
                               number: number != nil, radius: number != nil ? 14 : 10, label: number.map { String(format: "%03d", $0) })
            }
        }
        .overlay(alignment: .topTrailing) {
            Group {
                if marked || !coming.isEmpty || state == .owned {
                } else if state == .registered {
                    Image(systemName: "book.closed.fill").foregroundStyle(.cyan)
                } else if outside {
                    Image(systemName: "nosign").foregroundStyle(Color.ink.opacity(0.6))
                } else if progress.mythical.contains(s), exclusive.isEmpty {
                    Image(systemName: "sparkle").foregroundStyle(.purple)
                }
            }
            .font(.caption).padding(4).allowsHitTesting(false).accessibilityHidden(true)
        }
        .overlay(alignment: .top) {
            if let first = exclusive.first {
                Text(first.name + (exclusive.count > 1 ? " +" : ""))
                    .font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(first.badgeColor, in: .capsule)
                    .foregroundStyle(first.badgeTextColor)
                    .padding(3)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityHint(outside ? "Not in this game" : "")
    }

    @ViewBuilder private func link(_ s: Int, _ dex: RegionalDex, _ progress: ProfileProgress, _ catches: [CaughtRecord], radius: CGFloat, @ViewBuilder label: () -> some View) -> some View {
        if pick.active {
            Button { pick.toggle(s) } label: { label() }.buttonStyle(OpenRowStyle())
        } else if let route = route(s, dex) {
            PaneLink(value: route) { label() }
                .buttonStyle(OpenRowStyle())
                .roundedPreview(radius)
                .quickMenu(dex.pokemonID(s), profile: profile, registered: mark(s, progress), catches: catches)
        }
    }

    // MARK: Grid

    private func grid(dex: RegionalDex, progress: ProfileProgress, bySpecies: [Int: [CaughtRecord]], waiting to: [Int: [CaughtRecord]]) -> some View {
        let parts = DexPart.parts(dex, shows: { visible($0, progress, bySpecies, dex) }, has: { progress.state($0) != .missing })
        let few = parts.reduce(0) { $0 + $1.places.count } <= 150
        // Few enough to look at without unfolding anything.
        let all = isSearching || parts.count == 1 || ((!filterRaw.isEmpty || missingOnly) && few)
        let turned = Set(turnedParts.split(separator: ",").map(String.init))
        let numbers = Dictionary(dex.sections.flatMap { s in s.species.enumerated().map { ($0.element, s.numbers?[$0.element] ?? $0.offset + 1) } },
                                 uniquingKeysWith: { a, _ in a })
        return Group {
            if parts.isEmpty { ContentUnavailableView("No Pokémon", systemImage: "line.3.horizontal.decrease.circle") }
            ForEach(Array(parts.enumerated()), id: \.element.id) { i, part in
                let key = "\(profile.id.uuidString.prefix(8)).\(profile.goal.raw).\(part.id)"
                let open = all || (i == 0) != turned.contains(key)
                VStack(spacing: 10) {
                    Button {
                        withAnimation(.snappy) { turnedParts = turned.symmetricDifference([key]).sorted().joined(separator: ",") }
                    } label: {
                        RegionHeader(name: part.name, faces: part.faces, have: part.have, total: part.total, open: open, shiny: mode.isShiny)
                    }
                    .buttonStyle(OpenRowStyle())
                    .disabled(all)
                    if open {
                        LazyVGrid(columns: CollectionView.columns, spacing: 6) {
                            ForEach(part.places, id: \.self) { s in
                                link(s, dex, progress, bySpecies[s] ?? [], radius: 14) { tile(s, dex, progress, bySpecies, to, number: numbers[s] ?? 0) }
                            }
                        }
                    }
                }
                .padding(12)
                .background(Color.box(0.07), in: .rect(cornerRadius: 18))
                .padding(.bottom, 8)
            }
        }
    }

    // MARK: Boxes

    private func pager(dex: RegionalDex, progress: ProfileProgress, bySpecies: [Int: [CaughtRecord]], waiting to: [Int: [CaughtRecord]],
                       taken: Set<Int>, _ proxy: ScrollViewProxy) -> some View {
        let boxes = ProfileBox.boxes(dex).filter { !isSearching || $0.species.contains { visible($0, progress, bySpecies, dex) } }
        return OpenBoxes(boxes: boxes.map {
            let count = $0.count(progress)
            return BoxInfo(number: $0.number, range: $0.range, have: count.have, total: count.total)
        }, box: $box, fill: $fill, shiny: mode.isShiny, markable: { i in
            boxes[i].species.filter {
                progress.state($0) != .owned && !progress.mythical.contains($0) && !profile.isOutside($0) && visible($0, progress, bySpecies, dex)
            }
        }, jump: { id in withAnimation { proxy.scrollTo(id, anchor: .top) } }) { i, slot in
            let s = boxes[i].species[slot]
            let place = tile(s, dex, progress, bySpecies, to, taken: taken).opacity(visible(s, progress, bySpecies, dex) ? 1 : 0.2)
            if fill.active {
                Button { fill.toggle(s) } label: { place }.buttonStyle(OpenRowStyle()).disabled(taken.contains(s))
            } else {
                link(s, dex, progress, bySpecies[s] ?? [], radius: 10) { place }
            }
        }
    }

    /// Only to look at one place, from a route plan.
    private func placeBoxes(dex: RegionalDex, progress: ProfileProgress, bySpecies: [Int: [CaughtRecord]]) -> some View {
        let boxes = ProfileBox.boxes(dex), to = waiting(bySpecies)
        return BoxPlacePage(place: profile.displayName, pokemonID: target.map(dex.pokemonID) ?? 0, boxes: boxes.map {
            let count = $0.count(progress)
            return BoxInfo(number: $0.number, range: $0.range, have: count.have, total: count.total)
        }, target: target.flatMap { t in boxes.first { $0.species.contains(t) }?.number }) { i, slot in
            let s = boxes[i].species[slot]
            link(s, dex, progress, bySpecies[s] ?? [], radius: 10) { tile(s, dex, progress, bySpecies, to) }.targetBorder(s == target)
        }
    }

    // MARK: Parts

    /// What is still in the save and waiting to evolve, by the species it will be.
    private func waiting(_ bySpecies: [Int: [CaughtRecord]]) -> [Int: [CaughtRecord]] {
        let here = bySpecies.values.flatMap { $0 }.filter { $0.currentlyIn == nil }
        let species = WaitingToEvolve(here).bySpecies
        return slots.on ? species.merging(slots.waiting(here).filter { FormList.isExtra($0.key) }) { a, _ in a } : species
    }

    private var filter: Binding<CollectionFilter> {
        Binding(get: { FilterStore.decode(filterRaw, as: CollectionFilter.self) ?? CollectionFilter() },
                set: { filterRaw = $0.isEmpty ? "" : FilterStore.encode($0) })
    }

    private func visible(_ species: Int, _ progress: ProfileProgress, _ bySpecies: [Int: [CaughtRecord]], _ dex: RegionalDex,
                         _ other: CollectionFilter? = nil) -> Bool {
        if missingOnly && progress.state(species) != .missing { return false }
        // Nothing to decode while there is no filter.
        let f = other ?? (filterRaw.isEmpty ? CollectionFilter() : filter.wrappedValue)
        if !f.isEmpty && !f.matches(species: dex.pokemonID(species), state: progress.state(species),
                                                              records: bySpecies[species] ?? []) { return false }
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        if let n = Int(q.trimmingCharacters(in: CharacterSet(charactersIn: "#"))) { return Pokedex.shared.species(of: species) == n }
        return (FormList.isExtra(species) ? Pokedex.shared.entry(species) : Pokedex.shared.base(of: species))?.matches(q) ?? false
    }

    private func show<V: Hashable>(_ value: V) {
        if let opener { opener(value) } else { path.append(value) }
    }

    private func route(_ species: Int, _ dex: RegionalDex) -> PokemonRoute? {
        Pokedex.shared.entry(dex.pokemonID(species)).map { PokemonRoute(entry: $0, profileID: profile.id) }
    }

    /// The state of the Registered mark; nil where it can't be set.
    private func mark(_ species: Int, _ progress: ProfileProgress) -> Bool? {
        if FormList.isExtra(species) || progress.state(species) == .owned || only == .shiny { return nil }
        if profile.registered.contains(species) { return true }
        return progress.state(species) == .missing ? false : nil
    }
}
