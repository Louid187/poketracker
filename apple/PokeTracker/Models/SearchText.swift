import Foundation

/// Search that forgives spelling details: "mr mime" finds Mr. Mime, "farfetchd" Farfetch’d, "alolan vulpix" Vulpix (Alolan).
enum SearchText {
    private static let cache = NSCache<NSString, NSString>()

    /// Lowercase without accents, spaces and punctuation; ♀ and ♂ stay.
    static func plain(_ text: String) -> String {
        if let known = cache.object(forKey: text as NSString) { return known as String }
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
        let plain = folded.filter { $0.isLetter || $0.isNumber || $0 == "♀" || $0 == "♂" }
        cache.setObject(plain as NSString, forKey: text as NSString)
        return plain
    }

    private final class Words { let list: [String]; init(_ list: [String]) { self.list = list } }
    private static let wordCache = NSCache<NSString, Words>()

    /// The plain words of a text: Ho-Oh is "ho", "oh"; an apostrophe doesn't split (Farfetch’d).
    static func words(_ text: String) -> [String] {
        if let known = wordCache.object(forKey: text as NSString) { return known.list }
        let list = text.filter { !"'’ʼ‘".contains($0) }
            .split { !($0.isLetter || $0.isNumber || $0 == "♀" || $0 == "♂") }
            .map { plain(String($0)) }
        wordCache.setObject(Words(list), forKey: text as NSString)
        return list
    }

    /// `word` is inside one word, or starts with a word and runs on into the next ones:
    /// "hooh" is in Ho-Oh, "herba" isn't in Feather Ball.
    static func contains(_ word: String, in words: [String]) -> Bool {
        words.indices.contains { i in
            words[i].contains(word) || (word.hasPrefix(words[i]) && words[i...].joined().hasPrefix(word))
        }
    }
}

extension String {
    /// Finds a name in the chosen language or in English.
    func matchesSearch(_ search: String, or english: String) -> Bool { matchesSearch(search) || english != self && english.matchesSearch(search) }

    /// Every word of the search is in the text, in any order. An empty search matches.
    func matchesSearch(_ search: String) -> Bool {
        if localizedCaseInsensitiveContains(search) { return true }
        let words = search.split(whereSeparator: \.isWhitespace).map { SearchText.plain(String($0)) }.filter { !$0.isEmpty }
        // Only punctuation was typed, and the text doesn't have it.
        guard !words.isEmpty else { return search.allSatisfy(\.isWhitespace) }
        let own = SearchText.words(self)
        return words.allSatisfy { SearchText.contains($0, in: own) }
    }
}
