import SwiftUI

/// Recipes for a type, what they do to the odds, and the 30-minute timer.
struct SandwichView: View {
    /// The target's types, listed first.
    let types: [String]
    /// The hunt it was opened from: its game, method and bonuses are used.
    var hunt: Hunt?
    @State private var type: String
    @State private var charm = false
    @Environment(\.modelContext) private var context
    @AppStorage(SandwichBook.endKey) private var endsAt = 0.0
    @AppStorage(SandwichBook.typeKey) private var timerType = ""

    init(types: [String], hunt: Hunt? = nil) {
        self.types = types
        self.hunt = hunt
        _type = State(initialValue: types.first ?? "normal")
    }

    var body: some View {
        let recipes = SandwichBook.shared.recipes[type] ?? []
        Form {
            Section {
                Picker("Type", selection: $type) {
                    ForEach(types + PokemonType.all.filter { !types.contains($0) }, id: \.self) {
                        Text(PokemonType.name($0)).tag($0)
                    }
                }
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let left = endsAt - ctx.date.timeIntervalSince1970
                    if left > 0 {
                        HStack {
                            Label(PokemonType.name(timerType), systemImage: "timer")
                            Spacer()
                            Text(Format.duration(left)).font(.title3.bold().monospacedDigit())
                            Button("Stop", role: .destructive) {
                                SandwichTimer.stop(context)
                                endsAt = 0
                            }.buttonStyle(.bordered)
                        }
                    } else {
                        Button("Start \(SandwichBook.shared.minutes)-Minute Timer", systemImage: "timer") {
                            SandwichTimer.start(type: type, minutes: SandwichBook.shared.minutes, hunt: hunt, context: context)
                            // Through this view's own storage too: a write from outside reaches it late.
                            timerType = type
                            endsAt = AppData.defaults.double(forKey: SandwichBook.endKey)
                        }
                    }
                }
            }
            Section("Powers") {
                ForEach(["Sparkling Power", "Encounter Power", "Title Power"], id: \.self) {
                    LabeledContent($0, value: "\(PokemonType.name(type)) Lv. 3")
                }
            }
            oddsSection
            Section {
                NavigationLink("Where to Get Herba Mystica") { HerbaView(game: hunt?.game) }
            }
            ForEach(Array(recipes.enumerated()), id: \.element) { i, r in
                Section(i == 0 ? "Easiest Recipe" : "Recipe \(i + 1)") {
                    ForEach(r.fillings, id: \.self) { f in
                        LabeledContent("\(f.servings)× \(f.name)", value: (f.pieces == 1 ? "1 piece" : "\(f.pieces) pieces") + (f.servings > 1 ? " each" : ""))
                    }
                    ForEach(r.seasoningLines, id: \.self) { Text($0) }
                }
            }
        }
        .themed()
        .pageTitle("Sandwich")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var oddsSection: some View {
        Section("Odds") {
            if let hunt {
                LabeledContent("Without", value: label(hunt.game, hunt.method, hunt.settings, 0, chain: hunt.chain))
                LabeledContent("With Sandwich", value: label(hunt.game, hunt.method, hunt.settings, 3, chain: hunt.chain))
                Picker("Sparkling Power in This Hunt", selection: Binding(
                    get: { hunt.settings.sparklingPower }, set: { hunt.settings.sparklingPower = $0 })) {
                    Text("None").tag(0)
                    ForEach(1...3, id: \.self) { Text("Lv. \($0)").tag($0) }
                }
            } else {
                Toggle("Shiny Charm", isOn: $charm)
                let s = HuntSettings(shinyCharm: charm)
                ForEach([(HuntMethod.randomEncounter, 0), (.massOutbreak, 60)], id: \.0) { method, chain in
                    LabeledContent(method.name(in: .scarlet) + (chain > 0 ? " (\(chain)+)" : ""),
                                   value: "\(label(.scarlet, method, s, 0, chain: chain)) → \(label(.scarlet, method, s, 3, chain: chain))")
                }
            }
        }
        .monospacedDigit()
    }

    private func label(_ game: Game, _ method: HuntMethod, _ settings: HuntSettings, _ power: Int, chain: Int) -> String {
        var s = settings
        s.sparklingPower = power
        return OddsCalculator.odds(game: game, method: method, settings: s, chain: chain).label
    }
}

/// Opens the helper from a Scarlet/Violet hunt and shows the time left.
struct SandwichPill: View {
    let hunt: Hunt
    @AppStorage(SandwichBook.endKey) private var endsAt = 0.0
    @AppStorage(SandwichBook.typeKey) private var timerType = ""
    @State private var showing = false
    @State private var ended = 0
    @Environment(\.modelContext) private var context

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = endsAt - ctx.date.timeIntervalSince1970
            Button { showing = true } label: {
                Label(left > 0 ? "\(PokemonType.name(timerType)) \(Format.duration(left))"
                               : endsAt > 0 ? "Sandwich Over" : "Sandwich", systemImage: "fork.knife")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(left > 0 ? .green : endsAt > 0 ? .orange : nil)
        }
        .task(id: endsAt) {
            let left = endsAt - Date().timeIntervalSince1970
            guard left > 0 else { return }
            try? await Task.sleep(for: .seconds(left))
            if !Task.isCancelled {
                SandwichTimer.expire(context)
                ended += 1
            }
        }
        .sensoryFeedback(.warning, trigger: ended)
        .appSheet(isPresented: $showing, onDismiss: {
            let end = AppData.defaults.double(forKey: SandwichBook.endKey)
            endsAt = end < Date().timeIntervalSince1970 ? 0 : end
        }) {
            NavigationStack {
                SandwichView(types: hunt.pokemonTypes, hunt: hunt)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showing = false } } }
            }
        }
    }
}
