import SwiftData
import SwiftUI

extension CompletionGoal {
    /// Yellow like everything shiny, or green.
    var color: Color { shiny ? .yellow : .green }
    var pageTypes: [String] { shiny ? StatsLook.types : StatsLook.calendar }

    /// The Pokémon that stand for it: those that are there, then the next ones.
    static func faces(_ items: [Item], _ count: Int) -> [Item] {
        let shown = items.filter { $0.sprite != nil }
        return Array((shown.filter(\.done).suffix(count) + shown.filter { !$0.done }).prefix(count))
    }
}

/// Pins a goal to the Stats screen.
private struct PinButton: View {
    let goal: CompletionGoal
    var small = false
    @AppStorage(CompletionGoal.pinsKey) private var pinsRaw = ""

    var body: some View {
        let pinned = CompletionGoal.pins(pinsRaw).contains(goal.id)
        Button { withAnimation(.snappy) { pinsRaw = CompletionGoal.toggling(goal.id, in: pinsRaw) } } label: {
            Image(systemName: pinned ? "pin.fill" : "pin").font(small ? .footnote.bold() : .headline)
                .foregroundStyle(Color.ink.opacity(pinned ? 1 : 0.7))
                .frame(width: small ? 34 : 44, height: small ? 34 : 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(pinned ? "Unpin \(goal.title)" : "Pin \(goal.title)")
    }
}

/// A goal as a card with its bar and three of its Pokémon.
struct GoalCard: View {
    let goal: CompletionGoal
    let records: [CaughtRecord]
    /// On the Stats screen both collections stand together.
    var showsKind = false

    var body: some View {
        let items = goal.items(records), done = items.count(where: \.done), faces = CompletionGoal.faces(items, 3)
        PaneLink(value: goal) {
            VStack(spacing: 7) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 5) {
                            Text(goal.title).font(.headline)
                            if showsKind && goal.shiny { Image(systemName: "sparkles").font(.caption).foregroundStyle(Color.gold).accessibilityLabel("Shiny") }
                            if done == items.count { Image(systemName: "checkmark.seal.fill").foregroundStyle(goal.color) }
                        }
                        Text("\(Format.number(done)) / \(Format.number(items.count))").font(.title3.bold().monospacedDigit())
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: -12) {
                        ForEach(faces) { SpriteView(id: $0.sprite ?? 0, shiny: goal.shiny).frame(width: 50, height: 46).opacity($0.done ? 1 : 0.4) }
                    }
                    Color.clear.frame(width: 34, height: 1)
                }
                OpenBar(share: Double(done) / Double(max(items.count, 1)), color: goal.color)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 13).padding(.vertical, 9)
            .background { TypeFill(pokemonID: faces.first?.sprite ?? 0) }
            .clipShape(.rect(cornerRadius: 16))
            .contentShape(.rect(cornerRadius: 16))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(OpenRowStyle())
        // On top of the link, not in it.
        .overlay(alignment: .topTrailing) { PinButton(goal: goal).padding(.top, 9).padding(.trailing, 2) }
    }
}

/// A goal as a tile with a ring.
private struct GoalRing: View {
    let goal: CompletionGoal
    let records: [CaughtRecord]

    var body: some View {
        let items = goal.items(records), done = items.count(where: \.done), face = CompletionGoal.faces(items, 1).first
        PaneLink(value: goal) {
            VStack(spacing: 4) {
                ZStack {
                    Circle().stroke(Color.track(0.18), lineWidth: 7)
                    Circle().trim(from: 0, to: Double(done) / Double(max(items.count, 1)))
                        .stroke(goal.color, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
                    if let id = face?.sprite { SpriteView(id: id, shiny: goal.shiny).padding(9).opacity(face?.done == true ? 1 : 0.4) }
                }
                .frame(width: 74, height: 74).padding(.top, 4)
                Text(goal.title.replacingOccurrences(of: "Living Dex, ", with: "")).font(.caption.bold())
                Text("\(Format.number(done)) / \(Format.number(items.count))").font(.subheadline.bold().monospacedDigit())
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(Color.ink)
            .padding(8).frame(maxWidth: .infinity)
            .background { TypeFill(pokemonID: face?.sprite ?? 0) }
            .clipShape(.rect(cornerRadius: 16))
            .contentShape(.rect(cornerRadius: 16))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(OpenRowStyle())
        .overlay(alignment: .topTrailing) { PinButton(goal: goal, small: true) }
    }
}

/// The count of a goal on the colors, with a bar or its types.
private struct GoalTop: View {
    let goal: CompletionGoal
    let items: [CompletionGoal.Item]

    var body: some View {
        let done = items.count(where: \.done)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: goal.symbol)
                Text(goal.title)
                if done == items.count { Image(systemName: "checkmark.seal.fill") }
            }
            .font(.headline)
            Text("\(Format.number(done)) / \(Format.number(items.count))").font(.system(size: 60, weight: .black).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
            if case .types = goal.kind {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 9), spacing: 5) {
                    ForEach(items) { i in
                        Capsule().fill(PokemonType.color(i.type ?? "normal")).overlay { Capsule().strokeBorder(Color.dim(0.5), lineWidth: 1) }
                            .frame(height: 14).opacity(i.done ? 1 : 0.22)
                    }
                }
                .accessibilityHidden(true)
            } else {
                Capsule().fill(Color.dim(0.18)).frame(height: 10)
                    .overlay { GeometryReader { g in Capsule().fill(.black).frame(width: done > 0 ? max(10, g.size.width * Double(done) / Double(max(items.count, 1))) : 0) } }
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Every goal, for the shiny or the normal collection (0.8.9).
struct GoalsView: View {
    @Query private var records: [CaughtRecord]
    @AppStorage("goalsMode") private var modeRaw = CollectionMode.shiny.rawValue
    @AppStorage("goalsTiles") private var tiles = false
    @AppStorage(CompletionGoal.pinsKey) private var pinsRaw = ""

    var body: some View {
        let shiny = modeRaw == CollectionMode.shiny.rawValue
        let all = CompletionGoal.all(shiny: shiny), pins = CompletionGoal.pins(pinsRaw)
        let pinned = pins.compactMap { id in all.first { $0.id == id } }
        let first = tiles ? nil : pinned.first
        OpenPage(title: "Goals", types: shiny ? StatsLook.types : StatsLook.calendar) {
            Group {
                if let first {
                    PaneLink(value: first) { GoalTop(goal: first, items: first.items(records)) }.buttonStyle(OpenRowStyle())
                } else {
                    OpenTitle("Goals")
                }
            }
            .padding(.bottom, 34)
        } content: {
            HStack(spacing: 8) {
                OpenSegments(options: CollectionMode.allCases.map { (id: $0.rawValue, name: $0.name) }, shown: $modeRaw)
                TilesButton(tiles: $tiles)
            }
            .padding(.top, 12).padding(.bottom, 10)
            if tiles {
                if !pinned.isEmpty {
                    DexHeading(title: Text("Pinned"))
                    rings(pinned)
                }
                DexHeading(title: Text("All Goals"))
                rings(all.filter { !pins.contains($0.id) })
            } else {
                VStack(spacing: 8) { ForEach(all) { GoalCard(goal: $0, records: records) } }
            }
        } actions: {}
    }

    private func rings(_ goals: [CompletionGoal]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(goals) { GoalRing(goal: $0, records: records) }
        }
        .padding(.bottom, 8)
    }
}

/// What a goal still needs, then what is there.
struct GoalView: View {
    let goal: CompletionGoal
    @Query private var records: [CaughtRecord]
    @AppStorage(CompletionGoal.pinsKey) private var pinsRaw = ""

    var body: some View {
        let items = goal.items(records)
        let pinned = CompletionGoal.pins(pinsRaw).contains(goal.id)
        OpenPage(title: goal.title, types: goal.pageTypes) {
            GoalTop(goal: goal, items: items).padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 6)
            group("Missing", items.filter { !$0.done })
            group("Done", items.filter(\.done))
        } actions: {
            Button(pinned ? "Unpin" : "Pin", systemImage: pinned ? "pin.fill" : "pin") { pinsRaw = CompletionGoal.toggling(goal.id, in: pinsRaw) }
        }
        .modifier(QuickActionHost())
    }

    @ViewBuilder private func group(_ title: String, _ items: [CompletionGoal.Item]) -> some View {
        if !items.isEmpty {
            DexHeading(title: Text(title), count: items.count)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(items) { item in
                    if let id = item.sprite, let entry = Pokedex.shared.entry(id) {
                        PaneLink(value: entry) { cell(item) }.buttonStyle(OpenRowStyle()).quickMenu(id)
                    } else {
                        cell(item)
                    }
                }
            }
            .padding(.bottom, 8)
        }
    }

    private func cell(_ item: CompletionGoal.Item) -> some View {
        VStack(spacing: 2) {
            if let id = item.sprite {
                SpriteView(id: id, shiny: goal.shiny).frame(height: 52).opacity(item.done ? 1 : 0.4)
            } else {
                Image(systemName: "questionmark").font(.title2).opacity(0.5).frame(height: 52)
            }
            Text(item.name).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.65)
        }
        .foregroundStyle(Color.ink.opacity(item.done ? 1 : 0.75))
        .padding(5).frame(maxWidth: .infinity)
        .background {
            Group { if let type = item.type { ColorFill(color: TypeShade.tile(type)) } else { TypeFill(pokemonID: item.sprite ?? 0) } }
                .opacity(item.done ? 1 : 0.3)
        }
        .clipShape(.rect(cornerRadius: 13))
        .shinyBorder(item.done && goal.shiny, radius: 13)
        .contentShape(.rect(cornerRadius: 13))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.name)
        .accessibilityValue(item.done ? "Done" : "Missing")
    }
}
