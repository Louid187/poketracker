import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/collection_filter.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/pokedex.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:poketracker/ui/features.dart';
import 'package:poketracker/data/sprite_store.dart';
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
    dir = Directory.systemTemp.createTempSync('pt814');
  });
  tearDown(() => dir.deleteSync(recursive: true));
  test('all 112 Apple catch chance cases', () {
    final List rows = jsonDecode(File('test/catch_vectors.json').readAsStringSync());
    expect(rows.length, 112);
    final errors = <String>[];
    for (final v in rows) {
      final actual = catchChance(v[1], Game.fromRaw(v[0])!, v[2], v[3]);
      if ((actual - v[4]).abs() > 0.000001) errors.add('${v[0]} ${v[1]} ${v[2]} $actual vs ${v[4]}');
    }
    expect(errors, isEmpty);
  });
  test('upgrade popup has all eight releases', () {
    final body = whatsNew(File('assets/CHANGELOG.md').readAsStringSync(), '0.8.6');
    for (int i = 7; i <= 14; i++) {
      expect(body, contains('0.8.$i\n'));
    }
    expect(body, isNot(contains('Lock Screen widget')));
    expect(body, isNot(contains('0.8.6\n')));
  });
  test('slots stay local, fields survive older sync clients', () {
    final a = Device(dir), b = Device(dir);
    final r = CaughtRecord(pokemonID: 201, extra: {'form': 'b', 'event': 'other'});
    expect(recordSlot(r), 1000201);
    expect(sourceID(recordSlot(r)), 201);
    expect(pickSlot(recordSlot(r)), {'form': 'b'});
    expect(CollectionFilter.fromJson({'isEvent': true}).matchesRecord(r), isTrue);
    a.store.records.addAll([
      r,
      CaughtRecord(pokemonID: 327, extra: {'spots': '88888888'}),
    ]);
    a.send(b);
    for (final v in b.store.records) {
      v.extra.clear();
      v.notes = 'older';
    }
    b.send(a);
    expect(a.store.records.first.extra['form'], 'b');
    expect(a.store.records.last.extra['spots'], '88888888');
    expect(a.store.exportBackup(), isNot(contains('1000201')));
  });
  test('Spinda pixel counts and byte order', () {
    expect(spotText('12345678', Game.brilliantDiamond), '78563412');
    expect(validSpot('+1234567'), isFalse);
    final pixels = Uint8List.fromList([
      for (int i = 0; i < 96 * 96; i++) ...[230, 213, 164, 255],
    ]);
    paintSpots(pixels, 96, 0x88888888, false);
    expect(pixels.where((v) => v == 238).length, 229);
  });
  test('widget prefers chosen completed hunt and timer', () {
    final s = AppStore(dir);
    final h = Hunt(pokemonID: 25, game: Game.scarlet, method: HuntMethod.randomEncounter)..startTimer();
    final other = Hunt(pokemonID: 133, game: Game.scarlet, method: HuntMethod.randomEncounter)..encounters = 40;
    s.hunts.addAll([h, other]);
    expect(widgetHunt(s), h);
    other.completedAt = DateTime.now();
    final pinned = AppStore(dir, settings: {'widgetHunt': other.id});
    pinned.hunts.addAll(s.hunts);
    expect(widgetHunt(pinned), other);
  });
  test('moving fallback, distinct forms and genders', () {
    expect(SpriteStyle.blackWhiteMoving.remoteURL(716, false).path, endsWith('716-active.gif'));
    expect(SpriteStyle.blackWhiteMoving.remoteURL(1000133, true).path, endsWith('shiny/female/133.png'));
    expect(SpriteStyle.home.remoteURL(1000201, true).path, endsWith('/201-b.png'));
    expect(goalTargets('unown', false, []).length, 28);
  });
  test('IV readings, rating, characteristic and Hidden Power', () {
    final list = ivOptions([60, 60, 60, 60, 60, 60], 8, null, [], List.filled(6, ''), 25);
    expect(list[5], [0, 5, 10, 15, 20, 25, 30]);
    expect(list[0].last, 30);
    expect(hiddenPower(List.generate(6, (_) => [31]), 6), 'Dark');
    expect(trainedStat(0, 1, 100, 31, 252, 9, null), 1);
    expect(trainedStat(1, 100, 100, 31, 252, 9, {'up': 1, 'down': 3}), 328);
  });
  test('event fills empty details and preserves user values', () {
    final d = <String, dynamic>{'ball': 'poke'};
    applyEvent(d, {
      'id': 'test',
      'v': [50],
      'b': 'dive',
      'o': {'all': 'A'},
      'i': ['0012'],
    });
    expect(d['collector']['trainerID'], '0012');
    expect(d['level'], 50);
    expect(d['ball'], 'poke');
    expect(eventsBook['events'].length, greaterThan(1700));
  });
}
