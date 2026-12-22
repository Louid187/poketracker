import SwiftData
import SwiftUI

/// The new layout (0.7.0, on by default since 0.7.2; New Layout in Settings): one Pokémon page everywhere, long press for quick actions,
/// one catch form, "Added · Undo" and one All / Shiny / Normal switch.
enum TestLayout {
    static let key = "testLayout"
    static var isOn: Bool { AppData.defaults.object(forKey: key) as? Bool ?? true }

    /// Every form ends with "Done"; today's layout keeps its own words.
    static func done(_ classic: String) -> String { isOn ? "Done" : classic }
}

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
    let id = UUID()
}

/// The sheets of a screen's long-press menus. One per screen, not one per cell.
@MainActor @Observable
final class QuickActions {
    var adding: CatchRequest?
    var hunting: HuntPrefill?
    fileprivate(set) var wished: Set<Int> = []
}

struct QuickActionHost: ViewModifier {
    @State private var actions = QuickActions()
    @Query private var wishes: [Wish]

    func body(content: Content) -> some View {
        content
            .environment(actions)
            .onChange(of: Set(wishes.map(\.pokemonID)), initial: true) { _, ids in actions.wished = ids }
            .sheet(item: $actions.adding) { CatchFormView(request: $0) }
            .sheet(item: $actions.hunting) { NewHuntView(prefill: $0) }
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
                        actions.hunting = HuntPrefill(pokemonID: pokemonID, game: profile?.game)
                    }
                    let wished = actions.wished.contains(pokemonID)
                    Button(wished ? "Remove from Wishlist" : "Wishlist", systemImage: wished ? "star.slash" : "star") {
                        WishActions.toggle(pokemonID, in: context)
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
    func quickMenu(_ on: Bool, _ pokemonID: Int, profile: GameProfile? = nil, registered: Bool? = nil,
                   @ViewBuilder extra: () -> some View = { EmptyView() }) -> some View {
        modifier(QuickMenu(on: on, pokemonID: pokemonID, profile: profile, registered: registered, extra: extra))
    }
}

@MainActor
enum WishActions {
    static func toggle(_ pokemonID: Int, in context: ModelContext) {
        let found = (try? context.fetch(FetchDescriptor<Wish>(predicate: #Predicate { $0.pokemonID == pokemonID }))) ?? []
        if !found.isEmpty {
            Trash.delete(found, in: context)
            return
        }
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
