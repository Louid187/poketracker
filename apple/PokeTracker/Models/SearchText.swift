import Foundation

/// Search that forgives spelling details: "mr mime" finds Mr. Mime, "farfetchd" Farfetch’d, "alolan vulpix" Vulpix (Alolan).
enum SearchText {
    private static let cache = NSCache<NSString, NSString>()

    /// Lowercase without accents, spaces and punctuation; ♀ and ♂ stay.
    static func plain(_ text: String) -> String {
        if let known = cache.object(forKey: text as NSString) { return known as String }
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        let plain = folded.filter { $0.isLetter || $0.isNumber || $0 == "♀" || $0 == "♂" }
        cache.setObject(plain as NSString, forKey: text as NSString)
        return plain
    }
}

extension String {
    /// Every word of the search is in the text, in any order. An empty search matches.
    func matchesSearch(_ search: String) -> Bool {
        if localizedCaseInsensitiveContains(search) { return true }
        let words = search.split(whereSeparator: \.isWhitespace).map { SearchText.plain(String($0)) }.filter { !$0.isEmpty }
        // Only punctuation was typed, and the text doesn't have it.
        guard !words.isEmpty else { return search.allSatisfy(\.isWhitespace) }
        let text = SearchText.plain(self)
        return words.allSatisfy(text.contains)
    }
}
