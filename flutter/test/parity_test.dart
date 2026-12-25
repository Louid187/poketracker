// The remaining cases of apple/PokeTrackerTests/CollectionTests.swift, run against the real
// Pokédex (assets/pokedex.json), so the Windows app behaves like iOS.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/collection_filter.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/odds.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/models/route_plan.dart';
import 'package:poketracker/models/stats.dart';
import 'package:poketracker/ui/record_detail_screen.dart';

CaughtRecord rec(int id, Game game, HuntMethod? method, {int encounters = 0, double seconds = 0, bool shiny = true}) =>
    CaughtRecord(
      pokemonID: id,
      isShiny: shiny,
      gameRaw: game.raw,
      methodRaw: method?.raw,
      encounters: encounters,
      elapsedSeconds: seconds,
    );

Hunt hunt(int id, Game game, [HuntSettings? s]) =>
    Hunt(pokemonID: id, game: game, method: HuntMethod.randomEncounter, settings: s);

const planJson = '''
```json
{ "title": "Test Plan", "game": "SoulSilver", "steps": [
  { "title": "Prep", "stops": [
    { "title": "Day Care", "items": [ { "pokemon": 132, "role": "helper" }, { "pokemon": 132, "action": "catch" } ],
      "tasks": ["King's Rock"], "sources": ["https://www.serebii.net/x"] } ] },
  { "title": "Johto", "stops": [
    { "title": "Route 32", "unverified": true, "items": [ { "pokemon": 194 }, { "pokemon": 195, "action": "evolve" } ] } ] } ] }
```
''';

void main() {
  setUpAll(() {
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
  });

  test('method names', () {
    expect(rec(25, Game.scarlet, HuntMethod.masuda).methodName, 'Masuda Method');
    expect(rec(25, Game.scarlet, null).methodName, 'Chance');
    expect(rec(25, Game.scarlet, null, shiny: false).methodName, isNull);
  });

  test('stats: chance shinies and unknown durations', () {
    final hunted = rec(1, Game.scarlet, HuntMethod.masuda, encounters: 300, seconds: 3600);
    final random = rec(2, Game.scarlet, null, encounters: 999, seconds: 600);
    final unknown = rec(3, Game.scarlet, HuntMethod.randomEncounter, encounters: 100, seconds: 7200)
      ..durationUnknown = true;
    expect(random.isChance, isTrue);
    expect(hunted.isChance, isFalse);
    final s = ShinyStats([hunted, random, unknown], []);
    expect(s.totalEncounters, 400);
    expect(s.averageEncounters, 200);
    expect(s.averageSeconds, closeTo(3600, 0.1));
    expect(s.totalSeconds, closeTo(3600, 0.1));
  });

  test('hunt phase remembers the target', () {
    final h = hunt(25, Game.scarlet)..addEncounters(10);
    expect(h.recordShiny(pokemonID: 26, isTarget: false).phaseOfPokemonID, 25);
    expect(h.recordShiny(pokemonID: 25, isTarget: true).phaseOfPokemonID, isNull);
  });

  test('excluded chance games are left out of By Method', () {
    final a = rec(1, Game.scarlet, null);
    final b = rec(2, Game.sword, null);
    final c = rec(3, Game.sword, HuntMethod.masuda, encounters: 50);
    final s = ShinyStats([a, b, c], [], randomShinyExcluded: {Game.sword});
    final byMethod = {for (final (m, n) in s.byMethod) m: n};
    expect(byMethod[CaughtRecord.chanceName], 1);
    expect(byMethod[HuntMethod.masuda.displayName], 1);
    expect(s.totalShinies, 3);
  });

  test('hunt shiny keeps the charm', () {
    final s = HuntSettings(shinyCharm: true);
    expect(hunt(25, Game.scarlet, s).recordShiny(pokemonID: 25, isTarget: true).shinyCharm, isTrue);
    expect(hunt(25, Game.gold, s).recordShiny(pokemonID: 25, isTarget: true).shinyCharm, isFalse);
  });

  test('listed as evolved form but keeps caught form', () {
    final r = rec(4, Game.scarlet, null);
    expect(r.currentPokemonID, 4);
    r.evolvedToPokemonID = 6;
    expect(r.currentPokemonID, 6);
    expect(r.pokemonID, 4);
    expect(ShinyStats([r, rec(6, Game.scarlet, null)], []).uniquePokemon, 1);
  });

  test('evolutions come from the bundled Pokédex', () {
    final dex = Pokedex.shared;
    expect(dex.evolutions(4).map((e) => e.id).toSet(), {5, 6});
    expect(dex.evolutions(25).map((e) => e.dex).toList(), [26, 26]);
    expect(dex.evolutions(6), isEmpty);
    expect(dex.evolutions(133).map((e) => e.dex).toSet().length, 8);
  });

  test('currently in', () {
    final r = rec(25, Game.sword, null);
    expect(r.location, const Location.game(Game.sword));
    expect(r.gameLabel, 'Sword');
    r.currentlyIn = const Location.home();
    expect(r.currentlyInRaw, 'home');
    expect(r.gameLabel, 'Sword → Pokémon HOME');
    r.currentlyIn = const Location.game(Game.sword);
    expect(r.currentlyInRaw, isNull);
    expect(Location.fromRaw('scarlet'), const Location.game(Game.scarlet));
    expect(Location.fromRaw('bank'), isNull);
  });

  test('hunted without a count is not chance and not averaged', () {
    final noCount = rec(1, Game.scarlet, HuntMethod.randomEncounter);
    final counted = rec(2, Game.scarlet, HuntMethod.randomEncounter, encounters: 400)..oddsLabel = '1/512';
    final random = rec(3, Game.scarlet, null);
    expect(noCount.isChance, isFalse);
    expect(random.isChance, isTrue);
    final s = ShinyStats([noCount, counted, random], []);
    expect(s.averageEncounters, 400);
    expect(s.luckiest?.pokemonID, 2);
    final byMethod = {for (final (m, n) in s.byMethod) m: n};
    expect(byMethod[HuntMethod.randomEncounter.nameIn(Game.scarlet)], 2);
    expect(byMethod[CaughtRecord.chanceName], 1);
  });

  group('area hunt', () {
    Hunt area() => hunt(25, Game.scarlet)
      ..slots = [
        AreaSlot(pokemonID: 25, isTarget: true, rate: 20),
        AreaSlot(pokemonID: 16, rate: 50),
        AreaSlot(pokemonID: 19, rate: 30),
      ];

    test('found shiny phase, then complete', () {
      final h = area()..carryOver(100, 3600);
      final phase = h.recordShiny(pokemonID: 16, isTarget: false, complete: false);
      expect(phase.isPhase, isTrue);
      expect(phase.phaseOfPokemonID, 25);
      expect(phase.encounters, 100);
      expect(phase.elapsedSeconds, closeTo(3600, 0.1));
      expect(h.isActive, isTrue);
      h.tap(25, 50);
      h.elapsedSeconds = 5400;
      final target = h.recordShiny(pokemonID: 25, isTarget: true, complete: true);
      expect(target.isPhase, isFalse);
      expect(target.encounters, 50);
      expect(target.speciesEncounters, 50);
      expect(target.elapsedSeconds, closeTo(1800, 0.1));
      expect(h.isActive, isFalse);
      expect(h.slots.firstWhere((s) => s.pokemonID == 25).found, isTrue);
    });

    test('old slot data still loads', () {
      expect(AreaSlot.fromJson({'pokemonID': 25, 'isTarget': true}).count, 0);
    });

    test('no targets: no target odds, title lists the Pokémon', () {
      final h = Hunt(pokemonID: 519, game: Game.black, method: HuntMethod.randomEncounter)
        ..slots = [AreaSlot(pokemonID: 519, rate: 40), AreaSlot(pokemonID: 504, rate: 20)];
      expect(h.hasTargets, isFalse);
      expect(h.targetOdds, isNull);
      expect(h.title, 'Pidove, Patrat');
    });

    test('removing the last target does not break odds', () {
      final h = hunt(25, Game.scarlet)..slots = [AreaSlot(pokemonID: 25, isTarget: true), AreaSlot(pokemonID: 16)];
      expect(h.targetOdds, isNotNull);
      final s = h.slots;
      s[0].isTarget = false;
      h.slots = s;
      expect(h.targetOdds, isNull);
      expect(h.odds.oneIn, closeTo(4096, 1));
    });

    test('editing a count moves the total', () {
      final h = Hunt(pokemonID: 16, game: Game.black, method: HuntMethod.randomEncounter)
        ..slots = [AreaSlot(pokemonID: 16), AreaSlot(pokemonID: 504)]
        ..carryOver(3610, 0);
      h.setCount(1427, 16);
      expect(h.encounters, 3610 + 1427);
      h.setCount(1400, 16);
      expect(h.encounters, 3610 + 1400);
      expect(h.slots.first.count, 1400);
    });
  });

  test('mark caught also moves already caught to the chosen game', () {
    final bulbasaur = rec(1, Game.scarlet, null, shiny: false);
    final added = MassEdit.markCaught({1, 4}, isShiny: false, game: Game.sword, existing: [bulbasaur]);
    final all = [bulbasaur, ...added];
    expect(all.length, 2);
    expect(all.every((r) => r.game == Game.sword), isTrue);
  });

  test('progress total leaves out forms when filtered', () {
    final f = CollectionFilter()..includeForms = false;
    final (_, total) = f.progress(Pokedex.shared.entries, const {});
    expect(total, Pokedex.shared.entries.where((e) => e.form == null).length);
    expect(total, 1025);
  });

  group('route plans', () {
    test('import tolerates a code fence and game names', () {
      final file = PlanImport.load(planJson);
      expect(file.gameValue, Game.soulSilver);
      expect(file.steps[0].stops[0].sources.first.label, 'serebii.net');
      expect(file.steps[1].stops[0].unverified, isTrue);
      expect(() => PlanImport.load('{"hello": 1}'), throwsA(isA<PlanImportException>()));
    });

    test('progress follows the collection and ignores helpers', () {
      final file = PlanImport.load(planJson);
      var p = PlanProgress(file: file, checked: {}, caught: {132});
      expect(p.count().$2, 3);
      expect(p.count().$1, 1);
      expect(p.isStopDone(0, 0), isFalse);
      expect(p.nextStop?.$2, 0);
      p = PlanProgress(
        file: file,
        checked: {RoutePlan.helperKey(0, 0, 0), RoutePlan.taskKey(0, 0, 0)},
        caught: {132, 194},
      );
      expect(p.isStopDone(0, 0), isTrue);
      expect(p.nextStop?.$1, 1);
      expect(p.isComplete, isFalse);
      expect(PlanProgress(file: file, checked: {}, caught: {132, 194, 195}).isComplete, isTrue);
    });

    test('request lists missing and owned', () {
      final r = PlanRequest.make(game: Game.soulSilver, generations: {1, 2}, includeForms: false, caught: {1, 4});
      expect(r.missing.length + r.owned.length, 251);
      expect(r.owned.map((e) => e.$1).toList(), [1, 4]);
      expect(r.scope, 'Gen 1–2');
      expect(r.missing.any((e) => e.$1 == 1), isFalse);
    });

    test('markdown has nested checkboxes', () {
      final file = PlanImport.load(planJson);
      final md = PlanMarkdown.make(file, PlanProgress(file: file, checked: {}, caught: {194}));
      expect(md, contains('- [ ] **Route 32**'));
      expect(md, contains('    - [x] Wooper'));
      expect(md, contains("    - [ ] King's Rock"));
    });

    test('on hold stops the timer', () {
      final h = hunt(25, Game.scarlet)..startTimer();
      h.setOnHold(true);
      expect(h.isOnHold, isTrue);
      expect(h.timerStartedAt, isNull);
      h.setOnHold(false);
      expect(h.isOnHold, isFalse);
    });

    test('counterparts are allowed by default', () {
      expect(counterparts(Game.alphaSapphire), [Game.omegaRuby]);
      expect(counterparts(Game.fireRed), [Game.leafGreen]);
      expect(counterparts(Game.emerald).toSet(), {Game.ruby, Game.sapphire});
      expect(counterparts(Game.legendsArceus), isEmpty);
    });

    test('request carries allowed games; items resolve their game', () {
      final r = PlanRequest.make(
        game: Game.alphaSapphire,
        generations: {3},
        includeForms: false,
        caught: {},
        allowed: [Game.omegaRuby, Game.alphaSapphire],
      );
      expect(r.allowedGames, ['Omega Ruby']);
      expect(r.missing.length, 135);
      final file = PlanImport.load('''
{ "title": "Gen 3", "game": "alphaSapphire", "allowedGames": ["Omega Ruby"], "steps": [
  { "title": "OR", "stops": [ { "title": "Route 102", "items": [
    { "pokemon": 273, "game": "Omega Ruby" }, { "pokemon": 270 }, { "pokemon": 385, "game": "other" } ] } ] } ] }
''');
      expect(file.gameChoices, [Game.alphaSapphire, Game.omegaRuby]);
      final items = file.steps[0].stops[0].items;
      expect((items[0].target as GameTarget).game, Game.omegaRuby);
      expect(items[1].target, isA<PlanGameTarget>());
      expect(items[2].target, isA<UnknownTarget>());
    });

    test('bundled plans load (local plans/ folder only)', () {
      final ss = File('../plans/Gen 1-2 SoulSilver Plan.json');
      if (ss.existsSync()) {
        final file = PlanImport.load(ss.readAsStringSync());
        expect(file.gameValue, Game.soulSilver);
        expect(PlanProgress(file: file, checked: {}, caught: {}).count().$2, greaterThan(80));
      }
      final as = File('../plans/Gen 3 Alpha Sapphire Plan.json');
      if (as.existsSync()) {
        final file = PlanImport.load(as.readAsStringSync());
        expect(file.gameChoices, [Game.alphaSapphire, Game.omegaRuby]);
        expect(PlanProgress(file: file, checked: {}, caught: {}).dexPokemon(), {for (var i = 252; i <= 386; i++) i});
      }
    });
  });

  test('0.3.2: instructions cover per-version choices; charm ignored by raids', () {
    expect(PlanInstructions.text, contains('Never put all options in `game`'));
    expect(PlanInstructions.text, contains('10. Answer with the plan JSON only'));
    expect(Game.scarlet.hasShinyCharm, isTrue);
    expect(
      OddsCalculator.odds(Game.scarlet, HuntMethod.teraRaid, HuntSettings(shinyCharm: true), 0).probability,
      OddsCalculator.odds(Game.scarlet, HuntMethod.teraRaid, HuntSettings(), 0).probability,
    );
  });
}
