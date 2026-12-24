import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/collection_filter.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/models/route_plan.dart';

import 'package:poketracker/ui/sync_screen.dart';

import 'live_sync_test.dart' show Device;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadCatalog();
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
  });
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('pt86');
  });
  tearDown(() => dir.deleteSync(recursive: true));
  test('Windows and Android notes cover every applicable release', () {
    final text = whatsNew(File('assets/CHANGELOG.md').readAsStringSync(), '0.7.9');
    for (var i = 0; i <= 6; i++) {
      expect(text, contains('0.8.$i'));
    }
    expect(text, contains('dated backup'));
    expect(text, isNot(contains('Floating counter')));
    expect(text, isNot(contains('0.7.9\n')));
  });
  test('ignores punctuation accents and word order but respects boundaries', () {
    for (final (s, q) in [
      ('Mr. Mime', 'mr mime'),
      ('Farfetch’d', 'farfetchd'),
      ('Ho-Oh', 'hooh'),
      ('Pokémon', 'pokemon'),
      ('Vulpix (Alolan)', 'alolan vulpix'),
    ]) {
      expect(s.matchesSearch(q), isTrue);
    }
    expect('Feather Ball'.matchesSearch('herba'), isFalse);
    expect('Route 29'.matchesSearch('oute29'), isFalse);
  });
  test('profile filters distinguish registered and missing and keep regional forms', () {
    final f = CollectionFilter()
      ..status = FilterStatus.missing
      ..includeForms = false;
    final entry = Pokedex.shared.entry(10103)!;
    expect(f.matchesProfile(entry, [], registered: true), isFalse);
    expect(f.matchesProfile(entry, [], registered: false), isTrue);
    expect(f.includeForms, isFalse);
  });
  test('game, regional form, gender and last stage', () {
    expect(targets(191, null, 'soulSilver'), [192]);
    expect(targets(4, null, 'fireRed'), [5, 6]);
    expect(targets(25, null, 'soulSilver'), [26]);
    expect(targets(133, null, 'soulSilver')..sort(), [134, 135, 136, 196, 197]);
    expect(targets(10091, null, 'sun'), [10092]);
    expect(targets(10174, null, 'sword'), [10175, 862]);
    expect(targets(361, 'male', 'platinum'), [362]);
    expect(targets(677, 'female', 'x'), [10025]);
    expect(targets(217, null), [901]);
    final r = CaughtRecord(pokemonID: 191, needsEvolution: true);
    expect(r.targetID, 192);
    r.evolvedToPokemonID = 192;
    expect(r.waiting, isFalse);
  });
  test('stop progress follows a tick and undo without waiting', () {
    final file = PlanFile.fromJson({
      'steps': [
        {
          'stops': [
            {
              'tasks': ['Go'],
            },
          ],
        },
      ],
    });
    final checked = <String>{};
    final progress = PlanProgress(file: file, checked: checked, caught: {});
    expect(progress.isStopDone(0, 0), isFalse);
    checked.add(RoutePlan.taskKey(0, 0, 0));
    expect(progress.isStopDone(0, 0), isTrue);
    checked.clear();
    expect(progress.isStopDone(0, 0), isFalse);
  });
  test('daily backup writes once per date, leaves Test Mode isolated', () async {
    final s = AppStore(dir);
    s.records.add(CaughtRecord(pokemonID: 25));
    await s.dailyBackup(DateTime(2026, 1, 1));
    s.records.clear();
    await s.dailyBackup(DateTime(2026, 1, 1));
    final file = File('${s.backupFolder}/PokeTracker-2026-01-01.json');
    expect(file.readAsStringSync(), contains('pokemonID'));
    await s.dailyBackup(DateTime(2026, 1, 2));
    s.testing = true;
    await s.dailyBackup(DateTime(2026, 1, 3));
    expect(file.parent.listSync(), hasLength(2));
  });
  test('area undo survives reopening with another step', () async {
    final d = Device(dir),
        h = d.create()
          ..slots = [AreaSlot(pokemonID: 25)]
          ..increment = 5;
    d.store.areaTap(h, 25);
    h.increment = 1;
    await d.store.save();
    final s = await AppStore.open(dir);
    s.areaTap(s.hunts.single, null);
    expect(s.hunts.single.encounters, 0);
  });
  test('missing fields are preserved and explicit battle clears propagate', () {
    final a = Device(dir), b = Device(dir);
    final r = CaughtRecord(
      pokemonID: 25,
      extra: {
        'level': 20,
        'evolvesTo': 26,
        'collector': {'trainerID': '000023'},
      },
    );
    a.store.records.add(r);
    a.send(b);
    final copy = b.store.records.single;
    copy.extra.clear();
    copy.notes = 'old';
    b.send(a);
    expect(a.store.records.single.extra['level'], 20);
    expect(a.store.records.single.extra['evolvesTo'], 26);
    expect(a.store.records.single.extra['collector']['trainerID'], '000023');
    copy.extra['cleared'] = ['level'];
    b.send(a);
    expect(a.store.records.single.extra['level'], isNull);
    copy.extra['level'] = 32;
    copy.extra.remove('cleared');
    b.send(a);
    expect(a.store.records.single.extra['level'], 32);
    expect(a.store.records.single.extra['cleared'], isNull);
  });
  test('marks, wishes, filter format and leading zeros', () {
    expect(ribbons['marks'], hasLength(53));
    expect(ribbons['ribbons'], hasLength(109));
    final r = CaughtRecord(
      pokemonID: 25,
      extra: {
        'level': 40,
        'ball': 'luxury',
        'collector': {
          'marks': ['rare'],
          'alpha': true,
        },
      },
    );
    final f = CollectionFilter.fromJson({
      'minLevel': 30,
      'marks': ['rare'],
      'isAlpha': true,
    });
    expect(f.copy().matchesRecord(r), isTrue);
    final w = {'pokemonID': 25, 'ball': 'luxury'};
    expect(fulfilled(w, [r]), isTrue);
    r.extra['ball'] = 'poke';
    expect(fulfilled(w, [r]), isFalse);
  });
  test('forecast follows each link and preserves history', () {
    var checked = 0;
    for (final g in Game.values) {
      for (final m in g.methods) {
        if (m.chainLabelIn(g) == null) continue;
        final h = Hunt(pokemonID: 25, game: g, method: m);
        final predicted = h.forecast(700).$1;
        double miss = 1;
        for (int i = 0; i < 700; i++) {
          h.chain = i;
          miss *= 1 - h.odds.probability;
        }
        expect(predicted, closeTo(1 - miss, 1e-9), reason: g.raw);
        checked++;
      }
    }
    expect(checked, greaterThanOrEqualTo(21));
  });
}
