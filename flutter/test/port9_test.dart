import 'dart:io';

import 'package:poketracker/ui/sync_screen.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/models/donuts.dart';
import 'package:poketracker/data/sprite_store.dart';
import 'package:poketracker/models/caught_record.dart';

import 'live_sync_test.dart' show Device;

import 'package:poketracker/ui/features.dart' show profileTitle;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadCatalog();
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
  });
  test('upgrade covers both versions since 0.8.14', () {
    final text = whatsNew(File('assets/CHANGELOG.md').readAsStringSync(), '0.8.14');
    expect(text, contains('0.8.15'));
    expect(text, contains('0.9.0'));
    expect(text, isNot(contains('0.8.14\n')));
    final rows = noteRows(releaseNotes(File('assets/CHANGELOG.md').readAsStringSync(), '0.8.14'));
    expect(rows.first, (NoteKind.heading, 'Added'));
    expect(rows, contains((NoteKind.version, '0.8.15')));
    // Wrapped lines of the changelog run on in one bullet.
    final lists = rows.firstWhere((r) => r.$2.startsWith('**Several wishlists**'));
    expect(lists.$2, contains('on several of them.'));
    // Only what these two apps have.
    expect(text, contains('0.9.8'));
    expect(text, isNot(contains('On the Mac')));
    expect(text, isNot(contains('iOS 26')));
  });
  test('Dex excludes battle forms from catches', () {
    expect(Pokedex.shared.entries.length, 1158);
    for (final f in battleForms.values) {
      expect(Pokedex.shared.entry(f['id']), isNull);
      expect(Pokedex.shared.entry(f['of']), isNotNull);
    }
    expect(SpriteStyle.blackWhiteMoving.remoteURL(843, false).path, endsWith('.png'));
  });
  test('donut power probabilities', () {
    expect(donuts['berries'].length, 66);
    double pct(List<int> f, String key) => donutChances(f)[key]!.reduce((a, b) => a + b) * 100;
    expect(pct([760, 80, 80, 40, 0], 'sparkling'), closeTo(98.13, .01));
    final berries = (donuts['berries'] as List).where(
      (b) => ['Hyper Tanga Berry', 'Hyper Haban Berry'].contains(b['n']),
    );
    final mix = [for (int i = 0; i < 5; i++) berries.fold<int>(0, (n, b) => n + 4 * (b['f'][i] as int))];
    expect(pct(mix, 'sparkling'), closeTo(84.42, .01));
    expect(pct(mix, 'catching'), closeTo(95.78, .01));
  });
  test('optional EVs survive old client', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = Device(dir), b = Device(dir);
    final ev = [252, 0, 4, 0, 0, 252];
    a.store.records.add(CaughtRecord(pokemonID: 25, extra: {'evs': ev}));
    a.send(b);
    b.store.records.first.extra.clear();
    b.store.records.first.notes = 'older';
    b.send(a);
    expect(a.store.records.first.extra['evs'], ev);
  });

  test('A save file without a name of its own shows its game or region', () {
    expect(profileTitle({'game': 'soulSilver', 'name': ''}), 'SoulSilver');
    expect(profileTitle({'game': 'soulSilver', 'name': 'SoulSilver', 'asRegion': true}), 'Johto');
    expect(profileTitle({'game': 'soulSilver', 'name': 'Mine', 'asRegion': true}), 'Mine');
  });
}
