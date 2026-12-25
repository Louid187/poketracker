import SwiftData
import XCTest
@testable import PokeTracker

@MainActor
final class TeamTests: XCTestCase {
    private func context() throws -> ModelContext {
        ModelContext(try ModelContainer(for: Schema(AppData.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
    }
    private func move(_ name: String) -> Int { Facts.shared.englishMoves.first { $0.name == name }!.id }
    private func shared<T: Decodable>(_ path: String, _ type: T.Type) throws -> T {
        let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "shared/data/\(path)")
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }

    // MARK: Showdown

    private let sample = """
    === [gen4ou] Johto Team ===

    Beetle (Heracross) (M) @ Black Belt
    Ability: Guts
    Level: 40
    Shiny: Yes
    EVs: 252 Atk / 4 SpD / 252 Spe
    Adamant Nature
    IVs: 0 SpA
    - Close Combat
    - Megahorn
    - Rock Slide
    - Night Slash

    Rotom-Wash @ Leftovers
    Ability: Levitate
    Tera Type: Water
    - Hydro Pump
    - Hidden Power [Ice]
    """

    func testReadsShowdown() throws {
        let r = Showdown.read(sample, game: .heartGold)
        XCTAssertEqual(r.name, "Johto Team")
        XCTAssertEqual(r.found, 2)
        XCTAssertEqual(r.unknown, [])
        let m = try XCTUnwrap(r.members.first)
        XCTAssertEqual(m.pokemon, 214)
        XCTAssertEqual(m.nickname, "Beetle")
        XCTAssertEqual(m.gender, Gender.male.rawValue)
        XCTAssertEqual(m.level, 40)
        XCTAssertTrue(m.isShiny)
        XCTAssertEqual(m.evs, [0, 252, 0, 0, 4, 252])
        XCTAssertEqual(m.ivs, [31, 31, 31, 0, 31, 31])
        XCTAssertEqual(Nature.named(m.nature)?.english, "Adamant")
        XCTAssertEqual(m.item.flatMap { Items.shared.item($0)?.english }, "Black Belt")
        XCTAssertEqual(m.ability.flatMap { Facts.shared.ability($0)?.n }, "Guts")
        XCTAssertEqual(m.moves, ["Close Combat", "Megahorn", "Rock Slide", "Night Slash"].map(move))
        XCTAssertEqual(r.members[1].pokemon, 10009)
        XCTAssertEqual(r.members[1].level, 100)
        XCTAssertEqual(r.members[1].tera, "water")
        XCTAssertEqual(r.members[1].moves, [move("Hydro Pump"), move("Hidden Power")])
    }

    func testWritesWhatItReads() {
        let first = Showdown.read(sample, game: .heartGold).members
        let again = Showdown.read(Showdown.text(first, game: .heartGold), game: .heartGold)
        XCTAssertEqual(again.unknown, [])
        XCTAssertEqual(again.members.map { var m = $0; m.id = first[0].id; return m }, first.map { var m = $0; m.id = first[0].id; return m })
    }

    /// Every Pokémon, item, move and ability of the app finds itself again.
    func testEveryNameComesBack() {
        for e in Pokedex.shared.entries { XCTAssertEqual(Showdown.pokemon(named: Showdown.name(e)), e.id, Showdown.name(e)) }
        for (name, id) in [("Ninetales-Alola", 10104), ("Tauros-Paldea-Combat", 10250), ("Urshifu-Rapid-Strike", 10191), ("Nidoran-F", 29), ("Nidoran-M", 32),
                           ("Charizard-Mega-X", 6), ("Farfetch'd", 83), ("Farfetch’d-Galar", 10166), ("Ho-Oh", 250), ("Porygon-Z", 474), ("Flabebe", 669),
                           ("Mr. Mime-Galar", 10168), ("Maushold-Four", 925), ("Gastrodon-East", 423), ("Meowstic-F", 10025), ("Calyrex-Shadow", 10194), ("Indeedee-F", 10186)] {
            XCTAssertEqual(Showdown.pokemon(named: name), id, name)
        }
        XCTAssertNil(Showdown.pokemon(named: "Missingno"))
    }

    func testUnknownPartsAreNamed() {
        let r = Showdown.read("Foomon @ Leftovers\n- Tackle\n\nPikachu @ Nothing Stone\r\nAbility: Static\r\n- Splashdance\r\n- Thunderbolt", game: .sword)
        XCTAssertEqual(r.found, 2)
        XCTAssertEqual(r.members.map(\.pokemon), [25])
        XCTAssertEqual(r.members[0].moves, [move("Thunderbolt")])
        XCTAssertEqual(r.unknown, ["Foomon", "Nothing Stone", "Splashdance"])
        XCTAssertEqual(Showdown.read("", game: .sword).found, 0)
    }

    func testOldGamesCountDifferently() {
        let r = Showdown.read("Pikachu\nEVs: 252 HP\nIVs: 30 HP / 20 Atk\n- Thunderbolt", game: .crystal)
        XCTAssertNil(r.members[0].evs)
        XCTAssertEqual(r.members[0].ivs, [15, 10, 15, 15, 15, 15])
        XCTAssertTrue(Showdown.text(r.members, game: .crystal).contains("IVs: 20 Atk\n"))
    }

    // MARK: Types

    func testTypes() {
        var quagsire = TeamMember(pokemon: 195), espeon = TeamMember(pokemon: 196)
        quagsire.moves = [move("Earthquake"), move("Yawn")]
        let t = TeamTypes(members: [quagsire, espeon], game: .heartGold)
        XCTAssertEqual(t.types.count, 17)
        XCTAssertEqual(t.defense(quagsire, against: "grass"), 4)
        XCTAssertEqual(t.defense(quagsire, against: "electric"), 0)
        XCTAssertEqual(t.attack(quagsire, on: "fire"), 2)
        XCTAssertEqual(t.attack(quagsire, on: "flying"), 0)
        XCTAssertNil(t.attack(espeon, on: "fire"))
        XCTAssertEqual(t.hitHard, 5)
        // Water Absorb stops Water.
        quagsire.ability = 11
        XCTAssertEqual(t.defense(quagsire, against: "water"), 0)
        espeon.moves = [move("Hidden Power")]
        XCTAssertEqual(t.attack(espeon, on: "fire"), 1)
    }

    // MARK: Save files

    func testCurrentTeamAndOwners() throws {
        let p = GameProfile(game: .heartGold, name: "")
        let a = Team(name: "A", game: .scarlet), b = Team(name: "B", game: .heartGold)
        a.link(p, in: [a, b])
        b.link(p, in: [a, b])
        XCTAssertEqual(a.game, .heartGold)
        XCTAssertEqual(Team.current(of: p.id, in: [a, b])?.id, a.id)
        b.currentSince = Date(timeIntervalSinceNow: 5)
        XCTAssertEqual(Team.current(of: p.id, in: [a, b])?.id, b.id)
        // Without the current one, another takes over.
        XCTAssertEqual(Team.current(of: p.id, in: [a])?.id, a.id)

        let one = CaughtRecord(pokemonID: 181, isShiny: false, game: .heartGold, method: nil), elsewhere = CaughtRecord(pokemonID: 195, isShiny: false, game: .heartGold, method: nil)
        one.profileID = p.id
        var shiny = TeamMember(pokemon: 181)
        shiny.isShiny = true
        a.members = [TeamMember(pokemon: 181), TeamMember(pokemon: 181), shiny, TeamMember(pokemon: 195)]
        XCTAssertEqual(Set(TeamProgress.owners(a, [one, elsewhere]).keys), [a.members[0].id])
        a.link(nil, in: [a, b])
        XCTAssertEqual(TeamProgress.owners(a, [one, elsewhere]).count, 2)
    }

    func testStillToGetAndLearn() throws {
        let file = try shared("encounters/heartGold.json", EncounterFile.self)
        let group = try XCTUnwrap(Facts.shared.group(.heartGold))
        let learnset = try shared("learnsets/\(group.id).json", Learnset.self), items = try shared("items/heartGold.json", ItemPlaces.self)
        let eevee = CaughtRecord(pokemonID: 133, isShiny: false, game: .heartGold, method: nil)
        let espeon = TeamMember(pokemon: 196)
        XCTAssertEqual(TeamProgress.way(to: espeon, game: .heartGold, records: [eevee], places: file).text, "Evolve \(Pokedex.shared.name(133))")
        let gift = TeamProgress.way(to: espeon, game: .heartGold, records: [], places: file)
        XCTAssertTrue(gift.text.hasPrefix(Pokedex.shared.name(133)), gift.text)
        XCTAssertNotNil(gift.place)
        // The earliest place, not the one with the best rate at the end of the game.
        XCTAssertEqual(TeamProgress.way(to: TeamMember(pokemon: 169), game: .heartGold, records: [], places: file).text, "Zubat: Walking · Dark Cave")
        XCTAssertNotEqual(TeamProgress.way(to: TeamMember(pokemon: 214), game: .heartGold, records: [], places: file).place, "Mt. Silver")
        var biting = espeon
        biting.moves = [move("Bite")]
        let mine = CaughtRecord(pokemonID: 196, isShiny: false, game: .heartGold, method: nil), one = Team(name: "", game: .heartGold, members: [biting])
        XCTAssertEqual(TeamProgress.learning(one, TeamProgress.owners(one, [mine]), learnset: learnset, items: items).map(\.how), ["Eevee: Level 29"])

        let quagsire = CaughtRecord(pokemonID: 195, isShiny: false, game: .heartGold, method: nil)
        quagsire.moveIDs = ["Surf", "Slam", "Mud Bomb", "Yawn"].map(move)
        var m = TeamMember(pokemon: 195)
        m.moves = ["Surf", "Earthquake", "Ice Beam", "Yawn"].map(move)
        let team = Team(name: "", game: .heartGold, members: [m])
        let learn = TeamProgress.learning(team, TeamProgress.owners(team, [quagsire]), learnset: learnset, items: items)
        XCTAssertEqual(learn.map(\.move), [move("Earthquake"), move("Ice Beam")])
        XCTAssertTrue(learn[1].how.hasPrefix("TM13"), learn[1].how)
        learn.forEach(TeamProgress.learn)
        XCTAssertEqual(Set(quagsire.moveIDs), Set(m.moves!))
    }

    func testFillingFromACatchKeepsTheRest() {
        let r = CaughtRecord(pokemonID: 214, isShiny: true, game: .heartGold, method: nil)
        r.nickname = "Beetle"
        r.level = 40
        var m = TeamMember(pokemon: 214)
        m.level = 50
        m.moves = [move("Megahorn")]
        m.fill(from: r)
        XCTAssertEqual(m.level, 40)
        XCTAssertEqual(m.moves, [move("Megahorn")])
        XCTAssertEqual(m.nickname, "Beetle")
        XCTAssertTrue(m.isShiny)
        XCTAssertEqual(m.record, r.id)
    }

    // MARK: Backup, trash and sync

    func testPickingInTheCollection() throws {
        var pick = TeamPick()
        for id in 1...8 { pick.toggle(id) }
        XCTAssertEqual(pick.places, [1, 2, 3, 4, 5, 6])
        pick.toggle(2)
        pick.toggle(25)
        XCTAssertEqual(pick.places, [1, 3, 4, 5, 6, 25])

        let context = try context()
        let plain = CaughtRecord(pokemonID: 25, isShiny: true, game: .soulSilver, method: nil)
        let known = CaughtRecord(pokemonID: 25, isShiny: false, game: .soulSilver, method: nil)
        known.details = CatchDetails(level: 30, moves: [move("Thunderbolt")])
        [plain, known].forEach(context.insert)
        let members = TeamPick.members([25, 6]) { $0 == 25 ? [plain, known] : [] }
        XCTAssertEqual(members.map(\.pokemon), [25, 6])
        XCTAssertEqual(members[0].record, known.id)
        XCTAssertEqual(members[0].level, 30)
        XCTAssertNil(members[1].record)
        XCTAssertEqual(TeamPick.game(members, in: [plain, known]), .soulSilver)
        XCTAssertNil(TeamPick.game([members[1]], in: [plain, known]))
    }

    func testBackupAndTrash() throws {
        let a = try context(), b = try context()
        let p = GameProfile(game: .heartGold, name: "")
        let team = Team(name: "Johto", game: .heartGold, members: Showdown.read(sample, game: .heartGold).members)
        a.insert(p)
        a.insert(team)
        team.link(p, in: [team])
        try a.save()
        let data = try Backup(hunts: [], shinies: [], profiles: [p], teams: [team]).data()
        XCTAssertEqual(try Backup.load(data).restore(into: b), 2)
        let copy = try XCTUnwrap(b.fetch(FetchDescriptor<Team>()).first)
        XCTAssertEqual(copy.members, team.members)
        XCTAssertEqual(copy.profileID, p.id)
        XCTAssertEqual(try Backup.load(data).restore(into: b), 0)
        XCTAssertNil(try Backup.load(Backup(hunts: [], shinies: []).data()).teams)

        // Deleting the save file keeps the team; Undo links it again.
        ProfileActions.delete(p, in: a)
        XCTAssertNil(team.profileID)
        try Trash.restore(TrashUndo.shared.items, in: a)
        XCTAssertEqual(team.profileID, p.id)
        Trash.delete([team], in: a)
        XCTAssertEqual(try a.fetchCount(FetchDescriptor<Team>()), 0)
        try Trash.restore(TrashUndo.shared.items, in: a)
        XCTAssertEqual(try a.fetch(FetchDescriptor<Team>()).first?.members.count, 2)
    }

    func testSyncOnlyWithDevicesThatKnowTeams() throws {
        let a = try context(), b = try context()
        let mine = SyncStore(context: a, device: UUID()), theirs = SyncStore(context: b, device: UUID())
        let team = Team(name: "Johto", game: .heartGold, members: [TeamMember(pokemon: 214)])
        a.insert(team)
        a.insert(Wish(pokemonID: 25))
        // A version from before teams doesn't say it knows them: it gets everything else.
        let old = try JSONDecoder().decode(SyncSummary.self, from: Data(#"{"type":"summary","members":[],"items":{},"tombstones":{}}"#.utf8))
        XCTAssertNil(old.kinds)
        let forOld = try SyncBatch(mine.refresh(), missingFrom: SyncInventory(items: old.items, tombstones: old.tombstones, kinds: Set(old.kinds ?? []))).changes
        XCTAssertEqual(forOld.map(\.kind), [.wish])

        func send(_ from: SyncStore, _ to: SyncStore) throws {
            let data = try Backup.encoder.encode(SyncBatch(from.refresh(), missingFrom: .everything))
            try to.receive(Backup.decoder.decode(SyncBatch.self, from: data).changes)
        }
        try send(mine, theirs)
        let copy = try XCTUnwrap(b.fetch(FetchDescriptor<Team>()).first)
        XCTAssertEqual(copy.members, team.members)
        // Different fields changed on both sides come together.
        copy.name = "Kanto"
        team.members = team.members + [TeamMember(pokemon: 181)]
        try send(mine, theirs)
        try send(theirs, mine)
        XCTAssertEqual(team.name, "Kanto")
        XCTAssertEqual(copy.members.count, 2)
        // A deleted team goes away there too.
        a.delete(team)
        try send(mine, theirs)
        XCTAssertEqual(try b.fetchCount(FetchDescriptor<Team>()), 0)
    }
}
