import SwiftUI

/// What a nature does, in the games' colors: red for the stat it raises, blue for the one it lowers.
extension Nature {
    static let upColor = Color.readable(hex: "#F0443E")
    static let downColor = Color.readable(hex: "#3B82F6")

    static func upText(_ stat: Int) -> Text { Text("+\(Facts.statNames[stat])").foregroundStyle(upColor) }
    static func downText(_ stat: Int) -> Text { Text("−\(Facts.statNames[stat])").foregroundStyle(downColor) }

    /// `effect` in color; nil for the neutral ones.
    var effectText: Text? {
        guard !effect.isEmpty, let up, let down else { return nil }
        return Text("\(Self.upText(up)) \(Self.downText(down))")
    }
}

/// The nature row of a form, with a list to choose from.
struct NaturePicker: View {
    @Binding var selection: String?

    var body: some View {
        NavigationLink {
            NatureList(selection: $selection)
        } label: {
            LabeledContent("Nature") {
                let nature = Nature.named(selection)
                if let nature, let effect = nature.effectText { Text("\(nature.name) \(effect)") } else { Text(nature?.name ?? "None") }
            }
        }
    }
}

private struct NatureList: View {
    @Binding var selection: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            row(nil)
            ForEach(Nature.all) { row($0) }
        }
        .themed()
        .pageTitle("Nature")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ n: Nature?) -> some View {
        Button {
            selection = n?.id
            dismiss()
        } label: {
            HStack {
                Text(n?.name ?? "None").foregroundStyle(Color.primary)
                Spacer()
                n?.effectText
                Image(systemName: "checkmark").foregroundStyle(.tint).opacity(selection == n?.id ? 1 : 0)
            }
        }
        .rowButton()
        .accessibilityAddTraits(selection == n?.id ? .isSelected : [])
    }
}
