#if os(iOS)
import SwiftData
import SwiftUI

/// Everything about the tab bar, with the bar itself always in sight at the bottom (user, 2026-12-25).
struct TabBarPage: View {
    @AppStorage(TabBarLayout.key) private var raw = ""
    /// The tab whose symbol and color are shown.
    @State private var tab = BarTab.hunts
    @State private var message: String?
    @AppStorage(SearchPull.key) private var pulls = true
    /// Asks whether pulling down should still open the search.
    @State private var asksPull = false
    /// Search was chosen on the page of all shortcuts: asked once that is closed.
    @State private var asksLater = false
    @State private var pullNote = ""

    private var layout: Binding<TabBarLayout> { Binding { TabBarLayout(raw: raw) } set: { raw = $0.raw } }

    var body: some View {
        let l = TabBarLayout(raw: raw)
        OpenPage(title: "Tab Bar", types: ["psychic", "fairy"]) {
            CustomizeTitle("Tab Bar")
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                DexHeading(title: Text("Ready-Made")).padding(.top, 6)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(TabBarLayout.ready, id: \.name) { ready($0.name, $0.layout, on: l == $0.layout) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                DexHeading(title: Text("Your Tabs"))
                Label("Drag a tab to move it, tap it to change it", systemImage: "arrow.left.and.right")
                    .font(.subheadline.weight(.semibold)).padding(.bottom, 2)
                TabOrder(layout: layout, tab: $tab)
                if l.icons != .standard {
                    DexHeading(title: Text("Icon for \(tab.name)"))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                        ForEach(TabSymbol.allCases) { symbol($0, l) }
                    }
                }
                if l.coloring == .each, l.icons != .color, l.icons != .lights || l.names {
                    DexHeading(title: Text("Color for \(tab.name)"))
                    ColorDots(hex: Binding { l.colors[tab.rawValue] ?? tab.hex } set: { layout.wrappedValue.colors[tab.rawValue] = $0 }, name: "Color for \(tab.name)")
                }
                SettingSwitch("Show Names", isOn: layout.names)
                SettingSwitch("Show a Teams Tab", isOn: Binding { l.tabs.contains(.teams) } set: { on in
                    if on, l.side != .off { message = "Five fit in the bar. The extra button is now off." }
                    layout.wrappedValue.set(teams: on)
                })
            }
            VStack(alignment: .leading, spacing: 8) {
                DexHeading(title: Text("Icon Style"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    style("One Color", .drawn, l)
                    style("Full Color", .color, l)
                    style("Full Color When Open", .lights, l)
                    style("Simple", .standard, l)
                }
                DexHeading(title: Text("Colors"))
                OpenSegments(options: [(.each, "One per Tab"), (.one, "Same for All"), (.page, "Like the Pages")], shown: layout.coloring)
                if l.coloring == .one { ColorDots(hex: layout.color, name: "Color") }
                if l.icons == .drawn || l.icons == .standard {
                    SettingSwitch("Color Only the Open Tab", isOn: Binding { !l.allColored } set: { layout.wrappedValue.allColored = !$0 })
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                if TabBarSupport.strip {
                    DexHeading(title: Text("Above the Tabs"))
                    OpenSegments(options: [(.off, "Nothing"), (.count, "Hunt Count"), (.timer, "Hunt Timer"), (.chance, "Hunt Chance"), (.plan, "Route Plan")], shown: layout.strip)
                }
                DexHeading(title: Text("Extra Button"))
                OpenSegments(options: [(.off, "None"), (.search, "Search"), (.plus, "Count +1"), (.hunt, "New Hunt"), (.own, "Other")], shown: Binding { l.side } set: { new in
                    let note = new != .off && l.tabs.contains(.teams) ? "Five fit in the bar. The Teams tab is now off." : nil
                    layout.wrappedValue.set(side: new)
                    // One alert at a time.
                    if pulls, layout.wrappedValue.addsSearch(to: l) { pullNote = note ?? ""; asksPull = true } else { message = note }
                })
                if l.side == .own { OwnButtonRow(layout: Binding { l } set: { new in
                    asksLater = pulls && new.addsSearch(to: l)
                    layout.wrappedValue = new
                }) }
                DexHeading(title: Text("Active Hunts on the Hunts Tab"))
                OpenSegments(options: [(.off, "Hidden"), (.dot, "Red Dot"), (.number, "Number")], shown: layout.badge)
                if TabBarSupport.shrinks {
                    DexHeading(title: Text("When You Scroll"))
                    OpenSegments(options: [(.never, "Keep Full Size"), (.down, "Shrink on the Way Down"), (.up, "Shrink on the Way Up")], shown: layout.shrink)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                DexHeading(title: Text("Share Your Tab Bar"))
                HStack(spacing: 8) {
                    Button {
                        UIPasteboard.general.string = l.code
                        message = "Copied. Send it to a friend, who can paste it here."
                    } label: { pill("Copy Mine", "doc.on.doc") }
                    Button {
                        if let new = UIPasteboard.general.string.flatMap(TabBarLayout.init(code:)) { withAnimation(.snappy) { raw = new.raw } } else { message = "Copy a friend's tab bar first." }
                    } label: { pill("Paste a Friend's", "doc.on.clipboard") }
                }
                .buttonStyle(OpenRowStyle())
                Button("Back to Default", role: .destructive) { withAnimation(.snappy) { raw = "" } }
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 44).disabled(raw.isEmpty)
            }
        } actions: {}
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BarPreview(layout: l, tab: $tab).padding(.horizontal, 16).padding(.top, 22)
                .background { LinearGradient(colors: [Color.page.opacity(0), Color.page, Color.page], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        }
        .onAppear {
            guard asksLater else { return }
            asksLater = false
            pullNote = ""
            asksPull = true
        }
        .alert("Keep Pulling Down for Global Search?", isPresented: $asksPull) {
            Button("Keep") {}
            Button("Turn Off") { pulls = false }
        } message: { if !pullNote.isEmpty { Text(pullNote) } }
        .onChange(of: l.tabs) { _, tabs in if !tabs.contains(tab) { tab = .hunts } }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") { message = nil } }
    }

    /// Every style with this layout's own icons.
    private func style(_ name: String, _ icons: TabBarLayout.Icons, _ l: TabBarLayout) -> some View {
        var new = l
        new.icons = icons
        return ready(name, new, on: l.icons == icons)
    }

    private func ready(_ name: String, _ new: TabBarLayout, on: Bool) -> some View {
        Button { withAnimation(.snappy) { raw = new.raw } } label: {
            VStack(spacing: 6) {
                TabIcons(layout: new).frame(height: 28)
                Text(name).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color.ink)
            .padding(.vertical, 11).padding(.horizontal, 8).frame(maxWidth: .infinity)
            .background(Color.box(0.1), in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func symbol(_ s: TabSymbol, _ l: TabBarLayout) -> some View {
        let on = l.symbol(tab) == s
        return Button { layout.wrappedValue.symbols[tab.rawValue] = s == tab.symbol ? nil : s } label: {
            Image(uiImage: s.image(l.icons == .drawn ? .fill : .color)).foregroundStyle(on ? .black : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Color.chosen : .box(0.1), in: .rect(cornerRadius: 12))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel(s.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func pill(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 44).background(Color.box(0.12), in: .capsule)
    }
}

/// The icons of a layout, the first one chosen.
struct TabIcons: View {
    let layout: TabBarLayout
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: layout.tabs.count > 4 ? 4 : 10) {
            ForEach(layout.tabs) { t in
                Image(uiImage: layout.icon(t, chosen: t == layout.tabs.first, dark: scheme == .dark))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A tab as it looks when it is open.
struct TabIcon: View {
    let layout: TabBarLayout
    let tab: BarTab
    @Environment(\.colorScheme) private var scheme
    var body: some View { Image(uiImage: layout.icon(tab, chosen: true, dark: scheme == .dark)).accessibilityHidden(true) }
}

/// Seven colors and any other.
struct ColorDots: View {
    @Binding var hex: String
    let name: String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TabBarLayout.palette, id: \.hex) { c in
                let on = c.hex == hex
                Button { hex = c.hex } label: {
                    Circle().fill(Color(hex: c.hex) ?? .white).frame(width: 30, height: 30)
                        .overlay { Circle().strokeBorder(.gray.opacity(0.4), lineWidth: c.hex == TabBarLayout.plain ? 1 : 0) }
                        .padding(4).overlay { Circle().strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(c.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            ColorPicker(name, selection: Binding { Color(hex: hex) ?? .white } set: { hex = $0.hexText }, supportsOpacity: false)
                .labelsHidden().frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}

/// The tabs beside each other: a tap chooses one, dragging moves it.
private struct TabOrder: View {
    @Binding var layout: TabBarLayout
    @Binding var tab: BarTab
    @Environment(\.colorScheme) private var scheme
    @State private var order: [BarTab] = []
    @State private var held: BarTab?
    @State private var x: CGFloat = 0
    private let height: CGFloat = 78

    var body: some View {
        let tabs = held == nil ? layout.tabs : order
        GeometryReader { g in
            let w = g.size.width / CGFloat(max(1, tabs.count))
            ZStack {
                ForEach(tabs) { t in
                    let i = CGFloat(tabs.firstIndex(of: t) ?? 0), on = t == tab
                    VStack(spacing: 2) {
                        Image(uiImage: layout.icon(t, chosen: true, dark: scheme == .dark)).frame(height: 30)
                        Text(t.name).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
                        Image(systemName: "line.3.horizontal").font(.caption2.bold()).opacity(0.5)
                    }
                    .foregroundStyle(Color.ink)
                    .frame(width: w - 6, height: height)
                    .background(Color.box(held == t ? 0.25 : 0.1), in: .rect(cornerRadius: 14))
                    .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
                    .contentShape(.rect)
                    .scaleEffect(held == t ? 1.06 : 1)
                    .position(x: held == t ? min(max(x, w / 2), g.size.width - w / 2) : (i + 0.5) * w, y: height / 2)
                    .zIndex(held == t ? 1 : 0)
                    .onTapGesture { tab = t }
                    .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .named("order")).onChanged { d in
                        if held == nil {
                            order = layout.tabs
                            held = t
                            tab = t
                        }
                        guard held == t, let from = order.firstIndex(of: t) else { return }
                        x = d.location.x
                        let to = min(max(Int(d.location.x / w), 0), order.count - 1)
                        if to != from { withAnimation(.snappy) { order.insert(order.remove(at: from), at: to) } }
                    }.onEnded { _ in
                        withAnimation(.snappy) {
                            layout.tabs = order
                            held = nil
                        }
                    })
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(t.name)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { tab = t }
                    .accessibilityAdjustableAction { layout.move(t, to: (layout.tabs.firstIndex(of: t) ?? 0) + ($0 == .increment ? 1 : -1)) }
                }
            }
            .coordinateSpace(.named("order"))
        }
        .frame(height: height)
        .sensoryFeedback(.selection, trigger: order)
    }
}

/// A picture of the bar as it is set; a tap chooses the tab.
private struct BarPreview: View {
    let layout: TabBarLayout
    @Binding var tab: BarTab
    @Query(filter: #Predicate<Hunt> { $0.completedAt == nil && $0.onHoldSince == nil }) private var active: [Hunt]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark || AppLook.shared.colored
        VStack(spacing: 8) {
            if TabBarSupport.strip, layout.strip != .off { strip.frame(height: 48).frame(maxWidth: .infinity).modifier(PreviewGlass()).accessibilityHidden(true) }
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    ForEach(layout.tabs) { t in
                        let on = t == tab
                        Button { withAnimation(.snappy) { tab = t } } label: {
                            VStack(spacing: 1) {
                                Image(uiImage: layout.icon(t, chosen: on, dark: dark)).frame(height: 28)
                                if layout.names { Text(t.name).font(.system(size: 10, weight: on ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.7) }
                            }
                            .foregroundStyle(on ? Color(uiColor: layout.uiColor(t, dark: dark)) : .primary)
                            .overlay(alignment: .topTrailing) {
                                if t == .hunts, layout.badge != .off {
                                    Text(layout.badge == .dot ? " " : "\(max(active.count, 1))").font(.caption2.bold()).foregroundStyle(.white)
                                        .frame(minWidth: 18, minHeight: 18).background(.red, in: .capsule).offset(x: 6, y: -4)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background { if on { Capsule().fill(.primary.opacity(0.12)) } }
                            .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(t.name)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(4).frame(height: 62).modifier(PreviewGlass())
                if layout.side != .off {
                    Group {
                        switch layout.side {
                        case .plus: Image(uiImage: TabBarLayout.plusOne)
                        case .hunt: Image(uiImage: TabSymbol.ball.image(.color, size: 34))
                        case .own: Image(systemName: layout.button?.symbol ?? "magnifyingglass").font(.title2)
                        default: Image(systemName: "magnifyingglass").font(.title2)
                        }
                    }
                    .frame(width: 62, height: 62).modifier(PreviewGlass()).accessibilityHidden(true)
                }
            }
        }
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    @ViewBuilder private var strip: some View {
        if layout.strip == .plan {
            PlanStripInfo(title: "Next Stop", state: "24 / 60").padding(.horizontal, 14)
        } else {
            let hunt = StripChoice(raw: AppData.defaults.string(forKey: StripChoice.key) ?? "").hunt(in: active)
            HStack(spacing: 8) {
                HuntStripInfo(pokemonID: hunt?.pokemonID ?? 4, name: hunt?.title ?? Pokedex.shared.name(4), encounters: hunt?.encounters ?? 1204,
                              chance: hunt?.chanceNow ?? 0.255, kind: layout.strip) { hunt?.elapsed(at: $0) ?? 5025 }
                if layout.strip == .timer { Image(systemName: "play.fill").font(.headline).frame(width: 38) }
                StripPlus(step: hunt?.increment ?? 1)
            }
            .padding(.leading, 10).padding(.trailing, 6)
        }
    }
}

private struct PreviewGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.glassEffect(.regular, in: .capsule) } else { content.background(.regularMaterial, in: .capsule) }
    }
}
#endif
