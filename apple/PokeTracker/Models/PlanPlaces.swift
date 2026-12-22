import Foundation

/// Where the Pokémon of a plan are found, from the encounter data (0.7.9).
/// A plan only has free text for its stops, so they are matched by name.
@MainActor
enum PlanPlaces {
    struct Key: Hashable {
        let step: Int
        let stop: Int
        let item: Int
    }

    /// Nothing to look up in the wild for these.
    private static let elsewhere: Set<String> = ["evolve", "breed", "trade", "transfer"]

    static func games(_ file: PlanFile) -> [Game] {
        var out: [Game] = []
        for item in file.steps.flatMap({ $0.stops.flatMap(\.items) }) {
            if let g = game(item, file), EncounterStore.hasData(g), !out.contains(g) { out.append(g) }
        }
        return out
    }

    private static func game(_ item: PlanItem, _ file: PlanFile) -> Game? {
        switch item.target {
        case .planGame: file.gameValue
        case .game(let g): g
        case .unknown: nil
        }
    }

    /// At the stop: every way there, best rate first. Not found there: the best place in the game.
    static func find(_ file: PlanFile, in data: (Game) -> EncounterFile?) -> [Key: [EncounterPlace]] {
        var out: [Key: [EncounterPlace]] = [:]
        var files: [Game: EncounterFile] = [:]
        for g in games(file) { files[g] = data(g) }
        for (i, step) in file.steps.enumerated() {
            for (j, stop) in step.stops.enumerated() {
                let names = StopName(stop.title)
                for (k, item) in stop.items.enumerated() {
                    guard !elsewhere.contains(item.action?.lowercased() ?? ""), let g = game(item, file), let f = files[g] else { continue }
                    // Gifts and set encounters first; wild ones without a known rate last.
                    func value(_ p: EncounterPlace) -> Double { p.best?.rate ?? p.rate ?? (p.certain ? 101 : -1) }
                    let all = f.places(of: item.pokemon).enumerated()
                        .sorted { (value($1.element), $0.offset) < (value($0.element), $1.offset) }.map(\.element)
                    let here = all.filter { names.matches($0) }
                    let shown = here.isEmpty ? all.prefix(1) : here.prefix(4)
                    if !shown.isEmpty { out[Key(step: i, stop: j, item: k)] = Array(shown) }
                }
            }
        }
        return out
    }

    /// The places a stop's title means: "Azalea Town / Route 33", "Routes 11–13", "Rock Tunnel B1F".
    nonisolated struct StopName {
        private let text: String
        private let routes: Set<Int>

        init(_ title: String) {
            text = Self.plain(title)
            var routes: Set<Int> = []
            let list = /routes? (\d+(?: ?(?:-|\/|,|&|and) ?(?:routes? )?\d+)*)/
            for m in text.matches(of: list) {
                for part in m.output.1.split(whereSeparator: { "/,&".contains($0) }).flatMap({ $0.split(separator: "and") }) {
                    let n = part.matches(of: /\d+/).compactMap { Int($0.output) }
                    if part.contains("-"), n.count == 2, n[0] < n[1], n[1] - n[0] < 30 { routes.formUnion(n[0]...n[1]) } else { routes.formUnion(n) }
                }
            }
            self.routes = routes
        }

        private static func plain(_ s: String) -> String {
            s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
                .replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: "’", with: "'")
        }

        func matches(_ p: EncounterPlace) -> Bool {
            let location = Self.plain(p.location)
            if let m = location.wholeMatch(of: /(?:sea )?route (\d+)/), let n = Int(m.output.1) { return routes.contains(n) }
            // Whole words only; an area on its own only when it's the whole title ("Meadow" for "Safari Zone Meadow").
            return !location.isEmpty && " \(words(text)) ".contains(" \(words(location)) ") || !text.isEmpty && " \(words(Self.plain(p.area)))".hasSuffix(" \(words(text))")
        }

        private func words(_ s: String) -> String {
            s.split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        }
    }
}
