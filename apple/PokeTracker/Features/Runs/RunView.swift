import SwiftData
import SwiftUI

/// The pages of a save file's run (0.9.5).
struct RunRoute: Hashable {
    enum Page { case team, places, graveyard }
    let profileID: UUID
    var page = Page.team
}

struct RunRouteView: View {
    let route: RunRoute
    @Query private var profiles: [GameProfile]

    var body: some View {
        if let profile = profiles.first(where: { $0.id == route.profileID }), let run = profile.run {
            switch route.page {
            case .team: RunView(profile: profile, run: run)
            case .places: RunPlacesView(profile: profile, run: run)
            case .graveyard: GraveyardView(profile: profile, run: run)
            }
        } else {
            ContentUnavailableView("No Run", systemImage: "heart.slash")
        }
    }
}

/// How a Pokémon of a run looks now: from its catch, or as it was met.
struct RunMon {
    let id: Int?
    let name: String
    let level: Int?
    var shiny = false

    init(_ e: Run.Encounter, _ records: [CaughtRecord]) {
        let r = e.record.flatMap { id in records.first { $0.id == id } }
        id = r?.currentPokemonID ?? e.pokemon
        name = r.flatMap { $0.nickname.isEmpty ? nil : $0.nickname } ?? id.map(Pokedex.shared.name) ?? "?"
        level = r?.level
        shiny = r?.isShiny ?? false
    }

    init(_ s: Run.Side?) {
        id = s?.pokemon
        name = s?.nickname.flatMap { $0.isEmpty ? nil : $0 } ?? id.map(Pokedex.shared.name) ?? " "
        level = s?.level
    }

    var types: [String] { id.flatMap(Pokedex.shared.entry)?.types ?? [] }
}

/// The forms that open from a run's pages.
enum RunSheet: Identifiable {
    case new(String?), edit(UUID), lost(UUID), settings
    var id: String {
        switch self {
        case .new: "new"
        case .edit(let id): "edit\(id)"
        case .lost(let id): "lost\(id)"
        case .settings: "settings"
        }
    }
}

private struct RunSheets: ViewModifier {
    let profile: GameProfile
    @Binding var sheet: RunSheet?

    func body(content: Content) -> some View {
        content.appSheet(item: $sheet) { s in
            switch s {
            case .new(let place): EncounterForm(profile: profile, id: nil, place: place) { sheet = $0 }
            case .edit(let id): EncounterForm(profile: profile, id: id, place: nil) { sheet = $0 }
            case .lost(let id): LostForm(profile: profile, id: id)
            case .settings: RunSettingsView(profile: profile, kind: nil)
            }
        }
    }
}

@MainActor
enum RunActions {
    /// Changes the run and offers Undo; `also` undoes what came with it.
    static func change(_ profile: GameProfile, _ title: String? = nil, in context: ModelContext, also: (() -> Void)? = nil, _ edit: (inout Run) -> Void) {
        guard var run = profile.run else { return }
        let before = profile.savedRun
        edit(&run)
        profile.run = run
        try? context.save()
        guard let title else { return }
        TrashUndo.shared.offerAdded(title) {
            also?()
            profile.savedRun = before
            try? context.save()
        }
    }

    static func delete(_ profile: GameProfile, in context: ModelContext) {
        guard let run = profile.run else { return }
        let before = profile.savedRun
        profile.run = nil
        try? context.save()
        TrashUndo.shared.offerAdded("\(run.name) deleted") {
            profile.savedRun = before
            try? context.save()
        }
    }
}

/// The run's first page: the team, the next place, and the ways to the rest (user's idea 1; idea 4 for a Soul Link).
struct RunView: View {
    let profile: GameProfile
    let run: Run
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @State private var sheet: RunSheet?
    @State private var deleting = false
    @State private var export: TeamSheet?

    var body: some View {
        let records = allRecords.filter { $0.profileID == profile.id }
        let team = run.inTeam, box = run.inBox
        OpenPage(title: profile.title(of: run), types: types(team, records)) {
            top
        } content: {
            Color.clear.frame(height: 14)
            HStack(alignment: .firstTextBaseline) {
                DexHeading(title: Text("Team"), count: run.isSoulLink ? team.count : nil)
                if let cap = run.levelCap { Text("Level Cap \(cap)").font(.headline).foregroundStyle(.secondary).fixedSize() }
            }
            RunGroup(run: run, encounters: team, records: records, menu: menu) { sheet = .edit($0) }
            if team.isEmpty { Text("Nobody yet").foregroundStyle(.secondary).openRow() }
            NextPlace(profile: profile, run: run) { sheet = .new($0) }.padding(.top, 8)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                PaneLink(value: RunRoute(profileID: profile.id, page: .places)) {
                    RunTile(title: "Places", detail: "\(run.places.count) done", symbol: "map.fill", type: "grass")
                }
                PaneLink(value: RunRoute(profileID: profile.id, page: .graveyard)) {
                    RunTile(title: "Graveyard", detail: "\(run.graveyard.count) lost", symbol: "cross.fill", type: "ghost")
                }
                Button { sheet = .settings } label: { RunTile(title: "Rules", detail: "\(run.rulesOn) on", symbol: "checklist", type: "fighting") }
            }
            .buttonStyle(OpenRowStyle())
            .padding(.top, 8)
            if !box.isEmpty {
                DexHeading(title: Text("Box"), count: box.count)
                RunGroup(run: run, encounters: box, records: records, menu: menu) { sheet = .edit($0) }
            }
        } actions: {
            Menu {
                Button("Edit Run", systemImage: "slider.horizontal.3") { sheet = .settings }
                if !team.isEmpty {
                    Button("Export Team", systemImage: "square.and.arrow.up") {
                        export = .export(team.compactMap { e in
                            e.record.flatMap { id in records.first { $0.id == id } }.map(TeamMember.init) ?? e.pokemon.map(TeamMember.init(pokemon:))
                        }, profile.game)
                    }
                }
                Button("Delete Run", systemImage: "trash", role: .destructive) { deleting = true }
            } label: { Label("Run", systemImage: "ellipsis") }
            .confirmationDialog("Delete this run? Its Pokémon stay in your collection.", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete Run", role: .destructive) {
                    dismiss()
                    RunActions.delete(profile, in: context)
                }
            }
        }
        .modifier(RunSheets(profile: profile, sheet: $sheet))
        .teamSheets($export)
    }

    /// The first of the team, in a Soul Link with the partner's.
    private func types(_ team: [Run.Encounter], _ records: [CaughtRecord]) -> [String] {
        let own = team.first.map { RunMon($0, records).types } ?? []
        let usual = profile.cover.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]
        guard run.isSoulLink else { return own.isEmpty ? usual : [own[0]] }
        let other = RunMon(team.first?.partner).types.first ?? run.partnerGame?.mascot.flatMap(Pokedex.shared.entry)?.types.first
        return [own.first ?? usual[0], other].compactMap { $0 }
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 10) {
            OpenTitle(profile.title(of: run))
            if run.isSoulLink {
                OpenChip {
                    HStack(spacing: 6) {
                        Image(systemName: "link")
                        Text(run.partnerName)
                        run.partnerGame?.nameText
                    }
                }
            }
            HStack(spacing: 26) {
                number(run.alive.count, run.isSoulLink ? "Pairs Alive" : "Alive")
                number(run.graveyard.count, run.isSoulLink ? "Pairs Lost" : "Lost")
                if !run.isSoulLink { number(run.places.count, "Places") }
            }
        }
        .padding(.bottom, 34)
    }

    private func number(_ n: Int, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(n)").font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit()).contentTransition(.numericText())
            Text(title).font(.headline).opacity(0.75)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func menu(_ e: Run.Encounter) -> some View {
        let isIn = run.team.contains(e.id)
        if isIn || run.inTeam.count < Run.teamSize {
            Button(isIn ? "Move to Box" : "Add to Team", systemImage: isIn ? "archivebox" : "person.3") {
                withAnimation { RunActions.change(profile, in: context) { $0.setTeam(e.id, !isIn) } }
            }
        }
        Button("Edit", systemImage: "pencil") { sheet = .edit(e.id) }
        Button("Lost", systemImage: "cross") { sheet = .lost(e.id) }
    }
}

/// The next route, or a place to choose.
private struct NextPlace: View {
    let profile: GameProfile
    let run: Run
    let add: (String?) -> Void
    @State private var places: [String] = []

    var body: some View {
        let place = run.nextPlace(in: places)
        Button { add(place) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    if place != nil { Text("Next Place").font(.subheadline.weight(.semibold)).opacity(0.75) }
                    Text(place.map { Terms.place($0) } ?? (run.isSoulLink ? "New Pair" : "New Encounter")).font(.title2.bold())
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Image(systemName: "plus").font(.title2.bold()).foregroundStyle(.black).frame(width: 44, height: 44).background(Color.chosen, in: .circle)
            }
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 14).frame(minHeight: 70)
            .background { ColorFill(color: Color(white: 0.36)) }
            .clipShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
        .task {
            guard EncounterStore.hasData(profile.game) else { return }
            await EncounterStore.shared.load(profile.game)
            places = EncounterStore.shared.file(profile.game)?.locations.map(\.name) ?? []
        }
    }
}

/// A way to another page of the run.
private struct RunTile: View {
    let title: String
    let detail: String
    let symbol: String
    let type: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: symbol).font(.title2.bold()).foregroundStyle(AppLook.shared.colored ? .white : Color.accentColor)
            Spacer(minLength: 8)
            Text(title).font(.headline)
            Text(detail).font(.subheadline.monospacedDigit()).opacity(0.8)
        }
        .foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .background {
            TypeShade.tile(type)
            CornerFill(.black.opacity(0.18))
        }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// The living of a run: three tiles in a row, or pairs over the full width.
private struct RunGroup<M: View>: View {
    let run: Run
    let encounters: [Run.Encounter]
    let records: [CaughtRecord]
    let menu: (Run.Encounter) -> M
    let open: (UUID) -> Void

    var body: some View {
        if run.isSoulLink {
            let clashes = run.has(.types) ? clashes : []
            VStack(spacing: 8) {
                ForEach(encounters) { e in
                    button(e) { PairCard(place: e.place, own: RunMon(e, records), other: RunMon(e.partner), cap: run.levelCap, clash: clashes.contains(e.id)) }
                }
            }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(encounters) { e in button(e) { MonTile(mon: RunMon(e, records), cap: run.levelCap) } }
            }
        }
    }

    /// Pairs whose first type another Pokémon of the team has too.
    private var clashes: Set<UUID> {
        let types = run.inTeam.map { e in (e.id, [RunMon(e, records).types.first, RunMon(e.partner).types.first].compactMap { $0 }) }
        let count = Dictionary(grouping: types.flatMap(\.1), by: { $0 }).mapValues(\.count)
        return Set(types.filter { $0.1.contains { count[$0, default: 0] > 1 } }.map(\.0))
    }

    private func button(_ e: Run.Encounter, @ViewBuilder label: () -> some View) -> some View {
        Button { open(e.id) } label: { label() }
            .buttonStyle(OpenRowStyle())
            .roundedPreview(18)
            .contextMenu { menu(e) }
    }
}

/// "Lv. 16", red above the cap.
private struct LevelText: View {
    let level: Int?
    let cap: Int?
    var body: some View {
        let over = level.map { l in cap.map { l > $0 } ?? false } ?? false
        Text(level.map { "Lv. \($0)" } ?? " ").font(.caption.weight(.semibold).monospacedDigit())
            .padding(.horizontal, over ? 6 : 0)
            .background(over ? .red : .clear, in: .capsule)
            .foregroundStyle(over ? .white : Color.ink.opacity(0.8))
            .accessibilityHint(over ? "Above the level cap" : "")
    }
}

private struct MonTile: View {
    let mon: RunMon
    let cap: Int?
    var body: some View {
        VStack(spacing: 1) {
            SpriteView(id: mon.id ?? 0, shiny: mon.shiny).frame(width: 74, height: 68)
            Text(mon.name).font(.headline)
            LevelText(level: mon.level, cap: cap)
        }
        .foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(8)
        .frame(maxWidth: .infinity)
        .background { TypeFill(pokemonID: mon.id ?? 0) }
        .clipShape(.rect(cornerRadius: 18))
        .shinyBorder(mon.shiny, radius: 18)
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// Both halves of a pair on one card, each on its own color.
struct PairCard: View {
    let place: String
    let own: RunMon
    let other: RunMon
    var cap: Int?
    var clash = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Terms.place(place)).font(.subheadline.weight(.semibold)).opacity(0.85)
            HStack(spacing: 6) {
                SpriteView(id: own.id ?? 0, shiny: own.shiny).frame(width: 52, height: 52)
                name(own, .leading)
                Image(systemName: clash ? "exclamationmark.triangle.fill" : "link").font(.footnote.bold())
                    .foregroundStyle(clash ? .yellow : .white).frame(width: 28, height: 28).background(.black.opacity(0.7), in: .circle)
                    .accessibilityLabel(clash ? "Shared type" : "Linked with")
                name(other, .trailing)
                Group {
                    if let id = other.id { SpriteView(id: id, shiny: false) } else { Image(systemName: "questionmark").font(.title.bold()).opacity(0.6) }
                }
                .frame(width: 52, height: 52)
            }
        }
        .foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background { PairFill(first: own.types.first, second: other.types.first) }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    private func name(_ mon: RunMon, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(mon.name).font(.headline)
            if mon.level != nil { LevelText(level: mon.level, cap: cap) }
        }
        .frame(maxWidth: .infinity, alignment: side == .leading ? .leading : .trailing)
    }
}

/// Two types' colors, parted by a slanted line.
private struct PairFill: View {
    let first: String?
    let second: String?
    private struct Half: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                p.addLines([CGPoint(x: r.width * 0.54, y: 0), CGPoint(x: r.maxX, y: 0), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.width * 0.46, y: r.maxY)])
                p.closeSubpath()
            }
        }
    }
    var body: some View {
        TypeShade.tile(first ?? "normal")
        if AppLook.shared.colored { Half().fill(second.map { TypeShade.tile($0) } ?? Color(white: 0.2)) }
    }
}

/// Every place of the run on a line, the last one first (user's idea 2).
struct RunPlacesView: View {
    let profile: GameProfile
    let run: Run
    @Query private var allRecords: [CaughtRecord]
    @State private var sheet: RunSheet?

    var body: some View {
        let records = allRecords.filter { $0.profileID == profile.id }
        OpenPage(title: "Places", types: ["grass"]) {
            RunTop(title: "Places", count: run.places.count, detail: "\(run.encounters.filter { $0.result == .caught }.count) caught")
        } content: {
            Color.clear.frame(height: 14)
            NextPlace(profile: profile, run: run) { sheet = .new($0) }.padding(.bottom, 6)
            VStack(spacing: 0) {
                ForEach(run.encounters.reversed()) { e in
                    HStack(spacing: 12) {
                        ZStack {
                            Rectangle().fill(Color.track(0.25)).frame(width: 3)
                            Circle().fill(run.isAlive(e) ? Color.ink : .gray).frame(width: 13, height: 13)
                        }
                        .frame(width: 14)
                        .accessibilityHidden(true)
                        Button { sheet = .edit(e.id) } label: { card(e, records) }
                            .buttonStyle(OpenRowStyle())
                            .padding(.vertical, 4)
                    }
                }
            }
        } actions: { EmptyView() }
        .modifier(RunSheets(profile: profile, sheet: $sheet))
    }

    @ViewBuilder private func card(_ e: Run.Encounter, _ records: [CaughtRecord]) -> some View {
        if run.isSoulLink, run.isAlive(e) {
            PairCard(place: e.place, own: RunMon(e, records), other: RunMon(e.partner), cap: run.levelCap)
        } else {
            RunRow(encounter: e, mon: RunMon(e, records), alive: run.isAlive(e), detail: detail(e, records), partner: run.isSoulLink ? e.partner?.pokemon : nil)
        }
    }

    private func detail(_ e: Run.Encounter, _ records: [CaughtRecord]) -> String {
        if let lost = e.lost { return lost.text }
        if e.result != .caught { return e.result == .missed ? "Missed" : "Nobody met" }
        if !run.isAlive(e) { return "\(run.partnerName) missed" }
        return RunMon(e, records).level.map { "Lv. \($0)" } ?? ""
    }
}

extension Run.Loss {
    /// "Lost to Falkner, Lv. 9"
    var text: String {
        let who = name ?? (to == .other ? nil : to == .wild ? "a wild Pokémon" : "a Trainer")
        return (who.map { "Lost to \($0)" } ?? "Lost") + (level.map { ", Lv. \($0)" } ?? "")
    }
}

/// The top of the run's smaller pages.
private struct RunTop: View {
    let title: String
    let count: Int
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OpenTitle(title)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(count)").font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                if !detail.isEmpty { Text(detail).font(.title3.bold()).opacity(0.75) }
            }
        }
        .padding(.bottom, 34)
        .accessibilityElement(children: .combine)
    }
}

/// One encounter over the full width; grey when it is lost or was never caught.
private struct RunRow: View {
    let encounter: Run.Encounter
    let mon: RunMon
    let alive: Bool
    let detail: String
    var partner: Int?

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(Terms.place(encounter.place)).font(.subheadline.weight(.semibold)).opacity(0.8)
                if encounter.result != .none { Text(mon.name).font(.title3.bold()).strikethrough(encounter.lost != nil) }
                if !detail.isEmpty { Text(detail).font(.subheadline.weight(.medium).monospacedDigit()).opacity(0.85).lineLimit(2) }
            }
            Spacer(minLength: 0)
            HStack(spacing: -6) {
                if let id = mon.id { SpriteView(id: id, shiny: mon.shiny).frame(width: 58, height: 58) }
                if let partner { SpriteView(id: partner, shiny: false).frame(width: 58, height: 58) }
            }
            .grayscale(alive ? 0 : 1).opacity(alive ? 1 : 0.6)
        }
        .foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background { if alive { TypeFill(pokemonID: mon.id ?? 0) } else { ColorFill(color: Color(white: 0.17)) } }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// Everyone who was lost, the last one first.
struct GraveyardView: View {
    let profile: GameProfile
    let run: Run
    @Query private var allRecords: [CaughtRecord]
    @State private var sheet: RunSheet?

    var body: some View {
        let records = allRecords.filter { $0.profileID == profile.id }, lost = run.graveyard
        OpenPage(title: "Graveyard", types: ["ghost"]) {
            RunTop(title: "Graveyard", count: lost.count, detail: "of \(run.encounters.filter { $0.result == .caught }.count)")
        } content: {
            Color.clear.frame(height: 14)
            if lost.isEmpty { ContentUnavailableView("Nobody Lost", systemImage: "heart.fill") }
            ForEach(lost) { e in
                let detail = [e.lost?.text, e.lost?.place.map { Terms.place($0) }, e.lost?.note].compactMap { $0 }.joined(separator: " · ")
                Button { sheet = .lost(e.id) } label: {
                    RunRow(encounter: e, mon: RunMon(e, records), alive: false, detail: detail, partner: run.isSoulLink ? e.partner?.pokemon : nil)
                }
                .buttonStyle(OpenRowStyle())
                .padding(.bottom, 8)
            }
        } actions: { EmptyView() }
        .modifier(RunSheets(profile: profile, sheet: $sheet))
    }
}
