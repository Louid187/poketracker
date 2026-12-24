import SwiftData
import SwiftUI

/// Every catch of one Pokémon in the shiny or normal collection, or in both (`mode` nil).
struct PokemonRecordsView: View {
    let entry: PokemonEntry
    let mode: CollectionMode?

    var body: some View {
        PokemonPageView(entry: entry, startShiny: mode?.isShiny)
    }
}

struct Badge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text).font(.caption.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.2), in: Capsule())
    }
}

/// View and edit one catch.
struct RecordDetailView: View {
    let record: CaughtRecord

    var body: some View {
        CatchPageView(record: record)
    }
}

/// Method choice for shinies added by hand; "None" only for chance finds.
struct MethodPicker: View {
    let game: Game
    @Binding var method: HuntMethod?
    /// Chance finds may have no method.
    var allowNone = true

    var body: some View {
        Picker("Method", selection: $method) {
            if allowNone { Text("None").tag(HuntMethod?.none) }
            ForEach(game.methods) { Text($0.name(in: game)).tag(HuntMethod?.some($0)) }
        }
    }
}

/// A whole number that starts empty instead of with a 0 to type behind.
struct CountField: View {
    var title = "Encounters"
    @Binding var value: Int

    var body: some View {
        TextField(title, value: Self.optional($value), format: .number, prompt: Text("0"))
            .keyboardType(.numberPad)
    }

    static func optional(_ value: Binding<Int>) -> Binding<Int?> {
        Binding(get: { value.wrappedValue == 0 ? nil : value.wrappedValue }, set: { value.wrappedValue = $0 ?? 0 })
    }
}

/// The hours and minutes of a time in seconds.
enum DurationField {
    static func hours(_ s: Binding<Double>) -> Binding<Int> {
        Binding(get: { Int(s.wrappedValue) / 3600 },
                set: { s.wrappedValue = Double(max($0, 0) * 3600 + (Int(s.wrappedValue) % 3600)) })
    }

    static func minutes(_ s: Binding<Double>) -> Binding<Int> {
        Binding(get: { (Int(s.wrappedValue) % 3600) / 60 },
                set: { s.wrappedValue = Double((Int(s.wrappedValue) / 3600) * 3600 + min(max($0, 0), 59) * 60) })
    }
}

/// Pick from every tag in use, or add a new one.
struct TagEditor: View {
    var types: [String] = ["normal"]
    @Binding var tags: [String]
    @Query private var allRecords: [CaughtRecord]
    @State private var newTag = ""

    var body: some View {
        let known = Tags.normalize(Tags.all(in: allRecords) + tags)
        let chosen = Set(tags.map { $0.lowercased() })
        ChoicePage(title: "Tags", types: types) {
            HStack(spacing: 8) {
                TextField("New Tag", text: $newTag, prompt: Text("New Tag")).textFieldStyle(.plain).labelsHidden()
                    .font(.headline).submitLabel(.done).onSubmit(add)
                    .padding(.horizontal, 14).frame(minHeight: 44).background(Color.box(0.13), in: .capsule)
                let empty = newTag.trimmingCharacters(in: .whitespaces).isEmpty
                Button(action: add) {
                    Text("Add").font(.headline).foregroundStyle(.black).padding(.horizontal, 18).frame(minHeight: 44).background(Color.chosen, in: .capsule)
                }
                .buttonStyle(OpenRowStyle()).disabled(empty).opacity(empty ? 0.4 : 1)
            }
            .padding(.vertical, 6)
            ForEach(known, id: \.self) { tag in
                let on = chosen.contains(tag.lowercased())
                ChoiceRow(on: on) {
                    tags = on ? tags.filter { $0.lowercased() != tag.lowercased() } : Tags.normalize(tags + [tag])
                } label: { Text(tag).font(.headline) }
            }
        }
    }

    private func add() {
        tags = Tags.normalize(tags + [newTag])
        newTag = ""
    }
}
