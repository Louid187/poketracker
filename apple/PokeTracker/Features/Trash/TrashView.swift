import SwiftData
import SwiftUI

/// Deleted items of the last 30 days as tiles: tap several, then restore or delete them together (user, 2026-12-24).
struct TrashView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TrashItem.deletedAt, order: .reverse) private var items: [TrashItem]
    @State private var chosen: Set<UUID> = []
    @State private var deleting: [TrashItem] = []
    @State private var confirming = false
    @State private var error: String?

    private var selected: [TrashItem] { items.filter { chosen.contains($0.id) } }

    var body: some View {
        let selected = selected
        OpenPage(title: "Trash", types: ["fighting", "dark"]) {
            VStack(alignment: .leading, spacing: -8) {
                Text(Format.number(items.count)).font(.system(size: 104, weight: .black)).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                Text("In the Trash").font(.title2.bold())
            }
            .padding(.bottom, 34)
            .accessibilityElement(children: .combine)
        } content: {
            if items.isEmpty {
                ContentUnavailableView("Trash Is Empty", systemImage: "trash").padding(.top, 60)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(items) { item in
                        Button { chosen.formSymmetricDifference([item.id]) } label: { TrashTile(item: item, on: chosen.contains(item.id)) }
                            .buttonStyle(OpenRowStyle())
                            .accessibilityAddTraits(chosen.contains(item.id) ? .isSelected : [])
                            .contextMenu {
                                Button("Restore", systemImage: "arrow.uturn.backward") { restore([item]) }
                                Button("Delete", systemImage: "trash", role: .destructive) { ask([item]) }
                            }
                    }
                }
                .padding(.top, 14)
            }
        } actions: {
            if !items.isEmpty {
                Button(selected.count == items.count ? "Select None" : "Select All") {
                    chosen = selected.count == items.count ? [] : Set(items.map(\.id))
                }
            }
        }
        .modifier(TrashButtons(count: selected.count, restore: { restore(selected) }, delete: { ask(selected) }))
        .sensoryFeedback(.selection, trigger: chosen)
        .confirmationDialog(deleting.count == 1 ? "Delete \(deleting[0].title) for good?" : "Delete \(deleting.count) items for good?",
                            isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                TrashUndo.shared.clear()
                chosen.subtract(deleting.map(\.id))
                withAnimation { deleting.forEach(context.delete) }
                deleting = []
                try? context.save()
            }
        }
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        }
    }

    private func ask(_ list: [TrashItem]) {
        deleting = list
        confirming = true
    }

    private func restore(_ list: [TrashItem]) {
        TrashUndo.shared.clear()
        let ids = list.map(\.id)
        do {
            try withAnimation { try Trash.restore(list, in: context) }
            chosen.subtract(ids)
        } catch { self.error = error.localizedDescription }
    }
}

/// Shown while something is chosen.
private struct TrashButtons: ViewModifier {
    let count: Int
    let restore: () -> Void
    let delete: () -> Void

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if count > 0 {
                HStack(spacing: 8) {
                    Button(action: restore) { ShinyButton("Restore \(count)", systemImage: "arrow.uturn.backward") }
                    Button(action: delete) {
                        Image(systemName: "trash.fill").font(.title3.bold()).foregroundStyle(.red)
                            .frame(width: 54, height: 54).background(Color.box(0.14), in: .circle).contentShape(.circle)
                    }
                    .accessibilityLabel("Delete \(count)")
                }
                .buttonStyle(OpenRowStyle())
                .padding(.horizontal, 24).padding(.vertical, 8).background(Color.page)
                .look(.dark)
            }
        }
    }
}

private struct TrashTile: View {
    let item: TrashItem
    let on: Bool

    var body: some View {
        let days = item.daysLeft()
        VStack(spacing: 1) {
            Group {
                if item.pokemonID > 0 {
                    SpriteView(id: item.pokemonID, shiny: item.isShiny)
                } else {
                    Image(systemName: item.kind == "Plan" ? "map.fill" : "square.grid.3x3.fill").font(.title.bold())
                }
            }
            .frame(height: 64)
            Text(item.title).font(.subheadline.bold())
            Text(item.kind == "Profile" ? "Save File" : item.kind).font(.caption).opacity(0.75)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .foregroundStyle(Color.ink)
        .padding(9).frame(maxWidth: .infinity)
        .background { TypeFill(pokemonID: item.pokemonID) }
        .clipShape(.rect(cornerRadius: 16))
        .overlay(alignment: .topTrailing) {
            Text("\(days) d").font(.caption.bold().monospacedDigit()).foregroundStyle(days < 7 ? .white : .black)
                .padding(.horizontal, 7).frame(height: 22).background(days < 7 ? .red : .white, in: .capsule).padding(6)
        }
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.mark, lineWidth: on ? 3 : 0) }
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(item.kind == "Profile" ? "Save File" : item.kind), \(days) days left")
    }
}

/// "… deleted · Undo" above the tab bar for a few seconds.
struct UndoBar: ViewModifier {
    @Environment(\.modelContext) private var context
    private let undo = TrashUndo.shared
    /// Above the tab bar and its strip.
    private var bottom: CGFloat {
        #if os(iOS)
        TabBarState.shared.showsStrip ? 120 : 64
        #else
        64
        #endif
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: undo.isOverHunt ? .top : .bottom) {
                if undo.isShowing {
                    HStack {
                        Text(undo.title).lineLimit(1)
                        Spacer()
                        Button("Undo") { undo.perform(in: context) }
                        .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(radius: 8, y: 2)
                    .padding(.horizontal, 20)
                    .padding(undo.isOverHunt ? .top : .bottom, undo.isOverHunt ? 88 : bottom)
                    .transition(.move(edge: undo.isOverHunt ? .top : .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: undo.count)
            .animation(.snappy, value: undo.isShowing)
            .task(id: undo.isCovered ? -1 : undo.count) {
                guard undo.isShowing, !undo.isCovered else { return }
                try? await Task.sleep(for: .seconds(6))
                if !Task.isCancelled { undo.clear() }
            }
    }
}
