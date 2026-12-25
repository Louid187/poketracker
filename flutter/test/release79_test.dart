import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:crypto/crypto.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:poketracker/models/battle_facts.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/game_data.dart';
import 'package:poketracker/models/backup.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/route_plan.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/ui/features.dart';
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
    dir = Directory.systemTemp.createTempSync('pt79');
  });
  tearDown(() => dir.deleteSync(recursive: true));
  test('0.7.1 upgrade includes each intervening release and excludes earlier notes', () {
    final text = File('assets/CHANGELOG.md').readAsStringSync(), notes = whatsNew(text);
    for (final i in [2, 3, 4, 5, 6, 8, 9]) {
      expect(notes, contains('0.7.$i\n'));
    }
    expect(notes, isNot(contains('0.7.1\n')));
    expect(whatsNew(text, '0.7.8'), isNot(contains('0.7.8\n')));
    expect(notes, isNot(contains('Test Layout')));
  });
  test('Save goals, mythical species, regional forms and charm counts', () {
    for (final e in {
      'black2': 636,
      'x': 705,
      'alphaSapphire': 705,
      'sun': 300,
      'ultraMoon': 400,
      'letsGoEevee': 150,
      'sword': 400,
      'shiningPearl': 484,
      'legendsArceus': 237,
      'violet': 400,
    }.entries) {
      final p = <String, dynamic>{'game': e.key, 'registered': [], 'goal': 'charm'};
      expect(Progress(p, []).total.length, e.value, reason: e.key);
    }
    expect(Progress({'game': 'soulSilver', 'registered': [], 'newOnly': true}, []).total.length, 100);
    final p = <String, dynamic>{'game': 'scarlet', 'registered': [], 'goal': 'national'};
    expect(Progress(p, []).total.length, 1025);
    expect(sectionsFor(p).single['forms']['194'], 10253);
  });
  test('Battle facts follow the selected game', () {
    expect(battleFacts(25, 5)['s'], [35, 55, 30, 50, 40, 90]);
    expect(battleFacts(25, 6)['s'], [35, 55, 40, 50, 50, 90]);
    expect(battleFacts(35, 5)['t'], ['normal']);
    expect(battleFacts(6, 2)['a'], isEmpty);
    expect(moveInfo(85, Game.heartGold)['p'], 95);
    expect(moveInfo(85, Game.x)['p'], 90);
    expect(moveInfo(44, Game.emerald)['c'], 'special');
    expect(moveInfo(44, Game.diamond)['c'], 'physical');
    expect(damage('ghost', ['steel'], 5), .5);
    expect(damage('ice', ['ground', 'dragon'], 9), 4);
    for (final e in Pokedex.shared.entries) {
      expect(battleFacts(e.id, 9)['s'], hasLength(6));
    }
  });
  test('Bank paths expire and modern transfers can return', () {
    final r = CaughtRecord(pokemonID: 25, gameRaw: 'soulSilver');
    expect(destinations(r, '2026-12-22').any((v) => v['id'] == 'sv'), true);
    expect(destinations(r, '2027-02-27').any((v) => v['id'] == 'sv'), false);
    expect(
      destinations(
        CaughtRecord(pokemonID: 25, gameRaw: 'scarlet'),
        '2026-12-22',
      ).firstWhere((v) => v['id'] == 'swsh')['return'],
      true,
    );
  });
  test('Safari Zone swaps single slots, rates use the right time of day', () {
    final Data data = jsonDecode(File('../shared/data/encounters/soulSilver.json').readAsStringSync());
    final chansey = planPlaces(data, 113, 'Johto Safari Zone');
    expect(chansey.first['score'], closeTo(10, .01));
    expect(chansey.first['info'], contains('12 Plains'));
    expect(planPlaces(data, 163, 'Route 29').first['info'], contains('night'));
    expect(atStop('Routes 11–13 (night)', 'Route 12', ''), true);
    expect(atStop('Route 32', 'Route 3', ''), false);
    expect(atStop('Meadow', 'Johto Safari Zone', 'Safari Zone Meadow'), true);
  });
  test('Preserve catch odds and never backtrack past phase start', () {
    final h = Hunt(pokemonID: 25, game: Game.scarlet, method: HuntMethod.randomEncounter)..addEncounters(20);
    h.settings.sparklingPower = 3;
    h.addEncounters(40);
    final expected = h.chance(60);
    final r = h.recordShiny(pokemonID: 1, isTarget: false);
    expect(historyOf(r), hasLength(2));
    expect(luck(r), closeTo(1 - expected, 1e-10));
    h.addEncounters(-20);
    expect(h.phaseEncounters, 0);
    r.encounters++;
    expect(historyOf(r), isEmpty);
  });
  test('Plan links, evolution ticks, battle details, goals and TM checks survive protocol 4 and backup', () {
    final a = Device(dir), b = Device(Directory('${dir.path}/b'));
    final profile = <String, dynamic>{
      ...fresh(),
      'game': 'scarlet',
      'registered': [],
      'goal': 'national',
      'machines': ['TM001'],
      'name': 'Test',
    };
    a.store.data.profiles.add(profile);
    final r = CaughtRecord(
      pokemonID: 25,
      needsEvolution: true,
      extra: {
        'profileID': profile['id'],
        'level': 33,
        'nature': 'adamant',
        'heldItem': 1,
        'ability': 9,
        'moves': [85],
        'ivs': [31, 31, -1, 2, 3, 4],
      },
    );
    a.store.records.add(r);
    final p = RoutePlan(
      file: PlanFile(title: 'Route', game: 'scarlet', steps: []),
      profileIDs: [profile['id']],
      checked: {'e26.${r.id}'},
    );
    a.store.plans.add(p);
    a.send(b);
    final backup = Backup.load(b.store.exportBackup());
    expect(backup.plans.single.profileIDs, p.profileIDs);
    expect(backup.plans.single.checked, p.checked);
    expect(backup.shinies.single.extra, r.extra);
    expect(backup.profiles.single['machines'], ['TM001']);
    b.store.records.single.extra.clear();
    b.store.records.single.nickname = 'Test';
    b.store.plans.single.profileIDs = null;
    b.store.plans.single.toggle('other');
    b.send(a);
    expect(a.store.records.single.extra['level'], 33);
    expect(a.store.plans.single.profileIDs, p.profileIDs);
  });
  test('Data updates reject a bad hash and switch verified catalog files at next launch', () async {
    await initializeData(dir);
    final manifest = jsonDecode(jsonEncode(bundled));
    manifest['revision']++;
    final bytes = utf8.encode('${File('assets/natures.json').readAsStringSync()} ');
    manifest['files']['natures.json'] = sha256.convert(bytes).toString();
    bool valid = false;
    final client = MockClient(
      (request) async => request.url.path.endsWith('versions.json')
          ? http.Response(jsonEncode(manifest), 200)
          : http.Response.bytes(valid ? bytes : [0], 200),
    );
    await expectLater(refreshData(dir, client: client), throwsFormatException);
    expect(active, bundled);
    valid = true;
    await refreshData(dir, client: client);
    expect(active, bundled);
    await initializeData(dir);
    expect(active['revision'], manifest['revision']);
    expect(await catalogText(dir, 'natures.json'), utf8.decode(bytes));
  });
}
