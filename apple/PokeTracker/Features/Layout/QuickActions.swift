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

    /// Something a tab opens, asked for from the tab bar or from Settings. The tab takes it once it's there.
    private(set) var action: BarAction?
    /// Asked for after this one, by a page it opens.
    private var next: BarAction?
    func ask(_ action: BarAction, then next: BarAction? = nil) {
        self.action = action
        self.next = next
    }
    func take(_ tab: BarTab) -> BarAction? {
        guard let action, action.tab == tab else { return nil }
        self.action = next
        next = nil
        return action
    }

    /// A shortcut from the app's icon; the bar does it.
    private(set) var shortcut: Shortcut?
    /// The app was opened for something: it doesn't go to the start page's hunt.
    private(set) var wasAsked = false
    func run(_ shortcut: Shortcut) {
        self.shortcut = shortcut
        wasAsked = true
    }
    func takeShortcut() -> Shortcut? {
        defer { shortcut = nil }
        return shortcut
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

/// A Pokémon's page opened from a save file, or from the global search without one.
struct PokemonRoute: Hashable {
    let entry: PokemonEntry
    let profileID: UUID?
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
    var ball: String?
    let id = UUID()
}

/// The sheets of a screen's long-press menus. One per screen, not one per cell.
@MainActor @Observable
final class QuickActions {
    var adding: CatchRequest?
    var hunting: HuntPrefill?
    var wishing: WishAsk?
    var sharing: CaughtRecord?
    fileprivate(set) var wishes = WishState()
}

struct QuickActionHost: ViewModifier {
    @State private var actions = QuickActions()
    @Query private var wishes: [Wish]
    @AppStorage(WishLists.emptyKey) private var empty = ""

    func body(content: Content) -> some View {
        content
            .environment(actions)
            .onChange(of: WishState(wishes, empty: empty), initial: true) { _, state in actions.wishes = state }
            .appSheet(item: $actions.adding) { CatchFormView(request: $0) }
            .appSheet(item: $actions.hunting) { NewHuntView(prefill: $0) }
            .appSheet(item: $actions.sharing) { ShareCardView(record: $0) }
            .modifier(WishCheck(ask: $actions.wishing))
    }
}

/// Add Catch, Add Shiny, Start Hunt, Wishlist, Share for what is caught and, in a save file, Registered.
struct QuickMenu<Extra: View>: ViewModifier {
    let on: Bool
    let pokemonID: Int
    var profile: GameProfile?
    /// nil = the mark doesn't apply (owned, or registered through an evolution).
    var registered: Bool?
    /// The catches whose card can be shared.
    var catches: [CaughtRecord] = []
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
                    let wished = actions.wishes.isWished(FormList.source(pokemonID))
                    if actions.wishes.lists.isEmpty {
                        Button(wished ? "Remove from Wishlist" : "Wishlist", systemImage: wished ? "star.slash" : "star") {
                            WishActions.toggle(FormList.source(pokemonID), in: context) { actions.wishing = $0 }
                        }
                    } else {
                        Menu("Wishlist", systemImage: wished ? "star.fill" : "star") {
                            WishListItems(state: actions.wishes, pokemonID: FormList.source(pokemonID)) { actions.wishing = $0 }
                        }
                    }
                    if let registered, let profile, let species = Pokedex.shared.entry(pokemonID)?.dex {
                        Button(registered ? "Remove Registered" : "Registered", systemImage: registered ? "book.closed.fill" : "book.closed") {
                            profile.setRegistered(species, !registered)
                            try? context.save()
                        }
                    }
                    if catches.count == 1 {
                        Button("Share", systemImage: "square.and.arrow.up") { actions.sharing = catches[0] }
                    } else if !catches.isEmpty {
                        Menu("Share", systemImage: "square.and.arrow.up") {
                            ForEach(catches.sorted { ($0.isShiny ? 1 : 0, $0.date) > ($1.isShiny ? 1 : 0, $1.date) }) { r in
                                Button(Self.title(r), systemImage: r.isShiny ? "sparkles" : "checkmark") { actions.sharing = r }
                            }
                        }
                    }
                    extra
                }
            }
        } else {
            content
        }
    }

    /// Tells one catch from another: "Sparky · Violet · 812 Enc. · 3 May 2026".
    private static func title(_ r: CaughtRecord) -> String {
        [r.nickname, r.game.name, ShareCard.stats(r).first { $0.0 == "Encounters" }.map { "\($0.1) Enc." } ?? "", r.dateUnknown ? "" : Format.date(r.date)].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

extension View {
    func quickMenu(_ pokemonID: Int, on: Bool = true, profile: GameProfile? = nil, registered: Bool? = nil, catches: [CaughtRecord] = [],
                   @ViewBuilder extra: () -> some View = { EmptyView() }) -> some View {
        modifier(QuickMenu(on: on, pokemonID: pokemonID, profile: profile, registered: registered, catches: catches, extra: extra))
    }
}

/// What is on the wishlist, and which lists there are.
struct WishState: Equatable {
    /// Pokémon id → its lists.
    private(set) var wished: [Int: Set<String>] = [:]
    private(set) var lists: [String] = []

    init() {}

    init(_ wishes: [Wish], empty: String) {
        lists = WishLists.names(wishes, empty: empty)
        for w in wishes { wished[w.pokemonID, default: []].formUnion(w.lists.map { $0.lowercased() }) }
    }

    func isWished(_ id: Int) -> Bool { wished[id] != nil }
    func isOn(_ id: Int, _ list: String) -> Bool { wished[id]?.contains(list.lowercased()) == true }
}

/// The lists with a checkmark, for the menu of the star.
struct WishListItems: View {
    let state: WishState
    let pokemonID: Int
    let ask: (WishAsk) -> Void
    @Environment(\.modelContext) private var context

    var body: some View {
        Section {
            ForEach(state.lists, id: \.self) { list in
                Toggle(list, isOn: Binding(get: { state.isOn(pokemonID, list) },
                                           set: { WishActions.set(pokemonID, on: list, $0, in: context, ask: ask) }))
            }
            if !state.isWished(pokemonID) {
                Button("No List", systemImage: "star") { WishActions.toggle(pokemonID, in: context, ask: ask) }
            }
        }
        Section {
            Button("New List", systemImage: "plus") { ask(WishAsk(pokemonID: pokemonID, isNewList: true)) }
            if state.isWished(pokemonID) {
                Button("Remove from Wishlist", systemImage: "star.slash", role: .destructive) {
                    WishActions.toggle(pokemonID, in: context, ask: ask)
                }
            }
        }
    }
}

/// A question before something goes on the wishlist: the name of a new list, or a Pokémon that can never be shiny.
struct WishAsk: Equatable {
    var pokemonID: Int?
    var list: String?
    var isNewList = false
}

struct WishCheck: ViewModifier {
    @Binding var ask: WishAsk?
    /// Gets the name of a new list.
    var created: (String) -> Void = { _ in }
    @Environment(\.modelContext) private var context
    @AppStorage(WishLists.emptyKey) private var empty = ""
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .alert("Check This Wish", isPresented: shown(newList: false), presenting: ask) { a in
                Button("Add Anyway") { if let id = a.pokemonID { WishActions.add(id, list: a.list, in: context) } }
                Button("Cancel", role: .cancel) {}
            } message: { a in
                Text("\(Pokedex.shared.name(a.pokemonID ?? 0)) can never be shiny.")
            }
            .background {
                Color.clear.alert("New List", isPresented: shown(newList: true), presenting: ask) { a in
                    TextField("Name", text: $name)
                    Button("Create") { create(a) }
                    Button("Cancel", role: .cancel) { name = "" }
                }
            }
    }

    private func shown(newList: Bool) -> Binding<Bool> {
        Binding(get: { ask.map { $0.isNewList == newList } ?? false },
                set: { if !$0, ask?.isNewList == newList { ask = nil } })
    }

    private func create(_ a: WishAsk) {
        let wishes = (try? context.fetch(FetchDescriptor<Wish>())) ?? []
        let list = WishLists.clean(name, among: WishLists.names(wishes, empty: empty))
        name = ""
        guard let list else { return }
        if let id = a.pokemonID {
            // The next question can't open while this one is closing.
            WishActions.set(id, on: list, true, in: context) { next in
                Task {
                    try? await Task.sleep(for: .seconds(0.5))
                    ask = next
                }
            }
        } else if !wishes.contains(where: { $0.isOn(list) }) {
            empty = Tags.normalize(WishLists.parse(empty) + [list]).joined(separator: "\n")
        }
        created(list)
    }
}

@MainActor
enum WishActions {
    private static func found(_ pokemonID: Int, _ context: ModelContext) -> [Wish] {
        (try? context.fetch(FetchDescriptor<Wish>(predicate: #Predicate { $0.pokemonID == pokemonID }, sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    /// Removes the wish or makes one without a list; `ask` gets a Pokémon that can never be shiny (`WishCheck`).
    static func toggle(_ pokemonID: Int, in context: ModelContext, ask: (WishAsk) -> Void) {
        let found = found(pokemonID, context)
        if !found.isEmpty {
            delete(found, in: context)
            return
        }
        if ShinyLocks.shared.neverShiny(pokemonID) { ask(WishAsk(pokemonID: pokemonID)) } else { add(pokemonID, in: context) }
    }

    /// Puts a Pokémon on a list or takes it off. Its wish stays when it is on no list any more.
    static func set(_ pokemonID: Int, on list: String, _ on: Bool, in context: ModelContext, ask: (WishAsk) -> Void) {
        let found = found(pokemonID, context)
        guard !found.isEmpty else {
            guard on else { return }
            if ShinyLocks.shared.neverShiny(pokemonID) { ask(WishAsk(pokemonID: pokemonID, list: list)) } else { add(pokemonID, list: list, in: context) }
            return
        }
        // The newest wish goes on the list: an older one may be caught already.
        let changed = on ? (found.contains { $0.isOn(list) } ? [] : found.suffix(1)) : found.filter { $0.isOn(list) }[...]
        guard !changed.isEmpty else { return }
        for w in changed { w.set(list, on) }
        settle(list, in: context)
        try? context.save()
        TrashUndo.shared.offerAdded("\(Pokedex.shared.name(pokemonID)) \(on ? "added to" : "removed from") \(list)") {
            for w in changed where !w.isDeleted { w.set(list, !on) }
            settle(list, in: context)
            try? context.save()
        }
    }

    static func add(_ pokemonID: Int, list: String? = nil, in context: ModelContext) {
        let wish = Wish(pokemonID: pokemonID)
        if let list { wish.set(list, true) }
        context.insert(wish)
        filled(list)
        try? context.save()
        TrashUndo.shared.offerAdded("\(Pokedex.shared.name(pokemonID)) added to \(list ?? "Wishlist")") {
            context.delete(wish)
            if let list { keep([list]) }
            try? context.save()
        }
    }

    /// A list with a wish lives on that wish, no longer on this device.
    static func filled(_ list: String?) {
        guard let list, let stored = AppData.defaults.string(forKey: WishLists.emptyKey) else { return }
        let left = WishLists.parse(stored).filter { $0.caseInsensitiveCompare(list) != .orderedSame }
        AppData.defaults.set(left.joined(separator: "\n"), forKey: WishLists.emptyKey)
    }

    /// Deletes wishes; the lists they were on stay.
    static func delete(_ wishes: [Wish], in context: ModelContext) {
        keep(WishLists.losing(wishes, of: (try? context.fetch(FetchDescriptor<Wish>())) ?? []))
        Trash.delete(wishes, in: context)
    }

    /// Keeps a list on this device while no wish is on it.
    private static func settle(_ list: String, in context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Wish>())) ?? []
        if all.contains(where: { $0.isOn(list) }) { filled(list) } else { keep([list]) }
    }

    /// Lists stay until they are deleted, also without a wish.
    static func keep(_ lists: [String]) {
        guard !lists.isEmpty else { return }
        let stored = AppData.defaults.string(forKey: WishLists.emptyKey) ?? ""
        AppData.defaults.set(Tags.normalize(WishLists.parse(stored) + lists).joined(separator: "\n"), forKey: WishLists.emptyKey)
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
