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
    static func best(_ entry: PokemonEntry, in game: Game, adventures: Bool = true) -> (method: HuntMethod, odds: Odds)? {
        guard !ShinyLocks.shared.neverShiny(entry.id) else { return nil }
        let locked = !ShinyLocks.shared.locks(entry.id, in: game).isEmpty
        return methods(entry, in: game, .shared).filter { (!locked || !ShinyLocks.applies(to: $0)) && (adventures || $0 != .dynamaxAdventure) }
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
    @State private var showAll = false

    var body: some View {
        let rows = BestOdds.rows(entry)
        let limit = limit ?? rows.count
        if !rows.isEmpty {
            EntrySection("Best Odds") {
                ForEach(showAll ? rows : Array(rows.prefix(limit)), id: \.self) { r in
                    BestOddsButton(row: r, entry: entry, preferred: preferred, pick: pick).rowButton()
                }
                if rows.count > limit {
                    Button(showAll ? "Show Less" : "Show All \(rows.count)") { showAll.toggle() }
                }
            }
        }
    }
}

/// A way to hunt it with its odds; asks for the game where several share it.
struct BestOddsButton: View {
    let row: BestOdds.Row
    let entry: PokemonEntry
    var preferred: Game?
    var image: CGFloat = 32
    let pick: (Game, HuntMethod) -> Void
    @State private var choosing = false

    var body: some View {
        Button {
            if let game = row.games.count == 1 ? row.game : preferred.flatMap({ row.games.contains($0) ? $0 : nil }) {
                pick(game, row.method)
            } else {
                choosing = true
            }
        } label: {
            label.contentShape(Rectangle())
        }
        .confirmationDialog("Which game?", isPresented: $choosing, titleVisibility: .visible) {
            ForEach(row.games) { g in
                Button(g.name) { pick(g, row.method) }
            }
        }
        .foregroundStyle(.primary)
    }

    private var label: some View {
        HStack(spacing: 10) {
            GameImage(game: row.game).frame(width: image, height: image)
            VStack(alignment: .leading) {
                Text(row.method.name(in: row.game)).font(image > 32 ? .headline : .body)
                row.games.namesText().font(.caption).foregroundStyle(.secondary)
                let need = OddsCalculator.bestOddsNeed(game: row.game, method: row.method)
                if !need.isEmpty { Text(need).font(.caption).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if BestOdds.isLocked(row, entry) {
                Image(systemName: "lock.fill").foregroundStyle(.orange)
            }
            Text(row.odds.label).font(image > 32 ? .title3.bold() : .body).monospacedDigit()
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
        OpenPage(title: "Best Odds", types: entry.types) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.displayName).font(.headline).opacity(0.75)
                    OpenTitle("Best Odds")
                }
                Spacer(minLength: 8)
                SpriteView(id: entry.id, shiny: true).frame(width: 110, height: 96).accessibilityHidden(true)
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 12)
            let rows = BestOdds.rows(entry)
            if rows.isEmpty { ContentUnavailableView("No Methods", systemImage: "scope") }
            ForEach(rows, id: \.self) { r in
                BestOddsButton(row: r, entry: entry, preferred: game, image: 44) {
                    pick($0, $1)
                    dismiss()
                }
                .buttonStyle(OpenRowStyle())
                .padding(.vertical, 6)
            }
        } actions: {}
    }
}
