import SwiftData
import XCTest
@testable import PokeTracker

/// Plans: save file links and places (0.7.9).
final class Release079Tests: XCTestCase {
    private let data = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../shared/data").standardizedFileURL

    private func encounters(_ g: Game) throws -> EncounterFile {
        try JSONDecoder().decode(EncounterFile.self, from: Data(contentsOf: data.appendingPathComponent("encounters/\(g.rawValue).json")))
    }
    private func place(_ name: String, _ area: String = "") -> EncounterPlace {
        EncounterPlace(location: name, area: area, method: "", rate: nil, minLevel: 0, maxLevel: 0, conditions: [])
    }

    func testRatesAndConditions() throws {
        let f = try encounters(.soulSilver)
        // Hoothoot: only at night, with the rate at night.
        let hoothoot = try XCTUnwrap(f.places(of: 163, at: "Route 29").first { $0.method.hasPrefix("Walking") })
        XCTAssertEqual(hoothoot.conditions, ["At night"])
        XCTAssertGreaterThan(try XCTUnwrap(hoothoot.rate), 0)
        let pidgey = try XCTUnwrap(f.places(of: 16, at: "Route 29").first { $0.method.hasPrefix("Walking") })
        XCTAssertEqual(pidgey.conditions, ["In the morning or during the day"])
        // A trade says what it wants.
        let traded = f.places(of: 95).first { !$0.conditions.isEmpty && $0.conditions[0].hasPrefix("Give") }
        XCTAssertNotNil(traded)

        // Safari Zone blocks swap single slots of 10 %.
        for id in [113, 189, 246, 229] {
            for p in f.places(of: id, at: "Johto Safari Zone") {
                XCTAssertLessThanOrEqual(p.best?.rate ?? p.rate ?? 0, 60, "\(p)")
            }
        }
        let chansey = try XCTUnwrap(f.places(of: 113, at: "Johto Safari Zone").first { $0.area.hasSuffix("Meadow") })
        XCTAssertEqual(try XCTUnwrap(chansey.rate), 10, accuracy: 0.01)
        XCTAssertEqual(chansey.conditions, ["At least 12 Plains block points placed"])
    }

    /// A rate is above 0 and at most 100, and the best is better.
    func testRatesInEveryGame() throws {
        let files = try EncounterStore.games.map { ($0, try encounters($0)) }
        let lock = NSLock()
        nonisolated(unsafe) var wrong: [String] = []
        DispatchQueue.concurrentPerform(iterations: files.count) { i in
            let (g, f) = files[i]
            for id in Set(f.locations.flatMap { $0.areas.flatMap { $0.tables.flatMap { $0.entries.map(\.p) } } }) {
                for p in f.places(of: id) {
                    let rateOK = p.rate.map { $0 > 0 && $0 <= 100.01 } ?? true
                    let bestOK = p.best.map { $0.rate > (p.rate ?? 0) && $0.rate <= 100.01 && !$0.conditions.isEmpty } ?? true
                    if !rateOK || !bestOK || p.conditions.contains("") { lock.withLock { wrong.append("\(g) \(p)") } }
                }
            }
        }
        XCTAssertEqual(wrong, [])
    }

    func testStopNames() {
        func matches(_ title: String, _ name: String, _ area: String = "") -> Bool { PlanPlaces.StopName(title).matches(place(name, area)) }
        XCTAssertTrue(matches("Azalea Town / Route 33", "Route 33"))
        XCTAssertTrue(matches("Azalea Town / Route 33", "Azalea Town"))
        XCTAssertFalse(matches("Route 32", "Route 3"))
        XCTAssertFalse(matches("Route 3", "Route 32"))
        XCTAssertTrue(matches("Route 41", "Sea Route 41"))
        for n in 11...13 { XCTAssertTrue(matches("Routes 11–13 (night)", "Route \(n)")) }
        XCTAssertFalse(matches("Routes 11–13", "Route 14"))
        XCTAssertTrue(matches("Route 102 / 114 (Omega Ruby)", "Route 114"))
        XCTAssertTrue(matches("Routes 124 and 126 (Dive)", "Route 126"))
        XCTAssertTrue(matches("Fiery Path and Route 112", "Route 112"))
        XCTAssertTrue(matches("Rock Tunnel B1F", "Rock Tunnel"))
        XCTAssertTrue(matches("Meadow", "Johto Safari Zone", "Safari Zone Meadow"))
        XCTAssertFalse(matches("Viridian Forest", "Johto Safari Zone", "Safari Zone Forest"))
        XCTAssertFalse(matches("Route 111 desert", "Desert Ruins"))
    }

    @MainActor func testPlacesOfAPlan() throws {
        let file = PlanFile(title: "T", game: "soulSilver", allowedGames: ["HeartGold"], steps: [PlanStep(title: "S", stops: [
            PlanStop(title: "Route 29", items: [PlanItem(pokemon: 163, action: "catch"), PlanItem(pokemon: 164, action: "evolve"),
                                                PlanItem(pokemon: 249), PlanItem(pokemon: 167, game: "HeartGold"), PlanItem(pokemon: 251, game: "other")]),
        ])])
        XCTAssertEqual(PlanPlaces.games(file), [.soulSilver, .heartGold])
        let ss = try encounters(.soulSilver), hg = try encounters(.heartGold)
        let found = PlanPlaces.find(file) { $0 == .soulSilver ? ss : hg }
        XCTAssertEqual(found[.init(step: 0, stop: 0, item: 0)]?.first?.location, "Route 29")
        XCTAssertNil(found[.init(step: 0, stop: 0, item: 1)])
        XCTAssertEqual(found[.init(step: 0, stop: 0, item: 2)]?.map(\.location), ["Whirl Islands"])   // not at the stop: its best place
        XCTAssertEqual(found[.init(step: 0, stop: 0, item: 3)]?.isEmpty, false)
        XCTAssertNil(found[.init(step: 0, stop: 0, item: 4)])
    }

    @MainActor func testEarlierStage() throws {
        XCTAssertEqual(Pokedex.shared.earlierStages(of: 26).map(\.id), [172, 25])
        XCTAssertEqual(Pokedex.shared.earlierStages(of: 172).map(\.id), [])
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = c.mainContext
        let profile = GameProfile(game: .soulSilver, name: "")
        context.insert(profile)
        let plan = RoutePlan(file: PlanFile(title: "T", game: "soulSilver", steps: [PlanStep(title: "S", stops: [
            PlanStop(title: "Goldenrod City", items: [PlanItem(pokemon: 134), PlanItem(pokemon: 135)])])]))
        context.insert(plan)
        plan.linkOnlyProfiles(in: context)
        let eevee = PlanCatch(pokemon: 133, becoming: 134).add(to: plan, game: .soulSilver, profiles: [profile], in: context)
        XCTAssertTrue(eevee.needsEvolution)
        XCTAssertEqual(eevee.profileID, profile.id)
        // Only for the Pokémon it was caught for, and not done yet.
        XCTAssertEqual(plan.evolving(to: 134, in: [eevee])?.id, eevee.id)
        XCTAssertNil(plan.evolving(to: 135, in: [eevee]))
        func have() -> Int { PlanProgress(file: plan.file, checked: plan.checked, caught: [eevee.currentPokemonID]).count().have }
        XCTAssertEqual(have(), 0)
        PlanCatch.evolve(eevee, to: 134, plan: plan, in: context)
        XCTAssertEqual(have(), 1)
        XCTAssertFalse(eevee.needsEvolution)
        XCTAssertNil(plan.evolving(to: 134, in: [eevee]))
        TrashUndo.shared.perform(in: context)
        XCTAssertEqual(have(), 0)
        XCTAssertNotNil(plan.evolving(to: 134, in: [eevee]))
        // Evolved in the collection instead: checked just the same.
        eevee.evolvedToPokemonID = 134
        XCTAssertEqual(have(), 1)
        XCTAssertNil(plan.evolving(to: 134, in: [eevee]))
    }

    @MainActor func testProfileLink() throws {
        let c = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = c.mainContext
        let a = GameProfile(game: .soulSilver, name: "A"), h = GameProfile(game: .heartGold, name: ""), s = GameProfile(game: .scarlet, name: "")
        [a, h, s].forEach(context.insert)
        let plan = RoutePlan(file: PlanFile(title: "T", game: "soulSilver", allowedGames: ["HeartGold"], steps: []))
        context.insert(plan)
        XCTAssertNil(plan.profile(for: .soulSilver, in: [a, h, s]))
        plan.linkOnlyProfiles(in: context)
        XCTAssertEqual(Set(plan.profileIDsRaw ?? []), [a.id, h.id])
        let b = GameProfile(game: .soulSilver, name: "B")
        context.insert(b)
        plan.link(b.id, for: .soulSilver, in: [a, b, h, s])
        XCTAssertEqual(plan.profile(for: .soulSilver, in: [a, b, h, s])?.id, b.id)
        XCTAssertEqual(plan.profile(for: .heartGold, in: [a, b, h, s])?.id, h.id)

        // Backup and sync keep the link; an older app leaves it out.
        let dto = Backup(hunts: [], shinies: [], plans: [plan]).plans![0]
        let full = try Backup.encoder.encode(dto)
        var old = dto
        old.profileIDs = nil
        let base = try Backup.encoder.encode(old)
        old.checked = ["0.0.t0"]
        let without = try Backup.encoder.encode(old)
        XCTAssertFalse(String(decoding: without, as: UTF8.self).contains("profileIDs"))
        var x = SyncItem(kind: .plan, id: plan.id, version: ["A": 1], payload: full)
        try x.stamp(previous: base)
        var y = SyncItem(kind: .plan, id: plan.id, version: ["B": 1], payload: without)
        try y.stamp(previous: full)
        let joined = try Backup.decoder.decode(Backup.PlanDTO.self, from: XCTUnwrap(x.joining(y)?.payload))
        XCTAssertEqual(Set(joined.profileIDs ?? []), [b.id, h.id])
        let c2 = try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        try Backup(hunts: [], shinies: [], plans: [plan]).restore(into: c2.mainContext)
        XCTAssertEqual(try c2.mainContext.fetch(FetchDescriptor<RoutePlan>()).first?.profileIDsRaw, plan.profileIDsRaw)
        plan.link(nil, for: .soulSilver, in: [a, b, h, s])
        plan.link(nil, for: .heartGold, in: [a, b, h, s])
        XCTAssertEqual(plan.profileIDsRaw, [])
    }
}
