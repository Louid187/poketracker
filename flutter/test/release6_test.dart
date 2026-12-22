import 'dart:convert';
import 'dart:io';

import 'package:poketracker/data/app_store.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/backup.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/collection_filter.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/ui/sync_screen.dart';

import 'live_sync_test.dart' show Device;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadCatalog();
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
  });
  test('Bundled catalog, mascots, eggs, locks and gender rules', () {
    for (final name in ['availability', 'regional-dexes', 'balls', 'shiny-locks', 'odds', 'pokedex']) {
      expect(File('assets/$name.json').readAsBytesSync(), File('../shared/data/$name.json').readAsBytesSync());
    }
    for (final g in Game.values) {
      expect(species[g.table['mascot']], isNotNull);
    }
    expect(genders(81), ['genderless']);
    expect(genders(29), ['female']);
    expect(genders(32), ['male']);
    expect(genders(25), hasLength(2));
    expect(balls.first['id'], 'poke');
    for (final id in [249, 132]) {
      expect(species[id]['eggs'], false);
    }
    for (final id in [172, 31]) {
      expect(species[id]['eggs'], isNot(false));
    }
    expect(warning(494, Game.gold), isNotNull);
    expect(best(Game.scarlet, HuntMethod.masuda).oneIn, closeTo(512, 1));
    expect(supports('sosChain', 'sos', true, []), true);
  });
  test('Direct 0.4.0 upgrade preserves saved hunts, running timer, catches and link identity', () async {
    final dir = Directory.systemTemp.createTempSync('pt-upgrade');
    addTearDown(() => dir.deleteSync(recursive: true));
    final device = newUUID(), hunt = newUUID(), record = newUUID();
    final start = DateTime.utc(2026, 1, 1);
    final file = File('${dir.path}/data.json');
    await file.writeAsString(
      jsonEncode({
        'version': 2,
        'exportedAt': formatDate(start),
        'hunts': [
          {
            'id': hunt,
            'pokemonID': 25,
            'game': 'gold',
            'method': 'randomEncounter',
            'startedAt': formatDate(start),
            'timerStartedAt': formatDate(start),
            'elapsedSeconds': 30,
            'encounters': 19,
          },
        ],
        'shinies': [
          {'id': record, 'pokemonID': 1, 'game': 'gold', 'date': formatDate(start)},
        ],
        'plans': [],
        'sync': {'device': device},
      }),
    );
    await File('${dir.path}/settings.json').writeAsString(jsonEncode({'seen': '0.4.0', 'checkUpdates': false}));
    final before = await AppStore.open(dir);
    expect(before.seen, '0.4.0');
    expect(before.checks, false);
    await before.save();
    final after = await AppStore.open(dir);
    expect(after.hunts.single.id, hunt);
    expect(after.hunts.single.encounters, 19);
    expect(after.hunts.single.timerStartedAt!.toUtc(), start);
    expect(after.records.single.id, record);
    expect(after.sync['device'], device);
    expect(after.data.profiles, isEmpty);
    expect(after.data.cards, isEmpty);
  });
  test('Combined notes since 0.6.0 with current upgrade instructions', () {
    final text = File('assets/CHANGELOG.md').readAsStringSync();
    expect(text, File('../CHANGELOG.md').readAsStringSync());
    final notes = whatsNew(text, '0.6.0');
    for (final key in [
      'Achievements',
      'Egg Helper',
      'Test Mode',
      'Odds So Far',
      'Trash',
      'Only Generation',
      'Boxes',
      for (var i = 1; i <= 9; i++) '0.6.$i',
      '0.7.0',
      '0.7.1',
    ]) {
      expect(notes, contains(key));
    }
    expect(notes, isNot(contains('Test Layout')));
    expect(notes, isNot(contains('later release')));
  });
  test('Backup, protocol 4, profile progress and deletion', () async {
    final dir = Directory.systemTemp.createTempSync('pt6');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = Device(dir), b = Device(Directory('${dir.path}/b'));
    final profile = <String, dynamic>{
      ...fresh(),
      'game': 'gold',
      'registered': [10],
      'name': 'Gold',
    };
    final id = profile['id'];
    a.store.data.profiles.add(profile);
    a.create()
      ..game = Game.gold
      ..extra['profileID'] = id;
    final r = CaughtRecord(
      pokemonID: 1,
      evolvedToPokemonID: 3,
      gameRaw: 'gold',
      methodRaw: 'randomEncounter',
      oddsLabel: '≈1/100',
      encounters: 10,
      extra: {
        'profileID': id,
        'tags': ['Blue'],
        'gender': 'male',
        'ball': 'poke',
      },
    );
    a.store.records.add(r);
    a.store.data.wishes.add({...fresh(), 'pokemonID': 25, 'priority': 'high', 'notes': ''});
    a.store.data.cards.add({
      ...fresh(),
      'size': 3,
      'cells': [1, 2, 3, 4, 0, 6, 7, 8, 9],
      'name': 'test',
    });
    final data = Backup.load(a.store.exportBackup());
    expect(data.profiles.single, profile);
    expect(data.shinies.single.extra, r.extra);
    final progress = Progress(profile, data.shinies);
    expect(progress.owned, contains(3));
    expect(progress.registered, containsAll([1, 2, 10]));
    expect(progress.total, contains(151)); // Mythicals count since 0.7.3.
    expect(luck(r), closeTo(.90438, .0001));
    final f = CollectionFilter()
      ..balls = {'poke'}
      ..genders = {'male'}
      ..tags = {'Blue'};
    expect(CollectionFilter.fromJson(f.toJson()).matchesRecord(r), true);
    a.send(b);
    expect(b.store.data.cards.single, data.cards.single);
    expect(b.store.data.wishes.single, data.wishes.single);
    expect(b.store.data.profiles.single, profile);
    expect(b.store.records.single.extra, r.extra);
    profile['name'] = 'Changed';
    a.send(b);
    expect(b.store.data.profiles.single['name'], 'Changed');
    await a.store.deleteProfile(id);
    a.send(b);
    expect(b.store.data.profiles, isEmpty);
    expect(b.store.records.single.extra.containsKey('profileID'), false);
    expect(b.hunt().extra.containsKey('profileID'), false);
  });
  test('Date limits, forms, bingo lines and normalized tags', () {
    final r = CaughtRecord(pokemonID: 1, evolvedToPokemonID: 2, date: DateTime.utc(2025), gameRaw: 'gold');
    final w = {'pokemonID': 2, 'game': 'gold', 'createdAt': formatDate(r.date)};
    expect(fulfilled(w, [r]), false);
    expect(shinyIDs([r], since: formatDate(r.date)), containsAll([1, 2]));
    r.date = DateTime.utc(2026);
    expect(fulfilled(w, [r]), true);
    r.dateUnknown = true;
    expect(fulfilled(w, [r]), false);
    expect(lines(List.filled(9, true), 3), 8);
    expect(cleanTags([' x ', 'Alpha', 'X', '']), ['Alpha', 'x']);
  });
  test('Conditions, shared slot weights and level ranges', () {
    final t = TableData(
      {
        'methods': {
          'walk': {'random': true},
        },
        'conditions': {
          'rain': {'group': 'Weather', 'default': false},
        },
      },
      {
        'method': 'walk',
        'entries': [
          {'p': 1, 'min': 2, 'max': 3, 's': 1, 'r': 60},
          {
            'p': 2,
            'min': 2,
            'max': 3,
            's': 1,
            'r': 60,
            'c': ['rain'],
          },
          {'p': 1, 'min': 1, 'max': 8, 's': 2, 'r': 40},
        ],
      },
    );
    expect(t.initial['Weather'], '');
    expect(t.rows({}).single['rate'], 100);
    final rows = t.rows({'Weather': 'rain'});
    expect(rows.first['rate'], 70);
    expect(rows.first['max'], 8);
    expect(rows.last['rate'], 30);
  });
  test('Every shared encounter table evaluates offline', () {
    for (final g in encounterGames) {
      final data = jsonDecode(File('../shared/data/encounters/${g.raw}.json').readAsStringSync());
      for (final loc in data['locations']) {
        for (final area in loc['areas']) {
          for (final table in area['tables']) {
            final t = TableData(data, table);
            final rows = t.rows({});
            if (t.random && rows.isNotEmpty) {
              if ((table['entries'] as List).every((e) => e['r'] == null)) {
                expect(rows.every((r) => r['rate'] == 0), true, reason: g.raw);
              } else {
                expect(rows.fold<double>(0, (sum, r) => sum + r['rate']), closeTo(100, .001), reason: g.raw);
              }
            }
          }
        }
      }
    }
  });
}
