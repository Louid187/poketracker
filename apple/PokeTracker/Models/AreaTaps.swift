import Foundation

/// The last taps of each Area Hunt, for Undo after leaving the hunt or the app. Kept per device.
struct AreaTaps: Codable, Equatable {
    static let key = "areaTaps"

    struct Tap: Codable, Equatable {
        var pokemonID: Int
        var count: Int
    }
    private struct Entry: Codable, Equatable {
        var hunt: UUID
        /// Where the phase started: taps of an earlier phase can't be taken back.
        var phase: Int
        var taps: [Tap]
    }
    /// The hunt tapped last comes first.
    private var hunts: [Entry] = []

    func last(_ hunt: Hunt) -> Tap? {
        hunts.first { $0.hunt == hunt.id && $0.phase == hunt.phaseStartEncounters }?.taps.last
    }

    mutating func add(_ pokemonID: Int, count: Int, in hunt: Hunt) {
        let old = hunts.first { $0.hunt == hunt.id && $0.phase == hunt.phaseStartEncounters }?.taps ?? []
        hunts.removeAll { $0.hunt == hunt.id }
        hunts.insert(Entry(hunt: hunt.id, phase: hunt.phaseStartEncounters,
                           taps: Array((old + [Tap(pokemonID: pokemonID, count: count)]).suffix(200))), at: 0)
        hunts = Array(hunts.prefix(10))
    }

    mutating func takeBack(in hunt: Hunt) -> Tap? {
        guard let i = hunts.firstIndex(where: { $0.hunt == hunt.id && $0.phase == hunt.phaseStartEncounters }) else { return nil }
        return hunts[i].taps.popLast()
    }
}
