import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/models/backup.dart';
import 'package:poketracker/models/caught_record.dart';

/// A backup as iOS 0.3.2 writes it (trimmed), plus a key from a future version.
const iosBackup = '''
{
  "exportedAt" : "2026-12-20T10:15:30Z",
  "hunts" : [ { "id" : "AAAAAAAA-0000-4000-8000-000000000001", "pokemonID" : 25, "game" : "scarlet",
    "method" : "masuda", "settings" : { "shinyCharm" : true }, "encounters" : 812,
    "phaseStartEncounters" : 0, "chain" : 0, "increment" : 1, "startedAt" : "2026-12-01T08:00:00Z",
    "elapsedSeconds" : 3600.5, "completedAt" : "2026-12-02T08:00:00Z", "notes" : "" } ],
  "plans" : [ { "id" : "CCCCCCCC-0000-4000-8000-000000000003", "importedAt" : "2026-12-20T09:00:00Z",
    "checked" : [ "0-0-0" ], "file" : { "title" : "Living Dex", "game" : "alphaSapphire", "steps" : [] } } ],
  "shinies" : [
    { "id" : "BBBBBBBB-0000-4000-8000-000000000002", "pokemonID" : 25, "game" : "scarlet", "method" : "masuda",
      "encounters" : 812, "totalHuntEncounters" : 812, "oddsLabel" : "1/512", "date" : "2026-12-02T08:00:00Z",
      "elapsedSeconds" : 3600.5, "huntID" : "AAAAAAAA-0000-4000-8000-000000000001", "isPhase" : false,
      "nickname" : "Sparky", "notes" : "", "isShiny" : true, "needsEvolution" : true, "dateUnknown" : false,
      "durationUnknown" : false, "shinyCharm" : true, "currentlyIn" : "home", "foundByChance" : false,
      "speciesEncounters" : 0, "futureField" : { "x" : 1 } },
    { "id" : "dddddddd-0000-4000-8000-000000000004", "pokemonID" : 1, "game" : "fireRed",
      "encounters" : 0, "totalHuntEncounters" : 0, "oddsLabel" : "", "date" : "2026-11-30T12:00:00Z",
      "elapsedSeconds" : 0, "isPhase" : false, "nickname" : "", "notes" : "", "isShiny" : false }
  ],
  "version" : 2
}
''';

void main() {
  test('reads every field of an iOS backup', () {
    final b = Backup.load(iosBackup);
    expect(b.hunts, hasLength(1));
    expect(b.plans, hasLength(1));
    expect(b.shinies, hasLength(2));
    final pika = b.shinies.first;
    expect(pika.pokemonID, 25);
    expect(pika.methodRaw, 'masuda');
    expect(pika.huntID, 'AAAAAAAA-0000-4000-8000-000000000001');
    expect(pika.nickname, 'Sparky');
    expect(pika.needsEvolution, isTrue);
    expect(pika.shinyCharm, isTrue);
    expect(pika.currentlyIn?.isHome, isTrue);
    expect(pika.gameLabel, 'Scarlet → Pokémon HOME');
    expect(pika.isChance, isFalse);
    expect(pika.elapsedSeconds, 3600.5);
    final bulba = b.shinies.last;
    expect(bulba.id, 'DDDDDDDD-0000-4000-8000-000000000004');
    expect(bulba.isShiny, isFalse);
    expect(bulba.methodRaw, isNull);
    expect(bulba.foundByChance, isFalse); // missing → false for normal catches
  });

  test('round-trips without losing anything', () {
    final first = Backup.load(iosBackup);
    final again = jsonDecode(first.encode()) as Map<String, dynamic>;
    final original = jsonDecode(iosBackup) as Map<String, dynamic>;
    final hunt = (again['hunts'] as List).first as Map<String, dynamic>;
    final origHunt = (original['hunts'] as List).first as Map<String, dynamic>;
    for (final key in origHunt.keys) {
      if (key == 'settings') continue;
      expect(hunt[key], origHunt[key], reason: key);
    }
    expect((hunt['settings'] as Map)['shinyCharm'], isTrue);
    expect((hunt['settings'] as Map).keys, containsAll(['lure', 'sparklingPower', 'researchLevel']));
    expect(again['plans'], original['plans']);
    final s = (again['shinies'] as List).first as Map<String, dynamic>;
    expect(s['futureField'], {'x': 1});
    expect(s['date'], '2026-12-02T08:00:00Z');
    expect(s['currentlyIn'], 'home');
    expect(s.containsKey('phaseOfPokemonID'), isFalse);
    expect(again['version'], 2);
  });

  test('old records get the iOS defaults', () {
    final r = CaughtRecord.fromJson({
      'id': 'x',
      'pokemonID': 4,
      'game': 'gold',
      'encounters': 0,
      'totalHuntEncounters': 0,
      'oddsLabel': '',
      'date': '2025-01-01T00:00:00Z',
      'elapsedSeconds': 0,
      'isPhase': false,
      'nickname': '',
      'notes': '',
    });
    expect(r.isShiny, isTrue); // 0.0.1 backups were all shiny
    expect(r.foundByChance, isTrue); // shiny, no hunt, no method
    expect(r.methodName, 'Chance');
  });

  test('restore only adds new items and never overwrites', () {
    final store = Backup.load(iosBackup);
    store.shinies.first.nickname = 'Changed';
    final added = store.restore(Backup.load(iosBackup));
    expect(added, 0);
    expect(store.shinies.first.nickname, 'Changed');

    final empty = Backup();
    expect(empty.restore(Backup.load(iosBackup)), 4);
  });

  test('version 1 backups split hunt times per shiny', () {
    final b = Backup.load(iosBackup)..version = 1;
    final h = b.hunts.first.id;
    b.shinies
      ..clear()
      ..addAll([
        CaughtRecord(pokemonID: 25, huntID: h, date: DateTime.utc(2026, 1, 1), elapsedSeconds: 100),
        CaughtRecord(pokemonID: 25, huntID: h, date: DateTime.utc(2026, 1, 2), elapsedSeconds: 250),
      ]);
    final target = Backup();
    target.restore(b);
    expect(target.shinies.map((r) => r.elapsedSeconds), [100, 150]);
    expect(target.hunts.first.lastShinyElapsed, 250);
  });

  test('dates are written the way Swift reads them', () {
    expect(formatDate(DateTime.utc(2026, 12, 20, 10, 15, 30, 123)), '2026-12-20T10:15:30Z');
    expect(newUUID(), matches(RegExp(r'^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$')));
  });
}
