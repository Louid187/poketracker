import Combine
import Network
import SwiftData
import SwiftUI

struct PairPrompt: ViewModifier {
    let sync: SyncService
    let settings: Bool

    func body(content: Content) -> some View {
        content.alert(sync.prompt?.code ?? "", isPresented: Binding(
            get: { sync.prompt != nil && sync.settingsVisible == settings },
            set: { _ in }
        ), presenting: sync.prompt) { prompt in
            if prompt.incoming { Button("Link") { sync.answer(true) } }
            Button("Cancel", role: .cancel) { sync.answer(false) }
        } message: { prompt in
            Text(prompt.incoming ? "Does this code match the one on \(prompt.name)?"
                 : "Compare codes and tap Link on \(prompt.name).")
        }
        .alert("Sync Update Required", isPresented: Binding(
            get: { sync.updateNotice != nil && sync.settingsVisible == settings },
            set: { if !$0 { sync.updateNotice = nil } }
        )) {
            Button("OK") { sync.updateNotice = nil }
        } message: { Text(sync.updateNotice ?? "") }
    }
}

struct SyncSettings: View {
    @Environment(SyncService.self) private var sync
    @Query(filter: #Predicate<SyncMeta> { $0.pending != nil }) private var conflicts: [SyncMeta]
    @State private var address = ""
    @State private var removing: SyncMember?
    @State private var showAddress = false

    var body: some View {
        @Bindable var sync = sync
        Form {
            Section {
                Toggle("Find Devices", isOn: $sync.finding)
                if let problem = sync.problem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                    Button("Try Again") { sync.problem = nil; sync.restart() }
                }
            }
            if sync.finding {
                Section("Nearby") {
                    if sync.pairing != nil {
                        HStack {
                            ProgressView()
                            Text("Linking…")
                            Spacer()
                            Button("Cancel", role: .cancel) { sync.answer(false) }
                        }
                    } else {
                        if sync.nearby.isEmpty {
                            HStack { ProgressView(); Text("Searching…") }
                        }
                        ForEach(sync.nearby.keys.sorted(), id: \.self) { label in
                            Button(label, systemImage: "plus.circle") {
                                if let endpoint = sync.nearby[label] { sync.link(endpoint) }
                            }
                        }
                        Button("Connect by IP Address", systemImage: "network") { showAddress = true }
                    }
                }
            }
            if let group = sync.group, let id = sync.identity?.id, let me = group.active(id) {
                Section("Linked Devices") {
                    ForEach(sync.others) { member in
                        HStack {
                            Label(member.name, systemImage: icon(member))
                            Spacer()
                            Text(sync.online.contains(member.id) ? "Connected" : "Offline")
                                .foregroundStyle(.secondary)
                            Button(role: .destructive) { removing = member } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(member.name)")
                        }
                    }
                    Button("Unlink This Device", role: .destructive) { removing = me }
                }
            }
            if !conflicts.isEmpty {
                Section {
                    NavigationLink {
                        SyncConflicts()
                    } label: {
                        Label("Conflicts", systemImage: "arrow.triangle.branch")
                            .badge(conflicts.count)
                    }
                }
            }
        }
        .themed()
        .navigationTitle("Sync")
        .alert("Connect by IP Address", isPresented: $showAddress) {
            TextField("IP address", text: $address)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Connect") {
                let host = address.trimmingCharacters(in: .whitespacesAndNewlines)
                guard IPv4Address(host) != nil || IPv6Address(host) != nil else {
                    sync.problem = "Enter a valid IP address."
                    return
                }
                sync.link(.hostPort(host: .init(host), port: sync.port))
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Remove \(removing?.name ?? "") from sync?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), titleVisibility: .visible, presenting: removing) { member in
            Button(member.id == sync.identity?.id ? "Unlink This Device" : "Remove Device",
                   role: .destructive) { sync.remove(member.id) }
        } message: { _ in Text("Existing hunts, catches and plans stay on each device.") }
    }

    private func icon(_ member: SyncMember) -> String {
        if member.server == true { return "server.rack" }
        return ["windows", "macos"].contains(member.platform) ? "desktopcomputer" : "iphone"
    }
}

/// One open conflict as plain values, worked out once per load.
struct SyncConflictRow: Identifiable {
    struct Side {
        let name: String
        let deleted: Bool
        /// What differs from the other side, plus the game.
        let fields: [(key: String, value: String)]
    }

    let id: String
    let title: String
    let canKeepBoth: Bool
    let remote: SyncItem
    let mine: Side
    let other: Side

    @MainActor
    static func load(_ store: SyncStore?, _ context: ModelContext) throws -> [SyncConflictRow] {
        guard let store else { return [] }
        let items = try store.refresh()
        let metas = try context.fetch(FetchDescriptor<SyncMeta>(predicate: #Predicate { $0.pending != nil },
                                                                sortBy: [SortDescriptor(\.key)]))
        return try metas.flatMap { meta -> [SyncConflictRow] in
            guard let item = items[meta.key] else { return [] }
            return try meta.conflicts.enumerated().map { SyncConflictRow(item, $1, id: "\(meta.key)|\($0)") }
        }
    }

    private init(_ item: SyncItem, _ remote: SyncItem, id: String) {
        self.id = id
        self.remote = remote
        title = item.kind == .record ? "Catch" : item.kind.rawValue.capitalized
        canKeepBoth = (item.kind == .hunt || item.kind == .record) && item.payload != nil && remote.payload != nil
        let a = Self.details(item), b = Self.details(remote)
        func side(_ item: SyncItem, _ own: [String: String], _ opposite: [String: String]) -> Side {
            let keys = Set(own.keys).union(opposite.keys).subtracting(["Name"]).sorted()
                .filter { key in
                    guard item.payload != nil, opposite.isEmpty else { return own[key] != opposite[key] || key == "Game" }
                    // Deleted on the other side: enough to know which one it is.
                    return ["Game", "Encounters", "Date", "Nickname", "Notes"].contains(key) && own[key]?.isEmpty == false
                }
            return Side(name: own["Name"] ?? "", deleted: item.payload == nil,
                        fields: keys.map { ($0, own[$0] ?? "—") })
        }
        mine = side(item, a, b)
        other = side(remote, b, a)
    }

    private static func details(_ item: SyncItem) -> [String: String] {
        guard let data = item.payload, var values = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        var result: [String: String] = [:]
        let dates = ISO8601DateFormatter()
        if let file = values.removeValue(forKey: "file") as? [String: Any] {
            result["Name"] = file["title"] as? String
            values.merge(file) { old, _ in old }
        } else if let id = values["pokemonID"] as? Int {
            result["Name"] = Pokedex.shared.name(id)
        }
        func describe(_ value: Any, label: String) {
            if let fields = value as? [String: Any] {
                for (key, nested) in fields where key != "id" {
                    let title = key.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2",
                                                         options: .regularExpression).capitalized
                    describe(nested, label: label.isEmpty ? title : "\(label) · \(title)")
                }
            } else if let list = value as? [Any] {
                if let names = list as? [String] {
                    result[label] = names.joined(separator: ", ")
                } else {
                    for (i, element) in list.enumerated() {
                        describe(element, label: "\(label) \(i + 1)")
                    }
                }
            } else if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
                result[label] = number.boolValue ? "Yes" : "No"
            } else if let text = value as? String, let date = dates.date(from: text) {
                result[label] = date.formatted(date: .abbreviated, time: .standard)
            } else if label == "Game", let raw = value as? String, let game = Game(rawValue: raw) {
                result[label] = game.name
            } else {
                result[label] = String(describing: value)
            }
        }
        values.removeValue(forKey: "oddsSoFar") // Follows the encounters.
        if let key = values["key"] as? String { result["Name"] = key }
        if let name = values["name"] as? String { result["Name"] = name }
        if let ms = values.removeValue(forKey: "timerStartedAtMS") as? Int64 {
            result["Running Since"] = Date(timeIntervalSince1970: Double(ms) / 1000).formatted()
        }
        describe(values, label: "")
        return result
    }
}

/// The rows are kept in state: a live query here kept the screen rebuilding forever while it was opened (0.6.8).
struct SyncConflicts: View {
    @Environment(SyncService.self) private var sync
    @Environment(\.modelContext) private var context
    @State private var rows: [SyncConflictRow]?
    @State private var error: String?

    var body: some View {
        List {
            ForEach(rows ?? []) { row in
                Section(row.title) {
                    HStack(alignment: .top, spacing: 12) {
                        column("This Device", row.mine)
                        Divider()
                        column("Other", row.other)
                    }
                    Button("Keep This Device") { resolve(row, .local) }
                    Button("Keep Other") { resolve(row, .other) }
                    if row.canKeepBoth { Button("Keep Both") { resolve(row, .both) } }
                }
            }
        }
        .overlay {
            if rows?.isEmpty == true { ContentUnavailableView("No Conflicts", systemImage: "checkmark.circle") }
        }
        .themed()
        .navigationTitle("Conflicts")
        .task { reload() }
        // Changes that arrive from another device while this is open.
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave, object: context)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)) { _ in reload() }
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { _ in error = nil })) {
            Button("OK") {}
        }
    }

    private func reload() {
        do { rows = try SyncConflictRow.load(sync.store, context) }
        catch { self.error = error.localizedDescription }
    }

    private func resolve(_ row: SyncConflictRow, _ choice: SyncStore.Choice) {
        do {
            try sync.store?.resolve(row.remote, choice: choice)
            sync.dirty = true
        } catch { self.error = error.localizedDescription }
        reload()
    }

    private func column(_ label: String, _ side: SyncConflictRow.Side) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.headline)
            if side.deleted { Label("Deleted", systemImage: "trash").foregroundStyle(.red) } else {
                Text(side.name).bold()
                ForEach(side.fields, id: \.key) { field in
                    VStack(alignment: .leading) {
                        Text(field.key).font(.caption).foregroundStyle(.secondary)
                        Text(field.value)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
