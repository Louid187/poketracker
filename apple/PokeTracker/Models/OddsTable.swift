import Foundation

/// The shared odds tables (`shared/data/odds.json`): games, methods, bonuses and odds rules.
/// Every app reads the same file; `shared/data/odds-vectors.json` holds the expected results.
struct OddsTable: Decodable {
    struct Bonus: Decodable {
        struct Option: Decodable { let id: String; let name: String; let rolls: Int }
        let kind: String
        let name: String
        let rolls: Int?
        let max: Int?
        let rollsPerLevel: Int?
        let options: [Option]?
        let fixedOneIn: Double?
    }

    struct Rule: Decodable {
        let type: String
        let extra: Int?
        let approximate: Bool?
        let perChain: Int?
        let cap: Int?
        let steps: [[Int]]?
        let oneIn: Double?
        let charmOneIn: Double?
        let curve: String?
        let multiplier: Double?
        let charmAddsRolls: Bool?
    }

    struct GameMethod: Decodable {
        let method: String
        let charm: Bool
        let rule: Rule
        let bonuses: [String]?
        let chainLabel: String?
    }

    struct GameEntry: Decodable {
        let id: String
        let name: String
        let mascot: Int?
        /// "#RRGGBB", for the game's name.
        let color: String?
        let generation: Int
        /// The generation whose Pokémon are new in its Dex, where that isn't `generation` (remakes: SoulSilver = 2).
        let dexGeneration: Int?
        let baseOdds: Double
        let charmRolls: Int
        let openWorld: Bool?
        let methods: [GameMethod]
    }

    struct MethodEntry: Decodable {
        let id: String
        let name: String
        let overworldName: String?
        let chainCanBreak: Bool?
        let defaultIncrement: Int?
    }

    struct RadarCurves: Decodable {
        let gen4: [Int]
        let bdsp: [Int]
        func curve(_ name: String) -> [Int] { name == "bdsp" ? bdsp : gen4 }
    }

    let version: Int
    let bonuses: [String: Bonus]
    let radarCurves: RadarCurves
    let methods: [MethodEntry]
    let games: [GameEntry]

    static let shared: OddsTable = {
        guard let url = Bundle.main.url(forResource: "odds", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { fatalError("odds.json missing from the app bundle") }
        do { return try JSONDecoder().decode(OddsTable.self, from: data) }
        catch { fatalError("odds.json can't be read: \(error)") }
    }()

    private static let gameIndex: [String: GameEntry] = Dictionary(uniqueKeysWithValues: shared.games.map { ($0.id, $0) })
    private static let methodIndex: [String: MethodEntry] = Dictionary(uniqueKeysWithValues: shared.methods.map { ($0.id, $0) })

    static func game(_ g: Game) -> GameEntry {
        guard let e = gameIndex[g.rawValue] else { fatalError("odds.json has no game \(g.rawValue)") }
        return e
    }

    static func method(_ m: HuntMethod) -> MethodEntry {
        guard let e = methodIndex[m.rawValue] else { fatalError("odds.json has no method \(m.rawValue)") }
        return e
    }

    static func entry(_ g: Game, _ m: HuntMethod) -> GameMethod? {
        game(g).methods.first { $0.method == m.rawValue }
    }
}
