import SwiftData
import SwiftUI

/// One catch, to look at: big at the top, then how it was caught, its battle or its collector side (user, 2026-12-24: 3 and 4 merged,
/// with the story of 5). Edit opens the form.
struct CatchPageView: View {
    enum Side: String, CaseIterable { case caught = "Catch", battle = "Battle", collector = "Collector" }

    let record: CaughtRecord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var hunts: [Hunt]
    @Query private var profiles: [GameProfile]
    @State private var side = Side.caught
    @State private var sharing = false
    @State private var editing = false

    init(record: CaughtRecord) {
        self.record = record
        let id = record.huntID ?? UUID()
        _hunts = Query(filter: #Predicate<Hunt> { $0.id == id })
    }

    var body: some View {
        let entry = Pokedex.shared.entry(record.currentPokemonID)
        OpenPage(title: record.displayName, types: entry?.types ?? ["normal"]) {
            top
        } content: {
            Color.clear.frame(height: 14)
            switch side {
            case .caught: caught
            case .battle: CatchBattle(details: record.details, pokemonID: record.currentPokemonID, game: record.game) { editing = true }
            case .collector: collector
            }
        } actions: {
            Button { sharing = true } label: { Label("Share Card", systemImage: "square.and.arrow.up") }
            Button("Edit") { editing = true }
        }
        .appSheet(isPresented: $sharing) { ShareCardView(record: record) }
        .appSheet(isPresented: $editing) {
            CatchFormView(record: record) { models in
                dismiss()
                Trash.delete(models, in: context)
            }
        }
    }

    // MARK: Top

    private var top: some View {
        VStack(spacing: 6) {
            SpriteView(record: record).frame(width: 180, height: 156)
            Text(record.nickname.isEmpty ? Pokedex.shared.name(record.currentPokemonID) : record.nickname)
                .font(.system(size: 44, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                let name = record.nickname.isEmpty ? "" : Pokedex.shared.name(record.currentPokemonID)
                let symbol = record.gender.flatMap { $0 == .genderless ? nil : $0.symbol } ?? ""
                if !(name + symbol).isEmpty { Text([name, symbol].filter { !$0.isEmpty }.joined(separator: " ")) }
                if let b = Ball.named(record.ballRaw) { BallImage(ball: b).frame(width: 28, height: 28).accessibilityLabel(b.name) }
                Text(record.dateLabel).monospacedDigit()
            }
            .font(.headline).lineLimit(1).minimumScaleFactor(0.7).opacity(0.8)
            let blocks = Self.blocks(record)
            if !blocks.isEmpty {
                HStack(spacing: 6) { ForEach(blocks, id: \.title) { HuntBlock(value: $0.value, title: $0.title) } }.padding(.top, 4)
            }
            FillSegments(options: Side.allCases.map { ($0, $0.rawValue) }, shown: $side).padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 34)
    }

    /// What the hunt took. Chance finds and normal catches have none.
    static func blocks(_ r: CaughtRecord) -> [(value: String, title: String)] {
        guard r.isShiny, !r.isChance else { return [] }
        var out: [(value: String, title: String)] = []
        if r.encounters > 0 { out.append((Format.number(r.encounters), "Encounters")) }
        if !r.oddsLabel.isEmpty { out.append((r.oddsText, "Odds")) }
        // The chance of having found it by then.
        if let luck = Luck.value(r) { out.append((Format.percent(1 - luck), "Chance")) }
        if let time = r.knownDuration { out.append((Format.duration(time), "Time")) }
        return out
    }

    // MARK: Catch

    @ViewBuilder private var caught: some View {
        HStack {
            Text(record.game.name).font(.title3.bold())
            Spacer(minLength: 8)
            if let m = record.methodName { Text(m).font(.headline) }
        }
        .lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(Color.ink)
        .padding(14).background { TypeFill(pokemonID: record.game.mascot ?? 0) }.clipShape(.rect(cornerRadius: 16))
        .padding(.bottom, 18)
        let steps = CatchStory.steps(record, huntStarted: hunts.first?.startedAt)
        ForEach(steps.indices, id: \.self) { i in step(steps[i], last: i == steps.count - 1) }
        if let id = record.huntID {
            NavigationLink { PhaseTimelineView(huntID: id) } label: { OpenFact(title: "Phases") { OpenArrow() } }.buttonStyle(OpenRowStyle())
        }
        if let p = profiles.first(where: { $0.id == record.profileID }) { OpenFact("Save File", p.displayName) }
        if record.totalHuntEncounters > record.encounters { OpenFact("Hunt Total", Format.number(record.totalHuntEncounters)) }
        if let luck = Luck.value(record) { OpenFact("Luck", Luck.label(luck)) }
        if record.shinyCharm { OpenFact("Shiny Charm", "Yes") }
        if let event = record.event { OpenFact("Event", EventList.shared.title(event)) }
        if let form = record.formName { OpenFact("Form", form) }
        if !record.tags.isEmpty { OpenFact("Tags", record.tags.joined(separator: ", ")) }
        if !record.notes.isEmpty {
            DexHeading(title: Text("Notes"))
            Text(record.notes).textSelection(.enabled).openRow()
        }
    }

    private func step(_ s: CatchStory.Step, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Image(systemName: s.symbol).font(.headline).foregroundStyle(.black).frame(width: 38, height: 38).background(s.color, in: .circle)
                if !last { Rectangle().fill(Color.track(0.25)).frame(width: 3) }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.title).font(.title3.bold())
                if !s.detail.isEmpty { Text(s.detail).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
            }
            .frame(minHeight: 38).padding(.bottom, 22)
            Spacer(minLength: 0)
            if let id = s.sprite { SpriteView(id: id, shiny: record.isShiny, spots: record.spots).frame(width: 62, height: 54) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    // MARK: Collector

    @ViewBuilder private var collector: some View {
        let c = record.collector, trainer = profiles.first { $0.id == record.profileID }?.trainer ?? TrainerInfo()
        let name = c.trainer ?? trainer.name, id = c.trainerID ?? trainer.id, language = c.language ?? trainer.language
        if c.isEmpty && name == nil && id == nil && language == nil {
            CatchEmpty(title: "No Collector Details", symbol: "rosette") { editing = true }
        } else {
            if c.isAlpha { OpenFact("Alpha", "Yes") }
            if let t = c.teraType { OpenFact(title: "Tera Type") { TypeBadge(type: t) } }
            if let s = c.size { OpenFact("Size", s) }
            if let p = c.place { OpenFact("Place", p) }
            if let name { OpenFact("OT", name) }
            if let id { OpenFact("ID No.", id) }
            if let language { OpenFact("Language", TrainerInfo.languageName(language)) }
            labels("Marks", (c.marks ?? []).map(Ribbons.shared.markName))
            labels("Ribbons", (c.ribbons ?? []).map(Ribbons.shared.ribbonName))
        }
    }

    @ViewBuilder private func labels(_ title: String, _ names: [String]) -> some View {
        if !names.isEmpty {
            DexHeading(title: Text(title), count: names.count)
            WrapLayout(spacing: 8) {
                ForEach(names, id: \.self) {
                    Text($0).font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 34).background(Color.box(0.12), in: .capsule)
                }
            }
        }
    }
}

/// What happened to a catch, in order.
enum CatchStory {
    struct Step { let symbol: String, color: Color, title: String, detail: String, sprite: Int? }

    static func steps(_ r: CaughtRecord, huntStarted: Date?) -> [Step] {
        let dex = Pokedex.shared
        var out: [Step] = []
        if let start = huntStarted, r.dateUnknown || start <= r.date {
            out.append(Step(symbol: "flag.fill", color: .chosen, title: "Hunt Started", detail: Format.date(start), sprite: nil))
        }
        var how = [r.dateLabel]
        if r.isShiny && r.encounters > 0 { how.append("after \(Format.number(r.encounters))") }
        if r.isPhase { how.append(r.phaseOfPokemonID.map { "Phase of \(dex.name($0))" } ?? "Phase") }
        let evolved = r.evolvedToPokemonID
        out.append(Step(symbol: r.isShiny ? "sparkles" : "circle.circle.fill", color: r.isShiny ? .yellow : .chosen,
                        title: evolved == nil ? "Caught" : "Caught as \(r.pokemonName)", detail: how.joined(separator: " · "),
                        sprite: evolved == nil ? nil : r.pokemonID))
        if let evolved { out.append(Step(symbol: "arrow.up", color: .green, title: "Evolved to \(dex.name(evolved))", detail: "", sprite: evolved)) }
        if r.isWaitingToEvolve {
            out.append(Step(symbol: "arrow.up", color: .orange, title: r.evolvesTo.map { "Evolves to \(dex.name($0))" } ?? "Needs Evolution", detail: "", sprite: r.evolvesTo))
        }
        if let now = r.currentlyIn { out.append(Step(symbol: "house.fill", color: .cyan, title: "In \(now.name)", detail: "", sprite: nil)) }
        return out
    }
}

/// Where a side has nothing yet.
private struct CatchEmpty: View {
    let title: String
    let symbol: String
    let edit: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: symbol).font(.system(size: 44)).foregroundStyle(.tertiary).accessibilityHidden(true)
            Text(title).font(.title3.bold())
            OpenButton("Edit", systemImage: "pencil", action: edit).frame(maxWidth: 200)
        }
        .frame(maxWidth: .infinity).padding(.top, 30)
    }
}

/// Its own stats as a hexagon, then level, nature, ability, moves, held item, IVs and EVs.
private struct CatchBattle: View {
    let details: CatchDetails
    let pokemonID: Int
    let game: Game
    let edit: () -> Void

    var body: some View {
        if details.isEmpty {
            CatchEmpty(title: "No Battle Details", symbol: "bolt.fill", edit: edit)
        } else {
            let stats = details.stats(of: pokemonID, in: game)
            if let stats, let level = details.level { StatHexagon(stats: stats, full: StatHexagon.full(level: level), label: "Stats") }
            HStack(spacing: 6) {
                OpenBlock(value: details.level.map(String.init) ?? "–", title: "Level")
                if CatchDetails.hasNatures(game) || details.nature != nil { OpenBlock(value: Nature.named(details.nature)?.name ?? "–", title: "Nature") }
                if Facts.hasAbilities(game) || details.ability != nil { OpenBlock(value: details.ability.map { Facts.shared.ability($0)?.n ?? "#\($0)" } ?? "–", title: "Ability") }
            }
            .padding(.top, 8)
            if !details.moves.isEmpty {
                DexHeading(title: Text("Moves"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(details.moves, id: \.self) { id in
                        let m = Facts.shared.move(id, in: game)
                        Text(m?.name ?? "#\(id)").font(.headline).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
                            .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 50)
                            .background(TypeShade.tile(m?.type ?? "normal"), in: .rect(cornerRadius: 14))
                    }
                }
            }
            if let item = details.heldItem {
                OpenFact(title: "Held Item") { Text(Items.shared.item(item)?.name ?? "#\(item)") }.padding(.top, 8)
            }
            if !details.ivs.isEmpty || !details.evs.isEmpty { table }
        }
    }

    private var table: some View {
        Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 10) {
            GridRow {
                Text("Stat").gridColumnAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                if !details.ivs.isEmpty { Text("IV") }
                if !details.evs.isEmpty { Text("EV") }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(Facts.statNames.indices, id: \.self) { s in
                GridRow {
                    StatColor.name(s)
                    if !details.ivs.isEmpty { Text(details.iv(s).map(String.init) ?? "–") }
                    if !details.evs.isEmpty { Text(details.ev(s).map(String.init) ?? "–") }
                }
                .font(.headline.monospacedDigit())
            }
        }
        .padding(.top, 14)
    }
}
