import SwiftUI

extension EnvironmentValues {
    /// In a sheet, where pulling down closes it or goes back a page.
    @Entry var inSheet = false
}

/// Whether the global search is open.
@MainActor @Observable
final class SearchState {
    static let shared = SearchState()
    var isOpen = false
    /// The pages opened from it.
    var path = NavigationPath()
    /// Goes up when it is asked for again while open.
    private(set) var asked = 0

    /// From a page opened out of the search, back to it.
    func open() {
        if isOpen {
            path = NavigationPath()
            asked += 1
        } else {
            set(true)
        }
    }

    func close() { set(false) }

    /// It fades by itself.
    private func set(_ on: Bool) {
        path = NavigationPath()
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) { isOpen = on }
    }
}

struct SearchHost: ViewModifier {
    @Bindable private var state = SearchState.shared
    func body(content: Content) -> some View {
        #if os(macOS)
        content.appSheet(isPresented: $state.isOpen) { SearchView() }
        #else
        content.fullScreenCover(isPresented: $state.isOpen) { SearchView().presentationBackground(.clear) }
        #endif
    }
}

/// Pulling any page down shows the search bar; letting go opens it (user, 2026-12-24: "When i pull down the search bar should open").
struct SearchPull: ViewModifier {
    static let distance: CGFloat = 72
    /// Off = pulling down does nothing.
    static let key = "pullForSearch"
    @AppStorage(Self.key) private var pulls = true
    let on: Bool
    let scroll: EntryScroll
    /// A List doesn't say when it is let go.
    var isList = false
    @Environment(\.inSheet) private var inSheet
    @State private var ready = false

    func body(content: Content) -> some View {
        let on = on && pulls && !inSheet
        content
            .overlay(alignment: .top) { if on { PulledSearchBar(scroll: scroll) } }
            .onScrollPhaseChange { old, new, context in
                guard on, old == .interacting, new != .interacting else { return }
                if -(context.geometry.contentOffset.y + context.geometry.contentInsets.top) >= Self.distance { SearchState.shared.open() }
            }
            .onChange(of: on && scroll.y <= -Self.distance) { _, new in ready = new }
            #if os(iOS)
            .modifier(ListLetGo(isList: isList) { if on, scroll.y <= -Self.distance { SearchState.shared.open() } })
            #endif
            .sensoryFeedback(.impact(weight: .medium), trigger: ready) { _, new in new }
    }
}

/// The same on a page that doesn't scroll, the counter: `pull` goes on the parts to drag, this on the whole page.
struct SearchDrag: ViewModifier {
    let scroll: EntryScroll
    @Environment(\.inSheet) private var inSheet

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .offset(y: max(0, -scroll.y))
            .overlay(alignment: .top) { if !inSheet { PulledSearchBar(scroll: scroll, margin: 0) } }
            .sensoryFeedback(.impact(weight: .medium), trigger: scroll.y <= -SearchPull.distance) { _, new in new }
        #else
        content
        #endif
    }
}

extension View {
    /// Dragging it down pulls the page of `SearchDrag`.
    @ViewBuilder func pullsSearch(_ scroll: EntryScroll) -> some View {
        #if os(iOS)
        modifier(SearchDragArea(scroll: scroll))
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct ListLetGo: ViewModifier {
    let isList: Bool
    let action: () -> Void
    func body(content: Content) -> some View {
        if isList { content.gesture(LetGo(action: action)) } else { content }
    }
}

/// The end of a drag, beside the scrolling.
private struct LetGo: UIGestureRecognizerRepresentable {
    let action: () -> Void

    final class Beside: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Beside { Beside() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.cancelsTouchesInView = false
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        if pan.state == .ended { action() }
    }
}

private struct SearchDragArea: ViewModifier {
    let scroll: EntryScroll
    @Environment(\.inSheet) private var inSheet
    @AppStorage(SearchPull.key) private var pulls = true
    @GestureState private var dragging = false

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(DragGesture(minimumDistance: 20, coordinateSpace: .global)
                .updating($dragging) { _, state, _ in state = true }
                .onChanged { drag in
                    // As heavy as pulling a list; a swipe to the side goes back.
                    let down = drag.translation.height
                    scroll.y = down > abs(drag.translation.width) ? -(down - 20) * 0.5 : 0
                }
                .onEnded { _ in
                    if scroll.y <= -SearchPull.distance { SearchState.shared.open() }
                    back()
                }, isEnabled: pulls && !inSheet)
            // Also when the system takes the drag away.
            .onChange(of: dragging) { _, on in if !on { back() } }
    }

    private func back() { withAnimation(.snappy) { scroll.y = 0 } }
}
#endif

private struct PulledSearchBar: View {
    let scroll: EntryScroll
    var margin: CGFloat = 24

    var body: some View {
        let share = min(1, max(0, -scroll.y / SearchPull.distance))
        if share > 0.05 {
            Label("Global Search", systemImage: "magnifyingglass").font(.headline)
                .foregroundStyle(share < 1 ? Color.white : AppLook.shared.colored ? .black : .page)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(share < 1 ? Color.black.opacity(0.45) : AppLook.shared.colored ? .white : .primary, in: .capsule)
                .padding(.horizontal, margin)
                .scaleEffect(0.8 + 0.2 * share)
                .opacity(share)
                // In the middle of the room above the page.
                .offset(y: max(0, -scroll.y) / 2 - 22)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
