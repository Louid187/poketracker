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

extension SyncMember {
    var symbol: String {
        if server == true { return "server.rack" }
        return switch platform { case "windows": "desktopcomputer"; case "macos": "macbook"; case "android": "candybarphone"; default: "iphone" }
    }
    static var thisDevice: String {
        #if os(macOS)
        "macbook"
        #else
        "iphone"
        #endif
    }
}

/// This device in the middle, the linked ones and those nearby around it (user, 2026-12-24).
struct SyncSettings: View {
    @Environment(SyncService.self) private var sync
    @Query(filter: #Predicate<SyncMeta> { $0.pending != nil }) private var conflicts: [SyncMeta]
    @State private var address = ""
    @State private var removing: SyncMember?
    @State private var showAddress = false

    private var found: [String] { sync.finding && sync.pairing == nil ? sync.nearby.keys.sorted() : [] }

    var body: some View {
        @Bindable var sync = sync
        OpenPage(title: "Sync", types: ["water", "ice"]) {
            Text("Sync").font(.system(size: 48, weight: .black)).accessibilityAddTraits(.isHeader).padding(.bottom, 34)
        } content: {
            SyncMap(others: sync.others, online: sync.online, found: found, searching: sync.finding && sync.pairing == nil,
                    linking: sync.pairing != nil) { removing = $0 } link: { label in
                if let endpoint = sync.nearby[label] { sync.link(endpoint) }
            }
            if sync.pairing != nil {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Linking…").font(.headline)
                    Spacer()
                    Button("Cancel") { sync.answer(false) }.font(.headline)
                }
                .frame(minHeight: 46)
            }
            if !conflicts.isEmpty {
                NavigationLink { SyncConflicts() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.triangle.branch").font(.title2.bold())
                        Text(conflicts.count == 1 ? "1 Conflict" : "\(conflicts.count) Conflicts").font(.title3.bold())
                        Spacer()
                        Text("Choose").font(.headline)
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    .foregroundStyle(.black).padding(.horizontal, 16).frame(minHeight: 58)
                    .background(.yellow, in: .rect(cornerRadius: 18))
                }
                .buttonStyle(OpenRowStyle()).padding(.bottom, 6)
            }
            if let problem = sync.problem {
                HStack(spacing: 10) {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                    Spacer(minLength: 0)
                    Button("Try Again") { sync.problem = nil; sync.restart() }.font(.headline)
                }
                .frame(minHeight: 46)
            }
            SettingSwitch("Find Devices", isOn: $sync.finding)
            if sync.finding && sync.pairing == nil {
                Button { showAddress = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "network").font(.title3.bold())
                        Text("Connect by IP Address").font(.headline)
                        Spacer()
                    }
                    .foregroundStyle(Color.ink).frame(minHeight: 44)
                }
                .buttonStyle(OpenRowStyle())
            }
            if let id = sync.identity?.id, let me = sync.group?.active(id) {
                Button(role: .destructive) { removing = me } label: {
                    Text("Unlink This Device").font(.headline).foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 50).background(Color.box(0.1), in: .capsule)
                }
                .buttonStyle(OpenRowStyle()).padding(.top, 14)
            }
        } actions: {}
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
}

/// The devices as circles; the lines are green while connected.
struct SyncMap: View {
    let others: [SyncMember]
    let online: Set<UUID>
    let found: [String]
    let searching: Bool
    let linking: Bool
    let remove: (SyncMember) -> Void
    let link: (String) -> Void
    @State private var pulse = false

    /// Where the circles go, as shares of the width and points from the top. One of each kind of device fits well.
    private static let places: [(x: CGFloat, y: CGFloat)] = [(0.17, 66), (0.83, 76), (0.8, 318), (0.2, 312), (0.5, 40), (0.5, 352)]

    private enum Bubble: Identifiable {
        case member(SyncMember), new(String)
        var id: String { switch self { case .member(let m): m.id.uuidString; case .new(let label): label } }
    }

    var body: some View {
        let all = others.map(Bubble.member) + found.map(Bubble.new)
        // More than fit around it go below.
        let around = Array(all.prefix(Self.places.count)), below = all.dropFirst(Self.places.count)
        VStack(spacing: 12) {
            GeometryReader { g in
                let middle = CGPoint(x: g.size.width / 2, y: 190)
                let spots = Self.places.map { CGPoint(x: $0.x * g.size.width, y: $0.y) }
                ZStack {
                    ForEach([150, 270, 390], id: \.self) { d in
                        Circle().strokeBorder(Color.track(searching && pulse ? 0.2 : 0.08), lineWidth: 2)
                            .frame(width: CGFloat(d), height: CGFloat(d)).position(middle)
                            .animation(searching ? .easeInOut(duration: 1).repeatForever().delay(Double(d) / 500) : .default, value: pulse)
                    }
                    ForEach(Array(around.enumerated()), id: \.element.id) { i, b in
                        if case .member(let m) = b {
                            let on = online.contains(m.id)
                            Path { $0.move(to: middle); $0.addLine(to: spots[i]) }
                                .stroke(on ? Color.green : .gray.opacity(0.6), style: StrokeStyle(lineWidth: 4, dash: on ? [] : [8, 8]))
                        }
                    }
                    circle(SyncMember.thisDevice, "This Device", StatsLook.blue, 104, ring: .green).position(middle)
                    ForEach(Array(around.enumerated()), id: \.element.id) { i, b in bubble(b).position(spots[i]) }
                }
            }
            .frame(height: 400)
            if !below.isEmpty { WrapLayout(spacing: 12) { ForEach(Array(below)) { bubble($0) } } }
        }
        .onAppear { pulse = searching }
        .onChange(of: searching) { pulse = searching }
    }

    @ViewBuilder private func bubble(_ b: Bubble) -> some View {
        switch b {
        case .member(let m):
            let on = online.contains(m.id)
            Menu {
                Section("\(m.name) · \(on ? "Connected" : "Offline")") {
                    Button("Remove Device", systemImage: "minus.circle", role: .destructive) { remove(m) }
                }
            } label: {
                circle(m.symbol, m.name, on ? StatsLook.green : Color(white: 0.24), 80, ring: on ? .green : .gray)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(m.name).accessibilityValue(on ? "Connected" : "Offline")
        case .new(let label):
            Button { link(label) } label: { circle("plus", label, StatsLook.gold, 80, ring: .yellow) }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel("Link \(label)")
        }
    }

    private func circle(_ symbol: String, _ name: String, _ color: Color, _ size: CGFloat, ring: Color) -> some View {
        // White on every circle, in both looks.
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: size * 0.36, weight: .bold)).foregroundStyle(.white)
                .frame(width: size, height: size).background(color, in: .circle)
                .overlay { Circle().strokeBorder(ring, lineWidth: 4) }
            Text(name).font(.subheadline.bold()).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 5).background(Color.page.opacity(0.75), in: .capsule).frame(maxWidth: 130)
        }
        // Centered on the circle, not on circle and name.
        .padding(.top, 25)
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
        OpenPage(title: "Conflicts", types: ["electric", "fire"]) {
            VStack(alignment: .leading, spacing: -8) {
                Text(Format.number(rows?.count ?? 0)).font(.system(size: 104, weight: .black)).contentTransition(.numericText())
                Text(rows?.count == 1 ? "Conflict" : "Conflicts").font(.title2.bold())
            }
            .padding(.bottom, 34)
            .accessibilityElement(children: .combine)
        } content: {
            if rows?.isEmpty == true {
                ContentUnavailableView("No Conflicts", systemImage: "checkmark.circle").padding(.top, 60)
            }
            ForEach(rows ?? []) { row in
                VStack(alignment: .leading, spacing: 8) {
                    DexHeading(title: Text(row.title))
                    HStack(alignment: .top, spacing: 8) {
                        column("This Device", row.mine) { resolve(row, .local) }
                        column("Other", row.other) { resolve(row, .other) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if row.canKeepBoth { keep("Keep Both", color: .box(0.12), text: .ink) { resolve(row, .both) } }
                }
            }
        } actions: {}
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

    private func keep(_ title: String, color: Color, text: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(text)
                .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 44).background(color, in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
    }

    private func column(_ label: String, _ side: SyncConflictRow.Side, choose: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.subheadline.bold()).foregroundStyle(.secondary)
            if side.deleted { Label("Deleted", systemImage: "trash").font(.headline).foregroundStyle(.red) } else {
                Text(side.name).font(.title3.bold())
                ForEach(side.fields, id: \.key) { field in
                    VStack(alignment: .leading) {
                        Text(field.key).font(.caption).foregroundStyle(.secondary)
                        Text(field.value).font(.subheadline.weight(.semibold))
                    }
                }
            }
            Spacer(minLength: 0)
            keep(label == "Other" ? "Keep Other" : "Keep This Device", color: .yellow, text: .black, choose)
        }
        .padding(13).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.box(0.09), in: .rect(cornerRadius: 18))
    }
}
