import Foundation

/// Teams as Pokémon Showdown text, always in English.
enum Showdown {
    struct Result {
        var name: String?
        var members: [TeamMember] = []
        /// Pokémon in the text, also those that weren't recognized.
        var found = 0
        /// What wasn't recognized: "Item: Foo".
        var unknown: [String] = []
    }

    private static let stats = ["HP", "Atk", "Def", "SpA", "SpD", "Spe"]
    private static let regions = ["Alolan": "Alola", "Galarian": "Galar", "Hisuian": "Hisui", "Paldean": "Paldea"]
    private static let fillers: Set<String> = ["Form", "Forme", "Cloak", "Style", "Mask", "Size", "Plumage", "Cap", "Rider", "Flower", "Breed"]

    /// Letters and digits only, so spelling and accents don't matter.
    static func key(_ s: String) -> String {
        s.replacingOccurrences(of: "♀", with: "f").replacingOccurrences(of: "♂", with: "m")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    /// "Ninetales-Alola", "Rotom-Wash"
    static func name(_ e: PokemonEntry) -> String {
        let plain = e.name.replacingOccurrences(of: "♀", with: "-F").replacingOccurrences(of: "♂", with: "-M").replacingOccurrences(of: "’", with: "'")
        // Its plain name is the family of three there.
        if e.dex == 925 { return e.form == nil ? "Maushold-Four" : "Maushold" }
        guard let form = e.form else { return plain }
        if form == "Female" { return plain + "-F" }
        let words = form.replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "").split(separator: " ").map(String.init)
            .filter { !fillers.contains($0) && $0 != e.name }.map { regions[$0] ?? $0 }
        return ([plain] + words).joined(separator: "-")
    }

    private static let pokemon: [String: Int] = {
        var out = Dictionary(Pokedex.shared.entries.map { (key(name($0)), $0.id) }, uniquingKeysWith: { a, _ in a })
        for e in Pokedex.shared.entries where e.form == nil && out[key(e.name)] == nil { out[key(e.name)] = e.id }
        return out
    }()
    private static let moves = Dictionary(Facts.shared.englishMoves.map { (key($0.name), $0.id) }, uniquingKeysWith: { min($0, $1) })
    private static let abilities = Dictionary(Facts.shared.abilityNames.map { (key($0.english), $0.id) }, uniquingKeysWith: { min($0, $1) })
    private static let items = Dictionary(Items.shared.all.map { (key($0.english), $0.id) }, uniquingKeysWith: { min($0, $1) })

    /// A form the app doesn't keep apart, like a Mega Evolution, becomes its Pokémon.
    static func pokemon(named name: String) -> Int? {
        var parts = name.trimmingCharacters(in: .whitespaces).components(separatedBy: "-")
        while !parts.isEmpty {
            if let id = pokemon[key(parts.joined(separator: "-"))] { return id }
            parts.removeLast()
        }
        return nil
    }

    // MARK: Reading

    static func read(_ text: String, game: Game) -> Result {
        var out = Result()
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        var block: [String] = []
        func finish() {
            defer { block = [] }
            guard let first = block.first else { return }
            out.found += 1
            guard out.members.count < Team.size else { return }
            guard var m = header(first, &out.unknown) else { return }
            for line in block.dropFirst() { add(line, to: &m, game: game, &out.unknown) }
            // Left out means level 100 there.
            if m.level == nil { m.level = 100 }
            out.members.append(m)
        }
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { finish(); continue }
            if line.hasPrefix("===") {
                finish()
                let title = line.trimmingCharacters(in: CharacterSet(charactersIn: "= "))
                    .replacingOccurrences(of: #"^\[[^\]]*\]\s*"#, with: "", options: .regularExpression)
                if out.name == nil, !title.isEmpty { out.name = title }
                continue
            }
            block.append(line)
        }
        finish()
        return out
    }

    /// "Nickname (Species) (M) @ Item"
    private static func header(_ line: String, _ unknown: inout [String]) -> TeamMember? {
        var text = line, item: String?
        if let r = text.range(of: " @ ", options: .backwards) {
            item = String(text[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            text = String(text[..<r.lowerBound])
        }
        text = text.trimmingCharacters(in: .whitespaces)
        var gender: Gender?
        for (end, g) in [("(M)", Gender.male), ("(F)", .female), ("(N)", .genderless)] where text.hasSuffix(end) {
            gender = g
            text = String(text.dropLast(3)).trimmingCharacters(in: .whitespaces)
            break
        }
        var nickname: String?, species = text
        if text.hasSuffix(")"), let open = text.range(of: "(", options: .backwards) {
            let inside = String(text[open.upperBound...].dropLast())
            if pokemon(named: inside) != nil {
                species = inside
                nickname = String(text[..<open.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
        }
        guard let id = pokemon(named: species) else { unknown.append(species); return nil }
        var m = TeamMember(pokemon: id)
        if let nickname, !nickname.isEmpty { m.nickname = nickname }
        m.gender = gender?.rawValue
        if let item, !item.isEmpty {
            m.item = items[key(item)]
            if m.item == nil { unknown.append(item) }
        }
        return m
    }

    private static func add(_ line: String, to m: inout TeamMember, game: Game, _ unknown: inout [String]) {
        if line.hasPrefix("-") || line.hasPrefix("~") {
            let name = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #"\s*\[[^\]]*\]$"#, with: "", options: .regularExpression)
            // "Protect / Detect": the first one.
            let first = name.components(separatedBy: " / ")[0]
            guard !first.isEmpty else { return }
            if let id = moves[key(first)] ?? (key(first).hasPrefix("hiddenpower") ? moves["hiddenpower"] : nil) {
                if !(m.moves ?? []).contains(id), (m.moves ?? []).count < 4 { m.moves = (m.moves ?? []) + [id] }
            } else {
                unknown.append(first)
            }
            return
        }
        if line.hasSuffix(" Nature") {
            let name = key(String(line.dropLast(7)))
            m.nature = Nature.all.first { key($0.english) == name }?.id
            return
        }
        guard let colon = line.firstIndex(of: ":") else { return }
        let field = line[..<colon].lowercased(), value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        switch field {
        case "ability":
            m.ability = abilities[key(value)]
            if m.ability == nil, key(value) != "noability" { unknown.append(value) }
        case "level": m.level = Int(value).map { min(max($0, 1), 100) }
        case "shiny": m.isShiny = value.lowercased() == "yes"
        case "tera type": m.tera = CollectorDetails.teraTypes.first { $0 == value.lowercased() }
        case "evs":
            // Stat experience is counted in another way.
            guard game.generation > 2, CatchDetails.hasEVs(game) else { return }
            m.evs = numbers(value, other: 0, most: StatCheck.maxEV(game))
        case "ivs":
            let old = game.generation < 3
            m.ivs = numbers(value, other: 31, most: 31).map { old ? $0 / 2 : $0 }
        default: break
        }
    }

    private static func numbers(_ text: String, other: Int, most: Int) -> [Int] {
        var out = Array(repeating: other, count: 6)
        for part in text.components(separatedBy: "/") {
            let words = part.split(separator: " ")
            guard words.count == 2, let n = Int(words[0]), let i = stats.firstIndex(where: { $0.lowercased() == words[1].lowercased() }) else { continue }
            out[i] = min(max(n, 0), most)
        }
        return out
    }

    // MARK: Writing

    static func text(_ members: [TeamMember], game: Game) -> String {
        members.compactMap { text($0, game: game) }.joined(separator: "\n\n") + "\n"
    }

    static func text(_ m: TeamMember, game: Game) -> String? {
        guard let entry = m.entry else { return nil }
        let species = name(entry)
        var head = m.nickname.flatMap { $0.isEmpty ? nil : "\($0) (\(species))" } ?? species
        switch m.gender {
        case Gender.male.rawValue: head += " (M)"
        case Gender.female.rawValue: head += " (F)"
        default: break
        }
        if let item = m.item.flatMap({ Items.shared.item($0)?.english }) { head += " @ \(plain(item))" }
        var out = [head]
        if let a = m.ability.flatMap({ id in Facts.shared.abilityNames.first { $0.id == id }?.english }) { out.append("Ability: \(plain(a))") }
        if let level = m.level, level != 100 { out.append("Level: \(level)") }
        if m.isShiny { out.append("Shiny: Yes") }
        if let tera = m.tera { out.append("Tera Type: \(tera.capitalized)") }
        func line(_ title: String, _ values: [Int], _ keep: (Int) -> Bool) {
            let parts = values.enumerated().filter { $1 >= 0 && keep($1) }.map { "\($1) \(stats[$0])" }
            if !parts.isEmpty, values.count == 6 { out.append("\(title): " + parts.joined(separator: " / ")) }
        }
        if game.generation > 2, CatchDetails.hasEVs(game) { line("EVs", m.evs ?? []) { $0 > 0 } }
        if let nature = Nature.named(m.nature) { out.append("\(nature.english) Nature") }
        line("IVs", (m.ivs ?? []).map { game.generation < 3 && $0 >= 0 ? ($0 == 15 ? 31 : $0 * 2) : $0 }) { $0 != 31 }
        out += (m.moves ?? []).compactMap { Facts.shared.move($0).map { "- \(plain($0.english))" } }
        return out.joined(separator: "\n")
    }

    private static func plain(_ s: String) -> String { s.replacingOccurrences(of: "’", with: "'") }
}
