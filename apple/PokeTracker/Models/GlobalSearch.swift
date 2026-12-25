import Foundation

/// One search over everything (0.9.2): Pokémon, your hunts, catches, save files, wishes and plans, places, moves, items and abilities.
struct GlobalSearch: Sendable {
    /// In the order of the page; also decides between equally good results.
    enum Kind: Int, CaseIterable, Sendable {
        case pokemon, hunts, catches, saveFiles, teams, wishes, plans, places, moves, items, abilities
        var name: String {
            switch self {
            case .pokemon: "Pokémon"
            case .hunts: "Hunts"
            case .catches: "Catches"
            case .saveFiles: "Save Files"
            case .teams: "Teams"
            case .wishes: "Wishlist"
            case .plans: "Plans"
            case .places: "Places"
            case .moves: "Moves"
            case .items: "Items"
            case .abilities: "Abilities"
            }
        }
        /// Of one.
        var single: String {
            switch self {
            case .catches: "Catch"
            case .wishes, .pokemon: name
            case .abilities: "Ability"
            default: String(name.dropLast())
            }
        }
    }

    enum Target: Hashable, Sendable {
        /// Pokémon, moves, items, abilities.
        case id(Int)
        /// Hunts, catches, save files, wishes, plans.
        case own(UUID)
        case place(String, [Game])
    }

    /// Something that can be found, with its texts ready to compare.
    struct Entry: Sendable {
        let kind: Kind
        let target: Target
        /// What it's called; found before what is only mentioned in `notes`.
        let names: [Words]
        let notes: [Words]
        /// Names in other languages, with the language: only for whole names, or when nothing else fits.
        let foreign: [(language: String, name: Words)]

        init(_ kind: Kind, _ target: Target, names: [String], notes: [String] = [], foreign: [(language: String, name: String)] = []) {
            self.kind = kind
            self.target = target
            self.names = names.filter { !$0.isEmpty }.map(Words.init)
            self.notes = notes.filter { !$0.isEmpty }.map(Words.init)
            self.foreign = foreign.map { ($0.language, Words($0.name)) }
        }
    }

    struct Words: Sendable {
        let text: String
        let plain: String
        let list: [String]
        init(_ text: String) {
            self.text = text
            plain = SearchText.plain(text)
            list = SearchText.words(text)
        }

        /// 0 = the whole text, 1 = starts with it, 2 = a word starts with it, 3 = somewhere inside; nil = not there.
        func rank(_ search: Words) -> Int? {
            if plain == search.plain { return 0 }
            guard search.list.allSatisfy({ SearchText.contains($0, in: list) }) || plain.contains(search.plain) else { return nil }
            if plain.hasPrefix(search.plain) { return 1 }
            return search.list.allSatisfy { w in list.contains { $0.hasPrefix(w) } } ? 2 : 3
        }
    }

    struct Hit: Identifiable, Equatable, Sendable {
        let kind: Kind
        let target: Target
        let rank: Int
        /// The text that fits; not set where it is the name itself.
        var found: String?
        /// The language of a name in another one.
        var language: String?
        var id: Target { target }
    }

    struct Results: Equatable, Sendable {
        var best: Hit?
        /// Without the best one.
        var groups: [Group] = []
        struct Group: Identifiable, Equatable, Sendable {
            let kind: Kind
            let hits: [Hit]
            var id: Kind { kind }
        }
    }

    /// One letter fits nearly everything, but is a whole word in Chinese or Japanese.
    static func isEnough(_ text: String) -> Bool {
        let plain = SearchText.plain(text)
        return plain.count > 1 || plain.first.map { !$0.isASCII || $0.isNumber } ?? false
    }

    static func find(_ text: String, in entries: [Entry]) -> Results {
        guard isEnough(text) else { return Results() }
        let search = Words(text)
        let number = Int(search.plain)
        var hits: [Hit] = [], other: [Hit] = []
        for e in entries {
            // A number is a Pokémon's Dex number.
            if let number, e.kind == .pokemon, case .id(let id) = e.target {
                if Pokedex.shared.entry(id)?.dex == number { hits.append(Hit(kind: .pokemon, target: e.target, rank: 0)) }
                continue
            }
            var best: (rank: Int, index: Int)?
            for (i, name) in e.names.enumerated() { if let r = name.rank(search), r < best?.rank ?? 9 { best = (r, i) } }
            if let best {
                hits.append(Hit(kind: e.kind, target: e.target, rank: best.rank, found: best.index > 0 ? e.names[best.index].text : nil))
            } else if let note = e.notes.first(where: { $0.rank(search) != nil }) {
                hits.append(Hit(kind: e.kind, target: e.target, rank: 4, found: note.text))
            } else if let f = e.foreign.compactMap({ f in f.name.rank(search).map { (rank: $0, f: f) } }).min(by: { $0.rank < $1.rank }) {
                let hit = Hit(kind: e.kind, target: e.target, rank: f.rank == 0 ? 0 : 4 + f.rank, found: f.f.name.text, language: f.f.language)
                if f.rank == 0 { hits.append(hit) } else { other.append(hit) }
            }
        }
        if !hits.contains(where: { $0.kind == .pokemon }) { hits += other }
        // Stable: equally good ones stay in the order of the entries.
        let sorted = hits.enumerated().sorted { ($0.element.rank, $0.element.kind.rawValue, $0.offset) < ($1.element.rank, $1.element.kind.rawValue, $1.offset) }.map(\.element)
        guard let first = sorted.first else { return Results() }
        return Results(best: first, groups: Kind.allCases.compactMap { kind in
            let list = sorted.dropFirst().filter { $0.kind == kind }
            return list.isEmpty ? nil : Results.Group(kind: kind, hits: list)
        })
    }

    // MARK: What can be found

    /// Everything the app knows by itself. Takes a moment, so not on the main thread.
    static func facts(places files: [Game: URL]) -> [Entry] {
        let pokedex = Pokedex.shared, names = PokemonNames.shared
        var out: [Entry] = []
        var species = Set<Int>()
        for e in pokedex.entries {
            // The names in other languages are the species', so only its first form has them.
            let foreign = species.insert(e.dex).inserted ? names.all(e).dropFirst().map { (language: $0.language, name: $0.name) } : []
            out.append(Entry(.pokemon, .id(e.id), names: e.displayName == e.englishName ? [e.displayName] : [e.displayName, e.englishName], foreign: foreign))
        }
        out += DexForms.shared.all.map { Entry(.pokemon, .id($0.id), names: $0.displayName == $0.englishName ? [$0.displayName] : [$0.displayName, $0.englishName]) }
        out += placeNames(files).map { p in entry(.places, .place(p.name, p.games), p.name, Terms.place(p.name), p.name, \.places) }
        out += Facts.shared.moves.map { entry(.moves, .id($0.id), String($0.id), $0.name, $0.english, \.moves) }
        out += Items.shared.all.map { entry(.items, .id($0.id), String($0.id), $0.name, $0.english, \.items) }
        out += Facts.shared.abilityNames.map { entry(.abilities, .id($0.id), String($0.id), $0.name, $0.english, \.abilities) }
        return out
    }

    /// With its name in the chosen language, in English and in all the others.
    private static func entry(_ kind: Kind, _ target: Target, _ key: String, _ name: String, _ english: String,
                              _ table: KeyPath<Terms.Language, [String: String]>) -> Entry {
        let own = name == english ? [name] : [name, english]
        return Entry(kind, target, names: own, foreign: Terms.foreign(key, table, without: own))
    }

    /// Only the names of a file's locations: much less than the whole file.
    private struct Names: Decodable {
        struct Location: Decodable { let name: String }
        let locations: [Location]
    }

    /// The locations of the downloaded games, newest region first; versions of a pair together.
    private static func placeNames(_ files: [Game: URL]) -> [(name: String, games: [Game])] {
        var out: [(name: String, games: [Game])] = []
        for set in Region.allCases.flatMap(\.sets) {
            var index: [String: Int] = [:]
            for game in set {
                guard let url = files[game], let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(Names.self, from: data) else { continue }
                for l in file.locations {
                    if let i = index[l.name] { out[i].games.append(game) } else { index[l.name] = out.count; out.append((l.name, [game])) }
                }
            }
        }
        return out
    }

    /// Your own things, with every text you can write.
    @MainActor
    static func own(hunts: [Hunt], records: [CaughtRecord], profiles: [GameProfile], wishes: [Wish], plans: [RoutePlan], teams: [Team] = []) -> [Entry] {
        func names(_ id: Int) -> [String] {
            guard let e = Pokedex.shared.entry(id) else { return [] }
            return e.displayName == e.englishName ? [e.displayName] : [e.displayName, e.englishName]
        }
        // Active hunts first.
        var out = hunts.sorted { ($0.isActive ? 1 : 0, $0.startedAt) > ($1.isActive ? 1 : 0, $1.startedAt) }.map { h in
            Entry(.hunts, .own(h.id), names: [h.title] + (h.isArea ? h.slots.flatMap { names($0.pokemonID) } : names(h.pokemonID)), notes: [h.notes])
        }
        out += records.sorted { $0.date > $1.date }.compactMap { r in
            let c = r.collector
            let event = r.event.flatMap { id in EventList.shared.event(id)?.name }
            // The first one is the title of its row.
            let own = [r.nickname] + r.tags + [c.place, c.trainer, c.trainerID, event].compactMap { $0 }
                + (c.marks ?? []).map(Ribbons.shared.markName) + (c.ribbons ?? []).map(Ribbons.shared.ribbonName)
            guard own.contains(where: { !$0.isEmpty }) || !r.notes.isEmpty else { return nil }
            return Entry(.catches, .own(r.id), names: own, notes: [r.notes])
        }
        out += profiles.map { p in
            Entry(.saveFiles, .own(p.id), names: [p.displayName, p.game.name, p.game.englishName, p.trainer.name ?? "", p.trainer.id ?? ""])
        }
        out += teams.map { t in
            Entry(.teams, .own(t.id), names: [t.displayName] + t.members.flatMap { [$0.nickname ?? ""] + names($0.pokemon) } + [t.game.name, t.game.englishName])
        }
        out += wishes.map { w in Entry(.wishes, .own(w.id), names: w.lists, notes: [w.notes]) }.filter { !$0.names.isEmpty || !$0.notes.isEmpty }
        out += plans.map { p in
            let f = p.file
            let stops = f.steps.flatMap(\.stops)
            return Entry(.plans, .own(p.id), names: [f.title, f.gameValue?.name ?? "", f.gameValue?.englishName ?? ""],
                         notes: [f.note ?? ""] + f.steps.flatMap { [$0.title, $0.note ?? ""] }
                            + stops.flatMap { [$0.title, $0.note ?? ""] + $0.tasks + $0.items.compactMap(\.note) })
        }
        return out
    }
}
