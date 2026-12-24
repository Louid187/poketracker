import SwiftData
import SwiftUI

/// Where a Pokémon of a plan goes in the boxes: a save file's, or the Collection's.
struct BoxPlaceRoute: Hashable {
    let pokemonID: Int
    /// nil = the Collection.
    let profileID: UUID?

    /// The save file the plan adds the Pokémon to, if its Dex has a place for it; else the one that is open beside the plan.
    @MainActor
    init(_ item: PlanItem, plan: RoutePlan, profiles: [GameProfile], open: GameProfile? = nil) {
        let game: Game? = switch item.target {
        case .planGame: plan.file.gameValue
        case .game(let g): g
        case .unknown: nil
        }
        let species = Pokedex.shared.entry(item.pokemon)?.dex
        let linked = game.flatMap { plan.profile(for: $0, in: profiles) }
        pokemonID = item.pokemon
        profileID = [linked, open].compactMap { $0 }.first { p in
            p.dex?.sections.contains { s in species.map(s.species.contains) ?? false } ?? false
        }?.id
    }
}

/// The boxes at the place of one Pokémon.
struct BoxPlaceView: View {
    let route: BoxPlaceRoute
    @Binding var path: NavigationPath
    @Query private var profiles: [GameProfile]
    @Query private var allRecords: [CaughtRecord]
    @AppStorage(FilterStore.key(.normal)) private var filterRaw = ""
    @AppStorage("boxesByGeneration") private var byGeneration = false
    @AppStorage("boxesFormsApart") private var formsApart = false
    private let slotSettings = FormSlotSettings()

    var body: some View {
        Group {
            if let profile = profiles.first(where: { $0.id == route.profileID }) {
                ProfileDexView(profile: profile, path: $path, target: Pokedex.shared.entry(route.pokemonID)?.dex)
            } else {
                collection
            }
        }
        .tabBarHidden()
    }

    private var collection: some View {
        let slots = slotSettings.value
        let byPokemon = slots.group(allRecords)
        let boxes = DexBox.boxes(Self.pool(for: route.pokemonID, filterRaw: filterRaw, slots: slots), byGeneration: byGeneration, formsApart: formsApart,
                                 extrasAfter: slots.on && slots.after) {
            byPokemon[$0.id] != nil
        }
        let waiting = slots.waiting(allRecords)
        return BoxPlacePage(place: "Collection", pokemonID: route.pokemonID,
                            boxes: boxes.map { BoxInfo(number: $0.number, range: $0.range, have: $0.have, total: $0.entries.count) },
                            target: boxes.first { $0.entries.contains { $0.id == route.pokemonID } }?.number) { i, slot in
            let e = boxes[i].entries[slot], recs = byPokemon[e.id] ?? [], coming = recs.isEmpty ? waiting[e.id] ?? [] : []
            PaneLink(value: e) {
                CollectionTile(entry: e, state: DexState(caught: !recs.isEmpty, shiny: (recs + coming).contains(where: \.isShiny), waiting: !coming.isEmpty,
                                                         evolves: recs.contains(where: \.isWaitingToEvolve)), number: false, radius: 10)
            }
            .buttonStyle(OpenRowStyle()).roundedPreview(10).quickMenu(e.id, catches: recs)
            .targetBorder(e.id == route.pokemonID)
        }
    }

    /// The Pokémon the Collection's boxes have now, so the box number is the same there; all of them if this one is left out.
    static func pool(for pokemonID: Int, filterRaw: String, slots: FormSlots = FormSlots()) -> [PokemonEntry] {
        let pool = (FilterStore.decode(filterRaw, as: CollectionFilter.self) ?? CollectionFilter()).pool(slots)
        return pool.contains { $0.id == pokemonID } ? pool : slots.entries
    }
}

/// The boxes of the Collection or a save file, open at one Pokémon's place.
struct BoxPlacePage<Place: View>: View {
    /// The Collection or the save file.
    let place: String
    let pokemonID: Int
    let boxes: [BoxInfo]
    /// The number of its box.
    let target: Int?
    @ViewBuilder let slot: (_ box: Int, _ slot: Int) -> Place
    /// Went there already: coming back from a page keeps the place.
    @State private var arrived = false

    var body: some View {
        ScrollViewReader { proxy in
            OpenPage(title: Pokedex.shared.name(pokemonID), types: Pokedex.shared.entry(pokemonID)?.types ?? ["normal"]) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(place).font(.headline).opacity(0.75)
                        OpenTitle(Pokedex.shared.name(pokemonID))
                        if let target { OpenChip { Label("Box \(target)", systemImage: "archivebox.fill") } }
                    }
                    Spacer(minLength: 8)
                    SpriteView(id: pokemonID, shiny: false).frame(width: 110, height: 100).accessibilityHidden(true)
                }
                .padding(.bottom, 34)
            } content: {
                // Below the lowest point of the colors.
                Color.clear.frame(height: 14)
                BoxScroll(boxes: boxes, fill: .constant(BoxFill()), shiny: false, markable: { _ in [] },
                          jump: { id in withAnimation { proxy.scrollTo(id, anchor: .top) } }, looking: true, place: slot)
            } actions: {}
            .task {
                guard let box = boxes.first(where: { $0.number == target }), !arrived else { return }
                // Twice: boxes further down only get their real height once they are on screen.
                for wait in [50, 250] {
                    try? await Task.sleep(for: .milliseconds(wait))
                    // The first box is in sight already, below the top.
                    if box.number > 1 { proxy.scrollTo(BoxScroll<Place>.id(box), anchor: .center) }
                }
                arrived = !Task.isCancelled
            }
        }
        .modifier(QuickActionHost())
    }
}

extension View {
    /// The yellow outline of the place a Pokémon goes to.
    func targetBorder(_ on: Bool) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.yellow, lineWidth: 4)
                    .padding(-3)
                    .shadow(color: .yellow.opacity(0.9), radius: 6)
            }
        }
        .zIndex(on ? 1 : 0)
        .accessibilityHint(on ? "Goes here" : "")
    }
}
