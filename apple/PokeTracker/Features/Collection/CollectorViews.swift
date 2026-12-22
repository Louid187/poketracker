import SwiftData
import SwiftUI

/// The row in the forms that opens the collector details.
struct CollectorLink: View {
    @Binding var details: CollectorDetails
    let scope: CollectorScope
    let profileID: UUID?

    var body: some View {
        NavigationLink {
            CollectorView(details: $details, scope: scope, profileID: profileID)
        } label: {
            LabeledContent("Collector Details", value: details.summary)
        }
    }
}

/// Marks, Tera type, size and place; ribbons and the trainer behind More.
struct CollectorView: View {
    @Binding var details: CollectorDetails
    let scope: CollectorScope
    let profileID: UUID?
    @Query private var profiles: [GameProfile]
    @State private var more = false
    /// Filled when the page opened, so a field never vanishes while typing.
    @State private var kept: Set<CollectorDetails.Field>

    init(details: Binding<CollectorDetails>, scope: CollectorScope, profileID: UUID?) {
        _details = details
        self.scope = scope
        self.profileID = profileID
        _kept = State(initialValue: details.wrappedValue.filled)
    }

    var body: some View {
        let shown = CollectorDetails.Field.allCases.filter { scope.has($0) || kept.contains($0) || details.isFilled($0) }
        Form {
            Section {
                ForEach(shown.filter { !$0.isAdvanced }, id: \.self) { row($0) }
            }
            Section {
                ForEach(shown.filter { $0.isAdvanced && (more || kept.contains($0)) }, id: \.self) { row($0) }
                Button(more ? "Less" : "More", systemImage: more ? "chevron.up" : "chevron.down") {
                    kept = details.filled
                    withAnimation { more.toggle() }
                }
            }
        }
        .keyboardDismissable()
        .themed()
        .pageTitle("Collector Details")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func row(_ field: CollectorDetails.Field) -> some View {
        let trainer = profiles.first { $0.id == profileID }?.trainer ?? TrainerInfo()
        switch field {
        case .marks:
            MultiSelectLink(title: "Marks", selection: $details.markSet,
                            groups: [("", options(scope.marks().map { ($0.id, $0.name) }, details.marks, Ribbons.shared.markName))],
                            matchAll: true, searchable: true)
        case .teraType:
            Picker("Tera Type", selection: $details.teraType) {
                Text("None").tag(String?.none)
                ForEach(CollectorDetails.teraTypes, id: \.self) { Text(PokemonType.name($0)).tag(Optional($0)) }
            }
        case .size:
            Picker("Size", selection: $details.size) {
                Text("None").tag(String?.none)
                // One from before it changed games stays visible.
                ForEach(CollectorDetails.sizes.filter { scope.sizes().contains($0) || $0 == details.size }, id: \.self) { Text($0).tag(Optional($0)) }
            }
        case .alpha: Toggle("Alpha", isOn: $details.isAlpha)
        case .place: text("Place", $details.place)
        case .ribbons:
            let all = options(scope.ribbons().map { ($0.id, $0.name) }, details.ribbons, Ribbons.shared.ribbonName)
            let generation = Dictionary(Ribbons.shared.ribbons.map { ($0.id, $0.generation) }, uniquingKeysWith: { a, _ in a })
            MultiSelectLink(title: "Ribbons", selection: $details.ribbonSet,
                            groups: Dictionary(grouping: all) { generation[$0.0] ?? 0 }.sorted { $0.key > $1.key }
                                .map { ($0.key == 0 ? "Other" : "Generation \($0.key)", $0.value) },
                            matchAll: true, searchable: true)
        case .trainer: TrainerRows.name($details.trainer, prompt: trainer.name)
        case .trainerID: TrainerRows.number($details.trainerID, prompt: trainer.id)
        case .language: TrainerRows.language($details.language, none: trainer.language.map(TrainerInfo.languageName) ?? "None")
        }
    }

    private func text(_ title: String, _ value: Binding<String?>) -> some View {
        LabeledContent(title) {
            TextField(title, text: Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0.isEmpty ? nil : $0 }), prompt: Text("–"))
                .multilineTextAlignment(.trailing)
                .labelsHidden()
        }
    }

    /// The choices, with chosen ones the game doesn't have.
    private func options(_ list: [(String, String)], _ chosen: [String]?, _ name: (String) -> String) -> [(String, String)] {
        list + (chosen ?? []).filter { id in !list.contains { $0.0 == id } }.map { ($0, name($0)) }
    }
}

/// OT, ID and language, for a save file and for a catch that differs from it.
enum TrainerRows {
    static func name(_ value: Binding<String?>, prompt: String? = nil) -> some View {
        LabeledContent("OT") {
            TextField("OT", text: Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0.isEmpty ? nil : $0 }),
                      prompt: Text(prompt ?? "–"))
                .autocorrectionDisabled()
                .multilineTextAlignment(.trailing)
                .labelsHidden()
        }
    }

    static func number(_ value: Binding<String?>, prompt: String? = nil) -> some View {
        LabeledContent("ID No.") {
            TextField("ID No.", text: Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = TrainerInfo.cleanID($0) }),
                      prompt: Text(prompt ?? "–"))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .labelsHidden()
                .monospacedDigit()
        }
    }

    static func language(_ value: Binding<String?>, none: String = "None") -> some View {
        Picker("Language", selection: value) {
            Text(none).tag(String?.none)
            ForEach(TrainerInfo.languages, id: \.id) { Text($0.name).tag(Optional($0.id)) }
        }
    }
}

struct TrainerSection: View {
    @Binding var trainer: TrainerInfo

    var body: some View {
        Section("Trainer") {
            TrainerRows.name($trainer.name)
            TrainerRows.number($trainer.id)
            TrainerRows.language($trainer.language)
        }
    }
}
