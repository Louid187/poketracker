import SwiftUI

/// Forms that only look different (Unown's letters, Vivillon's patterns), and Pokémon whose females look different
/// (shared/data/forms.json, built by tools/build_forms.py; 0.8.9). A catch stores the form's id beside its Pokémon.
///
/// On screen each of them can be a slot of its own. A slot's id is the Pokémon's id plus a multiple of `step`; the first form
/// and the male keep the Pokémon's id. Slot ids are never saved: `pick` turns them back.
final class FormList {
    static let shared = FormList()
    static let step = 1_000_000

    struct Form: Decodable, Hashable, Identifiable {
        let id: String
        let name: String
        /// The first generation that has it, if later than the Pokémon's own.
        let gen: Int?
        /// Its sprite file per style; nil = the Pokémon's own sprite.
        let home: String?
        let pixel: String?
    }

    struct Pick: Equatable {
        let pokemonID: Int
        var form: String?
        var gender: Gender?
    }

    private struct File: Decodable {
        let forms: [String: [Form]]
        let genders: [Int]
    }

    let forms: [Int: [Form]]
    /// Pokémon whose females look different.
    let genders: Set<Int>

    init(data: Data? = DataFiles.url("forms").flatMap { try? Data(contentsOf: $0) }) {
        let file = data.flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        forms = Dictionary(uniqueKeysWithValues: (file?.forms ?? [:]).compactMap { k, v in Int(k).map { ($0, v) } })
        genders = Set(file?.genders ?? [])
    }

    static func isExtra(_ slot: Int) -> Bool { slot >= step }
    static func source(_ slot: Int) -> Int { slot % step }

    func forms(of pokemonID: Int?) -> [Form] { pokemonID.flatMap { forms[$0] } ?? [] }
    func form(_ id: String?, of pokemonID: Int) -> Form? { id.flatMap { id in forms(of: pokemonID).first { $0.id == id } } }

    /// The slot of a Pokémon in this form or gender. Not known = the first one.
    func slot(_ pokemonID: Int, form: String?, gender: Gender?, forms useForms: Bool = true, genders useGenders: Bool = true) -> Int {
        if useForms, let form, let i = forms(of: pokemonID).firstIndex(where: { $0.id == form }) { return i * Self.step + pokemonID }
        if useGenders, gender == .female, genders.contains(pokemonID) { return Self.step + pokemonID }
        return pokemonID
    }

    /// What a slot stands for.
    func pick(_ slot: Int) -> Pick {
        let id = Self.source(slot), i = slot / Self.step
        guard i > 0 else { return Pick(pokemonID: id) }
        let list = forms(of: id)
        return list.indices.contains(i) ? Pick(pokemonID: id, form: list[i].id) : Pick(pokemonID: id, gender: .female)
    }

    /// The slots a Pokémon has beside its own.
    func extras(of e: PokemonEntry, forms useForms: Bool = true, genders useGenders: Bool = true, generation: Int = .max) -> [PokemonEntry] {
        if useForms {
            let list = forms(of: e.id)
            if !list.isEmpty {
                return list.indices.dropFirst().filter { list[$0].gen ?? 0 <= generation }.compactMap { entry($0 * Self.step + e.id, of: e) }
            }
        }
        // Males and females look the same before Generation 4.
        if useGenders, generation >= 4, genders.contains(e.id) { return [entry(Self.step + e.id, of: e)].compactMap { $0 } }
        return []
    }

    func entry(_ slot: Int, of e: PokemonEntry) -> PokemonEntry? {
        let pick = pick(slot)
        let form = form(pick.form, of: e.id)
        guard form != nil || (pick.gender == .female && genders.contains(e.id)) else { return nil }
        // Arceus and Silvally have the type they are named after.
        let types = form != nil && [493, 773].contains(e.id) ? [form!.id] : e.types
        let name = form?.name.replacingOccurrences(of: "Type: ", with: "") ?? "Female"
        return PokemonEntry(id: slot, dex: e.dex, name: e.name, form: [e.form.map(PokemonEntry.shortForm), name].compactMap { $0 }.joined(separator: ", "),
                            generation: e.generation, types: types, from: e.from, gender: form == nil ? "f" : e.gender, eggs: e.eggs, cycles: e.cycles)
    }

    /// The same form one stage further: by its id, or its place in the list (Sinistcha). nil = none, or a choice of its own.
    func carry(_ form: String?, from: Int, to: Int) -> String? {
        guard let form else { return nil }
        let old = forms(of: from), new = forms(of: to)
        if new.contains(where: { $0.id == form }) { return form }
        guard old.count == new.count, let i = old.firstIndex(where: { $0.id == form }) else { return nil }
        return new[i].id
    }

    /// Where a slot's sprite is: the stored file's name, and its path below the style's folder.
    func sprite(_ slot: Int, style: SpriteStyle) -> (file: String, path: String) {
        if let own = DexForms.shared.entry(slot)?.sprite { return (own, own) }
        let pick = pick(slot), id = String(pick.pokemonID)
        if pick.gender == .female { return ("\(id)-female", "female/\(id)") }
        let form = form(pick.form, of: pick.pokemonID)
        var own = (style == .home ? form?.home : form?.pixel) ?? id
        // Poltchageist's and Sinistcha's second forms have no Black/White sprite.
        if style.still == .blackWhite, [1012, 1013].contains(pick.pokemonID) { own = id }
        if style == .blackWhiteMoving, pick.pokemonID == 716 { own = "716-active" }
        return (own, own)
    }

    /// Whether there is a file for a slot. Only the moving female Eevee is missing.
    func hasSprite(_ slot: Int, style: SpriteStyle) -> Bool {
        guard style == .blackWhiteMoving else { return true }
        let pick = pick(slot)
        return !(pick.pokemonID == 133 && pick.gender == .female)
    }

    /// Pikachu in a cap or costume and Stellar Terapagos: without a HOME picture, or with a "shiny" one that is the normal one.
    /// They show the pixel sprite.
    static func usesPixel(_ slot: Int, shiny: Bool) -> Bool {
        switch slot {
        case 10080...10085: true
        case 10094...10099, 10148, 10160, 10277: shiny
        default: false
        }
    }

    /// Moving sprites whose shiny file is the normal one: the still shiny is shown instead.
    static let stillShinies: Set<Int> = [493, 675, 679, 687, 774, 10013, 10220]

    /// Every sprite there is, the forms included.
    var allSlots: [Int] {
        Pokedex.shared.entries.flatMap { [$0.id] + extras(of: $0).map(\.id) } + DexForms.shared.all.map(\.id)
    }
}

extension PokemonEntry {
    /// The Pokémon behind a slot.
    var sourceID: Int { FormList.source(id) }
}

extension CaughtRecord {
    /// A form id from forms.json of what it is now, or nil. "" is kept once it was taken out, so other devices take it out too.
    var form: String? {
        get { formRaw.flatMap { $0.isEmpty ? nil : $0 } }
        set { if newValue != form { formRaw = newValue ?? "" } }
    }

    /// How it looks now: its form's or gender's own sprite.
    var spriteID: Int { FormList.shared.slot(currentPokemonID, form: form, gender: gender) }
    var formName: String? { FormList.shared.form(form, of: currentPokemonID)?.name }

    /// A new record for a slot.
    func take(slot: Int) {
        let pick = FormList.shared.pick(slot)
        pokemonID = pick.pokemonID
        form = pick.form
        if let g = pick.gender { genderRaw = g.rawValue }
    }
}

/// Which forms get a slot of their own in the Collection and save files. Off until chosen.
struct FormSlots: Equatable {
    var forms = false
    var genders = false
    /// After the main Dex instead of beside their Pokémon.
    var after = false

    var on: Bool { forms || genders }

    func slot(of r: CaughtRecord) -> Int {
        on ? FormList.shared.slot(r.currentPokemonID, form: r.form, gender: r.gender, forms: forms, genders: genders) : r.currentPokemonID
    }

    func group(_ records: [CaughtRecord]) -> [Int: [CaughtRecord]] { Dictionary(grouping: records, by: slot) }

    func extras(of e: PokemonEntry, generation: Int = .max) -> [PokemonEntry] {
        on ? FormList.shared.extras(of: e, forms: forms, genders: genders, generation: generation) : []
    }

    func expand(_ list: [PokemonEntry]) -> [PokemonEntry] {
        guard on else { return list }
        return after ? list + list.flatMap { extras(of: $0) } : list.flatMap { [$0] + extras(of: $0) }
    }

    var entries: [PokemonEntry] { expand(Pokedex.shared.entries) }

    /// Catches waiting to evolve, by the slot they will fill.
    func waiting(_ records: [CaughtRecord]) -> [Int: [CaughtRecord]] {
        let to = WaitingToEvolve(records).byPokemon
        guard on else { return to }
        var out: [Int: [CaughtRecord]] = [:]
        for (id, list) in to {
            for r in list {
                let form = FormList.shared.carry(r.form, from: r.currentPokemonID, to: id)
                out[FormList.shared.slot(id, form: form, gender: r.gender, forms: forms, genders: genders), default: []].append(r)
            }
        }
        return out
    }
}

/// The device's choice.
struct FormSlotSettings: DynamicProperty {
    @AppStorage("slotsForms") var forms = false
    @AppStorage("slotsGenders") var genders = false
    @AppStorage("slotsAfter") var after = false

    var value: FormSlots { FormSlots(forms: forms, genders: genders, after: after) }
}

/// The switches in the View menus.
struct FormSlotMenu: View {
    private let settings = FormSlotSettings()

    var body: some View {
        Section("Own Slots") {
            Toggle("Forms", systemImage: "square.on.square", isOn: settings.$forms)
            Toggle("Genders", systemImage: "person.2", isOn: settings.$genders)
            if settings.value.on {
                Toggle("After the Main Dex", systemImage: "arrow.down.to.line", isOn: settings.$after)
            }
        }
    }
}

/// The form of a catch, by picture. Nothing for a Pokémon with only one.
struct FormPicker: View {
    let pokemonID: Int?
    @Binding var form: String?
    var shiny = true

    var body: some View {
        if let pokemonID, !FormList.shared.forms(of: pokemonID).isEmpty {
            NavigationLink {
                FormGrid(pokemonID: pokemonID, form: $form, shiny: shiny)
            } label: {
                LabeledContent("Form", value: FormList.shared.form(form, of: pokemonID)?.name ?? "None")
            }
        }
    }
}

private struct FormGrid: View {
    let pokemonID: Int
    @Binding var form: String?
    let shiny: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(FormList.shared.forms(of: pokemonID)) { f in
                    let chosen = form == f.id
                    Button {
                        form = chosen ? nil : f.id
                        if !chosen { dismiss() }
                    } label: {
                        VStack(spacing: 4) {
                            SpriteView(id: FormList.shared.slot(pokemonID, form: f.id, gender: nil), shiny: shiny).frame(width: 72, height: 72)
                            Text(f.name).font(.caption).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(6)
                        .background(chosen ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.fill.quaternary), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding()
        }
        .themed()
        .pageTitle("Form")
        .navigationBarTitleDisplayMode(.inline)
    }
}
