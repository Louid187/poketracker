import Foundation

/// One huntable Pokémon or form. `id` is the PokeAPI Pokémon id, which also names its sprite files.
struct PokemonEntry: Codable, Identifiable, Hashable {
    let id: Int
    let dex: Int
    let name: String
    let form: String?
    let generation: Int
    var types: [String] = []
    /// National dex number of the species it evolves from.
    var from: Int? = nil
    /// nil = male or female, "m" / "f" = only that gender, "n" = genderless.
    var gender: String? = nil
    /// false = can't be bred (no eggs hatch it).
    var eggs: Bool? = nil
    /// Egg cycles of the species that hatches; nil = can't be bred.
    var cycles: Int? = nil
    /// false = only given away: it doesn't evolve and nothing evolves into it (Pikachu in a cap, Eternal Floette).
    var evolves: Bool? = nil

    // Only of forms for a while (`DexForms`).
    enum Kind: String, Codable { case mega, primal, gmax, battle, costume }
    var kind: Kind? = nil
    /// The full English name: "Mega Charizard X".
    var title: String? = nil
    /// The Pokémon it is a form of.
    var of: Int? = nil
    /// The generation that brought the form.
    var gen: Int? = nil
    /// Its sprite file, if that isn't named after the id.
    var sprite: String? = nil

    /// A form for a while, which can't be caught or kept.
    var isPassing: Bool { of != nil }

    /// The genders this Pokémon can have.
    var genders: [Gender] {
        switch gender {
        case "m": [.male]
        case "f": [.female]
        case "n": [.genderless]
        default: [.male, .female]
        }
    }

    /// The name in the language chosen in Settings.
    var displayName: String { PokemonNames.shared.name(self) ?? englishName }

    /// The English name, for plan requests and searching.
    var englishName: String {
        if let title { return title }
        guard let form else { return name }
        return "\(name) (\(Self.shortForm(form)))"
    }

    static func shortForm(_ form: String) -> String {
        form.replacingOccurrences(of: " Form", with: "").replacingOccurrences(of: " Forme", with: "")
    }

    /// Whether the name matches a search, in the chosen language or English.
    func matches(_ text: String) -> Bool {
        displayName.matchesSearch(text) || englishName.matchesSearch(text)
    }

    var dexLabel: String { String(format: "#%04d", dex) }
}

/// The bundled list of every Pokémon and huntable form (built by tools/build_pokedex.py).
final class Pokedex {
    static let shared = Pokedex()

    let entries: [PokemonEntry]
    private let byID: [Int: PokemonEntry]
    /// Species (dex) → the species it evolves from.
    private let parentOf: [Int: Int]
    private let baseOf: [Int: PokemonEntry]
    private let childrenOf: [Int: [Int]]
    private let formsOf: [Int: [PokemonEntry]]

    init(entries: [PokemonEntry]) {
        self.entries = entries
        self.byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        self.parentOf = Dictionary(entries.compactMap { e in e.from.map { (e.dex, $0) } },
                                   uniquingKeysWith: { a, _ in a })
        var base: [Int: PokemonEntry] = [:]
        for e in entries where base[e.dex] == nil || (e.form == nil && base[e.dex]?.form != nil) { base[e.dex] = e }
        self.baseOf = base
        self.formsOf = Dictionary(grouping: entries, by: \.dex)
        self.childrenOf = Dictionary(grouping: parentOf.keys.sorted()) { [parentOf] in parentOf[$0]! }
    }

    private convenience init() {
        let url = DataFiles.url("pokedex")
        let data = url.flatMap { try? Data(contentsOf: $0) } ?? Data("[]".utf8)
        self.init(entries: (try? JSONDecoder().decode([PokemonEntry].self, from: data)) ?? [])
    }

    /// Also of a form's slot (`FormList`).
    func entry(_ id: Int) -> PokemonEntry? {
        guard FormList.isExtra(id) else { return byID[id] ?? DexForms.shared.entry(id) }
        return byID[FormList.source(id)].flatMap { FormList.shared.entry(id, of: $0) }
    }

    /// A place in a save file's Dex is a species, or a form's slot.
    func species(of place: Int) -> Int { FormList.isExtra(place) ? entry(place)?.dex ?? 0 : place }

    /// The species (national dex number) the given species evolves from.
    func parent(of species: Int) -> Int? { parentOf[species] }

    /// The species that evolve directly from the given one.
    func children(of species: Int) -> [Int] { childrenOf[species] ?? [] }

    /// Every form of a species, the default one included.
    func forms(of species: Int) -> [PokemonEntry] { formsOf[species] ?? [] }

    /// The default form of a species, for showing it in a Dex.
    func base(of species: Int) -> PokemonEntry? { baseOf[species] }

    /// Every Pokémon (all forms) that the given one can evolve into, directly or later.
    func evolutions(of id: Int) -> [PokemonEntry] {
        guard let from = byID[id], from.evolves != false, childrenOf[from.dex] != nil else { return [] }
        let start = from.dex
        return entries.filter { e in
            if e.evolves == false { return false }
            var dex = parentOf[e.dex]
            while let d = dex {
                if d == start { return true }
                dex = parentOf[d]
            }
            return false
        }
    }

    /// The earlier stages of a Pokémon, first stage first; in its own form where that exists.
    func earlierStages(of id: Int) -> [PokemonEntry] {
        guard let target = byID[id], target.evolves != false else { return [] }
        var out: [PokemonEntry] = []
        var dex = parentOf[target.dex]
        while let d = dex {
            let stage = entries.filter { $0.dex == d && $0.evolves != false }
            if let e = stage.first(where: { $0.form == target.form }) ?? stage.first { out.insert(e, at: 0) }
            dex = parentOf[d]
        }
        return out
    }

    func name(_ id: Int) -> String { entry(id)?.displayName ?? "#\(id)" }

    /// Entries whose name, form or dex number matches the search text.
    func search(_ text: String, in list: [PokemonEntry]? = nil) -> [PokemonEntry] {
        let entries = list ?? self.entries
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return entries }
        if let n = Int(q.trimmingCharacters(in: CharacterSet(charactersIn: "#"))) {
            return entries.filter { $0.dex == n }
        }
        return entries.filter { $0.matches(q) }
    }

    static let generations = Array(1...9)
}
