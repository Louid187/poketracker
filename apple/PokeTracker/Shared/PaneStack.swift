import SwiftUI

/// The frame of a tab. iPhone: a navigation stack. Mac: the sidebar, the tab's own screen beside it, and what is opened
/// from there in a side page.
struct PaneStack<Root: View, Destinations: ViewModifier>: View {
    let tab: AppTab
    @Binding var path: NavigationPath
    /// The pages that can be opened (`navigationDestination`).
    let destinations: Destinations
    /// What the Mac's side page shows while nothing is opened from the list.
    var home: AnyView?
    @ViewBuilder let root: Root

    #if os(macOS)
    @State private var selected: AnyHashable?
    /// Starts the side page over for every page opened from the list.
    @State private var opened = 0
    @State private var columns = NavigationSplitViewVisibility.all

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar().environment(\.sidePage, nil).navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 280)
        } content: {
            root
                .environment(\.paneOpener, PaneOpener(selected: selected) { value, open in
                    selected = value
                    opened += 1
                    var new = NavigationPath()
                    open(&new)
                    path = new
                })
                .environment(\.sidePage, nil)
                .formStyle(.grouped)
                .navigationSplitViewColumnWidth(min: 380, ideal: 620, max: 1100)
        } detail: {
            NavigationStack(path: $path) {
                Group {
                    if let home {
                        home
                    } else {
                        EmptySide(tab: tab)
                            // Without anything here, the list's buttons move over to this side.
                            .pageTitle(" ")
                    }
                }
                .modifier(destinations)
            }
            .id(opened)
            .formStyle(.grouped)
            .navigationSplitViewColumnWidth(min: 380, ideal: 460)
        }
        // On the split view: pages opened in a stack inside it don't get what is set on the stack.
        .environment(\.sidePage, SidePage(isFirst: path.count <= (home == nil ? 1 : 0)))
        .onAppear {
            guard path.isEmpty, let saved = SidebarState.shared.pages[tab] else { return }
            (path, selected) = saved
        }
        .onChange(of: path) { _, new in
            if new.isEmpty { selected = nil }
            SidebarState.shared.pages[tab] = new.isEmpty ? nil : (new, selected)
        }
    }
    #else
    var body: some View {
        NavigationStack(path: $path) { root.modifier(destinations) }
    }
    #endif
}

enum AppTab: Int, CaseIterable, Identifiable {
    case hunts = 0, collection = 1, dex = 3, stats = 2
    var id: Int { rawValue }
    var name: String {
        switch self {
        case .hunts: "Hunts"
        case .collection: "Collection"
        case .dex: "Dex"
        case .stats: "Stats"
        }
    }
    var icon: String {
        switch self {
        case .hunts: "scope"
        case .collection: "sparkles"
        case .dex: "book.closed"
        case .stats: "chart.bar"
        }
    }
}

#if os(macOS)
/// The side page while nothing is open: the tab's colors go on over the whole window.
private struct EmptySide: View {
    let tab: AppTab
    @AppStorage(DexMode.storageKey) private var dexMode = DexMode.pokemon.rawValue
    @State private var scroll = EntryScroll()

    private var types: [String] {
        switch tab {
        case .hunts: ["psychic"]
        case .collection: ["grass", "electric"]
        case .dex: [(DexMode(rawValue: dexMode) ?? .pokemon).type]
        case .stats: StatsLook.types
        }
    }

    var body: some View {
        ContentUnavailableView("Nothing Open", systemImage: tab.icon)
            .look(.dark)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { EntryBackground(types: types, scroll: scroll).look(.dark) }
            .onAppear { scroll.top = 180 }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}
#endif

/// How a page's part of the Mac's toolbar looks: without a title while the big name is in view, black on bright colors.
struct PageBar { var showsTitle = true, dark = false }
extension EnvironmentValues { @Entry var pageBar = PageBar() }

/// Set in the Mac's side page. The first page there has nothing to go back to.
struct SidePage { let isFirst: Bool }
extension EnvironmentValues { @Entry var sidePage: SidePage? = nil }

/// A screen's title. The Mac's window title belongs to the list, so side pages show theirs in their own part of the toolbar.
private struct PageTitle: ViewModifier {
    let title: Text
    @Environment(\.sidePage) private var side
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pageBar) private var bar

    func body(content: Content) -> some View {
        #if os(macOS)
        if let side {
            content
                // The Mac puts it beside the list's title.
                .navigationBarBackButtonHidden()
                .toolbar {
                    if !side.isFirst {
                        ToolbarItem(placement: .automatic) {
                            Button("Back", systemImage: "chevron.backward") { dismiss() }
                                .foregroundStyle(bar.dark ? Color.black : .primary)
                                .keyboardShortcut("[", modifiers: .command)
                        }
                    }
                    if #available(macOS 26.0, *) {
                        ToolbarItem(placement: .automatic) { label }.sharedBackgroundVisibility(.hidden)
                        // The page's own buttons at the right.
                        ToolbarSpacer(.flexible)
                    } else {
                        ToolbarItem(placement: .automatic) { label }
                    }
                }
        } else {
            // Empty, not removed: it keeps the buttons at the right.
            content.navigationTitle(bar.showsTitle ? title : Text(" "))
        }
        #else
        content.navigationTitle(title)
        #endif
    }

    private var label: some View {
        title.font(.headline).lineLimit(1).fixedSize().padding(.horizontal, 6)
            .opacity(bar.showsTitle ? 1 : 0).animation(.default, value: bar.showsTitle)
    }
}

extension View {
    func pageTitle(_ title: Text) -> some View { modifier(PageTitle(title: title)) }
    func pageTitle<S: StringProtocol>(_ title: S) -> some View { pageTitle(Text(title)) }
}

/// Opens a page beside the list. Only set in the Mac's list column.
struct PaneOpener {
    let selected: AnyHashable?
    let open: (AnyHashable, (inout NavigationPath) -> Void) -> Void

    func callAsFunction<V: Hashable>(_ value: V) { open(AnyHashable(value)) { $0.append(value) } }
}
extension EnvironmentValues { @Entry var paneOpener: PaneOpener? = nil }

#if os(macOS)
/// A link to a page: beside the list on the Mac, else like `NavigationLink(value:)`.
struct PaneLink<Value: Hashable, Label: View>: View {
    let value: Value
    let label: Label
    @Environment(\.paneOpener) private var opener

    init(value: Value, @ViewBuilder label: () -> Label) {
        self.value = value
        self.label = label()
    }

    var body: some View {
        if let opener {
            Button { opener(value) } label: {
                label.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .paneSelected(value)
        } else {
            NavigationLink(value: value) { label }
        }
    }
}
#else
typealias PaneLink<Label: View> = NavigationLink<Label, Never>
#endif

extension View {
    /// Marks what is open in the side page.
    func paneSelected<V: Hashable>(_ value: V?) -> some View { modifier(PaneSelected(value: value.map(AnyHashable.init))) }
}

private struct PaneSelected: ViewModifier {
    let value: AnyHashable?
    @Environment(\.paneOpener) private var opener

    func body(content: Content) -> some View {
        #if os(macOS)
        content.background {
            if let value, opener?.selected == value {
                RoundedRectangle(cornerRadius: 10).fill(.tint.opacity(0.25)).padding(-4)
            }
        }
        #else
        content
        #endif
    }
}
