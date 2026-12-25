import SwiftData
import SwiftUI

/// The TMs of a save file, to tick off: a table or color tiles, by number or by place (user, 2026-12-24: ideas 4, 5 and 6).
struct MachinesView: View {
    enum Shown: String { case all, missing, have }
    let profileID: UUID
    @Query private var profiles: [GameProfile]
    @Environment(\.modelContext) private var context
    @AppStorage("machinesShown") private var shownRaw = Shown.all.rawValue
    @AppStorage("machinesTiles") private var tiles = false
    @AppStorage("machinesByPlace") private var byPlace = false
    @State private var search = ""
    @FocusState private var searching: Bool
    private let store = GameDataStore.shared

    var body: some View {
        if let profile = profiles.first(where: { $0.id == profileID }) {
            let data = store.items(profile.game)
            let names = data?.machineNames ?? []
            let have = profile.machines
            OpenPage(title: "TMs", types: profile.cover.flatMap(Pokedex.shared.entry)?.types ?? ["normal"], find: { searching = true }) {
                top(profile, done: names.count(where: have.contains), total: names.count)
            } content: {
                Color.clear.frame(height: 14)
                if let data {
                    controls
                    let shown = names.filter { self.shown($0, data, have) }
                    if shown.isEmpty {
                        ContentUnavailableView(search.isEmpty ? shownRaw == Shown.missing.rawValue ? "You Have Them All" : "No TMs Yet" : "No Results",
                                               systemImage: search.isEmpty ? "opticaldisc" : "magnifyingglass")
                    } else if byPlace {
                        ForEach(MachinePlace.groups(shown, data)) { place($0, data, profile, have) }
                    } else {
                        list(shown.map { (name: $0, detail: nil) }, data, profile, have)
                    }
                } else {
                    DownloadState(failed: store.failed.contains(GameDataStore.itemsPath(profile.game))) { await store.load(profile.game) }
                        .openRow()
                }
            } actions: { EmptyView() }
            .task { await store.load(profile.game) }
        }
    }

    private func top(_ profile: GameProfile, done: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            OpenChip { Label(profile.displayName, systemImage: "gamecontroller.fill") }
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    OpenTitle("TMs")
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(done)").font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit()).contentTransition(.numericText())
                        Text("of \(total)").font(.title3.bold()).opacity(0.75)
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 8)
                Image(systemName: "opticaldisc.fill").font(.system(size: 92)).opacity(0.8).accessibilityHidden(true)
            }
            OpenBar(share: Double(done) / Double(max(total, 1)), color: .primary, height: 10)
            FillSegments(options: [(id: Shown.all.rawValue, name: "All"), (id: Shown.missing.rawValue, name: "Missing"), (id: Shown.have.rawValue, name: "Got")],
                         shown: $shownRaw)
        }
        .padding(.bottom, 34)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            OpenSearch(prompt: "TM, move or place", text: $search, type: "dark", focus: $searching)
            Menu {
                Picker("Order", selection: $byPlace) {
                    Label("By Number", systemImage: "number").tag(false)
                    Label("By Place", systemImage: "map").tag(true)
                }
            } label: {
                RoundIcon(name: "arrow.up.arrow.down")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Order")
            TilesButton(tiles: $tiles)
        }
        .padding(.bottom, 10)
    }

    private func shown(_ name: String, _ data: ItemPlaces, _ have: Set<String>) -> Bool {
        switch Shown(rawValue: shownRaw) ?? .all {
        case .all: break
        case .missing: if have.contains(name) { return false }
        case .have: if !have.contains(name) { return false }
        }
        guard !search.isEmpty, let m = data.machines[name] else { return true }
        let move = Facts.shared.move(m.m)
        return ([name, move?.name ?? "", move?.english ?? ""] + m.places + m.places.map { Terms.place($0) }).contains { $0.matchesSearch(search) }
    }

    @ViewBuilder private func list(_ rows: [MachinePlace.Row], _ data: ItemPlaces, _ profile: GameProfile, _ have: Set<String>) -> some View {
        if tiles {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3), spacing: 8) {
                ForEach(rows, id: \.name) { tile($0, data, profile, have.contains($0.name)) }
            }
        } else {
            ForEach(rows, id: \.name) { row($0, data, profile, have.contains($0.name)) }
        }
    }

    private func place(_ p: MachinePlace, _ data: ItemPlaces, _ profile: GameProfile, _ have: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: p.isShop ? "cart.fill" : "mappin.circle.fill").foregroundStyle(p.isShop ? Color.gold : .green)
                Text(Terms.place(p.name)).font(.title3.bold()).lineLimit(2).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text(shownRaw == Shown.all.rawValue ? "\(p.rows.count { have.contains($0.name) }) / \(p.rows.count)" : "\(p.rows.count)")
                    .font(.headline.monospacedDigit()).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            list(p.rows, data, profile, have)
        }
        .padding(12)
        .background(Color.box(0.07), in: .rect(cornerRadius: 18))
        .padding(.bottom, 8)
    }

    @ViewBuilder private func row(_ r: MachinePlace.Row, _ data: ItemPlaces, _ profile: GameProfile, _ ticked: Bool) -> some View {
        if let machine = data.machines[r.name], let move = Facts.shared.move(machine.m, in: profile.game) {
            HStack(spacing: 4) {
                PaneLink(value: FactRoute.move(move.id, profile.game)) {
                    HStack(spacing: 10) {
                        Capsule().fill(PokemonType.color(move.type)).frame(width: 5).frame(minHeight: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(r.name).monospacedDigit().foregroundStyle(.secondary)
                                Text(move.name)
                            }
                            .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                            if let text = r.detail ?? (byPlace ? nil : MachinePlace.text(machine)), !text.isEmpty {
                                Text(text).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                            }
                        }
                        Spacer(minLength: 4)
                        if let price = Prices.shared.label(machine: r.name, in: profile.game) {
                            Text(price).font(.subheadline.bold().monospacedDigit()).foregroundStyle(Color.gold)
                                .multilineTextAlignment(.trailing).lineLimit(2).frame(maxWidth: 110, alignment: .trailing)
                        }
                    }
                    .opacity(ticked ? 0.55 : 1)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(OpenRowStyle())
                tick(r.name, profile, ticked)
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder private func tile(_ r: MachinePlace.Row, _ data: ItemPlaces, _ profile: GameProfile, _ ticked: Bool) -> some View {
        if let machine = data.machines[r.name], let move = Facts.shared.move(machine.m, in: profile.game) {
            PaneLink(value: FactRoute.move(move.id, profile.game)) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(MachinePlace.number(r.name)).font(.title2.bold().monospacedDigit()).frame(height: 28)
                    Text(move.name).font(.subheadline.bold()).frame(height: 20)
                    Text(Prices.shared.label(machine: r.name, in: profile.game) ?? r.detail ?? machine.places.first.map { Terms.place(MachinePlace.split($0).place) } ?? "")
                        .font(.caption).opacity(0.85).frame(height: 16)
                }
                .lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(Color.ink.opacity(ticked ? 1 : 0.8))
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    ZStack {
                        TypeShade.tile(move.type)
                        CornerFill(.black.opacity(0.18))
                    }
                    .opacity(ticked ? 1 : 0.4)
                }
                .clipShape(.rect(cornerRadius: 14))
            }
            .buttonStyle(OpenRowStyle())
            .overlay(alignment: .topTrailing) { tick(r.name, profile, ticked, plain: true) }
        }
    }

    private func tick(_ name: String, _ profile: GameProfile, _ ticked: Bool, plain: Bool = false) -> some View {
        Button {
            withAnimation(.snappy) {
                if ticked { profile.machines.remove(name) } else { profile.machines.insert(name) }
            }
            try? context.save()
        } label: {
            Image(systemName: ticked ? "checkmark.circle.fill" : "circle").font(plain ? .title3 : .title)
                .foregroundStyle(ticked ? AnyShapeStyle(plain ? Color.ink : .green) : AnyShapeStyle(Color.ink.opacity(0.5)))
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: ticked)
        .accessibilityLabel(name)
        .accessibilityValue(ticked ? "have it" : "missing")
    }
}

/// A place with its TMs, those with the most first.
struct MachinePlace: Identifiable {
    /// The detail is what the data says beyond the place, such as "Chuck".
    typealias Row = (name: String, detail: String?)
    let name: String
    let isShop: Bool
    let rows: [Row]
    var id: String { name }

    static func groups(_ names: [String], _ data: ItemPlaces) -> [MachinePlace] {
        var order: [String] = [], rows: [String: [Row]] = [:], shops = Set<String>()
        for n in names {
            guard let m = data.machines[n] else { continue }
            func add(_ text: String, shop: Bool) {
                let (place, detail, priced) = split(text)
                if rows[place] == nil { order.append(place) }
                if shop || priced { shops.insert(place) }
                if rows[place]?.contains(where: { $0.name == n }) != true { rows[place, default: []].append((n, detail)) }
            }
            // Every TM of Scarlet and Violet can be made; that only says something where there is no other way.
            let made = (m.s ?? []).filter { $0.hasPrefix("Craft") }, sold = (m.s ?? []).filter { !$0.hasPrefix("Craft") }
            for p in m.l ?? [] { add(p, shop: false) }
            for p in sold { add(p, shop: true) }
            if (m.l ?? []).isEmpty && sold.isEmpty && !made.isEmpty { add("TM Machine", shop: true) }
        }
        return order.enumerated().sorted { a, b in
            let x = rows[a.element]!.count, y = rows[b.element]!.count
            return x == y ? a.offset < b.offset : x > y
        }.map { MachinePlace(name: $0.element, isShop: shops.contains($0.element), rows: rows[$0.element]!) }
    }

    /// "Cianwood City (Chuck)" → the city and Chuck. A price in the brackets stands on its own already.
    static func split(_ text: String) -> (place: String, detail: String?, priced: Bool) {
        guard text.hasSuffix(")"), let open = text.firstIndex(of: "(") else { return (text, nil, false) }
        let place = text[..<open].trimmingCharacters(in: .whitespaces)
        let inside = String(text[text.index(after: open)...].dropLast())
        guard !place.isEmpty else { return (text, nil, false) }
        let price = inside.wholeMatch(of: /[\d,.]+( ?(₽|B\.?P\.?|Coins|Poké Coupons|Watts|W))?/) != nil
        return (place, price ? nil : inside, price)
    }

    /// Every place in one line, without the prices.
    static func text(_ m: ItemPlaces.Machine) -> String {
        m.places.map { let p = split($0); return Terms.place(p.priced ? p.place : $0) }.joined(separator: " · ")
    }

    /// "TM05" → "05"; "HM01" stays, so it isn't taken for a TM.
    static func number(_ name: String) -> String { name.hasPrefix("TM") ? String(name.dropFirst(2)) : name }
}
