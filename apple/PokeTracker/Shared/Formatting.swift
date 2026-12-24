import Foundation

enum Format {
    /// "1:02:03" or "12:34".
    static func duration(_ seconds: Double) -> String {
        let s = Int(max(seconds, 0))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// "45 min", "2 h 10 min", from 10 hours on "52 h".
    static func hours(_ seconds: Double) -> String {
        let m = max(Int((seconds / 60).rounded(.up)), 1)
        if m < 60 { return "\(m) min" }
        if m >= 600 { return "\(number(Int((Double(m) / 60).rounded()))) h" }
        return m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min"
    }

    /// "63.2 %".
    static func percent(_ value: Double) -> String {
        let p = value * 100
        if p > 0 && p < 0.1 { return "<0.1 %" }
        if p >= 99.9 && p < 100 { return ">99.9 %" }
        return String(format: "%.1f %%", p)
    }

    static func number(_ n: Int) -> String { n.formatted(.number) }

    static func date(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .omitted) }
}

import SwiftUI

extension View {
    /// Adds a Done button above the keyboard and lets a downward scroll close it.
    /// `next` adds a button that goes to the next field.
    func keyboardDismissable(next: (() -> Void)? = nil) -> some View {
        #if os(macOS)
        return self
        #else
        return self
            .scrollDismissesKeyboard(.interactively)
            .modifier(KeyboardButtonRoom())
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    if let next { Button("Next", action: next) }
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                        to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
            }
        #endif
    }
}

#if os(iOS)
/// Keeps the field being edited above the keyboard's Done button, which floats over the page.
private struct KeyboardButtonRoom: ViewModifier {
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, shown ? 52 : 0)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in shown = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in shown = false }
    }
}
#endif
