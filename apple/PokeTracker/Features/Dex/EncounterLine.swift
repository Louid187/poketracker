import SwiftUI

/// How to find a Pokémon at a place, with its rate, in one small line (and its best rate in a second).
struct EncounterLine: View {
    let place: EncounterPlace
    var showsLocation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(([showsLocation ? place.location : "", place.area, place.method, place.levels] + place.conditions)
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                Spacer()
                if let r = place.rate { Text(PokemonPageView.rateText(r)).monospacedDigit() }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            BestRateLine(place: place)
        }
    }
}

struct BestRateLine: View {
    let place: EncounterPlace

    var body: some View {
        if let best = place.best {
            HStack(alignment: .firstTextBaseline) {
                Text("Best: \(best.conditions.joined(separator: " · "))")
                Spacer()
                Text(PokemonPageView.rateText(best.rate)).monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}
