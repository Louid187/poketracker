import SwiftUI

/// Cancel that asks first when something was entered. Pair it with `.interactiveDismissDisabled(changed)`.
struct CancelButton: View {
    let changed: Bool
    /// An X on the pages with colors.
    var isSymbol = false
    let dismiss: () -> Void
    @State private var asking = false

    var body: some View {
        Button { if changed { asking = true } else { dismiss() } } label: {
            if isSymbol { Label("Cancel", systemImage: "xmark").labelStyle(.iconOnly) } else { Text("Cancel") }
        }
            .confirmationDialog("Discard what you entered?", isPresented: $asking, titleVisibility: .visible) {
                Button("Discard", role: .destructive, action: dismiss)
            }
    }
}
