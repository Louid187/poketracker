import SwiftUI

/// The pages of one sheet on the Mac: the first one closes it, the others go back.
@MainActor @Observable final class SheetPages { var first: UUID? }
extension EnvironmentValues {
    @Entry var sheetPages: SheetPages? = nil
    /// The button at the left of a sheet's bar.
    @Entry var sheetLeading: AnyView? = nil
}

extension View {
    /// The button at the left of a sheet's first page, to close it or start over.
    func sheetButton<B: View>(@ViewBuilder _ button: () -> B) -> some View {
        #if os(macOS)
        environment(\.sheetLeading, AnyView(button()))
        #else
        toolbar { ToolbarItem(placement: .cancellationAction, content: button) }
        #endif
    }

    /// The Mac puts the buttons of a sheet in gray bars above and below it; this puts them on the page's colors, as on the iPhone.
    func sheetBar<A: View>(title: String?, scrolled: Bool = false, dark: Bool = false, leading: AnyView? = nil,
                           @ViewBuilder actions: () -> A = { EmptyView() }) -> some View {
        #if os(macOS)
        modifier(SheetBar(title: title, scrolled: scrolled, dark: dark, leading: leading, actions: actions()))
        #else
        self
        #endif
    }
}

#if os(macOS)
/// Gives every sheet its own `SheetPages`.
struct SheetFrame: ViewModifier {
    @State private var pages = SheetPages()
    func body(content: Content) -> some View { content.environment(\.sheetPages, pages) }
}

private struct SheetBar<A: View>: ViewModifier {
    let title: String?
    let scrolled: Bool
    let dark: Bool
    let leading: AnyView?
    let actions: A
    @Environment(\.sheetPages) private var pages
    @Environment(\.sheetLeading) private var button
    @Environment(\.dismiss) private var dismiss
    @State private var id = UUID()

    func body(content: Content) -> some View {
        if let pages {
            content
                .safeAreaInset(edge: .top, spacing: 0) { bar(isFirst: pages.first == nil || pages.first == id) }
                .toolbarVisibility(.hidden, for: .windowToolbar)
                .navigationBarBackButtonHidden()
                .onAppear { if pages.first == nil { pages.first = id } }
        } else {
            content
        }
    }

    private func bar(isFirst: Bool) -> some View {
        HStack(spacing: 8) {
            if isFirst {
                leading
                button?.keyboardShortcut(.cancelAction)
            } else {
                Button("Back", systemImage: "chevron.backward") { dismiss() }.keyboardShortcut("[", modifiers: .command)
            }
            Spacer(minLength: 0)
            actions
        }
        .labelStyle(.iconOnly)
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(SheetBarStyle())
        .overlay { if let title { Text(title).font(.headline).lineLimit(1).opacity(scrolled ? 1 : 0).animation(.default, value: scrolled) } }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .accessibilityElement(children: .contain)
        .background { if scrolled { Color.page.ignoresSafeArea() } }
        .environment(\.colorScheme, AppLook.shared.colored ? (dark && !scrolled ? .light : .dark) : scheme)
    }

    @Environment(\.colorScheme) private var scheme
}

private struct SheetBarStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).foregroundStyle(.primary)
            .padding(.horizontal, 8).frame(minWidth: 32, minHeight: 32)
            .background(.primary.opacity(0.13), in: .capsule)
            .contentShape(.capsule)
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.5 : 1)
    }
}
#endif
