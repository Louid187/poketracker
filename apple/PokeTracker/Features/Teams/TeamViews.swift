import SwiftData
import SwiftUI

/// The pages of the Team Builder.
enum TeamRoute: Hashable {
    case team(UUID)
    /// The current team of a save file, with what is still to do.
    case save(UUID)
}

struct TeamRouteView: View {
    let route: TeamRoute
    @Query private var teams: [Team]
    @Query private var profiles: [GameProfile]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch route {
        case .team(let id):
            if let team = teams.first(where: { $0.id == id }) { TeamView(team: team) } else { none }
        case .save(let id):
            if let profile = profiles.first(where: { $0.id == id }), let team = Team.current(of: id, in: teams) {
                TeamInSaveView(profile: profile, team: team)
            } else { none }
        }
    }

    /// The team was deleted, here or on another device: back to where it was opened.
    private var none: some View { ContentUnavailableView("No Team", systemImage: "person.3").onAppear { dismiss() } }
}

@MainActor
enum TeamActions {
    /// Changes the Pokémon of a team and offers Undo.
    static func change(_ team: Team, _ title: String? = nil, in context: ModelContext, _ edit: (inout [TeamMember]) -> Void) {
        let before = team.members
        var members = before
        edit(&members)
        guard members != before else { return }
        team.members = members
        try? context.save()
        guard let title else { return }
        TrashUndo.shared.offerAdded(title) {
            team.members = before
            try? context.save()
        }
    }
}

extension Team {
    /// The colors at the top: its first Pokémon's, or the game's.
    var types: [String] {
        let own = members.compactMap { $0.entry?.types.first }
        if let first = own.first { return [first] + own.dropFirst().filter { $0 != first }.prefix(1) }
        return game.mascot.flatMap(Pokedex.shared.entry)?.types ?? ["flying"]
    }
}

/// The forms that open from the team pages.
enum TeamSheet: Identifiable {
    case new(UUID?), edit(Team), add(Team), member(Team, UUID), importing(UUID?), export([TeamMember], Game)
    var id: String {
        switch self {
        case .new: "new"
        case .edit(let t): "edit\(t.id)"
        case .add(let t): "add\(t.id)"
        case .member(_, let id): "member\(id)"
        case .importing: "import"
        case .export: "export"
        }
    }
}

extension View {
    func teamSheets(_ sheet: Binding<TeamSheet?>) -> some View {
        appSheet(item: sheet) { s in
            switch s {
            case .new(let profile): TeamForm(team: nil, start: profile)
            case .edit(let team): TeamForm(team: team, start: nil)
            case .add(let team): TeamMemberForm(team: team, id: nil)
            case .member(let team, let id): TeamMemberForm(team: team, id: id)
            case .importing(let profile): ShowdownImport(start: profile)
            case .export(let members, let game): ShowdownExport(members: members, game: game)
            }
        }
    }
}

/// Every team, newest first.
struct TeamListView: View {
    @Query(sort: \Team.createdAt, order: .reverse) private var teams: [Team]
    @Query private var profiles: [GameProfile]
    @Query private var records: [CaughtRecord]
    @Environment(\.modelContext) private var context
    @State private var sheet: TeamSheet?

    var body: some View {
        OpenPage(title: "Team Builder", types: [DexTool.teams.type]) {
            OpenTitle("Team Builder").padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            HStack(spacing: 8) {
                button("New Team", "plus") { sheet = .new(nil) }
                button("Import", "square.and.arrow.down") { sheet = .importing(nil) }
            }
            .padding(.bottom, 14)
            ForEach(teams) { team in
                PaneLink(value: TeamRoute.team(team.id)) {
                    TeamCard(team: team, profile: profiles.first { $0.id == team.profileID }, owned: Set(TeamProgress.owners(team, records).keys))
                }
                .buttonStyle(OpenRowStyle())
                .roundedPreview(18)
                .contextMenu {
                    Button("Edit Team", systemImage: "slider.horizontal.3") { sheet = .edit(team) }
                    if !team.members.isEmpty {
                        Button("Export", systemImage: "square.and.arrow.up") { sheet = .export(team.members, team.game) }
                    }
                    Button("Delete Team", systemImage: "trash", role: .destructive) { Trash.delete([team], in: context) }
                }
                .padding(.bottom, 8)
            }
        } actions: { EmptyView() }
        .teamSheets($sheet)
        .onChange(of: AppRouter.shared.action, initial: true) {
            switch AppRouter.shared.take(.teams) {
            case .newTeam: sheet = .new(nil)
            case .importTeam: sheet = .importing(nil)
            default: break
            }
        }
    }

    private func button(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 50).background(Color.box(0.12), in: .rect(cornerRadius: 16))
        }
        .buttonStyle(OpenRowStyle())
    }
}

private struct TeamCard: View {
    let team: Team
    let profile: GameProfile?
    let owned: Set<UUID>

    var body: some View {
        let members = team.members
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(team.displayName).font(.title3.bold())
                Spacer(minLength: 8)
                if let profile, profile.displayName != profile.game.name { Text(profile.displayName).font(.subheadline.bold()) }
                else { Text(team.game.name).font(.subheadline.bold()) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 4) {
                ForEach(0..<Team.size, id: \.self) { i in
                    Group {
                        if members.indices.contains(i) {
                            let m = members[i]
                            SpriteView(id: m.pokemon, shiny: m.isShiny).grayscale(owned.contains(m.id) ? 0 : 1).opacity(owned.contains(m.id) ? 1 : 0.6)
                        } else {
                            Circle().fill(.black.opacity(0.18)).padding(12)
                        }
                    }
                    .frame(maxWidth: .infinity).frame(height: 50)
                }
            }
        }
        .foregroundStyle(Color.ink)
        .padding(12)
        .background { if let first = members.first { TypeFill(pokemonID: first.pokemon) } else { ColorFill(color: Color(white: 0.3)) } }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// A team: its moves in rows, the type table below (user's ideas 2 and 3).
struct TeamView: View {
    let team: Team
    @Query private var teams: [Team]
    @Query private var records: [CaughtRecord]
    @Query private var profiles: [GameProfile]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: TeamSheet?
    @State private var side = Side.defense

    private enum Side: String { case defense = "Defense", attack = "Attack" }

    var body: some View {
        let members = team.members, types = TeamTypes(members: members, game: team.game)
        let owned = TeamProgress.owners(team, records)
        let profile = profiles.first { $0.id == team.profileID }
        OpenPage(title: team.displayName, types: team.types) {
            VStack(alignment: .leading, spacing: 8) {
                OpenChip {
                    if let profile, profile.displayName != profile.game.name { Label(profile.displayName, systemImage: "gamecontroller.fill") } else { team.game.nameText }
                }
                OpenTitle(team.displayName)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(types.hitHard)").font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit()).contentTransition(.numericText())
                    Text("of \(types.types.count) types hit hard").font(.title3.bold()).opacity(0.75)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityElement(children: .combine)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            ForEach(members) { m in
                Button { sheet = .member(team, m.id) } label: { MemberRow(member: m, game: team.game, owned: owned[m.id] != nil) }
                    .buttonStyle(OpenRowStyle())
                    .roundedPreview(18)
                    .contextMenu { menu(m, members) }
                    .padding(.bottom, 8)
            }
            if members.count < Team.size {
                Button { sheet = .add(team) } label: {
                    Label("Add Pokémon", systemImage: "plus").font(.headline).foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity, minHeight: 60).background(Color.box(0.12), in: .rect(cornerRadius: 18))
                }
                .buttonStyle(OpenRowStyle())
            }
            if !members.isEmpty {
                DexHeading(title: Text("Types"))
                OpenSegments(options: [(id: Side.defense, name: Side.defense.rawValue), (id: .attack, name: Side.attack.rawValue)], shown: $side)
                    .padding(.bottom, 10)
                TypeTable(types: types, attack: side == .attack)
            }
        } actions: {
            Menu {
                if let profile, !team.isCurrent(in: teams) {
                    Button("Current Team of \(profile.displayName)", systemImage: "checkmark.circle") {
                        team.currentSince = Date()
                        try? context.save()
                    }
                }
                Button("Edit Team", systemImage: "slider.horizontal.3") { sheet = .edit(team) }
                if !members.isEmpty { Button("Export", systemImage: "square.and.arrow.up") { sheet = .export(members, team.game) } }
                Button("Delete Team", systemImage: "trash", role: .destructive) {
                    dismiss()
                    Trash.delete([team], in: context)
                }
            } label: { Label("Team", systemImage: "ellipsis") }
        }
        .teamSheets($sheet)
    }

    @ViewBuilder private func menu(_ m: TeamMember, _ members: [TeamMember]) -> some View {
        let i = members.firstIndex { $0.id == m.id } ?? 0
        if i > 0 { Button("Move Up", systemImage: "arrow.up") { move(i, to: i - 1) } }
        if i < members.count - 1 { Button("Move Down", systemImage: "arrow.down") { move(i, to: i + 1) } }
        Button("Export", systemImage: "square.and.arrow.up") { sheet = .export([m], team.game) }
        Button("Remove", systemImage: "minus.circle", role: .destructive) {
            withAnimation { TeamActions.change(team, "\(m.name) removed", in: context) { $0.removeAll { $0.id == m.id } } }
        }
    }

    private func move(_ i: Int, to j: Int) {
        withAnimation { TeamActions.change(team, in: context) { $0.swapAt(i, j) } }
    }
}

/// A Pokémon at the left, its four moves in their colors at the right. Grey until it is caught.
private struct MemberRow: View {
    let member: TeamMember
    let game: Game
    let owned: Bool

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 0) {
                SpriteView(id: member.pokemon, shiny: member.isShiny).frame(width: 66, height: 62).grayscale(owned ? 0 : 1).opacity(owned ? 1 : 0.6)
                Text(member.name).font(.subheadline.bold())
            }
            .frame(width: 92)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow { chip(0); chip(1) }
                GridRow { chip(2); chip(3) }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(Color.ink)
        .padding(10)
        .background { if owned { TypeFill(pokemonID: member.pokemon) } else { ColorFill(color: Color(white: 0.17)) } }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityValue(owned ? "" : "Not caught")
    }

    private func chip(_ i: Int) -> some View {
        let move = (member.moves ?? []).indices.contains(i) ? Facts.shared.move(member.moves![i], in: game) : nil
        return MoveChip(move: move)
    }
}

private struct MoveChip: View {
    let move: Facts.Move?
    var body: some View {
        Text(move?.name ?? " ").font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 36)
            .background { if let move { TypeShade.tile(move.type) } else { Color.black.opacity(0.15) } }
            .clipShape(.rect(cornerRadius: 10))
            // Its color can be the row's.
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.ink.opacity(move == nil ? 0 : 0.35), lineWidth: 1) }
    }
}

/// What every type does to each of them, or what they do to it.
private struct TypeTable: View {
    let types: TeamTypes
    let attack: Bool

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                Color.clear.frame(width: 86, height: 1)
                ForEach(types.members) { m in SpriteView(id: m.pokemon, shiny: m.isShiny).frame(maxWidth: .infinity).frame(height: 46) }
                rest
            }
            .accessibilityHidden(true)
            ForEach(types.types, id: \.self) { t in
                HStack(spacing: 5) {
                    Text(PokemonType.name(t)).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 4)
                        .foregroundStyle(Color.ink)
                        .frame(width: 86, height: 38).background(TypeShade.tile(t), in: .rect(cornerRadius: 10))
                    ForEach(types.members) { m in cell(m, t) }
                    rest
                }
            }
        }
    }

    /// Always six columns, so a team that is just starting looks the same.
    @ViewBuilder private var rest: some View {
        if types.members.count < 6 { ForEach(types.members.count..<6, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity).frame(height: 1) } }
    }

    private func cell(_ m: TeamMember, _ type: String) -> some View {
        let factor = attack ? types.attack(m, on: type) : types.defense(m, against: type)
        let good = factor.map { attack ? $0 > 1 : $0 < 1 } ?? false, plain = factor == nil || factor == 1
        let label = factor.map { Facts.factorLabel($0) } ?? "–"
        return Text(plain ? "" : String(label.dropLast())).font(.headline.weight(.black)).foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(plain ? Color.box(factor == nil ? 0.03 : 0.1) : good ? Color(red: 0.27, green: 0.78, blue: 0.40) : Color(red: 0.97, green: 0.42, blue: 0.40), in: .rect(cornerRadius: 10))
            .accessibilityElement()
            .accessibilityLabel("\(m.name) \(label)")
    }
}

/// A save file's team: who is there, who is missing, and which moves (user's idea 6).
struct TeamInSaveView: View {
    let profile: GameProfile
    let team: Team
    @Query private var teams: [Team]
    @Query private var allRecords: [CaughtRecord]
    @Environment(\.modelContext) private var context
    @State private var sheet: TeamSheet?
    private let data = GameDataStore.shared

    var body: some View {
        let records = allRecords.filter { $0.profileID == profile.id }
        let owners = TeamProgress.owners(team, records), members = team.members
        let missing = members.filter { owners[$0.id] == nil }
        let places = EncounterStore.shared.file(profile.game)
        let learn = TeamProgress.learning(team, owners, learnset: Facts.shared.group(profile.game).flatMap(data.learnset), items: data.items(profile.game))
        OpenPage(title: team.displayName, types: team.types) {
            VStack(alignment: .leading, spacing: 6) {
                OpenChip { if profile.displayName == profile.game.name { profile.game.nameText } else { Label(profile.displayName, systemImage: "gamecontroller.fill") } }
                OpenTitle(team.displayName)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(owners.count)").font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit()).contentTransition(.numericText())
                    Text("of \(members.count) in your team").font(.title3.bold()).opacity(0.75)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityElement(children: .combine)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(members) { m in
                    Button { sheet = .member(team, m.id) } label: { TeamTile(member: m, owned: owners[m.id] != nil) }.buttonStyle(OpenRowStyle())
                }
            }
            PaneLink(value: TeamRoute.team(team.id)) {
                OpenFact(title: "Moves and Types") { OpenArrow() }
            }
            .buttonStyle(OpenRowStyle()).padding(.top, 6)
            if !missing.isEmpty {
                DexHeading(title: Text("Still to Get"), count: missing.count)
                ForEach(missing) { m in
                    let way = TeamProgress.way(to: m, game: profile.game, records: records, places: places)
                    link(way) { GetRow(way: way) }.buttonStyle(OpenRowStyle()).padding(.bottom, 8)
                }
            }
            if !learn.isEmpty {
                DexHeading(title: Text("Still to Learn"), count: learn.count)
                ForEach(learn) { l in learnRow(l) }
            }
        } actions: {
            Menu {
                let own = teams.filter { $0.profileID == profile.id }.sorted { $0.createdAt < $1.createdAt }
                if own.count > 1 {
                    Picker("Current Team", systemImage: "person.3", selection: Binding(get: { team.id }, set: { id in
                        own.first { $0.id == id }?.currentSince = Date()
                        try? context.save()
                    })) { ForEach(own) { Text($0.displayName).tag($0.id) } }
                    .pickerStyle(.menu)
                }
                Button("New Team", systemImage: "plus") { sheet = .new(profile.id) }
                Button("Import", systemImage: "square.and.arrow.down") { sheet = .importing(profile.id) }
                if !members.isEmpty { Button("Export", systemImage: "square.and.arrow.up") { sheet = .export(members, team.game) } }
                Button("Edit Team", systemImage: "slider.horizontal.3") { sheet = .edit(team) }
            } label: { Label("Team", systemImage: "ellipsis") }
        }
        .teamSheets($sheet)
        .task {
            if EncounterStore.hasData(profile.game) { await EncounterStore.shared.load(profile.game) }
            if let group = Facts.shared.group(profile.game) { await data.load(group) }
            await data.load(profile.game)
        }
    }

    @ViewBuilder private func link(_ way: TeamProgress.Get, @ViewBuilder label: () -> some View) -> some View {
        if let place = way.place {
            PaneLink(value: PlaceRoute(game: profile.game, location: place, profileID: profile.id), label: label)
        } else if let entry = way.member.entry {
            PaneLink(value: PokemonRoute(entry: entry, profileID: profile.id), label: label)
        }
    }

    /// The circle marks it as learned on the catch.
    private func learnRow(_ l: TeamProgress.Learn) -> some View {
        let move = Facts.shared.move(l.move, in: profile.game)
        return Button {
            let before = l.record.details
            withAnimation { TeamProgress.learn(l) }
            try? context.save()
            TrashUndo.shared.offerAdded("\(move?.name ?? "Move") learned") {
                l.record.details = before
                try? context.save()
            }
        } label: {
            HStack(spacing: 10) {
                SpriteView(id: l.member.pokemon, shiny: l.member.isShiny).frame(width: 46, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(move?.name ?? "").font(.headline)
                    if !l.how.isEmpty { Text(l.how).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
                if let move { TypeBadge(type: move.type) }
                Image(systemName: "circle").font(.title3).foregroundStyle(.tertiary)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .openRow()
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Marks it as learned")
    }
}

struct TeamTile: View {
    let member: TeamMember
    let owned: Bool
    var body: some View {
        VStack(spacing: 0) {
            SpriteView(id: member.pokemon, shiny: member.isShiny).frame(height: 74).grayscale(owned ? 0 : 1).opacity(owned ? 1 : 0.6)
            Text(member.name).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.6)
            Text(member.level.map { "Lv. \($0)" } ?? " ").font(.caption.weight(.semibold).monospacedDigit()).opacity(0.8)
        }
        .foregroundStyle(Color.ink)
        .padding(8).frame(maxWidth: .infinity)
        .background { if owned { TypeFill(pokemonID: member.pokemon) } else { ColorFill(color: Color(white: 0.17)) } }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityValue(owned ? "" : "Not caught")
    }
}

private struct GetRow: View {
    let way: TeamProgress.Get
    var body: some View {
        HStack(spacing: 12) {
            SpriteView(id: way.member.pokemon, shiny: way.member.isShiny).frame(width: 60, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(way.member.name).font(.title3.bold()).lineLimit(1)
                Label(way.text, systemImage: way.symbol).font(.subheadline.bold()).lineLimit(2)
            }
            .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            OpenArrow()
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background { TypeFill(pokemonID: way.member.pokemon) }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}
