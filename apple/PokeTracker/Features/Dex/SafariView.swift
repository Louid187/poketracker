import SwiftData
import SwiftUI

/// The best throw and the chance of every Pokémon of a zone, worked out once per game.
@MainActor @Observable
final class SafariList {
    static let shared = SafariList()
    private(set) var games: [Game: [Int: SafariSolver.Advice]] = [:]

    func load(_ game: Game) async {
        guard games[game] == nil, let book = SafariBook.shared else { return }
        // Many have the same rates.
        var alike: [[Int]: [Int]] = [:]
        for (id, rates) in book.games[game.rawValue]?.pokemon ?? [:] { if let id = Int(id) { alike[rates, default: []].append(id) } }
        let found = await withTaskGroup(of: ([Int], SafariSolver.Advice).self) { group in
            for ids in alike.values {
                guard let odds = book.odds(ids[0], in: game) else { continue }
                group.addTask { (ids, await SafariSolver(odds).advice(balls: odds.rules.balls, state: odds.start, steps: 1)) }
            }
            var all: [Int: SafariSolver.Advice] = [:]
            for await (ids, advice) in group { for id in ids { all[id] = advice } }
            return all
        }
        games[game] = found
    }
}

/// "37 %", with one digit where it matters.
private func percent(_ p: Double) -> String { p > 0 && p < 0.01 ? String(format: "%.1f %%", p * 100) : "\(Int((p * 100).rounded())) %" }

/// Every Pokémon of a Safari Zone with its chance and best throw (user, 2026-12-25: idea 3).
struct SafariView: View {
    @Query private var records: [CaughtRecord]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @AppStorage("safariGame") private var gameRaw = ""
    @AppStorage(SafariVisit.key) private var saved = ""
    @AppStorage("safariOrder") private var order = Order.hardest
    @State private var show = Show.missing
    @State private var search = ""
    @FocusState private var searching: Bool

    private enum Show { case missing, all }
    enum Order: String, CaseIterable, Identifiable {
        case hardest = "Hardest First", easiest = "Easiest First", dex = "Dex Order"
        var id: String { rawValue }
    }

    var body: some View {
        if let book = SafariBook.shared {
            let games = book.playable
            let game = [gameRaw, lastGameRaw].compactMap(Game.init(rawValue:)).first(where: games.contains) ?? .heartGold
            page(book, game)
        }
    }

    private func page(_ book: SafariBook, _ game: Game) -> some View {
        let owned = Set(records.map(\.currentPokemonID))
        let all = book.pokemon(in: game), missing = all.filter { !owned.contains($0) }
        let advice = SafariList.shared.games[game] ?? [:]
        let visit = SafariVisit.of(game, in: saved)
        let rows = sorted((show == .all ? all : missing).compactMap(Pokedex.shared.entry), advice)
            .filter { search.isEmpty || $0.matches(search) }
        return OpenPage(title: "Safari Zone", types: ["grass", "ground"]) {
            VStack(alignment: .leading, spacing: 8) {
                OpenTitle(SafariBook.zone(game) == "Great Marsh" ? "Great Marsh" : "Safari Zone")
                OpenGameMenu(game: Binding(get: { game }, set: { gameRaw = $0.rawValue; search = "" }), fits: { book.games[$0.rawValue] != nil })
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(missing.count)").font(.system(size: 56, weight: .black)).monospacedDigit()
                    Text("of \(all.count) missing").font(.title3.bold())
                }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            SafariVisitRow(game: game, visit: visit, balls: book.odds(all.first ?? 0, in: game)?.rules.balls ?? 30) { saved = SafariVisit.saving($0, of: game, in: saved) }
            OpenSegments(options: [(id: Show.missing, name: "Missing"), (id: .all, name: "All")], shown: $show).padding(.vertical, 14)
            if all.count > 40 { OpenSearch(prompt: "Name or number", text: $search, type: "dark", focus: $searching).padding(.bottom, 10) }
            ForEach(rows) { entry in
                PaneLink(value: FactRoute.safariPokemon(entry.id, game)) {
                    SafariRow(entry: entry, advice: advice[entry.id], caught: owned.contains(entry.id), here: visit.pokemon == entry.id)
                }
                .buttonStyle(OpenRowStyle()).padding(.bottom, 8)
            }
            if rows.isEmpty, search.isEmpty {
                Label("All Caught", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(.green).frame(maxWidth: .infinity, minHeight: 60)
            }
        } actions: {
            Menu("Sort", systemImage: "arrow.up.arrow.down") {
                Picker("Sort", selection: $order) { ForEach(Order.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.inline)
            }
        }
        .keyboardDismissable()
        .task(id: game) { await SafariList.shared.load(game) }
    }

    private func sorted(_ list: [PokemonEntry], _ advice: [Int: SafariSolver.Advice]) -> [PokemonEntry] {
        let list = list.sorted { ($0.dex, $0.id) < ($1.dex, $1.id) }
        guard order != .dex, !advice.isEmpty else { return list }
        func chance(_ e: PokemonEntry) -> Double { advice[e.id]?.chance ?? 0 }
        return list.enumerated().sorted {
            let a = chance($0.element), b = chance($1.element)
            return a == b ? $0.offset < $1.offset : order == .hardest ? a < b : a > b
        }.map(\.element)
    }
}

/// The balls left, what was caught and what got away.
private struct SafariVisitRow: View {
    let game: Game
    let visit: SafariVisit
    let balls: Int
    let save: (SafariVisit) -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    step("minus", -1)
                    VStack(spacing: 2) {
                        Text("\(visit.balls)").font(.title3.bold().monospacedDigit()).contentTransition(.numericText())
                        Text("Balls Left").font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    step("plus", 1)
                }
                .padding(.vertical, 11)
                .background(Color.box(0.09), in: .rect(cornerRadius: 14))
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Balls Left").accessibilityValue("\(visit.balls)")
                .accessibilityAdjustableAction { change($0 == .increment ? 1 : -1) }
                HStack(spacing: 8) {
                    OpenBlock(value: "\(visit.caught)", title: "Caught")
                    OpenBlock(value: "\(visit.fled)", title: "Fled")
                }
                .frame(maxWidth: .infinity)
            }
            if visit.balls != balls || visit.caught + visit.fled > 0 || visit.pokemon != nil {
                Button {
                    var new = visit
                    new.restart(balls: balls)
                    save(new)
                    TrashUndo.shared.offerAdded("New visit") { save(visit) }
                } label: {
                    Label("New Visit", systemImage: "arrow.counterclockwise").font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40).background(Color.box(0.12), in: .capsule)
                }
                .buttonStyle(OpenRowStyle())
            }
        }
        .animation(.snappy, value: visit)
    }

    private func change(_ by: Int) {
        var new = visit
        new.balls = min(balls, max(0, visit.balls + by))
        save(new)
    }

    private func step(_ symbol: String, _ by: Int) -> some View {
        Button { change(by) } label: { Image(systemName: symbol).font(.headline).frame(width: 40, height: 40).contentShape(.rect) }
            .buttonStyle(OpenRowStyle())
    }
}

private struct SafariRow: View {
    let entry: PokemonEntry
    let advice: SafariSolver.Advice?
    let caught: Bool
    /// In front of you right now.
    let here: Bool

    var body: some View {
        HStack(spacing: 10) {
            SpriteView(id: entry.id, shiny: false).frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.displayName).font(.title3.bold())
                    if caught { Image(systemName: "checkmark").font(.system(size: 9, weight: .black)).foregroundStyle(Color.black).frame(width: 18, height: 18).background(.white, in: .circle) }
                }
                if let best = advice?.best {
                    Label(here ? "In Battle" : best == .ball ? "Only Balls" : "\(best.name) First", systemImage: here ? "bolt.fill" : best.symbol)
                        .font(.subheadline.bold()).opacity(0.85)
                }
            }
            Spacer(minLength: 0)
            if let advice { Text(percent(advice.chance)).font(.title2.weight(.black)).monospacedDigit().fixedSize() }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 14).frame(height: 76)
        .background { TypeFill(pokemonID: entry.id) }
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

/// One Pokémon in front of you: every turn, the best throw and the pattern (user, 2026-12-25: "a merge of 1 and 2").
struct SafariPokemonView: View {
    let entry: PokemonEntry
    let game: Game
    @AppStorage(SafariVisit.key) private var saved = ""
    @State private var solver: SafariSolver?
    @State private var advice: SafariSolver.Advice?
    /// From the first turn with all balls, for the comparison.
    @State private var fresh: SafariSolver.Advice?
    @State private var adding: CatchRequest?

    private var visit: SafariVisit {
        get { SafariVisit.of(game, in: saved) }
        nonmutating set { saved = SafariVisit.saving(newValue, of: game, in: saved) }
    }

    var body: some View {
        if let odds = SafariBook.shared?.odds(entry.id, in: game) { page(odds) }
    }

    private struct Ask: Equatable { let state: SafariOdds.State, balls: Int }

    private func page(_ odds: SafariOdds) -> some View {
        let visit = visit, turns = visit.turns(against: entry.id), state = visit.state(entry.id, odds)
        return OpenPage(title: entry.displayName, types: entry.types) {
            top(state)
        } content: {
            Color.clear.frame(height: 14)
            HStack(spacing: 8) {
                OpenBlock(value: percent(odds.catchChance(state)), title: "Per Ball")
                OpenBlock(value: percent(odds.fleeChance(state)), title: "Flees")
                OpenBlock(value: "\(visit.balls)", title: "Balls Left")
                OpenBlock(value: "\(turns.count + 1)", title: "Turn")
            }
            buttons(odds, visit).padding(.top, 24)
            moods(odds, visit)
            if !turns.isEmpty { ends(visit).padding(.top, 10) }
            if let plan = advice?.plan, !plan.isEmpty {
                DexHeading(title: Text(turns.isEmpty ? "Best Pattern" : "Next"))
                pattern(plan)
            }
            if !turns.isEmpty {
                DexHeading(title: Text("Turns"), count: turns.count)
                ForEach(Array(turns.enumerated().reversed()), id: \.offset) { i, turn in
                    HStack(spacing: 12) {
                        Text("\(i + 1)").foregroundStyle(.secondary).monospacedDigit().frame(minWidth: 22, alignment: .leading)
                        Image(systemName: turn.thrown.symbol).frame(width: 24)
                        Text(turn.thrown.name)
                        Spacer(minLength: 0)
                        if let mood = turn.mood { Text(mood.name).foregroundStyle(.secondary) }
                    }
                    .font(.headline).openRow()
                }
            }
            if let fresh { compared(odds, fresh) }
            SafariPlaces(entry: entry, game: game, visit: visit) { self.visit = $0 }
        } actions: {
            Button("Undo", systemImage: "arrow.uturn.backward") { change { $0.undo() } }.disabled(turns.isEmpty)
        }
        .keyboardDismissable()
        .sensoryFeedback(.selection, trigger: turns.count)
        .task(id: Ask(state: state, balls: visit.balls)) {
            let solver = solver ?? SafariSolver(odds)
            self.solver = solver
            if fresh == nil { fresh = await solver.advice(balls: odds.rules.balls, state: odds.start) }
            let new = await solver.advice(balls: visit.balls, state: state)
            if !Task.isCancelled { withAnimation(.snappy) { advice = new } }
        }
        .appSheet(item: $adding) { CatchFormView(request: $0) }
    }

    private func change(_ edit: (inout SafariVisit) -> Void) {
        var v = visit
        edit(&v)
        withAnimation(.snappy) { visit = v }
    }

    private func top(_ state: SafariOdds.State) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    OpenChip { game.nameText }
                    if state.mood != .watching { OpenChip { Text(state.mood.name) } }
                }
                OpenTitle(entry.displayName)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(advice.map { percent($0.chance) } ?? " ").font(.system(size: 52, weight: .black)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text("to catch it").font(.headline)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            SpriteView(id: entry.id, shiny: false).frame(width: 128, height: 128)
        }
        .padding(.bottom, 34)
    }

    /// Each with the chance to catch it in the end if you throw this now.
    private func buttons(_ odds: SafariOdds, _ visit: SafariVisit) -> some View {
        HStack(spacing: 8) {
            ForEach(odds.throwsAllowed) { t in
                let best = advice?.best == t && visit.balls > 0
                Button { change { $0.add(t, against: entry.id, odds) } } label: {
                    VStack(spacing: 5) {
                        Image(systemName: t.symbol).font(.system(size: 27, weight: .bold)).frame(height: 34)
                        Text(t.name).font(.headline)
                        Text(advice?.chances[t].map(percent) ?? " ").font(.subheadline.bold().monospacedDigit()).opacity(0.75)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 116)
                    .foregroundStyle(best ? Color.black : Color.ink)
                    .background(best ? Color.yellow : .box(0.12), in: .rect(cornerRadius: 20))
                    .overlay(alignment: .top) {
                        if best {
                            Text("BEST").font(.caption.weight(.black)).foregroundStyle(.black)
                                .padding(.horizontal, 10).padding(.vertical, 3).background(.white, in: .capsule).offset(y: -11)
                        }
                    }
                }
                .buttonStyle(OpenRowStyle())
                .disabled(visit.balls == 0)
                .opacity(visit.balls == 0 ? 0.5 : 1)
                .accessibilityLabel("\(t.name)\(best ? ", best" : "")")
                .accessibilityValue(advice?.chances[t].map(percent) ?? "")
            }
        }
    }

    /// What the game said after the last throw, where it can say several things.
    @ViewBuilder private func moods(_ odds: SafariOdds, _ visit: SafariVisit) -> some View {
        let turns = visit.turns(against: entry.id)
        if let last = turns.last {
            let before = turns.dropLast().reduce(odds.start) { odds.state(after: $1.thrown, mood: $1.mood, from: $0) }
            let said = odds.outcomes(before, last.thrown).compactMap(\.mood)
            if said.count > 1 {
                OpenSegments(options: said.map { (id: $0, name: $0.name) }, shown: Binding(get: { last.mood ?? said[0] }, set: { mood in
                    change { $0.turns[$0.turns.count - 1].mood = mood }
                }))
                .padding(.top, 12)
            }
        }
    }

    private func ends(_ visit: SafariVisit) -> some View {
        HStack(spacing: 8) {
            Button {
                change { $0.end(entry.id, caught: true) }
                adding = CatchRequest(pokemonID: entry.id, shiny: false, game: game, ball: "safari")
            } label: { Text("Caught").foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 48).background(Color.chosen, in: .capsule) }
            Button {
                change { $0.end(entry.id, caught: false) }
                TrashUndo.shared.offerAdded("\(entry.displayName) fled") { self.visit = visit }
            } label: { Text("Fled").frame(maxWidth: .infinity, minHeight: 48).background(Color.box(0.14), in: .capsule) }
        }
        .font(.headline)
        .buttonStyle(OpenRowStyle())
    }

    private func pattern(_ plan: [SafariSolver.Advice.Step]) -> some View {
        WrapLayout(spacing: 8) {
            ForEach(Array(plan.enumerated()), id: \.offset) { i, step in
                HStack(spacing: 8) {
                    if i > 0 { Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary) }
                    Label(plan.count == 1 ? "Only \(step.thrown.name)s" : step.times > 1 ? "\(step.times) × \(step.thrown.name)" : step.thrown.name, systemImage: step.thrown.symbol)
                        .font(.subheadline.bold()).padding(.horizontal, 12).frame(minHeight: 36).background(Color.box(0.12), in: .capsule)
                }
            }
        }
        .padding(.vertical, 6)
    }

    /// A first throw and the best after it, against nothing but balls.
    private func compared(_ odds: SafariOdds, _ fresh: SafariSolver.Advice) -> some View {
        let only = odds.onlyBalls(odds.start, balls: odds.rules.balls)
        let ways = ([(name: "Only Balls", chance: only)] + odds.throwsAllowed.filter { $0 != .ball }.map { (name: "\($0.name) First", chance: fresh.chances[$0] ?? 0) })
            .sorted { $0.chance > $1.chance }
        return VStack(alignment: .leading, spacing: 0) {
            DexHeading(title: Text("Compared"))
            ForEach(ways, id: \.name) { way in
                VStack(spacing: 7) {
                    HStack {
                        Text(way.name)
                        Spacer(minLength: 0)
                        Text(percent(way.chance)).monospacedDigit()
                    }
                    .font(.headline)
                    OpenBar(share: way.chance, color: way.name == ways[0].name ? .yellow : .mark)
                }
                .openRow(6)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Where it lives in the zone, and in Johto the blocks it needs.
private struct SafariPlaces: View {
    let entry: PokemonEntry
    let game: Game
    let visit: SafariVisit
    let save: (SafariVisit) -> Void
    private let store = EncounterStore.shared

    var body: some View {
        let file = store.file(game)
        VStack(alignment: .leading, spacing: 0) {
            if let file {
                let needs = SafariBlock.needs(of: entry.id, in: file)
                if !needs.isEmpty { blocks(needs) }
                DexHeading(title: Text("Where"))
                ForEach(file.places(of: entry.id, at: SafariBook.zone(game))) { place in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(place.area.replacingOccurrences(of: "Safari Zone ", with: "")).font(.headline)
                            Text(([place.method, place.levels] + place.conditions.filter { !$0.contains("block") }).filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if let rate = place.best?.rate ?? place.rate { Text(PokemonPageView.rateText(rate)).font(.headline).monospacedDigit() }
                    }
                    .openRow()
                    .accessibilityElement(children: .combine)
                }
            } else if store.failed.contains(game) {
                Button("Try Again", systemImage: "arrow.clockwise") { Task { await store.load(game) } }.openRow()
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 60)
            }
        }
        .task { await store.load(game) }
    }

    private func blocks(_ needs: [SafariBlock: Int]) -> some View {
        let book = SafariBook.shared, most = book?.johto.maxBlocks ?? 30
        let placed = SafariBlock.allCases.reduce(0) { $0 + (visit.blocks?[$1.rawValue] ?? 0) }
        return VStack(alignment: .leading, spacing: 8) {
            DexHeading(title: Text("Blocks"))
            ForEach(SafariBlock.allCases.filter { needs[$0] != nil }) { kind in
                let have = visit.blocks?[kind.rawValue] ?? 0, times = book?.times(kind, days: visit.days ?? 0) ?? 1, need = needs[kind] ?? 0
                VStack(spacing: 9) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Label(kind.name, systemImage: kind.symbol).font(.title3.bold())
                        Spacer(minLength: 0)
                        if have * times >= need { Image(systemName: "checkmark.circle.fill") }
                        Text("\(have * times)").font(.title2.weight(.black)).monospacedDigit().contentTransition(.numericText())
                        Text("of \(need)").font(.headline).opacity(0.75)
                    }
                    OpenBar(share: Double(have * times) / Double(max(1, need)), color: .white, height: 10)
                    HStack {
                        Text("\(have) \(have == 1 ? "block" : "blocks") × \(times)").font(.headline).monospacedDigit()
                        Spacer(minLength: 0)
                        HStack(spacing: 0) {
                            step("minus", kind, have - 1).disabled(have == 0)
                            step("plus", kind, have + 1).disabled(placed >= most)
                        }
                        .background(.black.opacity(0.25), in: .capsule)
                    }
                }
                .foregroundStyle(Color.ink)
                .padding(16)
                .background { TypeShade.tile(kind.type); CornerFill(.black.opacity(0.18)) }
                .clipShape(.rect(cornerRadius: 18))
            }
            OpenFact("Placed", "\(placed) of \(most)")
            HStack {
                Text("Days Since Placed").font(.headline)
                Spacer(minLength: 0)
                OpenNumber(title: "Days Since Placed", value: Binding(get: { visit.days }, set: { var v = visit; v.days = $0; save(v) }), prompt: "0")
            }
            .openRow()
        }
        .animation(.snappy, value: visit)
    }

    private func step(_ symbol: String, _ kind: SafariBlock, _ n: Int) -> some View {
        Button {
            var v = visit
            v.blocks = (v.blocks ?? [:]).merging([kind.rawValue: n]) { $1 }
            save(v)
        } label: { Image(systemName: symbol).font(.headline).frame(width: 48, height: 38).contentShape(.rect) }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel(symbol == "plus" ? "One more \(kind.name) block" : "One less \(kind.name) block")
    }
}
