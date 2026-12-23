import Foundation
import Observation

/// Pokémon names in other languages (shared/data/names.json, from PokeAPI). Per device (0.6.2).
@Observable
final class PokemonNames {
    static let shared = PokemonNames()
    static let storageKey = "pokemonNameLanguage"
    static let english = "en"

    struct Language: Decodable {
        let code: String
        let name: String
        let species: [String: String]
        /// Pokémon id → form name; missing = use the English one.
        let forms: [String: String]
        /// Dex number → "Tiny Leaf Pokémon" (0.8.13).
        let categories: [String: String]?
    }
    private struct File: Decodable { let languages: [Language] }

    @ObservationIgnored let languages: [Language]
    @ObservationIgnored private let defaults: UserDefaults
    private var current: Language?

    var code: String {
        get { current?.code ?? Self.english }
        set {
            current = languages.first { $0.code == newValue }
            defaults.set(code, forKey: Self.storageKey)
        }
    }

    init(data: Data? = nil, defaults: UserDefaults = .standard) {
        let url = DataFiles.url("names")
        let raw = data ?? url.flatMap { try? Data(contentsOf: $0) } ?? Data()
        languages = (try? JSONDecoder().decode(File.self, from: raw))?.languages ?? []
        self.defaults = defaults
        let saved = defaults.string(forKey: Self.storageKey)
        current = languages.first { $0.code == saved }
    }

    /// The category in the chosen language, or nil in English.
    func category(_ dex: Int) -> String? { current?.categories?[String(dex)] }

    /// A species' name in every language, English first.
    func all(_ e: PokemonEntry) -> [(language: String, name: String)] {
        [("English", e.name)] + languages.compactMap { l in l.species[String(e.dex)].map { (l.name, $0) } }
    }

    /// "Alolan" in the chosen language.
    func form(_ e: PokemonEntry) -> String? {
        (e.isPassing ? nil : current?.forms[String(e.id)]) ?? e.form.map(PokemonEntry.shortForm)
    }

    /// The Pokémon's name in the chosen language, or nil in English.
    func name(_ e: PokemonEntry) -> String? {
        guard let current, let species = current.species[String(e.dex)] else { return nil }
        guard let form = e.form else { return species }
        // Forms for a while are stored with their full name.
        if e.isPassing, let full = current.forms[String(e.id)] { return full }
        return "\(species) (\(current.forms[String(e.id)] ?? PokemonEntry.shortForm(form)))"
    }
}
