import SwiftData
import SwiftUI

/// Picking up to six Pokémon in the Collection or a save file for a new team.
struct TeamPick: Equatable {
    var active = false
    /// The places picked, in order.
    private(set) var places: [Int] = []

    /// A seventh is ignored.
    mutating func toggle(_ place: Int) {
        if let i = places.firstIndex(of: place) { places.remove(at: i) } else if places.count < Team.size { places.append(place) }
    }

    /// The team's Pokémon: from the catch that says the most, otherwise only planned.
    static func members(_ places: [Int], pokemonID: (Int) -> Int = FormList.source, catches: (Int) -> [CaughtRecord]) -> [TeamMember] {
        places.map { place in best(catches(place)).map { TeamMember($0) } ?? TeamMember(pokemon: pokemonID(place)) }
    }

    /// The first one with moves, then the first with a level, then the first.
    private static func best(_ catches: [CaughtRecord]) -> CaughtRecord? {
        catches.first { !$0.details.moves.isEmpty } ?? catches.first { $0.details.level != nil } ?? catches.first
    }

    /// The game most of the catches are from.
    static func game(_ members: [TeamMember], in records: [CaughtRecord]) -> Game? {
        let ids = Set(members.compactMap(\.record))
        let games = Dictionary(grouping: records.filter { ids.contains($0.id) }, by: \.game)
        return games.max { ($0.value.count, $1.key.rawValue) < ($1.value.count, $0.key.rawValue) }?.key
    }
}

extension EnvironmentValues {
    /// A team is being picked: nothing else to do in the boxes.
    @Entry var pickingTeam = false
}

/// The bar at the bottom while picking: the six places and the button that opens the form.
struct TeamPickControls: ViewModifier {
    @Binding var pick: TeamPick
    /// The save file the team is for.
    var profileID: UUID?
    let members: ([Int]) -> [TeamMember]
    @Query private var records: [CaughtRecord]
    @State private var making = false

    func body(content: Content) -> some View {
        content
            .environment(\.pickingTeam, pick.active)
            .safeAreaInset(edge: .bottom) { if pick.active { bar } }
            .sensoryFeedback(.selection, trigger: pick.places)
            .appSheet(isPresented: $making) {
                let picked = members(pick.places)
                TeamForm(team: nil, start: profileID, members: picked, from: TeamPick.game(picked, in: records)) { stop() }
            }
    }

    private var bar: some View {
        let picked = members(pick.places)
        return VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<Team.size, id: \.self) { i in
                    if i < picked.count {
                        Button { withAnimation(.snappy) { pick.toggle(pick.places[i]) } } label: {
                            SpriteView(id: picked[i].pokemon, shiny: picked[i].isShiny).padding(3)
                                .frame(maxWidth: .infinity).frame(height: 54)
                                .background { TypeFill(pokemonID: picked[i].pokemon) }
                                .clipShape(.rect(cornerRadius: 14))
                        }
                        .accessibilityLabel("Remove \(picked[i].name)")
                    } else {
                        RoundedRectangle(cornerRadius: 14).fill(Color.box(0.08)).frame(height: 54).accessibilityHidden(true)
                    }
                }
            }
            HStack(spacing: 8) {
                Button { stop() } label: {
                    Image(systemName: "xmark").font(.title3.bold()).frame(width: 54, height: 54).background(Color.box(0.14), in: .circle)
                }
                .accessibilityLabel("Cancel")
                Button { making = true } label: { ShinyButton("New Team", systemImage: "person.3.fill") }
            }
        }
        .buttonStyle(OpenRowStyle())
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 6)
        .background { Color.page.ignoresSafeArea() }
        .look(.dark)
    }

    private func stop() { withAnimation(.snappy) { pick = TeamPick() } }
}
