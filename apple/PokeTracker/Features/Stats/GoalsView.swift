import SwiftData
import SwiftUI

/// A goal with its progress bar.
struct GoalRow: View {
    let goal: CompletionGoal
    let records: [CaughtRecord]
    /// On the Stats screen both collections stand together.
    var showsKind = false

    var body: some View {
        let items = goal.items(records), done = items.count(where: \.done)
        HStack(spacing: 12) {
            Image(systemName: goal.symbol).font(.title3).foregroundStyle(goal.shiny ? .yellow : .green).frame(width: 30)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(goal.title)
                    if showsKind && goal.shiny { Image(systemName: "sparkles").font(.caption).foregroundStyle(.yellow).accessibilityLabel("Shiny") }
                    Spacer()
                    if done == items.count {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(goal.shiny ? .yellow : .green)
                    }
                    Text("\(done) / \(items.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(done), total: Double(max(items.count, 1))).tint(goal.shiny ? .yellow : .green)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Every goal, for the shiny or the normal collection (0.8.9).
struct GoalsView: View {
    @Query private var records: [CaughtRecord]
    @AppStorage("goalsMode") private var modeRaw = CollectionMode.shiny.rawValue
    @AppStorage(CompletionGoal.pinsKey) private var pinsRaw = ""

    var body: some View {
        let pins = Set(CompletionGoal.pins(pinsRaw))
        List {
            Section {
                Picker("Collection", selection: $modeRaw) {
                    ForEach(CollectionMode.allCases) { Text($0.name).tag($0.rawValue) }
                }
                .segmented()
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                ForEach(CompletionGoal.all(shiny: modeRaw == CollectionMode.shiny.rawValue)) { goal in
                    let pinned = pins.contains(goal.id)
                    HStack(spacing: 8) {
                        PaneLink(value: goal) { GoalRow(goal: goal, records: records) }
                        Button { pinsRaw = CompletionGoal.toggling(goal.id, in: pinsRaw) } label: {
                            Image(systemName: pinned ? "pin.fill" : "pin").frame(width: 32, height: 32).contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(pinned ? "Unpin \(goal.title)" : "Pin \(goal.title)")
                    }
                }
            }
        }
        .themed()
        .pageTitle("Goals")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// What a goal still needs, then what is there.
struct GoalView: View {
    let goal: CompletionGoal
    @Query private var records: [CaughtRecord]
    @AppStorage(CompletionGoal.pinsKey) private var pinsRaw = ""
    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    var body: some View {
        let items = goal.items(records)
        let missing = items.filter { !$0.done }, done = items.filter(\.done)
        let pinned = CompletionGoal.pins(pinsRaw).contains(goal.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GoalRow(goal: goal, records: records).padding(.vertical)
                group("Missing", missing)
                group("Done", done)
            }
            .padding(.horizontal)
            .padding(.bottom)
        }
        .themed()
        .pageTitle(goal.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { pinsRaw = CompletionGoal.toggling(goal.id, in: pinsRaw) } label: {
                    Label(pinned ? "Unpin" : "Pin", systemImage: pinned ? "pin.fill" : "pin")
                }
            }
        }
        .modifier(QuickActionHost())
    }

    @ViewBuilder private func group(_ title: String, _ items: [CompletionGoal.Item]) -> some View {
        if !items.isEmpty {
            Text("\(title) (\(items.count))").font(.headline)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(items) { item in
                    if let id = item.sprite, let entry = Pokedex.shared.entry(id) {
                        PaneLink(value: entry) { cell(item) }.buttonStyle(.plain).quickMenu(id)
                    } else {
                        cell(item)
                    }
                }
            }
        }
    }

    private func cell(_ item: CompletionGoal.Item) -> some View {
        VStack(spacing: 4) {
            if let id = item.sprite {
                SpriteView(id: id, shiny: goal.shiny, dimmed: !item.done).frame(width: 56, height: 56)
            } else {
                Image(systemName: "questionmark").font(.title2).foregroundStyle(.tertiary).frame(width: 56, height: 56)
            }
            if let type = item.type {
                TypeBadge(type: type)
            } else {
                Text(item.name).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .background(item.done ? AnyShapeStyle((goal.shiny ? Color.yellow : .green).opacity(0.15)) : AnyShapeStyle(.fill.quaternary),
                    in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.name)
        .accessibilityValue(item.done ? "Done" : "Missing")
    }
}
