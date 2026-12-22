import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/data/sync.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/backup.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/ui/features.dart';

import 'live_sync_test.dart' show Device;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadCatalog();
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
  });
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('pt71');
  });
  tearDown(() => dir.deleteSync(recursive: true));
  test('0.7.1 assets and translations', () {
    for (final n in ['eggs', 'sandwiches', 'names', 'game-logos']) {
      expect(File('assets/$n.json').readAsStringSync(), File('../shared/data/$n.json').readAsStringSync());
    }
    language = 'de';
    addTearDown(() => language = '');
    expect(Pokedex.shared.name(1), 'Bisasam');
    expect(Pokedex.shared.search('Bulbasaur').first.id, 1);
    expect(eggSteps(1, Game.gold, true), 5120);
    expect(eggSteps(1, Game.scarlet, true), eggSteps(1, Game.scarlet, false)! ~/ 2);
    expect(recipes.length, 18);
    expect(huntWarning(906, Game.scarlet, HuntMethod.masuda), isNull);
    expect(huntWarning(906, Game.gold, HuntMethod.randomEncounter), isNotNull);
    expect(encounterMethod(Game.legendsZA, 'hyperspace-alpha'), HuntMethod.hyperspace);
  });
  test('Mixed odds, undo, thresholds and sync with a legacy peer', () {
    final a = Device(dir), b = Device(Directory('${dir.path}/b'));
    final h = a.create()
      ..carryOver(250, 300)
      ..settle();
    final first = h.odds.probability;
    h.settings.sparklingPower = 3;
    h.addEncounters(120);
    h.addEncounters(-20);
    expect(h.chance(350), closeTo(1 - pow(1 - first, 250) * pow(1 - h.odds.probability, 100), 1e-10));
    expect(h.stretches.last['encounters'], 100);
    final n = h.threshold(.9);
    expect(h.chance(n), greaterThanOrEqualTo(.9));
    expect(h.chance(n - 1), lessThan(.9));
    a.send(b);
    expect(b.hunt().stretches, h.stretches);
    b.hunt().extra.remove('oddsSoFar');
    b.hunt().encounters += 5;
    b.send(a);
    expect(a.hunt().stretches.first['encounters'], 250);
    expect(a.hunt().stretches.last['encounters'], 105);
  });
  test('Concurrent histories keep the higher count without conflict', () {
    final a = Device(dir), b = Device(Directory('${dir.path}/b'));
    a.create().addEncounters(10);
    a.send(b);
    a.hunt().addEncounters(8);
    b.hunt().settings.sparklingPower = 3;
    b.hunt().addEncounters(20);
    b.send(a);
    expect(a.ledger.conflicts, isEmpty);
    expect(a.hunt().stretches, b.hunt().stretches);
  });
  test('Day log splits midnight and ignores carryover, persists in backup only', () async {
    final a = Device(dir);
    final h = a.create()
      ..carryOver(500, 500)
      ..addEncounters(3)
      ..addEncounters(-1);
    h.startTimer(DateTime(2026, 1, 1, 23, 59));
    h.pauseTimer(DateTime(2026, 1, 2, 0, 2));
    await a.store.save();
    final b = Backup.load(a.store.exportBackup());
    expect(b.days.fold<int>(0, (n, v) => n + (v['encounters'] as int)), 2);
    expect(b.days.where((v) => v['day'] == '2026-01-01').single['seconds'], 60);
    expect(b.days.where((v) => v['day'] == '2026-01-02').single['seconds'], 120);
    expect(b.restore(Backup.load(a.store.exportBackup())), 0);
    expect(a.refresh().keys.any((k) => k.contains('day')), false);
  });
  test('Trash restores original identity after restart and stays out of backup', () async {
    final s = AppStore(dir);
    final r = CaughtRecord(pokemonID: 25);
    await s.add(r);
    await s.delete(r);
    final restored = await AppStore.open(dir);
    expect(restored.exportBackup(), isNot(contains(r.id)));
    await restored.undo(restored.trash.single);
    expect(restored.records.single.id, r.id);
    expect(medals(restored), hasLength(16));
    expect(medals(restored).first.tier, 1);
  });
  test('Profile generation, registered marks and Test Mode isolation', () {
    final p = <String, dynamic>{
      ...fresh(),
      'game': 'soulSilver',
      'registered': [152],
      'newOnly': true,
      'name': 'Johto',
    };
    final progress = Progress(p, []);
    expect(progress.total, contains(152));
    expect(progress.total, isNot(contains(1)));
    expect(progress.done, 1);
    expect(Progress(p, [], only: 'Shiny').done, 0);
    final test = Sync(AppStore(dir)..testing = true);
    expect(test.serviceType, '_poketest._tcp');
    expect(test.defaultPort, 47653);
    expect(Sync(AppStore(dir)).defaultPort, 47652);
  });
  test('Sandwich expires and preserves old odds', () async {
    final a = Device(dir), h = a.create();
    h.settings.sparklingPower = 3;
    h.addEncounters(100);
    final s = a.store;
    s.setLocal('beforePower', '1');
    s.setLocal('sandwichHunt', h.id);
    s.setLocal('sandwichEnd', '1');
    s.expire();
    expect(h.settings.sparklingPower, 1);
    expect(h.stretches.single['odds'], isNot(h.odds.probability));
    await s.save();
    await s.pending;
  });
}
