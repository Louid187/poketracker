import SwiftData
import SwiftUI

/// Which screen the Mac's window shows, and the pages left open in the others.
@MainActor @Observable
final class SidebarState {
    static let shared = SidebarState()
    var tab = AppTab.hunts
    var showingSettings = false
    @ObservationIgnored var pages: [AppTab: (NavigationPath, AnyHashable?)] = [:]
}

/// The Mac's sidebar: the tabs of the iPhone app and the save files.
struct Sidebar: View {
    private enum Item: Hashable { case tab(AppTab), profile(UUID) }

    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]
    @Query(filter: #Predicate<SyncMeta> { $0.pending != nil }) private var conflicts: [SyncMeta]
    @AppStorage(CollectionScope.key) private var scopeRaw = ""
    @State private var creating = false
    private let state = SidebarState.shared

    private var selection: Binding<Item?> {
        Binding {
            if state.tab == .collection, AppRouter.shared.visit == nil,
               let p = profiles.first(where: { $0.id.uuidString == scopeRaw }) { return .profile(p.id) }
            return .tab(state.tab)
        } set: { item in
            switch item {
            case .tab(let tab):
                if tab == .collection { open(scope: "") } else { state.tab = tab }
            case .profile(let id): open(scope: id.uuidString)
            case nil: break
            }
        }
    }

    private func open(scope: String) {
        AppRouter.shared.visit = nil
        AppRouter.shared.place = nil
        if scopeRaw != scope { state.pages[.collection] = nil }
        scopeRaw = scope
        state.tab = .collection
    }

    /// The color each screen has at its top.
    private func color(_ tab: AppTab) -> AnyShapeStyle {
        guard AppLook.shared.colored else { return AnyShapeStyle(.tint) }
        let type = switch tab {
        case .hunts: "psychic"
        case .collection: "grass"
        case .dex: "fire"
        case .stats: "electric"
        }
        return AnyShapeStyle(PokemonType.color(type))
    }

    var body: some View {
        List(selection: selection) {
            Section {
                ForEach(AppTab.allCases) { tab in
                    Label { Text(tab.name) } icon: { Image(systemName: tab.icon).foregroundStyle(color(tab)) }.tag(Item.tab(tab))
                }
            }
            Section("Save Files") {
                ForEach(profiles) { p in
                    Label { p.nameText.lineLimit(1) } icon: { GameImage(game: p.game).frame(width: 20, height: 20) }
                        .tag(Item.profile(p.id))
                }
                Button("New Profile", systemImage: "plus") { creating = true }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Button { state.showingSettings = true } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                if !conflicts.isEmpty {
                    Text("\(conflicts.count)")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .background(.red, in: Capsule())
                        .accessibilityLabel("Sync conflicts")
                }
                Spacer()
                Button { FloatingCounter.shared.toggle() } label: {
                    Label("Floating Counter", systemImage: "pip").labelStyle(.iconOnly)
                }
                .help("Floating Counter")
            }
            .buttonStyle(.plain)
            .padding(12)
        }
        .appSheet(isPresented: $creating) { NewProfileView { open(scope: $0.id.uuidString) } }
    }
}
