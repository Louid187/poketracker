import SwiftData
import SwiftUI

/// Tera type, size, marks, ribbons, place and trainer of a catch on one page (user, 2026-12-24: idea 8).
struct CollectorView: View {
    @Binding var details: CollectorDetails
    let scope: CollectorScope
    let profileID: UUID?
    let pokemonID: Int?
    var shiny = false
    @Query private var profiles: [GameProfile]
    /// Fields asked for or filled when the page opened, so one never vanishes while typing.
    @State private var kept: Set<CollectorDetails.Field>
    @FocusState private var typing: CollectorDetails.Field?

    init(details: Binding<CollectorDetails>, scope: CollectorScope, profileID: UUID?, pokemonID: Int?, shiny: Bool = false) {
        _details = details
        self.scope = scope
        self.profileID = profileID
        self.pokemonID = pokemonID
        self.shiny = shiny
        _kept = State(initialValue: details.wrappedValue.filled)
    }

    private var types: [String] { pokemonID.flatMap(Pokedex.shared.entry)?.types ?? ["normal"] }
    private func has(_ field: CollectorDetails.Field) -> Bool { scope.has(field) || kept.contains(field) || details.isFilled(field) }

    var body: some View {
        OpenPage(title: "Collector Details", types: types) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    if let pokemonID { Text(Pokedex.shared.name(pokemonID)).font(.headline).opacity(0.75) }
                    OpenTitle("Collector Details")
                    OpenChip { scope.game.nameText }
                }
                Spacer(minLength: 8)
                if let pokemonID { SpriteView(id: pokemonID, shiny: shiny).frame(width: 118, height: 104) }
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 10)
            if has(.teraType) {
                DexHeading(title: Text("Tera Type"))
                TypeGrid(all: CollectorDetails.teraTypes, isOn: { $0 == details.teraType }) { t in
                    withAnimation(.snappy) { details.teraType = details.teraType == t ? nil : t }
                }
            }
            if has(.size) {
                DexHeading(title: Text("Size"))
                // One from before it changed games stays visible.
                SizeButtons(sizes: CollectorDetails.sizes.filter { scope.sizes().contains($0) || $0 == details.size }, isOn: { $0 == details.size }) { s in
                    withAnimation(.snappy) { details.size = details.size == s ? nil : s }
                }
            }
            if has(.alpha) { OpenToggle("Alpha", isOn: $details.isAlpha).padding(.top, 14) }
            if has(.marks) {
                DexHeading(title: Text("Marks"))
                chips("Add Mark", details.marks, Ribbons.shared.markName, remove: { details.markSet.remove($0) }) {
                    MultiChoicePage(title: "Marks", types: types, selection: $details.markSet,
                                    groups: [("", options(scope.marks().map { ($0.id, $0.name) }, details.marks, Ribbons.shared.markName))], searchable: true)
                }
            }
            if details.ribbons != nil {
                DexHeading(title: Text("Ribbons"))
                chips("Add Ribbon", details.ribbons, Ribbons.shared.ribbonName, remove: { details.ribbonSet.remove($0) }) { ribbons }
            }
            DexHeading(title: Text("More"))
            more
        } actions: { EmptyView() }
        .keyboardDismissable()
    }

    /// What was chosen, and a chip to choose more.
    private func chips(_ add: String, _ ids: [String]?, _ name: @escaping (String) -> String, remove: @escaping (String) -> Void,
                       @ViewBuilder page: @escaping () -> some View) -> some View {
        WrapLayout(spacing: 8) {
            ForEach(ids ?? [], id: \.self) { id in ChosenChip(name(id)) { remove(id) } }
            NavigationLink { page() } label: { PlusChip(add) }.buttonStyle(OpenRowStyle())
        }
    }

    private var ribbons: some View {
        let all = options(scope.ribbons().map { ($0.id, $0.name) }, details.ribbons, Ribbons.shared.ribbonName)
        let generation = Dictionary(Ribbons.shared.ribbons.map { ($0.id, $0.generation) }, uniquingKeysWith: { a, _ in a })
        return MultiChoicePage(title: "Ribbons", types: types, selection: $details.ribbonSet,
                               groups: Dictionary(grouping: all) { generation[$0.id] ?? 0 }.sorted { $0.key > $1.key }
                                   .map { ($0.key == 0 ? "Other" : "Generation \($0.key)", $0.value) },
                               searchable: true)
    }

    /// The trainer only where it differs from the save file's, which shows behind the empty fields.
    @ViewBuilder private var more: some View {
        let trainer = profiles.first { $0.id == profileID }?.trainer ?? TrainerInfo()
        OpenFact(title: "OT") {
            TextField("OT", text: text($details.trainer), prompt: Text(trainer.name ?? "–")).autocorrectionDisabled().openField(width: 190)
        }
        OpenFact(title: "ID No.") {
            TextField("ID No.", text: Binding(get: { details.trainerID ?? "" }, set: { details.trainerID = TrainerInfo.cleanID($0) }), prompt: Text(trainer.id ?? "–"))
                .keyboardType(.numberPad).openField(width: 190)
        }
        if details.language != nil || kept.contains(.language) {
            OpenFact(title: "Language") {
                Picker("Language", selection: $details.language) {
                    Text(trainer.language.map(TrainerInfo.languageName) ?? "None").tag(String?.none)
                    ForEach(TrainerInfo.languages, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                }
                .labelsHidden()
            }
        }
        if details.place != nil || kept.contains(.place) {
            OpenFact(title: "Place") { TextField("Place", text: text($details.place), prompt: Text("–")).focused($typing, equals: .place).openField(width: 190) }
        }
        WrapLayout(spacing: 8) {
            if details.place == nil && !kept.contains(.place) {
                Button { withAnimation(.snappy) { _ = kept.insert(.place) }; typing = .place } label: { PlusChip("Place") }
            }
            if details.ribbons == nil && scope.has(.ribbons) { NavigationLink { ribbons } label: { PlusChip("Ribbons") } }
            if details.language == nil && !kept.contains(.language) {
                Button { withAnimation(.snappy) { _ = kept.insert(.language) } } label: { PlusChip("Language") }
            }
        }
        .buttonStyle(OpenRowStyle())
        .padding(.top, 8)
    }

    private func text(_ value: Binding<String?>) -> Binding<String> {
        Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0.isEmpty ? nil : $0 })
    }

    /// The choices, with chosen ones the game doesn't have.
    private func options(_ list: [(id: String, name: String)], _ chosen: [String]?, _ name: (String) -> String) -> [(id: String, name: String)] {
        list + (chosen ?? []).filter { id in !list.contains { $0.id == id } }.map { ($0, name($0)) }
    }
}

/// Sizes as buttons, with a dot that grows.
struct SizeButtons: View {
    let sizes: [String]
    let isOn: (String) -> Bool
    let choose: (String) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(sizes, id: \.self) { s in
                let on = isOn(s), step = CollectorDetails.sizes.firstIndex(of: s) ?? 4
                Button { choose(s) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "circle.fill").font(.system(size: 6 + CGFloat(step) * 2.4)).frame(height: 28)
                        Text(s).font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .foregroundStyle(on ? .black : Color.ink)
                    .background(on ? Color.chosen : .box(0.1), in: .rect(cornerRadius: 10))
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(s)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
