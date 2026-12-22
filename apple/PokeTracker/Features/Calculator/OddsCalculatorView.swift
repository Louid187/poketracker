import SwiftUI

/// Odds and expected encounters for any game, method and bonuses, without a hunt (0.6.0).
struct OddsCalculatorView: View {
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @Environment(\.dismiss) private var dismiss
    @State private var game: Game = .scarlet
    @State private var method: HuntMethod = .randomEncounter
    @State private var settings = HuntSettings()
    @State private var chain = 0
    @State private var encounters: Int?
    @State private var loaded = false
    @State private var showingCurve = false

    var body: some View {
        let odds = OddsCalculator.odds(game: game, method: method, settings: settings, chain: chain)
        let ahead = OddsCalculator.ahead(game: game, method: method, settings: settings, chain: chain)
        let next = OddsHistory(stretches: [], odds: odds, ahead: ahead)
        NavigationStack {
            Form {
                Section {
                    GamePicker(game: $game)
                    Picker("Method", selection: $method) {
                        ForEach(game.methods) { Text($0.name(in: game)).tag($0) }
                    }
                }
                HuntSettingsEditor(game: game, method: method, settings: $settings)
                if let label = method.chainLabel(in: game) {
                    Section {
                        Stepper(value: $chain, in: 0...9999) {
                            LabeledContent(label, value: "\(chain)")
                        }
                    }
                }
                Section {
                    LabeledContent("Odds", value: odds.label)
                    LabeledContent("Expected", value: "\(Format.number(Int(next.expected.rounded()))) encounters")
                    LabeledContent("50 % At", value: Format.number(next.encounters(forChance: 0.5)))
                    LabeledContent("90 % At", value: Format.number(next.encounters(forChance: 0.9)))
                    LabeledContent("99 % At", value: Format.number(next.encounters(forChance: 0.99)))
                    LabeledContent("Within 500", value: Format.percent(next.chance(next: 500)))
                    LabeledContent("Within \(Format.number(1000))", value: Format.percent(next.chance(next: 1000)))
                }
                Section {
                    OptionalNumberRow(title: "Encounters So Far", value: $encounters)
                    if let n = encounters, n > 0 {
                        LabeledContent("Chance by Now", value: Format.percent(odds.chance(after: n)))
                    }
                    Button("Odds Curve", systemImage: "chart.line.uptrend.xyaxis") { showingCurve = true }
                }
            }
            .keyboardDismissable()
            .themed()
            .navigationTitle("Odds Calculator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                game = Game(rawValue: lastGameRaw) ?? .scarlet
                method = game.methods.first ?? .randomEncounter
            }
            .onChange(of: game) { _, g in
                if !g.methods.contains(method) { method = g.methods.first ?? .randomEncounter }
                chain = 0
            }
            .onChange(of: method) { _, _ in chain = 0 }
            .sheet(isPresented: $showingCurve) { OddsCurveView(history: OddsHistory(stretches: OddsStretch.settled([], total: encounters ?? 0, odds: odds), odds: odds, ahead: ahead)) }
        }
    }
}
