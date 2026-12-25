import Foundation

// What can be set under Customize (user, 2026-12-25: "I really like the idea of customizing the app as much as possible"). All of it per device.

// MARK: Shortcuts

/// Something the app can do from anywhere: for holding a tab, the extra button, tapping the open tab again and the app icon.
enum Shortcut: Hashable, Identifiable {
    case search, count, hunt, newHunt, today, wishlist, newPlan
    case addCatch, addShiny, fillBoxes
    case tool(DexTool)
    case goals, calendar, year
    case newTeam, importTeam
    case save(UUID), plan(UUID)

    var id: String { raw }

    private static let plain: [(raw: String, value: Shortcut)] = [
        ("search", .search), ("count", .count), ("hunt", .hunt), ("newHunt", .newHunt), ("today", .today), ("wishlist", .wishlist), ("newPlan", .newPlan),
        ("addCatch", .addCatch), ("addShiny", .addShiny), ("fillBoxes", .fillBoxes), ("goals", .goals), ("calendar", .calendar), ("year", .year),
        ("newTeam", .newTeam), ("importTeam", .importTeam),
    ]

    var raw: String {
        switch self {
        case .tool(let t): "tool.\(t.rawValue)"
        case .save(let id): "save.\(id.uuidString)"
        case .plan(let id): "plan.\(id.uuidString)"
        default: Self.plain.first { $0.value == self }?.raw ?? ""
        }
    }

    init?(raw: String) {
        if let p = Self.plain.first(where: { $0.raw == raw }) { self = p.value; return }
        let parts = raw.split(separator: ".", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "tool": guard let t = DexTool(rawValue: parts[1]) else { return nil }; self = .tool(t)
        case "save": guard let id = UUID(uuidString: parts[1]) else { return nil }; self = .save(id)
        case "plan": guard let id = UUID(uuidString: parts[1]) else { return nil }; self = .plan(id)
        default: return nil
        }
    }

    /// nil for a save file or a plan: it has a name of its own.
    var name: String? {
        switch self {
        case .search: "Global Search"
        case .count: "Count +1"
        case .hunt: "Current Hunt"
        case .newHunt: "New Hunt"
        case .today: "Done Today"
        case .wishlist: "Wishlist & Bingo"
        case .newPlan: "New Plan"
        case .addCatch: "Add Catch"
        case .addShiny: "Add Shiny"
        case .fillBoxes: "Fill Boxes"
        case .tool(let t): t.name
        case .goals: "Goals"
        case .calendar: "Hunting Calendar"
        case .year: "Year in Shinies"
        case .newTeam: "New Team"
        case .importTeam: "Import a Team"
        case .save, .plan: nil
        }
    }

    var symbol: String {
        switch self {
        case .search: "magnifyingglass"
        case .count: "plus.circle.fill"
        case .hunt: "play.fill"
        case .newHunt: "scope"
        case .today: "checkmark.seal"
        case .wishlist: "star.fill"
        case .newPlan, .plan: "map"
        case .addCatch: "plus"
        case .addShiny: "sparkles"
        case .fillBoxes: "checkmark.circle"
        case .tool(let t): t.symbol
        case .goals: "target"
        case .calendar: "calendar"
        case .year: "sparkles.rectangle.stack"
        case .newTeam: "person.badge.plus"
        case .importTeam: "square.and.arrow.down"
        case .save: "gamecontroller.fill"
        }
    }

    /// What a tab opens for it; the others need more than a page.
    var action: BarAction? {
        switch self {
        case .search, .count, .hunt: nil
        case .newHunt: .newHunt
        case .today: .today
        case .wishlist: .wishlist
        case .newPlan: .newPlan
        case .addCatch: .addCatch
        case .addShiny: .addShiny
        case .fillBoxes: .fillBoxes
        case .tool(let t): .tool(t.rawValue)
        case .goals: .goals
        case .calendar: .calendar
        case .year: .year
        case .newTeam: .newTeam
        case .importTeam: .importTeam
        case .save(let id): .save(id)
        case .plan(let id): .plan(id)
        }
    }

    /// To choose from, by what they are about. Save files and plans come after Collection.
    static let groups: [(name: String, items: [Shortcut])] = [
        ("Hunting", [.count, .hunt, .newHunt, .today, .wishlist, .newPlan]),
        ("Collection", [.addCatch, .addShiny, .fillBoxes]),
        ("Dex", [.search] + DexTool.allCases.map(Shortcut.tool)),
        ("Stats and Teams", [.goals, .calendar, .year, .newTeam, .importTeam]),
    ]
}

struct ShortcutSettings: Codable, Equatable {
    static let key = "shortcuts"
    /// More don't fit well under a finger, or in Apple's menu of the app icon.
    static let most = 5, mostAtHome = 4

    /// By the tab's raw value; as usual where there is none.
    private var hold: [String: [String]] = [:]
    private var again: [String: String] = [:]
    private var home: [String]?

    init() {}
    init(raw: String) { self = FilterStore.decode(raw, as: ShortcutSettings.self) ?? ShortcutSettings() }
    var raw: String { self == ShortcutSettings() ? "" : FilterStore.encode(self) }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hold = (try? c.decodeIfPresent([String: [String]].self, forKey: .hold)) ?? [:]
        again = (try? c.decodeIfPresent([String: String].self, forKey: .again)) ?? [:]
        home = try? c.decodeIfPresent([String].self, forKey: .home)
    }

    static func usual(_ tab: BarTab) -> [Shortcut] {
        switch tab {
        case .hunts: [.newHunt, .newPlan, .hunt]
        case .collection: [.addCatch, .addShiny, .fillBoxes]
        case .dex: [.search, .tool(.teams), .tool(.safari), .tool(.effectiveness)]
        case .stats: [.goals, .calendar, .year]
        case .teams: [.newTeam, .importTeam]
        case .side: []
        }
    }
    static let usualHome: [Shortcut] = [.count, .addShiny, .newHunt, .search]

    /// Holding the tab.
    subscript(hold tab: BarTab) -> [Shortcut] {
        get { hold[tab.rawValue]?.compactMap(Shortcut.init(raw:)) ?? Self.usual(tab) }
        set { hold[tab.rawValue] = newValue == Self.usual(tab) ? nil : newValue.prefix(Self.most).map(\.raw) }
    }
    /// Tapping the open tab again; nil = Apple's way back to the top.
    subscript(again tab: BarTab) -> Shortcut? {
        get { again[tab.rawValue].flatMap(Shortcut.init(raw:)) }
        set { again[tab.rawValue] = newValue?.raw }
    }
    /// Holding the app's icon.
    var atHome: [Shortcut] {
        get { home?.compactMap(Shortcut.init(raw:)) ?? Self.usualHome }
        set { home = newValue == Self.usualHome ? nil : newValue.prefix(Self.mostAtHome).map(\.raw) }
    }
}

// MARK: Parts of a page

/// A part of a page that can be moved and hidden.
protocol PagePart: RawRepresentable, CaseIterable, Hashable where RawValue == String {
    static var key: String { get }
    static var usuallyHidden: Set<Self> { get }
    /// Can be moved only.
    static var always: Set<Self> { get }
    var name: String { get }
    var symbol: String { get }
}
extension PagePart {
    static var usuallyHidden: Set<Self> { [] }
    static var always: Set<Self> { [] }
}

/// The parts in their order, saved as "tiles,active,-plans"; the minus hides one.
struct PartList<P: PagePart>: Equatable {
    var order = Array(P.allCases)
    var hidden = P.usuallyHidden
    var shown: [P] { order.filter { !hidden.contains($0) } }

    init() {}
    init(raw: String) {
        guard !raw.isEmpty else { return }
        order = []
        for word in raw.split(separator: ",") {
            guard let p = P(rawValue: String(word.drop { $0 == "-" })), !order.contains(p) else { continue }
            order.append(p)
            if word.hasPrefix("-"), !P.always.contains(p) { hidden.insert(p) } else { hidden.remove(p) }
        }
        // Parts of a newer version stand after the one they usually follow.
        let all = Array(P.allCases)
        for (i, p) in all.enumerated() where !order.contains(p) {
            order.insert(p, at: i == 0 ? 0 : (order.firstIndex(of: all[i - 1]) ?? order.count - 1) + 1)
        }
    }
    var raw: String { self == Self() ? "" : order.map { (hidden.contains($0) ? "-" : "") + $0.rawValue }.joined(separator: ",") }
}

/// The boxes under the number of a hunt.
enum HuntBox: String, PagePart {
    case odds, now, hour, half, most, time, today
    static let key = "huntBoxes"
    static let usuallyHidden: Set<HuntBox> = [.time, .today]
    var name: String {
        switch self {
        case .odds: "Odds"
        case .now: "Chance by Now"
        case .hour: "Encounters per Hour"
        case .half: "Time to 50 %"
        case .most: "Time to 90 %"
        case .time: "Time Hunted"
        case .today: "Encounters Today"
        }
    }
    var symbol: String {
        switch self {
        case .odds: "dice"
        case .now: "percent"
        case .hour: "speedometer"
        case .half: "hourglass.bottomhalf.filled"
        case .most: "hourglass.tophalf.filled"
        case .time: "timer"
        case .today: "sun.max"
        }
    }
    /// For the picture under Customize.
    var sample: (value: String, title: String) {
        switch self {
        case .odds: ("1/512", "Odds")
        case .now: ("25.5 %", "by Now")
        case .hour: ("120", "per Hour")
        case .half: ("1.8 h", "to 50 %")
        case .most: ("8.5 h", "to 90 %")
        case .time: ("1:23:45", "Time")
        case .today: ("64", "Today")
        }
    }
}

enum HuntsPart: String, PagePart {
    case active, tiles, plans, completed, onHold
    static let key = "huntsParts"
    /// Else there would be no way to a hunt.
    static let always: Set<HuntsPart> = [.active]
    var name: String {
        switch self {
        case .active: "Active Hunts"
        case .tiles: "Save File, Event, Wishlist"
        case .plans: "Route Plans"
        case .completed: "Completed"
        case .onHold: "On Hold"
        }
    }
    var symbol: String {
        switch self {
        case .active: "scope"
        case .tiles: "square.grid.2x2"
        case .plans: "map"
        case .completed: "checkmark.seal"
        case .onHold: "pause.circle"
        }
    }
}

enum PokemonPart: String, PagePart {
    case catches, battle, evolutions, details, entry, odds, places
    static let key = "pokemonParts"
    var name: String {
        switch self {
        case .catches: "Your Catches"
        case .battle: "Stats and Weaknesses"
        case .evolutions: "Evolutions"
        case .details: "Details"
        case .entry: "Dex Entry"
        case .odds: "Best Odds"
        case .places: "Where to Find"
        }
    }
    var symbol: String {
        switch self {
        case .catches: "checkmark.circle"
        case .battle: "chart.bar.xaxis"
        case .evolutions: "arrow.right.circle"
        case .details: "info.circle"
        case .entry: "text.quote"
        case .odds: "sparkles"
        case .places: "mappin.and.ellipse"
        }
    }
}

/// The tiles on Hunts, each of which can be left out.
enum HuntsTile {
    static let event = "huntsShowsEvent", wishlist = "huntsShowsWishlist", save = "huntsProfileCard"
    /// The current hunt big at the top.
    static let current = "huntsShowsCurrent"
}

// MARK: Counting and swipes

enum CountVibration: String, CaseIterable {
    case off, light, strong
    static let key = "countVibration"
    var name: String { rawValue.capitalized }
}

enum CountSound: String, CaseIterable {
    case off, low, high
    static let key = "countSound"
    var name: String { self == .off ? "Off" : self == .low ? "Low Click" : "High Click" }
}

/// The step new hunts start with; 0 = by the method.
enum CountStep {
    static let key = "newHuntStep"
    static func start(_ usual: Int, defaults: UserDefaults = AppData.defaults) -> Int {
        let own = defaults.integer(forKey: key)
        return (1...100).contains(own) ? own : usual
    }
}

/// What swiping a hunt on the Hunts page does.
enum HuntSwipe: String, CaseIterable, Identifiable {
    case none, count, undo, timer, hold, found, edit
    static let left = "huntSwipeLeft", right = "huntSwipeRight"
    static let usualLeft = HuntSwipe.undo, usualRight = HuntSwipe.timer
    var id: String { rawValue }
    var name: String {
        switch self {
        case .none: "Nothing"
        case .count: "Count +1"
        case .undo: "Undo Last Count"
        case .timer: "Start or Pause Timer"
        case .hold: "Put on Hold"
        case .found: "Found Shiny"
        case .edit: "Edit Hunt"
        }
    }
    var symbol: String {
        switch self {
        case .none: "circle.slash"
        case .count: "plus"
        case .undo: "arrow.uturn.backward"
        case .timer: "playpause.fill"
        case .hold: "pause.circle.fill"
        case .found: "sparkles"
        case .edit: "slider.horizontal.3"
        }
    }
}

// MARK: Start page

enum StartPage {
    static let key = "startPage"
    /// Opens the current hunt.
    static let hunt = "hunt"
    static func tab(_ raw: String) -> BarTab { BarTab(rawValue: raw).flatMap { $0 == .side ? nil : $0 } ?? .hunts }
    static func name(_ raw: String) -> String { raw == hunt ? "Current Hunt" : tab(raw).name }
}

// MARK: Page colors

/// Own colors for the four main pages. A page's color stands where a type would: "#rrggbb".
@Observable final class PageColors {
    static let shared = PageColors()
    static let key = "pageColors"
    var hex: [String: String] {
        didSet { if hex != oldValue { AppData.defaults.set(hex.isEmpty ? "" : FilterStore.encode(hex), forKey: Self.key) } }
    }
    init(defaults: UserDefaults = AppData.defaults) { hex = Self.stored(in: defaults) }
    private static func stored(in defaults: UserDefaults) -> [String: String] {
        FilterStore.decode(defaults.string(forKey: key) ?? "", as: [String: String].self) ?? [:]
    }
    /// Test mode has its own settings.
    func reload() { hex = Self.stored(in: AppData.defaults) }

    func types(_ tab: BarTab, _ usual: [String]) -> [String] { hex[tab.rawValue].map { [$0] } ?? usual }
}
