import SwiftData
import SwiftUI

/// A route made by tapping places in the order you go there, or filled by the app (0.9.4, user: ideas 2 and 3).
struct NewPlanView: View {
    let onMake: (PlanFile) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var game: Game?
    @State private var name = ""
    @State private var route = PlanRoute()
    /// The places of a filled route stand first, in its order.
    @State private var first: [String] = []
    @State private var spots: [PlanSpot]?

    private var caught: Set<Int> { Set(allRecords.filter { !$0.isShiny }.map(\.currentPokemonID)) }

    var body: some View {
        let game = game ?? Game(rawValue: lastGameRaw) ?? .scarlet
        NavigationStack {
            OpenPage(title: "New Plan", types: game.mascot.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]) {
                top(game)
            } content: {
                Color.clear.frame(height: 14)
                GameTiles(game: Binding(get: { game }, set: { self.game = $0 }))
                OpenFact(title: "Name") {
                    TextField("Name", text: $name, prompt: Text("\(game.name) Plan")).openField(width: 190)
                }
                .padding(.top, 6)
                fill
                PlanPlaceRows(spots: spots, route: route, first: first) { place in
                    withAnimation(.snappy) { route.toggle(place, in: spots ?? []) }
                }
            } actions: { EmptyView() }
            .bottomButton {
                Button {
                    let typed = name.trimmingCharacters(in: .whitespaces)
                    dismiss()
                    onMake(route.file(title: typed.isEmpty ? "\(game.name) Plan" : typed, game: game))
                } label: { ShinyButton("Make Plan", systemImage: "map") }
            }
            .sheetButton { CancelButton(changed: !route.stops.isEmpty, isSymbol: true) { dismiss() } }
            .sensoryFeedback(.selection, trigger: route.stops.count)
            .task(id: game) {
                spots = nil
                route = PlanRoute()
                first = []
                let found = await PlanPlaces.spots(game, caught: caught)
                if !Task.isCancelled { spots = found }
            }
        }
    }

    private func top(_ game: Game) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("New Plan").font(.headline).opacity(0.75)
                HStack(alignment: .firstTextBaseline, spacing: 26) {
                    number(route.stops.count, route.stops.count == 1 ? "Stop" : "Stops")
                    number(route.pokemon.count, "Pokémon")
                }
            }
            Spacer(minLength: 0)
            GameImage(game: game).frame(width: 96, height: 90)
        }
        .padding(.bottom, 34)
        .animation(.snappy, value: route)
    }

    private func number(_ n: Int, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(n)").font(.system(size: 52, weight: .heavy, design: .rounded).monospacedDigit()).contentTransition(.numericText())
            Text(title).font(.headline)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }

    private var fill: some View {
        HStack(spacing: 8) {
            Text("Fill for Me").font(.headline)
            Spacer(minLength: 0)
            button("Fewest Places", .fewestPlaces)
            button("Best Rates", .bestRates)
        }
        .padding(.vertical, 6)
        .disabled(spots?.isEmpty ?? true)
        .opacity(spots?.isEmpty ?? true ? 0.4 : 1)
    }

    private func button(_ title: String, _ way: PlanRoute.Fill) -> some View {
        Button {
            withAnimation(.snappy) {
                route = .filled(way, from: spots ?? [])
                first = route.stops.map(\.place)
            }
        } label: {
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 13).frame(minHeight: 36).background(Color.box(0.14), in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
    }
}

extension PlanPlaces {
    /// What a game's places have for you, worked out in the background.
    static func spots(_ game: Game, caught: Set<Int>) async -> [PlanSpot] {
        guard EncounterStore.hasData(game) else { return [] }
        await EncounterStore.shared.load(game)
        guard let file = EncounterStore.shared.file(game) else { return [] }
        return await Task.detached { file.spots(caught: caught) }.value
    }
}

/// The places of a game with what you're missing there. A chosen one has its number and only what it adds to the route.
struct PlanPlaceRows: View {
    /// nil = still loading.
    let spots: [PlanSpot]?
    var route = PlanRoute()
    var first: [String] = []
    let tap: (String) -> Void
    @State private var search = ""

    var body: some View {
        if let spots {
            let taken = route.pokemon
            let places = Dictionary(grouping: spots, by: \.place)
            let names = first + places.keys.filter { !first.contains($0) }.sorted { Terms.place($0).localizedStandardCompare(Terms.place($1)) == .orderedAscending }
            let shown = names.filter { search.isEmpty || $0.matchesSearch(search) || Terms.place($0).matchesSearch(search) }
            DexHeading(title: Text("Places"), count: names.count)
            if names.isEmpty {
                EmptyView()
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("Place", text: $search).textFieldStyle(.plain).autocorrectionDisabled().submitLabel(.search)
                }
                .padding(.horizontal, 14).frame(minHeight: 42).background(Color.box(0.09), in: .capsule).padding(.bottom, 8)
            }
            ForEach(shown, id: \.self) { name in
                let number = route.number(of: name)
                let ids = number.map { route.stops[$0 - 1].spots.map(\.pokemon) } ?? (places[name] ?? []).map(\.pokemon).filter { !taken.contains($0) }
                Button { tap(name) } label: { row(name, ids, number: number) }
                    .buttonStyle(OpenRowStyle())
                    .disabled(number == nil && ids.isEmpty)
                    .padding(.bottom, 8)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
        }
    }

    private func row(_ name: String, _ ids: [Int], number: Int?) -> some View {
        HStack(spacing: 12) {
            Group {
                if let number {
                    Text("\(number)").font(.headline.weight(.heavy).monospacedDigit()).minimumScaleFactor(0.6).foregroundStyle(.black)
                        .frame(width: 34, height: 34).background(.yellow, in: .circle)
                } else {
                    Circle().strokeBorder(Color.ink.opacity(0.35), lineWidth: 2).frame(width: 34, height: 34)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(Terms.place(name)).font(.headline).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                Text(number == nil ? "\(ids.count) missing" : "\(ids.count) Pokémon").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack(spacing: -10) {
                ForEach(ids.prefix(4), id: \.self) { SpriteView(id: $0, shiny: false).frame(width: 46, height: 46) }
            }
        }
        .padding(.horizontal, 12).frame(minHeight: 62)
        .background(Color.box(number == nil ? 0.07 : 0.18), in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.yellow, lineWidth: number == nil ? 0 : 2) }
        .opacity(number == nil && ids.isEmpty ? 0.4 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(number == nil ? [] : .isSelected)
    }
}
