import Foundation

enum Format {
    /// "1:02:03" or "12:34".
    static func duration(_ seconds: Double) -> String {
        let s = Int(max(seconds, 0))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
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
import UIKit

extension View {
    /// Adds a Done button above the keyboard and lets a downward scroll close it.
    func keyboardDismissable() -> some View {
        self
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                        to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
            }
    }
}
