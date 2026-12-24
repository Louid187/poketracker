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

/// The nature of a catch, from the chart.
struct NatureList: View {
    var types: [String] = ["grass"]
    @Binding var selection: String?
    @Environment(\.dismiss) private var dismiss
    @State private var up: Int?
    @State private var down: Int?

    var body: some View {
        ChoicePage(title: "Nature", types: types) {
            NatureChart(up: $up, down: $down, chosen: Set([selection].compactMap { $0 })) { u, d in
                selection = NatureChart.nature(up: u, down: d)?.id
                dismiss()
            }
        } actions: {
            Button("Clear") { selection = nil; dismiss() }.disabled(selection == nil)
        }
    }
}

/// Several natures, for the filter.
struct NatureChoice: View {
    let types: [String]
    @Binding var selection: Set<String>
    @State private var up: Int?
    @State private var down: Int?

    var body: some View {
        ChoicePage(title: "Nature", types: types) {
            NatureChart(up: $up, down: $down, chosen: selection) { u, d in
                if let id = NatureChart.nature(up: u, down: d)?.id { selection.formSymmetricDifference([id]) }
            }
            OpenToggle("Not Set", isOn: Binding(get: { selection.contains(CollectionFilter.notSet) },
                                                set: { _ in selection.formSymmetricDifference([CollectionFilter.notSet]) }))
                .padding(.top, 14)
        } actions: {
            Button("Clear") { selection = [] }.disabled(selection.isEmpty)
        }
    }
}
