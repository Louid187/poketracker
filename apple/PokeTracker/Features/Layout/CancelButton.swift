import SwiftUI

/// Cancel that asks first when something was entered. Pair it with `.interactiveDismissDisabled(changed)`.
struct CancelButton: View {
    let changed: Bool
    let dismiss: () -> Void
    @State private var asking = false

    var body: some View {
        Button("Cancel") { if changed { asking = true } else { dismiss() } }
            .confirmationDialog("Discard what you entered?", isPresented: $asking, titleVisibility: .visible) {
                Button("Discard", role: .destructive, action: dismiss)
            }
    }
}
