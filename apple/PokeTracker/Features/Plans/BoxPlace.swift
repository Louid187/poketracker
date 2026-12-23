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
                ProfileDexView(profile: profile, chosenMode: .normal, path: $path, target: Pokedex.shared.entry(route.pokemonID)?.dex)
                    .pageTitle(profile.displayName)
            } else {
                collection.pageTitle("Collection")
            }
        }
        .themed()
        .navigationBarTitleDisplayMode(.inline)
        .tabBarHidden()
    }

    private var collection: some View {
        let slots = slotSettings.value
        let byPokemon = slots.group(allRecords)
        let boxes = DexBox.boxes(Self.pool(for: route.pokemonID, filterRaw: filterRaw, slots: slots), byGeneration: byGeneration, formsApart: formsApart,
                                 extrasAfter: slots.on && slots.after) {
            byPokemon[$0.id] != nil
        }
        return BoxesView(boxes: boxes, mode: .normal, combined: true, byPokemon: byPokemon,
                         waiting: slots.waiting(allRecords), highlighted: nil,
                         isFilled: { byPokemon[$0.id] != nil }, fill: .constant(BoxFill()), target: route.pokemonID) { EmptyView() }
    }

    /// The Pokémon the Collection's boxes have now, so the box number is the same there; all of them if this one is left out.
    static func pool(for pokemonID: Int, filterRaw: String, slots: FormSlots = FormSlots()) -> [PokemonEntry] {
        let pool = (FilterStore.decode(filterRaw, as: CollectionFilter.self) ?? CollectionFilter()).pool(slots)
        return pool.contains { $0.id == pokemonID } ? pool : slots.entries
    }
}

extension View {
    /// The yellow outline of the place a Pokémon goes to.
    func targetBorder(_ on: Bool) -> some View {
        overlay {
            if on {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(.yellow, lineWidth: 4)
                    .padding(-3)
                    .shadow(color: .yellow.opacity(0.9), radius: 6)
            }
        }
        .zIndex(on ? 1 : 0)
        .accessibilityHint(on ? "Goes here" : "")
    }
}
