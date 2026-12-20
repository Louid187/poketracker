// Port of apple/PokeTrackerTests/LiveSyncTests.swift (sync protocol 2), against shared/formats/sync-v2.json.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/data/ledger.dart';
import 'package:poketracker/data/sync.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/collection_filter.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/hunt.dart';

final Json fixture = jsonDecode(File('../shared/formats/sync-v2.json').readAsStringSync());
DateTime at(num ms) => DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true);
Object? copy(Object? x) => jsonDecode(jsonEncode(x));

class Device {
  Device(this.dir) : store = AppStore(dir) {
    ledger = Ledger(store, id);
  }
  final Directory dir;
  final id = newUUID();
  AppStore store;
  late Ledger ledger;

  Hunt create() {
    final h = Hunt(pokemonID: 25, game: Game.scarlet, method: HuntMethod.randomEncounter);
    store.hunts.add(h);
    return h;
  }

  Hunt hunt() => store.hunts.single;
  Map<String, Json> refresh() {
    ledger.refresh();
    return {for (final e in ledger.current.entries) e.key: copy(e.value) as Json};
  }

  Map<String, Object?> versions() => refresh().map((k, v) => MapEntry(k, v['version']));

  void send(Device to) {
    final mine = refresh(), theirs = to.refresh();
    to.receive([
      for (final e in mine.entries)
        if (!covers(theirs[e.key]?['version'] ?? {}, e.value['version'])) e.value,
    ]);
  }

  void receive(Iterable<Json> items) {
    ledger.refresh();
    for (final item in items) {
      ledger.receive(copy(item) as Json);
    }
  }

  Future<void> reopen() async {
    await store.save();
    await store.pending;
    store = await AppStore.open(dir);
    ledger = Ledger(store, id);
  }
}

void main() {
  late Directory root;
  final devices = <Device>[];
  setUp(() => root = Directory.systemTemp.createTempSync('pt-live'));
  tearDown(() async {
    // Settings setters write in the background: let them finish before deleting the folders.
    for (int i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      for (final d in devices) {
        await d.store.pending;
      }
    }
    devices.clear();
    root.deleteSync(recursive: true);
  });
  Device device() {
    final d = Device(Directory('${root.path}/${newUUID()}')..createSync());
    devices.add(d);
    return d;
  }

  test('Timer timeline, relaunch and delayed replay', () async {
    final a = device(), b = device(), c = device();
    a.create().startTimer(at(fixture['start']));
    final stale = a.refresh().values.toList();
    a.send(b);
    await b.reopen();
    expect(b.hunt().timerStartedAt, at(fixture['start']));
    expect(b.refresh().values.first['version'], stale.first['version']);
    b.hunt().pauseTimer(at(fixture['stop']));
    b.send(c);
    c.receive(stale);
    expect(c.hunt().isTimerRunning, isFalse);
    c.hunt().startTimer(at(fixture['resume']));
    c.send(b);
    b.send(a);
    for (final d in [a, b, c]) {
      d.receive(stale);
      expect(d.hunt().elapsed(at(fixture['check'])), fixture['elapsed']);
      expect(d.versions(), a.versions());
    }
    expect(a.store.exportBackup().contains('timerStartedAtMS'), isFalse);
  });

  test('Independent stop and notes merge', () {
    final a = device(), b = device();
    final start = at(123456);
    a.create().startTimer(start);
    a.send(b);
    a.hunt().notes = 'Keep this';
    b.hunt().pauseTimer(start.add(const Duration(seconds: 100)));
    b.send(a);
    a.send(b);
    expect(a.hunt().isTimerRunning, isFalse);
    expect(a.hunt().elapsedSeconds, closeTo(100, 0.001));
    expect(b.hunt().notes, 'Keep this');
    final h = a.hunt()..startTimer(start);
    h.correctTime(30, start.add(const Duration(seconds: 20)));
    expect(h.elapsed(start.add(const Duration(seconds: 10))), 30);
    expect(h.elapsed(start.add(const Duration(seconds: 25))), 35);
    h.setOnHold(true);
    a.send(b);
    expect(b.hunt().isTimerRunning, isFalse);
  });

  test('Counter fixtures and intentional decrease', () {
    for (final List row in fixture['counters']) {
      final a = device(), b = device();
      a.create().encounters = row[0];
      a.send(b);
      a.hunt().encounters = row[1];
      b.hunt().encounters = row[2];
      b.send(a);
      if (row[3] != null) {
        expect(a.hunt().encounters, row[3]);
        a.send(b);
        a.hunt().encounters = 1;
        a.send(b);
        expect(b.hunt().encounters, 1);
      } else {
        expect(a.hunt().encounters, 0);
        expect(a.ledger.conflicts.length, 1);
      }
    }
  });

  test('Preferences, saved filters and local isolation', () async {
    for (final e in (fixture['preferences'] as Map).entries) {
      expect(preferenceID(e.key), e.value);
    }
    final a = device(), b = device(), c = device();
    final h = b.create();
    final filter = SavedFilter(name: 'Mine', filter: CollectionFilter());
    a.store
      ..savedFilters = [filter]
      ..charmGames = {'scarlet'}
      ..randomShinyExcludedGames = {'violet'}
      ..lastGame = Game.ruby;
    b.store.charmGames = {'gold'};
    for (final (d, v) in [(a, 'grid'), (b, 'list')]) {
      d.store
        ..collectionLayout = v
        ..checks = v == 'grid';
    }
    a.send(b);
    b.send(c);
    expect(c.store.charmGames, {'gold', 'scarlet'});
    expect(c.store.randomShinyExcludedGames, {'violet'});
    expect(c.store.lastGameRaw, 'ruby');
    expect(h.settings.shinyCharm, isFalse);
    expect([for (final f in c.store.savedFilters) f.toJson()], [filter.toJson()]);
    expect(b.store.collectionLayout, 'list');
    expect(b.store.checks, isFalse);
    a.store
      ..charmGames = {}
      ..savedFilters = [];
    a.send(b);
    b.send(c);
    expect(c.store.charmGames, {'gold'});
    expect(c.store.savedFilters, isEmpty);
    expect(b.versions(), c.versions());
  });

  test('Protocol 1 metadata upgrade', () {
    for (final Json row in fixture['migration']) {
      final d = device();
      final h = d.create();
      final data = h.toJson();
      d.ledger.meta['hunt:${h.id}'] = {
        'hash': digest(data),
        'version': {d.id: row['oldVersion']},
      };
      if (row['running']) h.startTimer();
      for (int i = 0; i < 2; i++) {
        final item = d.refresh().values.single;
        expect(item['version'][d.id], row['newVersion']);
        expect(item['fields'], isNotEmpty);
      }
    }
  });

  test('Version gate before sync', () {
    expect(compatible({'protocol': 1, 'dataVersion': 2}), isFalse);
    expect(compatible({'protocol': 2, 'dataVersion': 3}), isFalse);
    expect(compatible({'protocol': 2, 'dataVersion': 2}), isFalse);
    expect(compatible({'protocol': 4, 'dataVersion': 4}), isTrue);
    expect(versions, {'protocol': 4, 'dataVersion': 4});
  });

  test('Timer conflict and invalid field clock', () async {
    final a = device(), b = device();
    final start = at(1000000);
    a.create().startTimer(start);
    a.send(b);
    a.hunt().pauseTimer(start.add(const Duration(seconds: 80)));
    b.hunt().correctTime(20, start.add(const Duration(seconds: 30)));
    b.send(a);
    final k = a.ledger.conflicts.keys.single;
    final Json conflict = copy(a.ledger.conflicts[k]) as Json;
    expect(a.hunt().isTimerRunning, isFalse);
    await a.ledger.resolve(k, 'This Device');
    a.send(b);
    expect(b.hunt().isTimerRunning, isFalse);
    expect(b.hunt().elapsedSeconds, 80);
    final malformed = {
      ...conflict,
      'fields': {
        ...conflict['fields'],
        'elapsedSeconds': {newUUID(): 1},
      },
    };
    expect(() => a.ledger.receive(malformed), throwsFormatException);
  });

  test('Shiny and hunt travel together', () {
    final a = device(), b = device();
    final hunt = a.create()..elapsedSeconds = 120;
    a.store.records.add(hunt.recordShiny(pokemonID: 1, isTarget: false));
    a.send(b);
    final other = b.hunt();
    expect(other.lastShinyElapsed, 120);
    other.correctTime(300);
    b.store.records.add(other.recordShiny(pokemonID: 25, isTarget: true));
    b.send(a);
    expect(a.hunt().isActive, isFalse);
    final records = a.store.records;
    expect([for (final r in records) r.elapsedSeconds]..sort(), [120, 180]);
    expect(records.every((r) => r.huntID == hunt.id), isTrue);
  });

  test('Concurrent reply does not echo', () {
    final a = device(), b = device();
    final hunt = a.create();
    a.send(b);
    hunt.notes = 'A';
    b.hunt().notes = 'B';
    Json inventory = {};
    final sent = a.refresh().values.single;
    inventory = join(inventory, sent['version']);
    inventory = join(inventory, b.refresh().values.single['version']);
    expect(covers(inventory, sent['version']), isTrue);
    hunt.notes = 'C';
    expect(covers(inventory, a.refresh().values.single['version']), isFalse);
  });
}
