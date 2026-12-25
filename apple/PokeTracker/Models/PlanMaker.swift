import Foundation

/// What a place of a game offers for a plan (0.9.4).
nonisolated struct PlanSpot: Hashable, Sendable {
    let place: String
    let pokemon: Int
    /// catch, gift or trade, as in a plan.
    let action: String
    /// The better way first: gifts and set encounters, then by rate.
    let value: Double
    let rate: Double?
    /// Nothing special is needed, such as a swarm or a raid.
    let isUsual: Bool
}

extension EncounterFile {
    private static let specialMethods: Set<String> = [
        "dynamax-adventure", "max-raid", "tera-raid", "mass-outbreak", "massive-mass-outbreak", "distortion", "island-scan", "sos",
        "sos-from-bubbling-spot", "feebas-tile-fishing", "hidden-grotto", "npc-trade", "hyperspace", "hyperspace-alpha",
    ]
    private static let specialGroups: Set<String> = [
        "Swarm", "Radio", safari, "Poké Radar", "Slot 2", "Backlot", "Great Marsh", "Honey Tree", "Coins", "Trade", "Item", "Stars",
        "Max Raid Den", "Max Raid Rating", "Special", "Save Data", "Friend Safari", "Bug-Catching Contest",
    ]

    /// The Pokémon you still need at every place, each with its best way there.
    func spots(caught: Set<Int>, pokedex: Pokedex = .shared) -> [PlanSpot] {
        let all = Set(locations.flatMap { $0.areas.flatMap { $0.tables.flatMap { $0.entries.map(\.p) } } })
        let have = Set(caught.compactMap { pokedex.entry($0)?.dex })
        let wanted = all.filter { id in
            guard !caught.contains(id), let e = pokedex.entry(id) else { return false }
            guard let form = e.form else { return true }
            // Regional forms are Pokémon of their own; of the others one is enough.
            if ["Alolan", "Galarian", "Hisuian", "Paldean"].contains(where: form.hasPrefix) { return true }
            return !have.contains(e.dex) && !all.contains(e.dex)
        }
        var out: [PlanSpot] = []
        for loc in locations {
            var best: [Int: PlanSpot] = [:]
            // Not all of a Safari Zone's areas are there at once.
            let isSafari = loc.areas.contains { $0.tables.contains { choices(for: $0).contains { $0.group == Self.safari } } }
            for table in loc.areas.flatMap(\.tables) {
                for id in Set(table.entries.map(\.p)).intersection(wanted) {
                    let need = need(of: id, in: table)
                    let random = methods[table.method]?.random == true
                    let action = table.method == "npc-trade" ? "trade" : table.method.hasPrefix("gift") ? "gift" : "catch"
                    let spot = PlanSpot(place: loc.name, pokemon: id, action: action, value: random ? need.rate ?? 0 : 101, rate: random ? need.rate : nil,
                                        isUsual: !isSafari && !Self.specialMethods.contains(table.method) && !need.conditions.contains { Self.specialGroups.contains($0.group) })
                    if best[id].map({ PlanRoute.better(spot, $0) }) ?? true { best[id] = spot }
                }
            }
            out += best.values.sorted { ($1.value, $0.pokemon) < ($0.value, $1.pokemon) }
        }
        return out
    }
}

/// The stops chosen for a new plan, in order. Every Pokémon is at one of them only.
nonisolated struct PlanRoute: Equatable {
    struct Stop: Equatable {
        let place: String
        var spots: [PlanSpot]
    }
    enum Fill { case fewestPlaces, bestRates }

    private(set) var stops: [Stop] = []

    var pokemon: Set<Int> { Set(stops.flatMap { $0.spots.map(\.pokemon) }) }

    static func better(_ a: PlanSpot, _ b: PlanSpot) -> Bool { a.isUsual != b.isUsual ? a.isUsual : a.value > b.value }

    func number(of place: String) -> Int? { stops.firstIndex { $0.place == place }.map { $0 + 1 } }

    /// Adds a place with what isn't at an earlier stop, or takes it out: then the other stops get what they have too.
    mutating func toggle(_ place: String, in spots: [PlanSpot]) {
        guard let i = stops.firstIndex(where: { $0.place == place }) else {
            let taken = pokemon
            stops.append(Stop(place: place, spots: spots.filter { $0.place == place && !taken.contains($0.pokemon) }))
            return
        }
        for spot in stops.remove(at: i).spots {
            guard let (j, other) = stops.indices.lazy.compactMap({ [stops] j in
                spots.first { $0.place == stops[j].place && $0.pokemon == spot.pokemon }.map { (j, $0) }
            }).first else { continue }
            stops[j].spots.append(other)
            stops[j].spots.sort { ($1.value, $0.pokemon) < ($0.value, $1.pokemon) }
        }
    }

    /// Every Pokémon of the game that is missing, places with the most first.
    static func filled(_ fill: Fill, from spots: [PlanSpot]) -> PlanRoute {
        var route = PlanRoute()
        switch fill {
        case .fewestPlaces:
            // What needs something special only decides about a place where nothing else is left.
            for usual in [true, false] {
                while true {
                    let taken = route.pokemon
                    let left = Dictionary(grouping: spots.filter { $0.isUsual == usual && !taken.contains($0.pokemon) }, by: \.place)
                    guard let next = left.min(by: { ($1.value.count, $0.key) < ($0.value.count, $1.key) }) else { break }
                    if let i = route.stops.firstIndex(where: { $0.place == next.key }) {
                        route.stops[i].spots += next.value
                    } else {
                        route.stops.append(Stop(place: next.key, spots: next.value))
                    }
                }
            }
        case .bestRates:
            let size = Dictionary(grouping: spots, by: \.place).mapValues(\.count)
            let best = Dictionary(grouping: spots, by: \.pokemon).values.compactMap {
                $0.min { a, b in better(a, b) || !better(b, a) && (size[b.place] ?? 0, a.place) < (size[a.place] ?? 0, b.place) }
            }
            route.stops = Dictionary(grouping: best, by: \.place).map { Stop(place: $0.key, spots: $0.value) }
                .sorted { ($1.spots.count, $0.place) < ($0.spots.count, $1.place) }
        }
        for i in route.stops.indices { route.stops[i].spots.sort { ($1.value, $0.pokemon) < ($0.value, $1.pokemon) } }
        return route
    }

    func file(title: String, game: Game) -> PlanFile {
        PlanFile(title: title, game: game.rawValue, allowedGames: game.counterparts.isEmpty ? nil : game.counterparts.map(\.englishName),
                 steps: [PlanStep(title: "Route", stops: stops.map { s in PlanStop(title: s.place, items: s.spots.map(PlanItem.init)) })])
    }
}

extension PlanItem {
    init(_ spot: PlanSpot) { self.init(pokemon: spot.pokemon, action: spot.action) }
}

/// A plan while it is edited. Its parts keep their ticks wherever they go.
struct PlanDraft: Equatable {
    struct Item: Identifiable, Equatable {
        var id = UUID()
        var value: PlanItem
        var isChecked = false
    }
    struct Task: Identifiable, Equatable {
        var id = UUID()
        var text: String
        var isChecked = false
    }
    struct Stop: Identifiable, Equatable {
        var id = UUID()
        var title: String
        var note = ""
        var items: [Item] = []
        var tasks: [Task] = []
        var sources: [PlanSource] = []
        var unverified = false
    }
    struct Step: Identifiable, Equatable {
        var id = UUID()
        var title: String
        var note = ""
        var stops: [Stop] = []
    }

    var title: String
    var note: String
    var allowed: Set<Game>
    var steps: [Step]
    private let original: PlanFile
    /// Marks of catches that wait to evolve; they don't belong to a place in the plan.
    private let otherKeys: Set<String>

    init(_ file: PlanFile, checked: Set<String>) {
        original = file
        title = file.title
        note = file.note ?? ""
        allowed = Set((file.allowedGames ?? []).compactMap(Game.parse))
        steps = file.steps.enumerated().map { i, step in
            Step(title: step.title, note: step.note ?? "", stops: step.stops.enumerated().map { j, stop in
                Stop(title: stop.title, note: stop.note ?? "",
                     items: stop.items.enumerated().map { Item(value: $1, isChecked: checked.contains(RoutePlan.helperKey(step: i, stop: j, item: $0))) },
                     tasks: stop.tasks.enumerated().map { Task(text: $1, isChecked: checked.contains(RoutePlan.taskKey(step: i, stop: j, task: $0))) },
                     sources: stop.sources, unverified: stop.unverified)
            })
        }
        otherKeys = checked.filter { $0.hasPrefix("e") }
    }

    var game: Game? { original.gameValue }
    /// The plan's game first, then the allowed ones.
    var games: [Game] { (game.map { [$0] } ?? []) + Game.allCases.filter { allowed.contains($0) && $0 != game } }
    var pokemon: Set<Int> { Set(steps.flatMap { $0.stops.flatMap { $0.items.map(\.value.pokemon) } }) }

    /// Without empty tasks and nameless empty stops.
    private var cleaned: [Step] {
        steps.map { step in
            var step = step
            step.stops = step.stops.compactMap { stop in
                var stop = stop
                stop.tasks.removeAll { $0.text.trimmed.isEmpty }
                return stop.title.trimmed.isEmpty && stop.note.trimmed.isEmpty && stop.items.isEmpty && stop.tasks.isEmpty ? nil : stop
            }
            return step
        }
    }

    var file: PlanFile {
        var file = original
        file.title = title.trimmed.isEmpty ? original.title : title.trimmed
        file.note = note.trimmed.isEmpty ? nil : note.trimmed
        if allowed != Set((original.allowedGames ?? []).compactMap(Game.parse)) {
            let names = Game.allCases.filter { allowed.contains($0) && $0 != game }.map(\.englishName)
            file.allowedGames = names.isEmpty ? nil : names
        }
        file.steps = cleaned.map { step in
            PlanStep(title: step.title.trimmed.isEmpty ? "Step" : step.title.trimmed, note: step.note.trimmed.isEmpty ? nil : step.note.trimmed,
                     stops: step.stops.map { stop in
                PlanStop(title: stop.title.trimmed.isEmpty ? "Stop" : stop.title.trimmed, note: stop.note.trimmed.isEmpty ? nil : stop.note.trimmed,
                         items: stop.items.map(\.value), tasks: stop.tasks.map(\.text.trimmed), sources: stop.sources, unverified: stop.unverified)
            })
        }
        return file
    }

    var checked: Set<String> {
        var out = otherKeys
        for (i, step) in cleaned.enumerated() {
            for (j, stop) in step.stops.enumerated() {
                for (k, item) in stop.items.enumerated() where item.isChecked && item.value.isHelper { out.insert(RoutePlan.helperKey(step: i, stop: j, item: k)) }
                for (k, task) in stop.tasks.enumerated() where task.isChecked { out.insert(RoutePlan.taskKey(step: i, stop: j, task: k)) }
            }
        }
        return out
    }

    // MARK: Moving

    private func place(ofStop id: UUID) -> (step: Int, stop: Int)? {
        for i in steps.indices { if let j = steps[i].stops.firstIndex(where: { $0.id == id }) { return (i, j) } }
        return nil
    }

    /// Puts a stop where another one is; the others make room.
    mutating func move(stop id: UUID, to other: UUID) {
        guard id != other, let from = place(ofStop: id), let to = place(ofStop: other) else { return }
        let stop = steps[from.step].stops.remove(at: from.stop)
        steps[to.step].stops.insert(stop, at: to.stop)
    }

    /// Puts a stop at the end of another step.
    mutating func move(stop id: UUID, toStep step: UUID) {
        guard let from = place(ofStop: id), let to = steps.firstIndex(where: { $0.id == step }), to != from.step else { return }
        steps[to].stops.append(steps[from.step].stops.remove(at: from.stop))
    }

    mutating func move(step id: UUID, to other: UUID) {
        guard id != other, let from = steps.firstIndex(where: { $0.id == id }), let to = steps.firstIndex(where: { $0.id == other }) else { return }
        steps.insert(steps.remove(at: from), at: to)
    }

    /// Puts a Pokémon where another one is.
    mutating func move(item id: UUID, to other: UUID) {
        guard id != other, let at = place(ofItem: other), let item = take(item: id, unlessIn: nil) else { return }
        steps[at.step].stops[at.stop].items.insert(item, at: min(at.item, steps[at.step].stops[at.stop].items.count))
    }

    /// Puts a Pokémon at the end of another stop.
    mutating func move(item id: UUID, toStop stop: UUID) {
        guard let to = place(ofStop: stop), let item = take(item: id, unlessIn: stop) else { return }
        steps[to.step].stops[to.stop].items.append(item)
    }

    private func place(ofItem id: UUID) -> (step: Int, stop: Int, item: Int)? {
        for i in steps.indices {
            for j in steps[i].stops.indices { if let k = steps[i].stops[j].items.firstIndex(where: { $0.id == id }) { return (i, j, k) } }
        }
        return nil
    }

    private mutating func take(item id: UUID, unlessIn stop: UUID?) -> Item? {
        guard let at = place(ofItem: id), steps[at.step].stops[at.stop].id != stop else { return nil }
        return steps[at.step].stops[at.stop].items.remove(at: at.item)
    }

    /// One place up or down, into the next step at an end.
    mutating func step(stop id: UUID, by way: Int) {
        guard let at = place(ofStop: id) else { return }
        let stops = steps[at.step].stops
        if stops.indices.contains(at.stop + way) {
            steps[at.step].stops.swapAt(at.stop, at.stop + way)
        } else if steps.indices.contains(at.step + way) {
            let stop = steps[at.step].stops.remove(at: at.stop)
            steps[at.step + way].stops.insert(stop, at: way > 0 ? 0 : steps[at.step + way].stops.count)
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
