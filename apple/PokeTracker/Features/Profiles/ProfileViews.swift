import SwiftData
import SwiftUI

/// The collection scope kept per device: "" = global, otherwise a profile's UUID.
enum CollectionScope {
    static let key = "collectionScope"
}

/// Collection scope switcher: All Games or one of the game profiles, plus New Profile.
struct ScopeMenu: View {
    @Binding var scopeRaw: String
    let profiles: [GameProfile]
    @Binding var creating: Bool
    /// On the colors of the Collection, with its name.
    var chip = false

    var body: some View {
        Menu {
            Picker("Collection", selection: $scopeRaw) {
                Label("All Games", systemImage: "globe").tag("")
                ForEach(profiles) { p in
                    Text(p.displayName).tag(p.id.uuidString)
                }
            }
            Button("New Profile", systemImage: "plus") { creating = true }
        } label: {
            if chip {
                OpenChip {
                    let shown = profiles.first { $0.id.uuidString == scopeRaw }
                    HStack(spacing: 6) {
                        Image(systemName: shown == nil ? "globe" : "gamecontroller.fill")
                        Text(shown?.displayName ?? "All Games")
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }
                }
            } else {
                Label("Profiles", systemImage: scopeRaw.isEmpty ? "gamecontroller" : "gamecontroller.fill")
            }
        }
    }
}

enum ProfileActions {
    /// Deletes a profile; its catches stay in the collection without the link.
    @MainActor static func delete(_ profile: GameProfile, in context: ModelContext) {
        let id = profile.id
        let records = (try? context.fetch(FetchDescriptor<CaughtRecord>(predicate: #Predicate { $0.profileID == id }))) ?? []
        let hunts = (try? context.fetch(FetchDescriptor<Hunt>(predicate: #Predicate { $0.profileID == id }))) ?? []
        let teams = (try? context.fetch(FetchDescriptor<Team>(predicate: #Predicate { $0.profileID == id }))) ?? []
        let kept = Trash.keep(profile, in: context, linkedIDs: records.map(\.id) + hunts.map(\.id) + teams.map(\.id))
        records.forEach { $0.profileID = nil }
        hunts.forEach { $0.profileID = nil }
        teams.forEach { $0.profileID = nil }
        context.delete(profile)
        try? context.save()
        TrashUndo.shared.offer(kept.map { [$0] } ?? [])
    }
}

/// Picks a profile of the given game, or none. Used for catches and hunts.
struct ProfilePicker: View {
    let game: Game
    @Binding var profileID: UUID?
    var title = Text("Profile")
    @Query(sort: \GameProfile.createdAt) private var profiles: [GameProfile]

    var body: some View {
        let choices = profiles.filter { $0.game == game }
        if !choices.isEmpty || profileID != nil {
            Picker(selection: $profileID) {
                Text("None").tag(UUID?.none)
                ForEach(choices) { Text($0.displayName).tag(Optional($0.id)) }
            } label: {
                title
            }
            // Colored while the save file is just called like its game, as in `nameText`.
            .tint(choices.first { $0.id == profileID && $0.displayName == $0.game.name }?.game.color)
            .id(profileID)
        }
    }
}
