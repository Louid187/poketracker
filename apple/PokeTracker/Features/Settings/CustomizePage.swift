#if os(iOS)
import SwiftData
import SwiftUI

/// Everything that can be set the own way, behind one tile each (user, 2026-12-25: "when tapping customize there will be sub-menu tiles").
struct CustomizePage: View {
    @AppStorage(TabBarLayout.key) private var barRaw = ""
    @AppStorage(ShortcutSettings.key) private var shortcutsRaw = ""
    @AppStorage(StartPage.key) private var start = ""
    @AppStorage(HuntsPart.key) private var huntsRaw = ""
    @AppStorage(HuntBox.key) private var boxesRaw = ""
    @AppStorage(PokemonPart.key) private var pokemonRaw = ""
    @AppStorage(CountVibration.key) private var vibration = CountVibration.light
    @AppStorage(CountSound.key) private var sound = CountSound.off
    @AppStorage(HuntSwipe.left) private var left = HuntSwipe.usualLeft
    @AppStorage(HuntSwipe.right) private var right = HuntSwipe.usualRight

    var body: some View {
        let layout = TabBarLayout(raw: barRaw), shortcuts = ShortcutSettings(raw: shortcutsRaw)
        OpenPage(title: "Customize", types: ["psychic", "fairy"]) {
            CustomizeTitle("Customize")
        } content: {
            VStack(spacing: 8) {
                tile(TabBarPage(), "Tab Bar", "Tabs, Icons and Colors", Color(red: 0.55, green: 0.12, blue: 0.4)) { TabIcons(layout: layout).frame(height: 40) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    tile(TabShortcutsPage(), "Tab Shortcuts", layout.hold ? "Hold or Tap a Tab" : "Tap a Tab Again", StatsLook.purple) {
                        symbols(shortcuts[hold: .hunts].map(\.symbol))
                    }
                    tile(IconShortcutsPage(), "App Icon Shortcuts", "Hold the App's Icon", StatsLook.blue) { symbols(shortcuts.atHome.map(\.symbol)) }
                    tile(StartPagePage(), "Start Page", StartPage.name(start), StatsLook.green) { symbol("house.fill") }
                    if AppLook.shared.colored {
                        tile(PageColorsPage(), "Page Colors", PageColors.shared.hex.isEmpty ? "As Usual" : "Your Own", Color(white: 0.2)) {
                            HStack(spacing: 7) {
                                ForEach(PageColorsPage.pages) { t in EntryPicture(types: PageColors.shared.types(t, PageColorsPage.usual(t))).frame(width: 28, height: 38).clipShape(.rect(cornerRadius: 6)) }
                            }
                            .frame(height: 40)
                        }
                    }
                    tile(HuntsPagePage(), "Hunts Page", huntsRaw.isEmpty ? "Usual Order" : "Your Order", Color(red: 0.62, green: 0.28, blue: 0.05)) { symbol("rectangle.grid.1x2.fill") }
                    tile(HuntScreenPage(), "Hunt Screen", "\(PartList<HuntBox>(raw: boxesRaw).shown.count) Boxes", Color(red: 0.5, green: 0.12, blue: 0.16)) { symbol("number.square.fill") }
                    tile(CountingPage(), "Counting", vibration == .off && sound == .off ? "Silent" : vibration == .off ? "Sound" : sound == .off ? "\(vibration.name) Vibration" : "Vibration and Sound", StatsLook.gold) {
                        Text("+1").font(.system(.title, design: .rounded).weight(.heavy)).frame(height: 40)
                    }
                    tile(SwipesPage(), "Hunt Swipes", left == .none && right == .none ? "Off" : "Left and Right", Color(red: 0.05, green: 0.4, blue: 0.45)) { symbols([left.symbol, "hand.draw.fill", right.symbol]) }
                    if !AppLook.shared.colored { pokemonTile }
                }
                // Nine tiles with Page Colors: the last one takes the whole width.
                if AppLook.shared.colored { pokemonTile }
            }
            .buttonStyle(OpenRowStyle()).padding(.top, 10)
        } actions: {}
    }

    private var pokemonTile: some View {
        tile(PokemonPagePage(), "Pokémon Page", pokemonRaw.isEmpty ? "Usual Order" : "Your Order", Color(red: 0.45, green: 0.32, blue: 0.1)) { SpriteView(id: 25).frame(width: 52, height: 44) }
    }

    private func tile<Page: View>(_ page: Page, _ title: String, _ state: String, _ color: Color, @ViewBuilder _ content: () -> some View) -> some View {
        let content = content()
        return NavigationLink { page } label: { SettingsTile(title, state, color: color) { content } }
    }
    private func symbol(_ name: String) -> some View { Image(systemName: name).font(.title.bold()).frame(height: 40) }
    private func symbols(_ names: [String]) -> some View {
        HStack(spacing: 9) { ForEach(Array(names.prefix(5).enumerated()), id: \.offset) { Image(systemName: $0.element).font(.headline) } }.frame(height: 40)
    }
}

struct CustomizeTitle: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.system(size: 48, weight: .black)).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader).padding(.bottom, 34)
    }
}

/// A page behind one of the tiles, with the way back to the default at its end.
private struct CustomPage<Content: View>: View {
    let title: String
    /// nil = nothing was changed.
    let reset: (() -> Void)?
    @ViewBuilder let content: Content

    var body: some View {
        OpenPage(title: title, types: ["psychic", "fairy"]) { CustomizeTitle(title) } content: {
            VStack(alignment: .leading, spacing: 8) {
                content
                Button("Back to Default", role: .destructive) { withAnimation(.snappy) { reset?() } }
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 44).disabled(reset == nil).padding(.top, 12)
            }
            .padding(.top, 10)
        } actions: {}
    }
}

/// A bold line that says what can be done here.
private struct HowTo: View {
    let text: String
    let symbol: String
    init(_ text: String, _ symbol: String) { self.text = text; self.symbol = symbol }
    var body: some View { Label(text, systemImage: symbol).font(.subheadline.weight(.semibold)).padding(.vertical, 2) }
}

// MARK: Rows to drag

/// Rows with a handle at the right to drag them into another order.
private struct MoveRows<ID: Hashable, Row: View>: View {
    @Binding var order: [ID]
    let name: (ID) -> String
    @ViewBuilder let row: (ID) -> Row
    @State private var held: ID?
    /// Where the held row started, and how far the finger went.
    @State private var from = 0
    @State private var way: CGFloat = 0
    private static var step: CGFloat { 56 }

    var body: some View {
        VStack(spacing: 6) {
            ForEach(order, id: \.self) { id in
                let on = held == id
                HStack(spacing: 0) {
                    row(id)
                    Image(systemName: "line.3.horizontal").font(.headline).opacity(0.6)
                        .frame(width: 50, height: 50).contentShape(.rect)
                        .gesture(AxisPan(vertical: true) { move(id, $0) } end: { _ in withAnimation(.snappy) { held = nil; way = 0 } })
                        .accessibilityElement()
                        .accessibilityLabel("Move \(name(id))")
                        .accessibilityAdjustableAction { shift(id, $0 == .increment ? -1 : 1) }
                }
                .foregroundStyle(Color.ink)
                .frame(height: 50)
                .background(Color.box(on ? 0.28 : 0.1), in: .rect(cornerRadius: 14))
                .scaleEffect(on ? 1.03 : 1)
                .offset(y: on ? way - CGFloat((order.firstIndex(of: id) ?? 0) - from) * Self.step : 0)
                .zIndex(on ? 1 : 0)
            }
        }
        .sensoryFeedback(.selection, trigger: order)
    }

    private func move(_ id: ID, _ y: CGFloat) {
        guard let now = order.firstIndex(of: id) else { return }
        if held != id { held = id; from = now }
        way = y
        let to = min(max(from + Int((y / Self.step).rounded()), 0), order.count - 1)
        if to != now { put(now, to) }
    }
    private func shift(_ id: ID, _ by: Int) {
        guard let now = order.firstIndex(of: id), order.indices.contains(now + by) else { return }
        put(now, now + by)
    }
    private func put(_ from: Int, _ to: Int) {
        // In one go: the order is saved with every change.
        var new = order
        new.insert(new.remove(at: from), at: to)
        withAnimation(.snappy) { order = new }
    }
}

/// The parts of a page: drag to move, tap the eye to hide.
private struct PartEditor<P: PagePart>: View {
    @Binding var raw: String

    var body: some View {
        let list = PartList<P>(raw: raw)
        HowTo("Drag to move, tap the eye to hide", "arrow.up.arrow.down")
        MoveRows(order: Binding { PartList<P>(raw: raw).order } set: { new in change { $0.order = new } }, name: \.name) { p in
            let on = !list.hidden.contains(p)
            HStack(spacing: 12) {
                Image(systemName: p.symbol).frame(width: 26).accessibilityHidden(true)
                Text(p.name).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .font(.headline).opacity(on ? 1 : 0.45).padding(.leading, 14)
            if !P.always.contains(p) {
                Button { withAnimation(.snappy) { change { if on { $0.hidden.insert(p) } else { $0.hidden.remove(p) } } } } label: {
                    Image(systemName: on ? "eye" : "eye.slash").font(.headline).opacity(on ? 1 : 0.45).frame(width: 46, height: 50).contentShape(.rect)
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel("Show \(p.name)").accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func change(_ edit: (inout PartList<P>) -> Void) {
        var list = PartList<P>(raw: raw)
        edit(&list)
        raw = list.raw
    }
}

/// Shortcuts to drag, take out and add.
private struct ShortcutList: View {
    @Binding var list: [Shortcut]
    let most: Int
    @Query(sort: \RoutePlan.importedAt, order: .reverse) private var plans: [RoutePlan]
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]

    var body: some View {
        let names = ShortcutNames(plans: plans, profiles: profiles)
        // One for a save file or plan that is gone isn't shown and goes with the next change.
        let shown = Binding { list.filter { names[$0] != nil } } set: { list = $0 }
        MoveRows(order: shown, name: { names[$0] ?? "" }) { s in
            HStack(spacing: 12) {
                Button { withAnimation(.snappy) { shown.wrappedValue.removeAll { $0 == s } } } label: {
                    Image(systemName: "minus.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(.white, .red)
                        .frame(width: 44, height: 50).contentShape(.rect)
                }
                .buttonStyle(OpenRowStyle()).accessibilityLabel("Remove \(names[s] ?? "")")
                Image(systemName: s.symbol).frame(width: 26).accessibilityHidden(true)
                Text(names[s] ?? "").lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .font(.headline)
        }
        if shown.wrappedValue.count < most {
            NavigationLink {
                ShortcutPicker(title: "Add a Shortcut", hidden: Set(shown.wrappedValue)) { new in if let new { shown.wrappedValue.append(new) } }
            } label: {
                Label("Add a Shortcut", systemImage: "plus").font(.headline).foregroundStyle(Color.ink)
                    .frame(maxWidth: .infinity, minHeight: 50).background(Color.box(0.12), in: .rect(cornerRadius: 14))
            }
            .buttonStyle(OpenRowStyle())
        } else {
            HowTo("\(most) at most. Remove one to add another", "checkmark.circle")
        }
    }
}

/// Everything the app can open or do, to choose one.
struct ShortcutPicker: View {
    let title: String
    var hidden: Set<Shortcut> = []
    var chosen: Shortcut?
    /// The choice for none, first in the list.
    var none: (name: String, symbol: String)?
    let choose: (Shortcut?) -> Void
    @Query(sort: \RoutePlan.importedAt, order: .reverse) private var plans: [RoutePlan]
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let names = ShortcutNames(plans: plans, profiles: profiles)
        var groups = Shortcut.groups
        groups.insert(("Save Files", profiles.map { .save($0.id) }), at: 2)
        groups.insert(("Route Plans", plans.map { .plan($0.id) }), at: 3)
        return OpenPage(title: title, types: ["psychic", "fairy"]) { CustomizeTitle(title) } content: {
            VStack(alignment: .leading, spacing: 6) {
                if let none { row(none.name, none.symbol, on: chosen == nil) { choose(nil) } }
                ForEach(groups, id: \.name) { group in
                    let items = group.items.filter { !hidden.contains($0) }
                    if !items.isEmpty {
                        DexHeading(title: Text(group.name))
                        ForEach(items) { s in row(names[s] ?? "", s.symbol, on: chosen == s) { choose(s) } }
                    }
                }
            }
            .padding(.top, 10)
        } actions: {}
    }

    private func row(_ name: String, _ symbol: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { action(); dismiss() } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 26).accessibilityHidden(true)
                Text(name).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark") }
            }
            .font(.headline).foregroundStyle(Color.ink).padding(.horizontal, 14).frame(height: 50)
            .background(Color.box(0.1), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// What is chosen, leading to the list of choices.
struct ChosenRow: View {
    let name: String
    let symbol: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).frame(width: 26).accessibilityHidden(true)
            Text(name).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.subheadline.bold()).opacity(0.5)
        }
        .font(.headline).foregroundStyle(Color.ink).padding(.horizontal, 14).frame(height: 50)
        .background(Color.box(0.1), in: .rect(cornerRadius: 14)).contentShape(.rect)
    }
}

// MARK: The pages

private struct TabShortcutsPage: View {
    @AppStorage(TabBarLayout.key) private var barRaw = ""
    @AppStorage(ShortcutSettings.key) private var raw = ""
    @State private var tab = BarTab.hunts

    private var settings: Binding<ShortcutSettings> { Binding { ShortcutSettings(raw: raw) } set: { raw = $0.raw } }

    var body: some View {
        let layout = TabBarLayout(raw: barRaw), again = settings.wrappedValue[again: tab]
        CustomPage(title: "Tab Shortcuts", reset: isUsual ? nil : reset) {
            HowTo("Choose a tab, then set its shortcuts", "hand.tap")
            HStack(spacing: 6) {
                ForEach(layout.tabs) { t in
                    let on = t == tab
                    Button { withAnimation(.snappy) { tab = t } } label: {
                        VStack(spacing: 3) {
                            TabIcon(layout: layout, tab: t).frame(height: 30)
                            Text(t.name).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 64)
                        .background(Color.box(0.1), in: .rect(cornerRadius: 14))
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
                    }
                    .buttonStyle(OpenRowStyle()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            DexHeading(title: Text("Tap \(tab.name) Again While It's Open"))
            NavigationLink {
                ShortcutPicker(title: "Tap Again", chosen: again, none: ("Back to the Top", "arrow.up.to.line")) { settings.wrappedValue[again: tab] = $0 }
            } label: { AgainRow(shortcut: again) }
            .buttonStyle(OpenRowStyle())
            if TabBarSupport.holds {
                DexHeading(title: Text("Hold a Tab"))
                SettingSwitch("Hold a Tab for Shortcuts", isOn: Binding { layout.hold } set: { on in
                    var new = layout
                    new.hold = on
                    withAnimation(.snappy) { barRaw = new.raw }
                })
                if layout.hold {
                    Text("When You Hold \(tab.name)").font(.headline).padding(.top, 4)
                    ShortcutList(list: settings[hold: tab], most: ShortcutSettings.most).id(tab)
                }
            }
        }
    }

    private var isUsual: Bool {
        BarTab.pages.allSatisfy { settings.wrappedValue[hold: $0] == ShortcutSettings.usual($0) && settings.wrappedValue[again: $0] == nil }
    }
    private func reset() {
        for t in BarTab.pages {
            settings.wrappedValue[hold: t] = ShortcutSettings.usual(t)
            settings.wrappedValue[again: t] = nil
        }
    }
}

private struct AgainRow: View {
    let shortcut: Shortcut?
    @Query private var plans: [RoutePlan]
    @Query private var profiles: [GameProfile]
    var body: some View {
        // Of a save file or plan that is gone nothing is left.
        let name = shortcut.flatMap { ShortcutNames(plans: plans, profiles: profiles)[$0] }
        ChosenRow(name: name ?? "Back to the Top", symbol: name == nil ? "arrow.up.to.line" : shortcut?.symbol ?? "")
    }
}

/// What the extra button does when it is something else than the ready choices.
struct OwnButtonRow: View {
    @Binding var layout: TabBarLayout
    @Query private var plans: [RoutePlan]
    @Query private var profiles: [GameProfile]
    var body: some View {
        let s = layout.button ?? .search
        NavigationLink {
            ShortcutPicker(title: "Extra Button", chosen: s) { if let new = $0 { layout.set(button: new) } }
        } label: { ChosenRow(name: ShortcutNames(plans: plans, profiles: profiles)[s] ?? "Search", symbol: s.symbol) }
        .buttonStyle(OpenRowStyle())
    }
}

private struct IconShortcutsPage: View {
    @AppStorage(ShortcutSettings.key) private var raw = ""

    var body: some View {
        let settings = Binding { ShortcutSettings(raw: raw) } set: { raw = $0.raw }
        CustomPage(title: "App Icon Shortcuts", reset: settings.wrappedValue.atHome == ShortcutSettings.usualHome ? nil : { settings.wrappedValue.atHome = ShortcutSettings.usualHome }) {
            HStack(spacing: 14) {
                IconPreview(pokemonID: AppIcon.current).frame(width: 66, height: 66).accessibilityHidden(true)
                HowTo("Hold PokeTracker's icon on your Home Screen to see these", "hand.point.up.left")
            }
            .padding(.bottom, 6)
            ShortcutList(list: settings.atHome, most: ShortcutSettings.mostAtHome)
        }
    }
}

private struct StartPagePage: View {
    @AppStorage(StartPage.key) private var start = ""
    @AppStorage(TabBarLayout.key) private var barRaw = ""

    var body: some View {
        let layout = TabBarLayout(raw: barRaw)
        CustomPage(title: "Start Page", reset: start.isEmpty ? nil : { start = "" }) {
            HowTo("PokeTracker opens here", "house")
            ForEach(layout.tabs) { t in
                let raw = t == .hunts ? "" : t.rawValue
                row(t.name, on: start == raw || t == .hunts && start != StartPage.hunt && !layout.tabs.contains(StartPage.tab(start)), choose: raw) { TabIcon(layout: layout, tab: t) }
            }
            row("Current Hunt", on: start == StartPage.hunt, choose: StartPage.hunt) { Image(systemName: "play.fill").font(.title3) }
        }
    }

    private func row(_ name: String, on: Bool, choose: String, @ViewBuilder icon: () -> some View) -> some View {
        let icon = icon()
        return Button { withAnimation(.snappy) { start = choose } } label: {
            HStack(spacing: 14) {
                icon.frame(width: 36, height: 34)
                Text(name)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark") }
            }
            .font(.headline).foregroundStyle(Color.ink).padding(.horizontal, 14).frame(height: 56)
            .background(Color.box(0.1), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
        }
        .buttonStyle(OpenRowStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct PageColorsPage: View {
    static let pages: [BarTab] = [.hunts, .collection, .dex, .stats]

    var body: some View {
        let colors = PageColors.shared
        CustomPage(title: "Page Colors", reset: colors.hex.isEmpty ? nil : { colors.hex = [:] }) {
            ForEach(Self.pages) { t in
                let own = colors.hex[t.rawValue]
                HStack(spacing: 12) {
                    EntryPicture(types: own.map { [$0] } ?? Self.usual(t)).frame(width: 46, height: 62).clipShape(.rect(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.3)) }
                    Text(t.name).font(.title3.bold())
                    Spacer(minLength: 0)
                    OpenSegments(options: [(false, "As Usual"), (true, "My Color")], shown: Binding { own != nil } set: { on in
                        withAnimation(.snappy) { colors.hex[t.rawValue] = on ? own ?? t.hex : nil }
                    })
                    .frame(width: 196)
                }
                .padding(.top, 8)
                if own != nil { ColorDots(hex: Binding { own ?? t.hex } set: { colors.hex[t.rawValue] = $0 }, name: "Color for \(t.name)") }
            }
        }
    }

    static func usual(_ t: BarTab) -> [String] {
        switch t {
        case .collection: ["grass", "electric"]
        case .dex: [DexMode.pokemon.type]
        case .stats: ["electric", "fire"]
        default: ["psychic"]
        }
    }
}

/// A small page in its colors.
private struct EntryPicture: View {
    let types: [String]
    var body: some View {
        let bright = PokemonType.isBright(types[0]), range = EntryFacets.range(darkText: bright)
        ZStack(alignment: .top) {
            Color.page
            GeometryReader { g in
                EntryFacets(first: TypeShade.color(types[0], .dark, luminance: range.first),
                            last: types.count > 1 ? TypeShade.color(types[1], .dark, luminance: range.second) : nil, darkText: bright).frame(height: g.size.height * 0.55)
            }
        }
        
        .accessibilityHidden(true)
    }
}

private struct HuntsPagePage: View {
    @AppStorage(HuntsPart.key) private var raw = ""
    @AppStorage(HuntsTile.current) private var current = true
    @AppStorage(HuntsTile.save) private var save = ""
    @AppStorage(HuntsTile.event) private var event = true
    @AppStorage(HuntsTile.wishlist) private var wishlist = true

    var body: some View {
        let usual = raw.isEmpty && current && save != "hidden" && event && wishlist
        CustomPage(title: "Hunts Page", reset: usual ? nil : {
            raw = ""
            current = true
            if save == "hidden" { save = "" }
            event = true
            wishlist = true
        }) {
            SettingSwitch("Show the Current Hunt Big at the Top", isOn: $current)
            DexHeading(title: Text("Parts of the Page"))
            PartEditor<HuntsPart>(raw: $raw)
            if !PartList<HuntsPart>(raw: raw).hidden.contains(.tiles) {
                DexHeading(title: Text("Which Tiles to Show"))
                SettingSwitch("Save File", isOn: Binding { save != "hidden" } set: { save = $0 ? "" : "hidden" })
                SettingSwitch("Event", isOn: $event)
                SettingSwitch("Wishlist", isOn: $wishlist)
            }
        }
    }
}

private struct HuntScreenPage: View {
    @AppStorage(HuntBox.key) private var raw = ""

    var body: some View {
        CustomPage(title: "Hunt Screen", reset: raw.isEmpty ? nil : { raw = "" }) {
            // As on a hunt.
            VStack(spacing: 10) {
                Text("1,204").font(.system(size: 64, weight: .heavy, design: .rounded).monospacedDigit())
                HuntBlockRows(blocks: PartList<HuntBox>(raw: raw).shown.map(\.sample))
            }
            .frame(maxWidth: .infinity).padding(14)
            .background(Color.box(0.1), in: .rect(cornerRadius: 18))
            .accessibilityHidden(true)
            DexHeading(title: Text("Boxes Under the Number"))
            PartEditor<HuntBox>(raw: $raw)
        }
    }
}

private struct CountingPage: View {
    @AppStorage(CountVibration.key) private var vibration = CountVibration.light
    @AppStorage(CountSound.key) private var sound = CountSound.off
    @AppStorage(CountStep.key) private var step = 0
    @Query(filter: #Predicate<Hunt> { $0.completedAt == nil && $0.onHoldSince == nil }, sort: \.startedAt) private var hunts: [Hunt]
    @Environment(\.modelContext) private var context
    @State private var tries = 0

    var body: some View {
        CustomPage(title: "Counting", reset: vibration == .light && sound == .off && step == 0 ? nil : {
            vibration = .light
            sound = .off
            step = 0
        }) {
            Button { withAnimation(.snappy) { tries += 1 } } label: {
                HStack {
                    Text("Tap to Try It").font(.headline)
                    Spacer()
                    Text("\(tries)").font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit()).contentTransition(.numericText(value: Double(tries)))
                }
                .foregroundStyle(Color.ink).padding(.horizontal, 18).frame(height: 84)
                .background(Color.box(0.14), in: .rect(cornerRadius: 18))
            }
            .buttonStyle(OpenRowStyle())
            .countFeedback(tries)
            DexHeading(title: Text("Vibration"))
            OpenSegments(options: CountVibration.allCases.map { ($0, $0.name) }, shown: $vibration)
            DexHeading(title: Text("Sound"))
            OpenSegments(options: CountSound.allCases.map { ($0, $0.name) }, shown: $sound)
            DexHeading(title: Text("New Hunts Count in Steps Of"))
            OpenSegments(options: [(0, "By Method"), (1, "+1"), (5, "+5"), (-1, "Other")], shown: Binding { [0, 1, 5].contains(step) ? step : -1 } set: { step = $0 < 0 ? 3 : $0 })
            if ![0, 1, 5].contains(step) { stepper("Step", $step) }
            if !hunts.isEmpty {
                DexHeading(title: Text("Steps of Your Hunts"))
                ForEach(hunts) { hunt in
                    HStack(spacing: 8) {
                        SpriteView(id: hunt.pokemonID).frame(width: 40, height: 40).accessibilityHidden(true)
                        stepper(hunt.title, Binding { hunt.increment } set: { hunt.increment = $0; try? context.save() })
                    }
                }
            }
        }
    }

    private func stepper(_ name: String, _ value: Binding<Int>) -> some View {
        Stepper(value: value, in: 1...100) {
            HStack {
                Text(name).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text("+\(value.wrappedValue)").monospacedDigit()
            }
            .font(.headline)
        }
        .frame(minHeight: 44)
    }
}

private struct SwipesPage: View {
    @AppStorage(HuntSwipe.left) private var left = HuntSwipe.usualLeft
    @AppStorage(HuntSwipe.right) private var right = HuntSwipe.usualRight

    var body: some View {
        CustomPage(title: "Hunt Swipes", reset: left == HuntSwipe.usualLeft && right == HuntSwipe.usualRight ? nil : {
            left = HuntSwipe.usualLeft
            right = HuntSwipe.usualRight
        }) {
            HowTo("Swipe a hunt on the Hunts page to the side", "hand.draw")
            choice("Swipe Left", "arrow.left", $left)
            choice("Swipe Right", "arrow.right", $right)
        }
    }

    @ViewBuilder private func choice(_ title: String, _ arrow: String, _ shown: Binding<HuntSwipe>) -> some View {
        DexHeading(title: Text("\(Image(systemName: arrow)) \(title)")).accessibilityLabel(title)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
            ForEach(HuntSwipe.allCases) { s in
                let on = shown.wrappedValue == s
                Button { withAnimation(.snappy) { shown.wrappedValue = s } } label: {
                    Label(s.name, systemImage: s.symbol).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(Color.ink).padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.box(0.1), in: .rect(cornerRadius: 14))
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
                }
                .buttonStyle(OpenRowStyle()).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

private struct PokemonPagePage: View {
    @AppStorage(PokemonPart.key) private var raw = ""
    var body: some View {
        CustomPage(title: "Pokémon Page", reset: raw.isEmpty ? nil : { raw = "" }) { PartEditor<PokemonPart>(raw: $raw) }
    }
}
#endif
