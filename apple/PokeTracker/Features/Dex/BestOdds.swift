import SwiftUI

/// Every game and method a Pokémon can be hunted with, best odds first.
@MainActor
enum BestOdds {
    typealias Row = PokemonPageView.OddsRow

    static func isLocked(_ r: Row, _ entry: PokemonEntry) -> Bool {
        ShinyLocks.applies(to: r.method) && !ShinyLocks.shared.locks(entry.id, in: r.game).isEmpty
    }

    /// Games where it can be found (regional Dex or encounter data) × the methods that fit.
    /// With encounter data, methods tied to a place (SOS, raids, fishing…) need the data to show it there.
    static func rows(_ entry: PokemonEntry) -> [Row] {
        guard !ShinyLocks.shared.neverShiny(entry.id) else { return [] }
        let store = EncounterStore.shared
        let rows = Game.allCases.flatMap { g in
            methods(entry, in: g, store).map { Row(games: [g], method: $0, odds: OddsCalculator.bestOdds(game: g, method: $0)) }
        }
        .sorted { $0.odds.probability != $1.odds.probability ? $0.odds.probability > $1.odds.probability
                  : $0.game.generation > $1.game.generation }
        return Row.merged(rows) { isLocked($0, entry) }
    }

    /// The best way to hunt it in one game that isn't shiny locked; nil when there is none (0.8.9).
    static func best(_ entry: PokemonEntry, in game: Game) -> (method: HuntMethod, odds: Odds)? {
        guard !ShinyLocks.shared.neverShiny(entry.id) else { return nil }
        let locked = !ShinyLocks.shared.locks(entry.id, in: game).isEmpty
        return methods(entry, in: game, .shared).filter { !locked || !ShinyLocks.applies(to: $0) }
            .map { ($0, OddsCalculator.bestOdds(game: game, method: $0)) }
            .max { $0.1.probability < $1.1.probability }
    }

    private static func methods(_ entry: PokemonEntry, in g: Game, _ store: EncounterStore) -> [HuntMethod] {
            let unbreedable = entry.eggs == false
            let inDex = RegionalDexes.shared.dex(for: g)?.species.contains(entry.dex) ?? false
            let file = store.file(g)
            let inData = file?.contains(entry.id) ?? false
            guard inDex || inData else { return [] }
            return g.methods.filter { m in
                if unbreedable && (m == .breeding || m == .masuda) { return false }
                if let file {
                    return file.supports(m, pokemonID: entry.id) ?? true
                }
                // No (downloaded) data: only methods that don't depend on a place.
                return ![.softReset, .runAway, .fossil, .friendSafari, .horde, .sosChain, .islandScan,
                         .dynamaxAdventure, .maxRaid, .pokeRadar, .chainFishing, .ultraWormhole].contains(m)
            }
    }
}

struct BestOddsSection: View {
    let entry: PokemonEntry
    /// Taken without asking when a row is shared by several games.
    var preferred: Game?
    /// Rows shown before Show All; nil = all.
    var limit: Int? = 3
    let pick: (Game, HuntMethod) -> Void
    @State private var choosingGame: BestOdds.Row?
    @State private var showAll = false
    @AppStorage("bestOddsHideDynamax") private var hideDynamax = false

    var body: some View {
        let all = BestOdds.rows(entry)
        let rows = hideDynamax ? all.filter { $0.method != .dynamaxAdventure } : all
        let limit = limit ?? rows.count
        if !all.isEmpty {
            Section("Best Odds") {
                if all.contains(where: { $0.method == .dynamaxAdventure }) {
                    Toggle("Hide Dynamax Adventures", isOn: $hideDynamax)
                }
                ForEach(showAll ? rows : Array(rows.prefix(limit)), id: \.self) { r in
                    Button {
                        if let game = r.games.count == 1 ? r.game : preferred.flatMap({ r.games.contains($0) ? $0 : nil }) {
                            pick(game, r.method)
                        } else {
                            choosingGame = r
                        }
                    } label: {
                        row(r).contentShape(Rectangle())
                    }
                    .rowButton()
                    .confirmationDialog("Which game?", isPresented: Binding(get: { choosingGame == r }, set: { if !$0 { choosingGame = nil } }),
                                        titleVisibility: .visible) {
                        ForEach(r.games) { g in
                            Button(g.name) { pick(g, r.method) }
                        }
                    }
                    .foregroundStyle(.primary)
                }
                if rows.count > limit {
                    Button(showAll ? "Show Less" : "Show All \(rows.count)") { showAll.toggle() }
                }
            }
        }
    }

    private func row(_ r: BestOdds.Row) -> some View {
        HStack(spacing: 10) {
            GameImage(game: r.game).frame(width: 32, height: 32)
            VStack(alignment: .leading) {
                Text(r.method.name(in: r.game))
                r.games.namesText().font(.caption).foregroundStyle(.secondary)
                let need = OddsCalculator.bestOddsNeed(game: r.game, method: r.method)
                if !need.isEmpty { Text(need).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if BestOdds.isLocked(r, entry) {
                Image(systemName: "lock.fill").foregroundStyle(.orange)
            }
            Text(r.odds.label).monospacedDigit()
        }
    }
}

/// Best Odds from New Hunt: a tap fills in the game and method.
struct BestOddsPicker: View {
    let entry: PokemonEntry
    let game: Game
    let pick: (Game, HuntMethod) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            BestOddsSection(entry: entry, preferred: game, limit: nil) {
                pick($0, $1)
                dismiss()
            }
        }
        .themed()
        .pageTitle(entry.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
