import SwiftData
import SwiftUI

/// Opens a hunt on the Hunts tab from anywhere.
@MainActor @Observable
final class AppRouter {
    static let shared = AppRouter()
    private(set) var requests = 0
    private var hunt: Hunt?

    func open(_ hunt: Hunt) {
        self.hunt = hunt
        requests += 1
    }

    func take() -> Hunt? {
        defer { hunt = nil }
        return hunt
    }

    /// The shiny collection opened with a filter from Stats. Your own filter, view and save file stay as they are behind it.
    struct Visit: Identifiable {
        let id = UUID()
        let title: String
        var filter: CollectionFilter
    }
    var visit: Visit?

    /// The box of a plan's Pokémon, shown in the Mac's Collection beside the plan. Your own view stays as it is behind it.
    struct Place: Identifiable {
        let id = UUID()
        let route: BoxPlaceRoute
    }
    var place: Place?
}

/// A Pokémon's page opened from a save file.
struct PokemonRoute: Hashable {
    let entry: PokemonEntry
    let profileID: UUID
}

/// What the catch form starts with.
struct CatchRequest: Identifiable {
    var pokemonID: Int?
    var shiny: Bool
    var profile: GameProfile?
    /// The game it has to be from, outside a save file (0.8.9).
    var game: Game?
    /// An event to link (0.8.7).
    var event: String?
    let id = UUID()
}

/// The sheets of a screen's long-press menus. One per screen, not one per cell.
@MainActor @Observable
final class QuickActions {
    var adding: CatchRequest?
    var hunting: HuntPrefill?
    var wishing: Int?
    fileprivate(set) var wished: Set<Int> = []
}

struct QuickActionHost: ViewModifier {
    @State private var actions = QuickActions()
    @Query private var wishes: [Wish]

    func body(content: Content) -> some View {
        content
            .environment(actions)
            .onChange(of: Set(wishes.map(\.pokemonID)), initial: true) { _, ids in actions.wished = ids }
            .appSheet(item: $actions.adding) { CatchFormView(request: $0) }
            .appSheet(item: $actions.hunting) { NewHuntView(prefill: $0) }
            .modifier(WishCheck(pokemonID: $actions.wishing))
    }
}

/// Add Catch, Add Shiny, Start Hunt, Wishlist and, in a save file, Registered.
struct QuickMenu<Extra: View>: ViewModifier {
    let on: Bool
    let pokemonID: Int
    var profile: GameProfile?
    /// nil = the mark doesn't apply (owned, or registered through an evolution).
    var registered: Bool?
    @ViewBuilder let extra: Extra
    @Environment(QuickActions.self) private var actions: QuickActions?
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        if on, let actions {
            content.contextMenu {
                Section(Pokedex.shared.name(pokemonID)) {
                    Button("Add Catch", systemImage: "plus") {
                        actions.adding = CatchRequest(pokemonID: pokemonID, shiny: false, profile: profile)
                    }
                    Button("Add Shiny", systemImage: "sparkles") {
                        actions.adding = CatchRequest(pokemonID: pokemonID, shiny: true, profile: profile)
                    }
                    Button("Start Hunt", systemImage: "scope") {
                        actions.hunting = HuntPrefill(pokemonID: FormList.source(pokemonID), game: profile?.game)
                    }
                    let wished = actions.wished.contains(FormList.source(pokemonID))
                    Button(wished ? "Remove from Wishlist" : "Wishlist", systemImage: wished ? "star.slash" : "star") {
                        WishActions.toggle(FormList.source(pokemonID), in: context) { actions.wishing = $0 }
                    }
                    if let registered, let profile, let species = Pokedex.shared.entry(pokemonID)?.dex {
                        Button(registered ? "Remove Registered" : "Registered", systemImage: registered ? "book.closed.fill" : "book.closed") {
                            profile.setRegistered(species, !registered)
                            try? context.save()
                        }
                    }
                    extra
                }
            }
        } else {
            content
        }
    }
}

extension View {
    func quickMenu(_ pokemonID: Int, on: Bool = true, profile: GameProfile? = nil, registered: Bool? = nil,
                   @ViewBuilder extra: () -> some View = { EmptyView() }) -> some View {
        modifier(QuickMenu(on: on, pokemonID: pokemonID, profile: profile, registered: registered, extra: extra))
    }
}

/// Asks before a Pokémon that can never be shiny goes on the wishlist.
struct WishCheck: ViewModifier {
    @Binding var pokemonID: Int?
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.alert("Check This Wish", isPresented: Binding(get: { pokemonID != nil }, set: { if !$0 { pokemonID = nil } }),
                      presenting: pokemonID) { id in
            Button("Add Anyway") { WishActions.add(id, in: context) }
            Button("Cancel", role: .cancel) {}
        } message: { id in
            Text("\(Pokedex.shared.name(id)) can never be shiny.")
        }
    }
}

@MainActor
enum WishActions {
    /// Removes the wish or makes one; `ask` gets a Pokémon that can never be shiny (`WishCheck`).
    static func toggle(_ pokemonID: Int, in context: ModelContext, ask: (Int) -> Void) {
        let found = (try? context.fetch(FetchDescriptor<Wish>(predicate: #Predicate { $0.pokemonID == pokemonID }))) ?? []
        if !found.isEmpty {
            Trash.delete(found, in: context)
            return
        }
        if ShinyLocks.shared.neverShiny(pokemonID) { ask(pokemonID) } else { add(pokemonID, in: context) }
    }

    static func add(_ pokemonID: Int, in context: ModelContext) {
        let wish = Wish(pokemonID: pokemonID)
        context.insert(wish)
        try? context.save()
        TrashUndo.shared.offerAdded("\(Pokedex.shared.name(pokemonID)) added to Wishlist") {
            context.delete(wish)
            try? context.save()
        }
    }
}

extension GameProfile {
    func setRegistered(_ species: Int, _ on: Bool) {
        var set = Set(registered)
        if on { set.insert(species) } else { set.remove(species) }
        registered = set.sorted()
    }
}

extension Hunt {
    /// Puts a shiny's effects on the hunt back; call before `recordShiny`, run the result to undo.
    /// Encounters counted in the meantime stay.
    @MainActor func shinyUndo(for pokemonID: Int) -> () -> Void {
        let start = phaseStartEncounters, last = lastShinyElapsed, done = completedAt, running = isTimerRunning
        let before = stretches, count = encounters
        let slot = slots.first { $0.pokemonID == pokemonID }, area = isArea
        return { [self] in
            // What was counted since goes on top of the phase as it was.
            let since = encounters >= count ? stretches : []
            let completed = completedAt != nil
            phaseStartEncounters = start
            lastShinyElapsed = last
            completedAt = done
            savedStretches = (completed || since.isEmpty ? before : before + since).reduce(into: []) { list, s in
                if let i = list.firstIndex(where: { $0.odds == s.odds }) { list[i].encounters += s.encounters } else { list.append(s) }
            }
            if area {
                var list = slots
                if let i = list.firstIndex(where: { $0.pokemonID == pokemonID }) {
                    if let slot { list[i].found = slot.found } else if list[i].count == 0 { list.remove(at: i) }
                }
                slots = list
            }
            if running && completed { startTimer() }
        }
    }
}
