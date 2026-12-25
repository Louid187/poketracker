import Foundation

/// A tab of the iPhone's bar; `side` is the round button beside it.
enum BarTab: String, Codable, CaseIterable, Identifiable {
    case hunts, collection, dex, stats, teams, side
    var id: String { rawValue }
    /// The pages, in the order the codes count them.
    static let pages: [BarTab] = [.hunts, .collection, .dex, .stats, .teams]

    var name: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .hunts: "scope"
        case .collection: "sparkles"
        case .dex: "book.closed"
        case .stats: "chart.bar"
        case .teams: "person.3"
        case .side: "magnifyingglass"
        }
    }
    /// The color of its page.
    var hex: String {
        switch self {
        case .hunts: "#ed802e"
        case .collection: "#6bbf54"
        case .dex: "#e04045"
        case .stats, .side: "#408cf2"
        case .teams: "#9e66e6"
        }
    }
    var symbol: TabSymbol {
        switch self {
        case .hunts, .side: .sparkles
        case .collection: .ball
        case .dex: .dex
        case .stats: .chart
        case .teams: .team
        }
    }
}

/// The app's own symbols. Their order is part of the codes: new ones go at the end.
enum TabSymbol: String, Codable, CaseIterable, Identifiable {
    case target, sparkles, grass, egg, ball, great, ultra, master, box, dex, badge, chart, team
    var id: String { rawValue }
    var name: String {
        switch self {
        case .target: "Target"
        case .sparkles: "Sparkles"
        case .grass: "Tall Grass"
        case .egg: "Egg"
        case .ball: "Poké Ball"
        case .great: "Great Ball"
        case .ultra: "Ultra Ball"
        case .master: "Master Ball"
        case .box: "Box"
        case .dex: "Pokédex"
        case .badge: "Gym Badge"
        case .chart: "Chart"
        case .team: "Team"
        }
    }
}

/// How the iPhone's tab bar looks and what it does (user, 2026-12-25). Kept per device.
struct TabBarLayout: Codable, Equatable {
    enum Coloring: String, Codable, CaseIterable { case page, one, each }
    enum Icons: String, Codable, CaseIterable { case standard, drawn, color, lights }
    enum Strip: String, Codable, CaseIterable { case off, count, timer, chance, plan }
    enum Shrink: String, Codable, CaseIterable { case never, down, up }
    enum Badge: String, Codable, CaseIterable { case off, dot, number }
    enum Side: String, Codable, CaseIterable { case off, search, plus, hunt, own }

    var coloring = Coloring.each
    /// For one color.
    var color = "#ffd60a"
    /// For a color per tab, by the tab's raw value; the page's color where there is none.
    var colors = [BarTab.hunts.rawValue: "#ffe100"]
    /// The tabs that aren't chosen have their color too.
    var allColored = true
    var icons = Icons.drawn
    var symbols: [String: TabSymbol] = [:]
    var tabs: [BarTab] = [.hunts, .collection, .dex, .stats]
    var names = true
    var strip = Strip.count
    var shrink = Shrink.never
    /// Holding a tab opens its shortcuts.
    var hold = false
    var badge = Badge.off
    var side = Side.search
    /// What the extra button does when it is none of the ready ones.
    var own = Shortcut.addShiny.raw

    static let key = "tabBar"
    /// White follows the light or dark look.
    static let plain = "#ffffff"

    func hex(_ tab: BarTab) -> String {
        switch coloring {
        case .page: PageColors.shared.hex[tab.rawValue] ?? tab.hex
        case .one: color
        case .each: colors[tab.rawValue] ?? tab.hex
        }
    }
    func symbol(_ tab: BarTab) -> TabSymbol { symbols[tab.rawValue] ?? tab.symbol }

    // Apple's bar has five places with the round button; a sixth would turn into More.
    mutating func set(side: Side) {
        self.side = side
        if side != .off { tabs.removeAll { $0 == .teams } }
    }
    /// Search was just put on the extra button, so pulling down for it may not be needed any more.
    func addsSearch(to old: TabBarLayout) -> Bool { button == .search && old.button != .search }
    /// What the extra button does.
    var button: Shortcut? {
        switch side {
        case .off: nil
        case .search: .search
        case .plus: .count
        case .hunt: .newHunt
        case .own: Shortcut(raw: own) ?? .search
        }
    }
    mutating func set(button new: Shortcut) {
        own = Shortcut.addShiny.raw
        switch new {
        case .search: set(side: .search)
        case .count: set(side: .plus)
        case .newHunt: set(side: .hunt)
        default:
            own = new.raw
            set(side: .own)
        }
    }
    mutating func set(teams on: Bool) {
        tabs.removeAll { $0 == .teams }
        if on { tabs.append(.teams); side = .off }
    }
    mutating func move(_ tab: BarTab, to place: Int) {
        guard let from = tabs.firstIndex(of: tab), tabs.indices.contains(place) else { return }
        tabs.insert(tabs.remove(at: from), at: place)
    }

    // MARK: Ready-made

    /// The first one is the app's default.
    static let ready: [(name: String, layout: TabBarLayout)] = [
        ("Colorful", TabBarLayout()),
        ("Classic", TabBarLayout(coloring: .one, color: "#ffd60a", colors: [:], allColored: false, icons: .standard, strip: .off, side: .off)),
        ("Like the Pages", TabBarLayout(coloring: .page, colors: [:], allColored: false, shrink: .down, hold: true, side: .off)),
        ("Full Color", TabBarLayout(coloring: .one, color: plain, colors: [:], allColored: false, icons: .color, shrink: .down, side: .search)),
        ("Full Color When Open", TabBarLayout(coloring: .page, colors: [:], allColored: false, icons: .lights, shrink: .down, hold: true, side: .off)),
        ("Only Icons", TabBarLayout(coloring: .page, colors: [:], tabs: BarTab.pages, names: false, strip: .off, shrink: .down, hold: true, side: .off)),
    ]

    // MARK: Saved

    init() {}
    init(coloring: Coloring = .each, color: String = "#ffd60a", colors: [String: String], allColored: Bool = true, icons: Icons = .drawn,
         tabs: [BarTab] = [.hunts, .collection, .dex, .stats], names: Bool = true, strip: Strip = .count, shrink: Shrink = .never,
         hold: Bool = false, side: Side) {
        self.coloring = coloring; self.color = color; self.colors = colors; self.allColored = allColored; self.icons = icons
        self.tabs = tabs; self.names = names; self.strip = strip; self.shrink = shrink; self.hold = hold; self.side = side
    }

    /// What is missing or unknown to this version is as in the default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ usual: T) -> T { (try? c.decodeIfPresent(T.self, forKey: key)) ?? usual }
        let usual = TabBarLayout()
        coloring = read(.coloring, usual.coloring)
        color = read(.color, usual.color)
        colors = read(.colors, usual.colors)
        allColored = read(.allColored, usual.allColored)
        icons = read(.icons, usual.icons)
        symbols = read(.symbols, [:])
        names = read(.names, true)
        strip = read(.strip, usual.strip)
        shrink = read(.shrink, usual.shrink)
        hold = read(.hold, usual.hold)
        badge = read(.badge, usual.badge)
        side = read(.side, usual.side)
        own = read(.own, usual.own)
        tabs = read(.tabs, usual.tabs)
        if !Self.isComplete(tabs) { tabs = usual.tabs }
        if tabs.contains(.teams) { side = .off }
    }

    init(raw: String) { self = FilterStore.decode(raw, as: TabBarLayout.self) ?? TabBarLayout() }
    var raw: String { self == TabBarLayout() ? "" : FilterStore.encode(self) }

    private static func isComplete(_ tabs: [BarTab]) -> Bool {
        Set(tabs).count == tabs.count && !tabs.contains(.side) && Set(tabs).isSuperset(of: BarTab.pages.dropLast())
    }

    // MARK: Codes

    /// The same as on the Tab bar builder page: "TB1-", ten choices, five symbols, the order and the colors.
    var code: String {
        func place<T: CaseIterable & Equatable>(_ v: T) -> Int where T.AllCases == [T] { T.allCases.firstIndex(of: v)! }
        let choices = [coloring == .page ? 0 : coloring == .one ? 8 : 9, allColored ? 1 : 0, place(icons), names ? 1 : 0, place(strip),
                       place(shrink), hold ? 1 : 0, place(badge),
                       // An own shortcut can be about something only this device has.
                       place(side == .own ? .search : side), 0]
        let marks = BarTab.pages.map { String(TabSymbol.allCases.firstIndex(of: symbol($0))!, radix: 36) }
        let order = tabs.compactMap { BarTab.pages.firstIndex(of: $0) }.map(String.init)
        let end = coloring == .page ? "" : "-" + (coloring == .one ? [color] : BarTab.pages.map(hex)).map { $0.dropFirst() }.joined()
        return "TB1-" + choices.map(String.init).joined() + marks.joined() + order.joined() + end
    }

    /// Finds a code anywhere in a text.
    init?(code text: String) {
        guard let m = text.firstMatch(of: /TB1-([0-9]{10})([0-9a-c]{5})([0-4]{4,5})(?:-([0-9a-f]{30}|[0-9a-f]{6}))?(?![0-9a-z])/.ignoresCase()) else { return nil }
        let n = m.1.compactMap(\.wholeNumberValue), hex = m.4.map { $0.lowercased() } ?? ""
        func pick<T: CaseIterable>(_ i: Int) -> T? where T.AllCases == [T] { T.allCases.indices.contains(n[i]) ? T.allCases[n[i]] : nil }
        let order = m.3.compactMap(\.wholeNumberValue).map { BarTab.pages[$0] }
        guard n[1] < 2, n[3] < 2, n[6] < 2, let icons: Icons = pick(2), let strip: Strip = pick(4), let shrink: Shrink = pick(5),
              let badge: Badge = pick(7), let side: Side = pick(8), side != .own, Self.isComplete(order), order.count < 5 || side == .off else { return nil }
        self.init()
        colors = [:]
        switch n[0] {
        case 0: coloring = .page
        case 9:
            guard hex.count == 30 else { return nil }
            coloring = .each
            for (i, tab) in BarTab.pages.enumerated() {
                let own = "#" + hex.dropFirst(i * 6).prefix(6)
                if own != tab.hex { colors[tab.rawValue] = own }
            }
        case 8:
            guard hex.count == 6 else { return nil }
            coloring = .one
            color = "#" + hex
        default:
            coloring = .one
            color = Self.palette[n[0] - 1].hex
        }
        (allColored, self.icons, names, self.strip, self.shrink, hold, self.badge, self.side, tabs) = (n[1] == 1, icons, n[3] == 1, strip, shrink, n[6] == 1, badge, side, order)
        for (tab, mark) in zip(BarTab.pages, m.2) {
            let symbol = TabSymbol.allCases[Int(String(mark), radix: 36)!]
            if symbol != tab.symbol { symbols[tab.rawValue] = symbol }
        }
    }

    /// The colors to tap. Their order is part of the codes.
    static let palette: [(name: String, hex: String)] = [
        ("Yellow", "#ffd60a"), ("White", plain), ("Red", "#ff453a"), ("Green", "#30d158"), ("Blue", "#0a84ff"), ("Purple", "#bf5af2"), ("Pink", "#ff375f"),
    ]
}

/// What a tab opens when it is asked for from the bar or from Settings.
enum BarAction: Equatable {
    case newHunt, newPlan, plan(UUID), save(UUID), today, wishlist
    case addCatch, addShiny, fillBoxes
    case tool(String)
    case goals, calendar, year
    case newTeam, importTeam

    var tab: BarTab {
        switch self {
        case .newHunt, .newPlan, .plan, .save, .today, .wishlist: .hunts
        case .addCatch, .addShiny, .fillBoxes: .collection
        case .tool: .dex
        case .goals, .calendar, .year: .stats
        case .newTeam, .importTeam: .teams
        }
    }
}
