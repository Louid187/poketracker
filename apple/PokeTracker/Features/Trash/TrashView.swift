import SwiftData
import SwiftUI

/// Deleted items of the last 30 days, to put back or remove for good.
struct TrashView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TrashItem.deletedAt, order: .reverse) private var items: [TrashItem]
    @State private var confirmingEmpty = false
    @State private var error: String?

    var body: some View {
        List {
            ForEach(items) { item in
                HStack(spacing: 12) {
                    Group {
                        if item.pokemonID > 0 {
                            SpriteView(id: item.pokemonID, shiny: item.isShiny)
                        } else {
                            Image(systemName: item.kind == "Plan" ? "map" : "square.grid.3x3").font(.title2)
                        }
                    }
                    .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).lineLimit(1)
                        Text("\(item.kind) · \(item.daysLeft()) days left")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Restore") { restore([item]) }.buttonStyle(.bordered)
                }
                .swipeActions {
                    Button("Delete", role: .destructive) {
                        TrashUndo.shared.clear()
                        context.delete(item)
                        try? context.save()
                    }
                }
            }
        }
        .overlay { if items.isEmpty { ContentUnavailableView("Trash Is Empty", systemImage: "trash") } }
        .themed()
        .navigationTitle("Trash")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !items.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Restore All", systemImage: "arrow.uturn.backward") { restore(items) }
                        Button("Empty Trash", systemImage: "trash", role: .destructive) { confirmingEmpty = true }
                    } label: { Label("More", systemImage: "ellipsis.circle") }
                }
            }
        }
        .confirmationDialog("Delete \(items.count) items for good?", isPresented: $confirmingEmpty, titleVisibility: .visible) {
            Button("Empty Trash", role: .destructive) {
                TrashUndo.shared.clear()
                items.forEach(context.delete)
                try? context.save()
            }
        }
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        }
    }

    private func restore(_ list: [TrashItem]) {
        TrashUndo.shared.clear()
        do { try Trash.restore(list, in: context) } catch { self.error = error.localizedDescription }
    }
}

/// "… deleted · Undo" above the tab bar for a few seconds.
struct UndoBar: ViewModifier {
    @Environment(\.modelContext) private var context
    private let undo = TrashUndo.shared

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if !undo.items.isEmpty {
                    HStack {
                        Text(undo.title).lineLimit(1)
                        Spacer()
                        Button("Undo") {
                            let items = undo.items
                            undo.clear()
                            try? Trash.restore(items, in: context)
                        }
                        .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(radius: 8, y: 2)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: undo.count)
            .animation(.snappy, value: undo.items.isEmpty)
            .task(id: undo.count) {
                guard !undo.items.isEmpty else { return }
                try? await Task.sleep(for: .seconds(6))
                if !Task.isCancelled { undo.clear() }
            }
    }
}
