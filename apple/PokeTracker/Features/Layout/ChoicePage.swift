import SwiftUI

/// A list to choose from, in the open look: colors and search at the top, rows below (0.9.0).
struct ChoicePage<Rows: View, Actions: View>: View {
    let title: String
    let types: [String]
    /// nil = too short to search.
    let prompt: String?
    @Binding var search: String
    @ViewBuilder let rows: Rows
    @ViewBuilder let actions: Actions
    @FocusState private var searching: Bool

    init(title: String, types: [String] = ["normal"], prompt: String? = nil, search: Binding<String> = .constant(""),
         @ViewBuilder rows: () -> Rows, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.types = types
        self.prompt = prompt
        _search = search
        self.rows = rows()
        self.actions = actions()
    }

    var body: some View {
        OpenPage(title: title, types: types, find: prompt == nil ? nil : { searching = true }) {
            VStack(alignment: .leading, spacing: 10) {
                OpenTitle(title)
                if let prompt { OpenSearch(prompt: prompt, text: $search, type: types.first ?? "normal", focus: $searching) }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 10)
            rows
        } actions: { actions }
        .keyboardDismissable()
    }
}

extension ChoicePage where Actions == EmptyView {
    init(title: String, types: [String] = ["normal"], prompt: String? = nil, search: Binding<String> = .constant(""), @ViewBuilder rows: () -> Rows) {
        self.init(title: title, types: types, prompt: prompt, search: search, rows: rows) { EmptyView() }
    }
}

/// A row of a `ChoicePage`, with a check while it is chosen.
struct ChoiceRow<Label: View>: View {
    let on: Bool
    let choose: () -> Void
    @ViewBuilder let label: Label
    @Environment(\.entryTint) private var tint

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 10) {
                label
                Spacer(minLength: 0)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(on ? AnyShapeStyle(tint ?? .accentColor) : AnyShapeStyle(.tertiary)).accessibilityHidden(true)
            }
            .openRow()
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Several to choose, in groups.
struct MultiChoicePage: View {
    typealias Group = (name: String, options: [(id: String, name: String)])
    let title: String
    var types: [String] = ["normal"]
    @Binding var selection: Set<String>
    let groups: [Group]
    var searchable = false
    @State private var search = ""

    var body: some View {
        ChoicePage(title: title, types: types, prompt: searchable ? title : nil, search: $search) {
            ForEach(groups, id: \.name) { group in
                let options = group.options.filter { search.isEmpty || $0.name.matchesSearch(search) }
                if !options.isEmpty {
                    if !group.name.isEmpty { DexHeading(title: Text(group.name)) }
                    ForEach(options, id: \.id) { o in
                        ChoiceRow(on: selection.contains(o.id)) { selection.formSymmetricDifference([o.id]) } label: {
                            (Game(rawValue: o.id)?.nameText ?? Text(o.name)).font(.headline)
                        }
                    }
                }
            }
        } actions: {
            Button("Clear") { selection = [] }.disabled(selection.isEmpty)
        }
    }
}

/// A chip that adds or opens something.
struct PlusChip: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Label(title, systemImage: "plus").font(.subheadline.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 12).frame(minHeight: 38).background(Color.box(0.12), in: .capsule).contentShape(.capsule)
    }
}

/// Something chosen, in white; a tap takes it out.
struct ChosenChip: View {
    let title: String
    let remove: () -> Void
    init(_ title: String, remove: @escaping () -> Void) { self.title = title; self.remove = remove }

    var body: some View {
        Button { withAnimation(.snappy) { remove() } } label: {
            HStack(spacing: 6) { Text(title); Image(systemName: "xmark").font(.caption.bold()) }
                .font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(.black)
                .padding(.horizontal, 12).frame(minHeight: 36).background(Color.chosen, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel("Remove \(title)")
    }
}

/// The types as buttons in their colors. Stellar is there only for Tera types.
struct TypeGrid: View {
    var all = PokemonType.all
    let isOn: (String) -> Bool
    let choose: (String) -> Void

    var body: some View {
        // Without a choice they all have their full color.
        let none = !all.contains(where: isOn)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(all, id: \.self) { t in
                let on = isOn(t), full = on || none
                Button { choose(t) } label: {
                    Text(PokemonType.name(t)).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.65)
                        .padding(.horizontal, 5).frame(maxWidth: .infinity).frame(height: 34)
                        .foregroundStyle(full ? PokemonType.textColor(t) : Color.ink)
                        .background(PokemonType.color(t).opacity(full ? 1 : 0.32), in: .capsule)
                        .overlay { if on { Capsule().strokeBorder(Color.mark, lineWidth: 2.5) } }
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
