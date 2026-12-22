import Foundation

/// A mark, with the games that give it.
struct Mark: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let games: [String]
}

/// A ribbon, with the generation it came with.
struct Ribbon: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let generation: Int
}

/// Marks and ribbons (`ribbons.json`, 0.8.5).
struct Ribbons: Decodable {
    let marks: [Mark]
    let ribbons: [Ribbon]

    static let shared: Ribbons = DataFiles.url("ribbons").flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(Ribbons.self, from: $0) } ?? Ribbons(marks: [], ribbons: [])

    func markName(_ id: String) -> String { marks.first { $0.id == id }?.name ?? id }
    func ribbonName(_ id: String) -> String { ribbons.first { $0.id == id }?.name ?? id }
}

/// Original Trainer, ID and language: of a save file, or of one catch that differs (0.8.5).
struct TrainerInfo: Codable, Equatable {
    var name: String?
    /// Digits as text, because an ID can start with 0.
    var id: String?
    var language: String?

    static let languages: [(id: String, name: String)] = [
        ("en", "English"), ("ja", "Japanese"), ("fr", "French"), ("it", "Italian"), ("de", "German"), ("es", "Spanish"),
        ("es-419", "Spanish (Latin America)"), ("ko", "Korean"), ("zh-Hans", "Chinese (Simplified)"), ("zh-Hant", "Chinese (Traditional)")]

    static func languageName(_ id: String) -> String { languages.first { $0.id == id }?.name ?? id }
    static func cleanID(_ text: String) -> String? {
        let digits = String(text.filter { ("0"..."9").contains($0) }.prefix(6))
        return digits.isEmpty ? nil : digits
    }
    var isEmpty: Bool { self == TrainerInfo() }
}

/// The collector details of a catch, all optional (0.8.5).
struct CollectorDetails: Codable, Equatable {
    /// Ids from ribbons.json, sorted. nil when none, so an untouched catch stays as it is.
    var marks: [String]?
    var ribbons: [String]?
    var size: String?
    var teraType: String?
    var alpha: Bool?
    var place: String?
    /// Only what differs from the save file's.
    var trainer: String?
    var trainerID: String?
    var language: String?

    var isEmpty: Bool { self == CollectorDetails() }

    var markSet: Set<String> {
        get { Set(marks ?? []) }
        set { marks = newValue.isEmpty ? nil : newValue.sorted() }
    }
    var ribbonSet: Set<String> {
        get { Set(ribbons ?? []) }
        set { ribbons = newValue.isEmpty ? nil : newValue.sorted() }
    }
    var isAlpha: Bool {
        get { alpha ?? false }
        set { alpha = newValue ? true : nil }
    }

    static let sizes = ["XXXS", "XXS", "XS", "S", "M", "L", "XL", "XXL", "XXXL"]
    static let teraTypes = PokemonType.all + ["stellar"]

    /// "Rare Mark · Fire Tera", or what else is known.
    var summary: String {
        var parts = (marks ?? []).map(Ribbons.shared.markName)
        if let teraType { parts.append("\(PokemonType.name(teraType)) Tera") }
        if let size { parts.append(size) }
        if isAlpha { parts.append("Alpha") }
        if let place { parts.append(place) }
        if let n = ribbons?.count { parts.append(n == 1 ? "1 Ribbon" : "\(n) Ribbons") }
        parts += [trainer, trainerID, language.map(TrainerInfo.languageName)].compactMap { $0 }
        return parts.isEmpty ? "None" : parts.prefix(2).joined(separator: " · ")
    }

    // MARK: What a game has

    enum Field: CaseIterable {
        case marks, teraType, size, alpha, place, ribbons, trainer, trainerID, language
        /// Behind More until filled.
        var isAdvanced: Bool { [.ribbons, .trainer, .trainerID, .language].contains(self) }
    }

    func isFilled(_ field: Field) -> Bool {
        switch field {
        case .marks: marks != nil
        case .teraType: teraType != nil
        case .size: size != nil
        case .alpha: isAlpha
        case .place: place != nil
        case .ribbons: ribbons != nil
        case .trainer: trainer != nil
        case .trainerID: trainerID != nil
        case .language: language != nil
        }
    }
    var filled: Set<Field> { Set(Field.allCases.filter(isFilled)) }
}

/// Where a catch was and is, which decides what it can have.
struct CollectorScope {
    let game: Game
    let location: Location

    private var games: [Game] {
        if case .game(let g) = location, g != game { return [game, g] }
        return [game]
    }

    func marks() -> [Mark] {
        Ribbons.shared.marks.filter { m in location == .home || games.contains { m.games.contains($0.rawValue) } }
    }

    /// Ribbons stay on a Pokémon, so everything up to the newest game it has been in.
    func ribbons() -> [Ribbon] {
        let with = games.filter { $0.generation >= 3 && ![.letsGoPikachu, .letsGoEevee].contains($0) }
        guard let newest = location == .home ? 9 : with.map(\.generation).max() else { return [] }
        return Ribbons.shared.ribbons.filter { $0.generation <= newest }
    }

    /// Nine steps in Scarlet and Violet, five in Let's Go and Legends: Z-A; the others don't name one.
    func sizes() -> [String] {
        if games.contains(where: { [.scarlet, .violet].contains($0) }) { return CollectorDetails.sizes }
        if games.contains(where: { [.letsGoPikachu, .letsGoEevee, .legendsZA].contains($0) }) { return Array(CollectorDetails.sizes[2...6]) }
        return []
    }

    func has(_ field: CollectorDetails.Field) -> Bool {
        switch field {
        case .marks: !marks().isEmpty
        case .teraType: games.contains { [.scarlet, .violet].contains($0) }
        case .size: !sizes().isEmpty
        case .alpha: [.legendsArceus, .legendsZA].contains(game)
        case .ribbons: !ribbons().isEmpty
        case .place, .trainer, .trainerID, .language: true
        }
    }
}

/// Small values kept as JSON in one stored property; empty data = never set.
enum StoredJSON {
    static func decode<T: Decodable>(_ data: Data) -> T? { data.isEmpty ? nil : try? JSONDecoder().decode(T.self, from: data) }
    static func encode(_ value: some Encodable) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(value)) ?? Data()
    }
}

extension CaughtRecord {
    /// nil = never set; empty once everything was cleared, so other devices clear it too.
    var savedCollector: CollectorDetails? {
        get { StoredJSON.decode(collectorData) }
        set { collectorData = newValue.map(StoredJSON.encode) ?? Data() }
    }
    var collector: CollectorDetails {
        get { savedCollector ?? CollectorDetails() }
        set { if newValue != collector { savedCollector = newValue } }
    }
}

extension GameProfile {
    var savedTrainer: TrainerInfo? {
        get { StoredJSON.decode(trainerData) }
        set { trainerData = newValue.map(StoredJSON.encode) ?? Data() }
    }
    var trainer: TrainerInfo {
        get { savedTrainer ?? TrainerInfo() }
        set { if newValue != trainer { savedTrainer = newValue } }
    }
}
