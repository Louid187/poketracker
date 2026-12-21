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
                sync.link(.hostPort(host: .init(host), port: SyncService.port))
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

struct SyncConflicts: View {
    @Environment(SyncService.self) private var sync
    @Query(filter: #Predicate<SyncMeta> { $0.pending != nil }) private var conflicts: [SyncMeta]
    @State private var local: [String: SyncItem] = [:]
    @State private var error: String?

    var body: some View {
        List {
            if conflicts.isEmpty {
                ContentUnavailableView("No Conflicts", systemImage: "checkmark.circle")
            }
            ForEach(conflicts, id: \.key) { meta in
                if let item = local[meta.key], let versions = try? meta.conflicts {
                    ForEach(Array(versions.enumerated()), id: \.offset) { _, other in
                        Section {
                            HStack(alignment: .top, spacing: 12) {
                                column("This Device", item, other)
                                Divider()
                                column("Other", other, item)
                            }
                            Button("Keep This Device") { resolve(other, .local) }
                            Button("Keep Other") { resolve(other, .other) }
                            if (item.kind == .hunt || item.kind == .record) && item.payload != nil && other.payload != nil {
                                Button("Keep Both") { resolve(other, .both) }
                            }
                        } header: {
                            Text(item.kind == .record ? "Catch" : item.kind.rawValue.capitalized)
                        }
                    }
                }
            }
        }
        .themed()
        .navigationTitle("Conflicts")
        .task(id: conflicts.map(\.pending)) { reload() }
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { _ in error = nil })) {
            Button("OK") {}
        }
    }

    private func reload() {
        do { local = try sync.store?.refresh() ?? [:] }
        catch { self.error = error.localizedDescription }
    }

    private func resolve(_ other: SyncItem, _ choice: SyncStore.Choice) {
        do {
            try sync.store?.resolve(other, choice: choice)
            sync.dirty = true
            reload()
        } catch { self.error = error.localizedDescription }
    }

    private func column(_ label: String, _ item: SyncItem, _ other: SyncItem) -> some View {
        let fields = details(item)
        let opposite = details(other)
        return VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.headline)
            if item.payload == nil { Label("Deleted", systemImage: "trash").foregroundStyle(.red) }
            else {
                Text(fields["Name"] ?? "").bold()
                ForEach(Set(fields.keys).union(opposite.keys).sorted(), id: \.self) { key in
                    if key != "Name", fields[key] != opposite[key] || key == "Game" {
                        VStack(alignment: .leading) {
                            Text(key).font(.caption).foregroundStyle(.secondary)
                            Text(fields[key] ?? "—")
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func details(_ item: SyncItem) -> [String: String] {
        guard let data = item.payload, var values = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        var result: [String: String] = [:]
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
            } else if let text = value as? String, let date = ISO8601DateFormatter().date(from: text) {
                result[label] = date.formatted(date: .abbreviated, time: .standard)
            } else {
                result[label] = String(describing: value)
            }
        }
        if let key = values["key"] as? String { result["Name"] = key }
        if let name = values["name"] as? String { result["Name"] = name }
        if let ms = values.removeValue(forKey: "timerStartedAtMS") as? Int64 {
            result["Running Since"] = Date(timeIntervalSince1970: Double(ms) / 1000).formatted()
        }
        describe(values, label: "")
        return result
    }
}
