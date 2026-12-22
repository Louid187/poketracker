import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/collection_filter.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/pokedex.dart';

final dex = Pokedex.fromJsonString('''[
  {"id":1,"dex":1,"name":"Bulbasaur","form":null,"generation":1,"types":["grass","poison"]},
  {"id":2,"dex":2,"name":"Ivysaur","form":null,"generation":1,"types":["grass","poison"],"from":1},
  {"id":3,"dex":3,"name":"Venusaur","form":null,"generation":1,"types":["grass","poison"],"from":2},
  {"id":25,"dex":25,"name":"Pikachu","form":null,"generation":1,"types":["electric"]},
  {"id":10100,"dex":26,"name":"Raichu","form":"Alolan Form","generation":7,"types":["electric","psychic"],"from":25}
]''');

Map<int, List<CaughtRecord>> group(List<CaughtRecord> rs) {
  final m = <int, List<CaughtRecord>>{};
  for (final r in rs) {
    (m[r.currentPokemonID] ??= []).add(r);
  }
  return m;
}

void main() {
  setUpAll(() {
    Pokedex.shared = dex;
  });
  test('pokedex names, search and evolutions', () {
    expect(dex.entry(10100)!.displayName, 'Raichu (Alolan)');
    expect(dex.entry(25)!.dexLabel, '#0025');
    expect(dex.search('#25').map((e) => e.id), [25]);
    expect(dex.search('alolan').map((e) => e.id), [10100]);
    expect(dex.evolutions(1).map((e) => e.id), [2, 3]);
  });

  test('filter status, sections and progress match iOS', () {
    final records = group([
      CaughtRecord(pokemonID: 1, gameRaw: 'fireRed', needsEvolution: true),
      CaughtRecord(pokemonID: 25, gameRaw: 'scarlet', methodRaw: 'masuda', huntID: 'H'),
    ]);
    final f = CollectionFilter();
    expect(f.entries(dex.entries, records), hasLength(5));
    expect(f.progress(dex.entries, records), (2, 5));

    f.status = FilterStatus.missing;
    expect(f.entries(dex.entries, records).map((e) => e.id), [2, 3, 10100]);

    f
      ..status = FilterStatus.all
      ..includeForms = false
      ..caughtIn = {'scarlet'};
    expect(f.entries(dex.entries, records).map((e) => e.id), [25]);
    expect(f.progress(dex.entries, records), (1, 4));
    expect(f.activeCount, 2);

    final chance = CollectionFilter()..foundBy = FoundBy.chance;
    expect(chance.entries(dex.entries, records).map((e) => e.id), [1]);
    final needs = CollectionFilter()..status = FilterStatus.needsEvolution;
    expect(needs.entries(dex.entries, records).map((e) => e.id), [1]);
  });

  test('evolved records are listed under the evolved form', () {
    final r = CaughtRecord(pokemonID: 25, evolvedToPokemonID: 10100);
    expect(group([r]).keys, [10100]);
  });

  test('filter json round trip keeps every section', () {
    final f = CollectionFilter()
      ..status = FilterStatus.caught
      ..generations = {1, 7}
      ..flags = {FilterFlag.phase}
      ..dateFrom = DateTime.utc(2026, 1, 1)
      ..minEncounters = 10;
    final back = CollectionFilter.fromJson(f.toJson());
    expect(back.toJson(), f.toJson());
    expect(CollectionFilter.fromJson({}).isEmpty, isTrue);
  });

  test('games and methods', () {
    expect(Game.fromRaw('legendsZA')!.displayName, 'Legends: Z-A');
    expect(HuntMethod.randomEncounter.nameIn(Game.scarlet), 'Overworld');
    expect(Game.letsGoEevee.methods.first, HuntMethod.catchCombo);
    expect(Game.emerald.hasShinyCharm, isFalse);
    expect(Game.byGeneration.first.$1, 9);
  });
}
