// The Swift tests of iOS 0.9.1 to 0.9.8 (apple/PokeTrackerTests), offline.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/data/sync.dart';
import 'package:poketracker/models/backup.dart';
import 'package:poketracker/models/battle_facts.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/customizing.dart';
import 'package:poketracker/models/exclusives.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/global_search.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/places.dart';
import 'package:poketracker/models/plan_maker.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/models/route_plan.dart';
import 'package:poketracker/models/run.dart';
import 'package:poketracker/models/safari.dart';
import 'package:poketracker/models/showdown.dart';
import 'package:poketracker/models/stats.dart';
import 'package:poketracker/models/stats_layout.dart';
import 'package:poketracker/models/team.dart';
import 'package:poketracker/models/terms.dart';

import 'live_sync_test.dart' show Device;

Map<String, dynamic> shared(String path) => jsonDecode(File('../shared/data/$path').readAsStringSync());
int move(String name) =>
    int.parse((facts['moves'] as Map).entries.firstWhere((e) => e.value['en'] == name).key as String);
CaughtRecord caught(int id, Game g, {bool shiny = false, Map<String, dynamic> extra = const {}}) => CaughtRecord(
  pokemonID: id,
  isShiny: shiny,
  gameRaw: g.raw,
  date: DateTime.now(),
  extra: {...extra},
);

const sample = '''
=== [gen4ou] Johto Team ===

Beetle (Heracross) (M) @ Black Belt
Ability: Guts
Level: 40
Shiny: Yes
EVs: 252 Atk / 4 SpD / 252 Spe
Adamant Nature
IVs: 0 SpA
- Close Combat
- Megahorn
- Rock Slide
- Night Slash

Rotom-Wash @ Leftovers
Ability: Levitate
Tera Type: Water
- Hydro Pump
- Hidden Power [Ice]
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadCatalog();
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
  });

  group('Version exclusives', () {
    int? facing(int id, Game left) => VersionPair.rows(
      VersionPair.linesOf(left),
      VersionPair.linesOf(VersionPair.all.firstWhere((p) => p.left == left).right),
    ).where((r) => r.left?.contains(id) == true).firstOrNull?.right?.first;
    test('pairs and known ones', () {
      expect(VersionPair.all.length, 15);
      for (final p in VersionPair.all) {
        final a = exclusivesOf(p.left), b = exclusivesOf(p.right);
        expect([a.isEmpty, b.isEmpty, a.any(b.contains)], [false, false, false], reason: p.name);
        final rows = VersionPair.rows(VersionPair.linesOf(p.left), VersionPair.linesOf(p.right));
        expect([for (final r in rows) ?r.left].length, VersionPair.linesOf(p.left).length);
        expect([for (final r in rows) ?r.right].length, VersionPair.linesOf(p.right).length);
      }
      expect(exclusivesOf(Game.diamond), containsAll([408, 409, 483]));
      expect(exclusivesOf(Game.x), containsAll([127, 345, 347, 716]));
      expect(exclusivesOf(Game.shield), containsAll([792, 842, 889]));
      expect(exclusivesOf(Game.shield).any([10025, 765, 766].contains), false);
      expect(VersionPair.start(Game.soulSilver)!.left, Game.heartGold);
      expect(VersionPair.start(Game.crystal)!.third, Game.crystal);
      expect(VersionPair.start(Game.legendsZA)!.left, Game.scarlet);
    });
    test('lines and facing Pokémon', () {
      expect(VersionPair.lines([248, 246, 247, 207]), [
        [207],
        [246, 247, 248],
      ]);
      expect(VersionPair.lines([10103, 10104, 1007]), [
        [10103, 10104],
        [1007],
      ]);
      final sword = [for (final l in VersionPair.linesOf(Game.sword)) l.join(',')];
      expect(sword, containsAll(['10166,865', '83']));
      for (final (id, g, other) in [
        (335, Game.ruby, 336), (335, Game.omegaRuby, 336), (335, Game.brilliantDiamond, 336), (311, Game.black, 312),
        (338, Game.sword, 337), (371, Game.sword, 443), (633, Game.sword, 246), (246, Game.diamond, 371),
        (246, Game.scarlet, 371), (408, Game.omegaRuby, null), (10103, Game.sun, 10101), (207, Game.heartGold, 225),
        (127, Game.x, 214), (1007, Game.scarlet, 1008), //
      ]) {
        expect(facing(id, g), other, reason: '$id ${g.raw}');
      }
    });
  });

  group('Terms', () {
    tearDown(() => setLanguage(''));
    test('places, steps and search', () {
      expect(placeName('Abandoned Ship (Room 1)', terms['de']), 'Schiffswrack (Room 1)');
      expect(placeName('Route 220', terms['es']), 'Ruta 220');
      expect(stepText('Use Fire Stone', terms['de']), 'Use Feuerstein');
      final f = findFacts([]);
      for (final (t, k) in [
        ('Donnerblitz', FindKind.moves),
        ('Hyperball', FindKind.items),
        ('ハイパーボール', FindKind.items),
        ('10まんボルト', FindKind.moves),
      ]) {
        expect(findAll(t, f).best?.kind, k, reason: t);
      }
    });
    test('changing the language keeps English', () {
      setLanguage('de');
      expect(facts['moves']['${move('Thunderbolt')}']['n'], 'Donnerblitz');
      expect(findAll('thunderbolt', findFacts([])).best?.kind, FindKind.moves);
      expect(Showdown.read(sample, Game.heartGold).unknown, isEmpty);
    });
  });

  group('Search', () {
    List<FindEntry> own({List<CaughtRecord> records = const [], List<Map<String, dynamic>> profiles = const []}) => [
      ...findOwn([], records, profiles, [], [], [], (p) => p['name']),
      ...findFacts([]),
    ];
    test('facts', () {
      final f = own();
      expect(findAll('pikachu', f).best?.target, 25);
      expect(findAll('char', f).best?.kind, FindKind.pokemon);
      expect(findAll('25', f).best?.target, 25);
      expect(findAll('thunderbolt', f).best?.kind, FindKind.moves);
      expect(findAll('master ball', f).best?.kind, FindKind.items);
      expect(findAll('intimidate', f).best?.kind, FindKind.abilities);
      expect(findAll('p', f).best, null);
      expect(findAll('xqzzzv', f).best, null);
      final hit = findAll('Glumanda', f).best;
      expect([hit?.target, hit?.found, hit?.lang != null], [4, 'Glumanda', true]);
      expect(findAll('Gluman', f).best?.target, 4);
    });
    test('own texts', () {
      final r = caught(25, Game.scarlet, extra: {
        'tags': ['Favorite Ones'],
        'collector': {'trainer': 'Zorblax'},
      })
        ..nickname = 'Sparky Boy'
        ..notes = 'Found while waiting for the train';
      for (final t in ['sparky', 'waiting for the train', 'favorite ones', 'zorblax']) {
        expect(findAll(t, own(records: [r])).best?.target, r, reason: t);
      }
      expect(findAll('waiting for the train', own(records: [r])).best?.found, r.notes);
      final plain = findAll('pikachu', own(records: [caught(25, Game.scarlet)]));
      expect(plain.groups.any((g) => g.$1 == FindKind.catches), false);
      final p = {'id': newUUID(), 'game': 'violet', 'name': 'Second Run'};
      expect(findAll('second run', own(profiles: [p])).best?.target, p);
    });
  });

  group('Places', () {
    test('Scarlet rates', () {
      final f = shared('encounters/scarlet.json');
      final area = (f['locations'] as List)
          .firstWhere((l) => l['name'] == 'South Province (Area One)')['areas']
          .firstWhere((a) => a['name'] == '');
      final table = area['tables'].firstWhere((t) => t['method'] == 'overworld'), data = TableData(f, table);
      expect(data.options[habitat]!.length, greaterThan(5));
      final rows = data.rows({...data.initial, habitat: 'habitat-prairie', 'Time': 'time-day'});
      expect(rows.first['id'], 915);
      expect(rows.first['rate'], closeTo(25.3, .1));
      expect(rows.firstWhere((r) => r['id'] == 440)['rate'], closeTo(.3, .1));
      final need = needOf(f, table, 915);
      expect(need.conditions.where((c) => c.$1 == habitat).length, 1);
      final best = [
        for (final h in data.options[habitat]!)
          for (final r in data.rows({...data.initial, habitat: h, 'Time': 'time-day'}))
            if (r['id'] == 915) r['rate'] as num,
      ].reduce((a, b) => a > b ? a : b);
      expect(need.rate, closeTo(best, .001));
    });
    test('the radar needs grass', () {
      final d = shared('encounters/diamond.json'), x = shared('encounters/x.json');
      bool radar(Map<String, dynamic> f, int id) => fileSupports(f, 'pokeRadar', id);
      expect([radar(d, 95), radar(d, 201), radar(d, 396), radar(d, 459)], [false, false, true, true]);
      expect([radar(x, 703), radar(x, 659)], [false, true]);
      expect(fileSupports(d, 'randomEncounter', 95), true);
    });
    test('ways at a place', () {
      final f = shared('encounters/soulSilver.json'), ways = waysAt(f, 'Route 29');
      expect(ways.first.name, 'Walking');
      final rates = [for (final p in ways.first.pokemon) p.rate ?? 101];
      expect(rates, [...rates]..sort((a, b) => b.compareTo(a)));
      expect(ways.first.pokemon.any((p) => p.id == 16), true);
      expect(waysAt(f, 'Nowhere'), isEmpty);
    });
  });

  group('Stats', () {
    test('luck goes by odds', () {
      CaughtRecord shiny(int id, int n, String odds, String method) =>
          caught(id, Game.legendsArceus, shiny: true)
            ..encounters = n
            ..oddsLabel = odds
            ..methodRaw = method;
      final psyduck = shiny(54, 2, '1/158', 'massOutbreak'), wild = shiny(16, 2, '1/4096', 'randomEncounter');
      final s = ShinyStats([
        psyduck, wild, shiny(1, 3000, '1/4096', 'randomEncounter'), shiny(4, 1000, '1/158', 'randomEncounter'), //
      ], []);
      expect([for (final r in s.ranking) r.$1.pokemonID], [16, 54, 1, 4]);
      expect([s.luckiest?.pokemonID, s.unluckiest?.pokemonID, s.longest?.pokemonID], [16, 4, 1]);
      expect(luckOneIn(wild), '1 in 2,048');
      expect(luckOneIn(psyduck), startsWith('≤ 1 in '));
      expect(luckChance(psyduck), startsWith('≥ '));
    });
    test('saved and read', () {
      expect(StatsLayout.read('').tiles, StatsLayout.usual.tiles);
      final l = StatsLayout.read('')
        ..move('games', 'today')
        ..resize('calendar', TileSize.small)
        ..resize('phases', TileSize.large);
      expect(l.tiles.first.kind, StatKind.games);
      expect(l.tiles.firstWhere((t) => t.kind == StatKind.phases).size, TileSize.small);
      expect(StatsLayout.read(l.raw).tiles, l.tiles);
      expect(StatsLayout.read(StatsLayout([]).raw).tiles, isEmpty);
      expect(StatsLayout.read('1;later=h,today=w,today=s,phases=l').tiles, [
        StatTile.of(StatKind.today, TileSize.wide),
      ]);
      expect(StatsLayout.usual.missing.toSet(), {
        StatKind.unluckiest, StatKind.ranking, StatKind.balls, StatKind.types, //
      });
    });
    test('pinned goals', () {
      final l = StatsLayout.usual.withPins(['shiny.gen1', 'normal.dex', 'shiny.types']);
      expect([for (final t in l.tiles) ?t.goalID], ['normal.dex', 'shiny.types']);
      expect(l.withPins(['shiny.gen1']).tiles, StatsLayout.usual.tiles);
      expect(StatsLayout.read(l.raw).tiles, l.tiles);
      expect(StatsLayout([StatTile.of(StatKind.today)]).withPins(['shiny.gen1']).tiles.last.goalID, 'shiny.gen1');
    });
    test('resizing and rows', () {
      TileSize to(TileSize s, double x, double y) => StatsLayout.sizeFrom(s, x, y, 390, TileSize.values);
      expect(to(TileSize.half, 0, 0), TileSize.half);
      expect(to(TileSize.half, 150, 10), TileSize.wide);
      expect(to(TileSize.half, 0, 150), TileSize.wide);
      expect(to(TileSize.half, -50, 0), TileSize.small);
      expect(to(TileSize.wide, 0, 80), TileSize.large);
      expect(to(TileSize.large, 0, -80), TileSize.wide);
      expect(to(TileSize.large, -400, 0), TileSize.small);
      expect(StatsLayout.sizeFrom(TileSize.wide, 0, 300, 390, StatKind.phases.sizes), TileSize.wide);
      expect(StatsLayout.rows([3, 3, 6, 2, 2, 2]), [(0, 2), (2, 3), (3, 6)]);
      expect(StatsLayout.rows([2, 3, 2, 6]), [(0, 2), (2, 3), (3, 4)]);
      expect(StatsLayout.rows([]), isEmpty);
    });
  });

  group('Plan maker', () {
    PlanSpot spot(String p, int id, double r, [bool usual = true]) =>
        (place: p, pokemon: id, action: 'catch', value: r, rate: r, usual: usual);
    final spots = [
      spot('A', 16, 40), spot('A', 19, 10), spot('A', 41, 5), spot('B', 19, 50), spot('B', 74, 30), spot('C', 74, 60),
      spot('C', 95, 5, false), spot('D', 95, 5), spot('D', 16, 1, false), //
    ];
    List<List<int>> ids(PlanRoute r) => [
      for (final s in r.stops) [for (final p in s.spots) p.pokemon],
    ];
    test('tapping', () {
      final r = PlanRoute()
        ..toggle('A', spots)
        ..toggle('B', spots);
      expect(ids(r), [
        [16, 19, 41],
        [74],
      ]);
      expect(r.number('B'), 2);
      r.toggle('A', spots);
      expect(ids(r), [
        [19, 74],
      ]);
      final file = r.file('T', Game.heartGold);
      expect(PlanDraft(file, {}).games, [Game.heartGold, Game.soulSilver]);
      expect([for (final i in file.steps[0].stops[0].items) i.pokemon], [19, 74]);
    });
    test('filling', () {
      final few = PlanRoute.filled(true, spots), best = PlanRoute.filled(false, spots);
      expect([for (final s in few.stops) s.place], ['A', 'B', 'D']);
      expect(few.pokemon, {16, 19, 41, 74, 95});
      expect(
        {
          for (final s in best.stops) s.place: [for (final p in s.spots) p.pokemon],
        },
        {
          'A': [16, 41],
          'B': [19],
          'C': [74],
          'D': [95],
        },
      );
      expect(best.stops.first.place, 'A');
    });
    test('spots', () {
      final file = jsonDecode(
        '{"game":"heartGold","methods":{"walk":{"name":"Walking","random":true},"gift":{"name":"Gift","random":false},"npc-trade":{"name":"Trade","random":false}},"conditions":{"swarm-yes":{"name":"During a swarm","group":"Swarm","default":false},"swarm-no":{"name":"No swarm","group":"Swarm","default":true}},"locations":[{"name":"Route 1","areas":[{"name":"","tables":[{"method":"walk","entries":[{"p":16,"min":2,"max":2,"s":1,"r":80},{"p":19,"min":2,"max":2,"s":2,"r":20,"c":["swarm-no"]},{"p":113,"min":2,"max":2,"s":2,"r":20,"c":["swarm-yes"]}]},{"method":"gift","entries":[{"p":133,"min":5,"max":5}]},{"method":"npc-trade","entries":[{"p":95,"min":5,"max":5},{"p":10091,"min":5,"max":5}]}]}]}]}',
      );
      final by = {for (final s in spotsOf(file, {16})) s.pokemon: s};
      expect(by.keys.toSet(), {19, 113, 133, 95, 10091});
      expect(by[19]!.rate, 20);
      expect([for (final i in [19, 113, 133, 95]) by[i]!.usual], [true, false, true, false]);
      expect([by[133]!.action, by[95]!.action], ['gift', 'trade']);
    });
    test('editing', () {
      final file = PlanFile.fromJson({
        'title': 'P',
        'game': 'soulSilver',
        'allowedGames': ['HeartGold'],
        'steps': [
          {
            'title': 'Step 1: A',
            'stops': [
              {
                'title': 'Route 29',
                'items': [
                  {'pokemon': 16},
                  {'pokemon': 132, 'role': 'helper'},
                ],
                'tasks': ['Buy balls', 'Sleep'],
                'sources': [
                  {'url': 'https://example.com'},
                ],
              },
              {
                'title': 'Route 30',
                'items': [
                  {'pokemon': 19},
                ],
              },
            ],
          },
          {'title': 'B', 'stops': []},
        ],
      });
      final checked = {'0.0.h1', '0.0.t1', 'e6.X'}, d = PlanDraft(file, checked);
      expect(jsonEncode(d.file.toJson()), jsonEncode(file.toJson()));
      expect(d.checked, checked);
      final first = d.steps[0].stops[0];
      d.moveStop(first, d.steps[0].stops[1]);
      expect([for (final s in d.steps[0].stops) s.title], ['Route 30', 'Route 29']);
      first.tasks
        ..removeAt(0)
        ..add(DraftTask(' '));
      d.steps[1].stops.add(DraftStop());
      expect(d.checked, {'0.1.h1', '0.1.t0', 'e6.X'});
      expect(d.file.steps[0].stops[1].tasks, ['Sleep']);
      expect(d.file.steps[1].stops, isEmpty);
      d
        ..moveToStep(first, d.steps[1])
        ..nudge(first, -1)
        ..nudge(first, -1);
      expect([for (final s in d.steps[0].stops) s.title], ['Route 30', 'Route 29']);
      final pidgey = first.items[0];
      d
        ..moveToStop(pidgey, d.steps[0].stops[0])
        ..moveItem(pidgey, d.steps[0].stops[0].items[0]);
      expect(
        [
          for (final s in d.steps[0].stops) [for (final i in s.items) i.value.pokemon],
        ],
        [
          [16, 19],
          [132],
        ],
      );
      expect(d.checked, {'0.1.h0', '0.1.t0', 'e6.X'});
    });
  });

  group('Runs', () {
    Run made(String kind, List<String> places) {
      final r = Run.start(kind);
      for (final p in places) {
        r.save(Run.newEncounter(p, pokemon: 16), true);
      }
      return r;
    }

    List<Object?> places(List<Map> l) => [for (final e in l) e['place']];
    test('a team holds six of the living', () {
      final r = made('nuzlocke', [for (int i = 29; i < 36; i++) 'Route $i']);
      String id(int i) => r.encounters[i]['id'];
      expect(r.inTeam.length, 6);
      expect(places(r.inBox), ['Route 35']);
      r.lose(id(0), {'name': 'Falkner', 'level': 9, 'to': 'trainer'});
      expect([r.alive.length, r.graveyard.length, r.inTeam.length], [6, 1, 5]);
      expect(Run.lossText(r.graveyard[0]['lost']), 'Lost to Falkner, Lv. 9');
      r.setTeam(id(6), true);
      expect(r.inTeam.last['place'], 'Route 35');
      r.setTeam(id(0), true);
      expect(r.team.contains(id(0)), false);
      r.lose(id(0), null);
      expect(places(r.inBox), ['Route 29']);
      r.remove(id(1));
      expect([r.encounters.length, r.team.length], [6, 5]);
    });
    test('a missed half breaks the pair', () {
      final r = made('soulLink', ['Route 29']);
      expect(r.alive.length, 1);
      r.encounters[0]['partner'] = {'result': 'missed', 'pokemon': 19};
      expect([r.alive.length, r.inTeam.length, r.graveyard.length], [0, 0, 0]);
      r.json['kind'] = 'nuzlocke';
      expect(r.alive.length, 1);
    });
    test('next place, duplicates and rules', () {
      final all = ['New Bark Town', 'Route 29', 'Route 30', 'Route 31', 'Union Cave'];
      expect(made('nuzlocke', ['New Bark Town']).nextPlace(all), null);
      expect(made('nuzlocke', ['Route 29', 'Union Cave']).nextPlace(all), 'Route 30');
      expect(made('nuzlocke', ['Route 30', 'Route 29']).nextPlace(all), null);
      expect(made('nuzlocke', ['Route 31']).nextPlace(all), null);
      expect(familyOf([17]), {16, 17, 18});
      expect(familyOf([136]), containsAll([133, 134, 135, 136, 196, 700]));
      final r = made('nuzlocke', []);
      expect(r.rulesOn, 5);
      r.json['cap'] = 17;
      expect(r.levelCap, null);
      r.set('levelCap', true);
      expect(r.levelCap, 17);
      r.set('types', true);
      expect(r.rulesOn, 6);
      r.json['kind'] = 'soulLink';
      expect(r.rulesOn, 7);
    });
    test('kept by a device that leaves it out, deleted everywhere', () {
      final p = <String, dynamic>{'game': 'soulSilver', 'name': ''}, r = made('soulLink', ['Route 29']);
      Run.put(p, null);
      expect(p.containsKey('run'), false);
      Run.put(p, r);
      expect(Run.of(p)!.encounters.length, 1);
      Run.put(p, null);
      expect([Run.of(p), p['run']['encounters']], [null, []]);
      expect(r.titleOf('SoulSilver'), 'Soul Link');
    });
  });

  group('Safari', () {
    test('every game and Pokémon', () {
      expect(safariGames.length, 10);
      for (final g in safariGames) {
        for (final id in safariPokemon(g)) {
          expect(Pokedex.shared.entry(id), isNotNull);
          final o = safariOdds(id, g)!;
          expect(o.catchChance(o.start), inInclusiveRange(0, 1));
          expect(o.fleeChance(o.start), inInclusiveRange(0, 1));
        }
      }
      expect(safariOdds(128, Game.emerald), null);
    });
    test('chances', () {
      final o = safariOdds(128, Game.fireRed)!, a = SafariSolver(o).advice(30, o.start);
      expect(o.catchChance(o.start), closeTo(.0809, .0005));
      expect(o.fleeChance(o.start), closeTo(.45, .0001));
      expect(o.onlyBalls(o.start, 30), closeTo(.164, .001));
      expect(a.chances['ball'], closeTo(.178, .002));
      expect(a.chances['bait'], closeTo(.191, .002));
      expect(a.chances['rock'], closeTo(.101, .002));
      expect([a.best, a.plan.first], ['bait', ('bait', 2)]);
      final next = SafariSolver(o).advice(30, o.after('bait', 'eating', o.start));
      expect(next.plan.first, ('bait', 1));
      final m = safariOdds(129, Game.leafGreen)!, k = SafariSolver(m).advice(30, m.start);
      expect(k.plan, [('ball', 8)]);
      expect(k.chance, closeTo(.91, .002));
    });
    test('Pokéblocks, bait and mud', () {
      final o = safariOdds(214, Game.emerald)!, a = SafariSolver(o).advice(30, o.start);
      expect(a.best, 'block');
      expect(a.chances['block'], closeTo(.712, .003));
      expect(a.chances['ball'], closeTo(.635, .003));
      double flee(String t, String? m) => o.fleeChance(o.after(t, m, o.start));
      expect(flee('block', 'curious'), 0);
      expect(flee('block', 'enthralled'), .05);
      expect(flee('block', 'ignored'), closeTo(.15, .0001));
      expect(flee('near', null), closeTo(.35, .0001));
      final marsh = safariOdds(455, Game.platinum)!, johto = safariOdds(455, Game.heartGold)!;
      double after(SafariOdds o, String t) => o.catchChance(o.outcomes(o.start, t)[0].state);
      expect(after(marsh, 'bait'), greaterThan(marsh.catchChance(marsh.start)));
      expect(after(johto, 'bait'), lessThan(johto.catchChance(johto.start)));
      expect(after(johto, 'mud'), greaterThan(johto.catchChance(johto.start)));
    });
    test('a visit', () {
      final o = safariOdds(128, Game.fireRed)!, v = SafariVisit()..add('bait', 128, o);
      expect([v.balls, v.turns.length, v.turns[0].mood], [30, 1, 'eating']);
      expect(o.fleeChance(v.state(128, o)), closeTo(.1, .0001));
      v.add('ball', 128, o);
      expect(v.balls, 29);
      v.turns[1] = (thrown: 'ball', mood: 'watching');
      expect(o.fleeChance(v.state(128, o)), closeTo(.45, .0001));
      v.undo();
      expect([v.balls, v.turns.length], [30, 1]);
      v.end(128, true);
      expect([v.balls, v.caught, v.turns.length], [29, 1, 0]);
      v
        ..add('ball', 113, safariOdds(113, Game.fireRed)!)
        ..end(113, true);
      expect([v.balls, v.caught], [28, 2]);
      v.blocks = {'peak': 14};
      final saved = v.saving(Game.fireRed, '');
      expect(SafariVisit.of(Game.fireRed, saved).toJson(), v.toJson());
      expect(SafariVisit.of(Game.emerald, saved).toJson(), SafariVisit().toJson());
      v.restart(30);
      expect([v.balls, v.caught, v.blocks!['peak']], [30, 0, 14]);
    });
    test('Johto blocks', () {
      expect([blockTimes('peak', 0), blockTimes('peak', 70), blockTimes('water', 250)], [1, 3, 7]);
      final file = {
        'locations': [
          {
            'name': 'Johto Safari Zone',
            'areas': [
              {
                'tables': [
                  {
                    'entries': [
                      {
                        'p': 447,
                        'c': ['johto-safari-blocks-forest-min-28', 'johto-safari-blocks-peak-min-42'],
                      },
                      {
                        'p': 246,
                        'c': ['johto-safari-blocks-peak-min-5'],
                      },
                      {
                        'p': 246,
                        'c': ['johto-safari-blocks-inactive'],
                      },
                    ],
                  },
                ],
              },
            ],
          },
        ],
      };
      expect(blockNeeds(447, file), {'forest': 28, 'peak': 42});
      expect(blockNeeds(246, file), isEmpty);
    });
  });

  group('Teams', () {
    test('reads and writes Showdown', () {
      final r = Showdown.read(sample, Game.heartGold), m = r.members.first;
      expect([r.name, r.found, r.unknown], ['Johto Team', 2, []]);
      expect([m['pokemon'], m['nickname'], m['gender'], m['level'], m['shiny']], [214, 'Beetle', 'male', 40, true]);
      expect(m['evs'], [0, 252, 0, 0, 4, 252]);
      expect(m['ivs'], [31, 31, 31, 0, 31, 31]);
      expect(natures.firstWhere((n) => n['id'] == m['nature'])['en'], 'Adamant');
      expect(facts['abilities']['${m['ability']}']['en'], 'Guts');
      expect(m['moves'], [for (final n in ['Close Combat', 'Megahorn', 'Rock Slide', 'Night Slash']) move(n)]);
      final w = r.members[1];
      expect([w['pokemon'], w['level'], w['tera']], [10009, 100, 'water']);
      expect(w['moves'], [move('Hydro Pump'), move('Hidden Power')]);
      final again = Showdown.read(Showdown.write(r.members, Game.heartGold), Game.heartGold);
      expect(again.unknown, isEmpty);
      expect([for (final x in again.members) {...x, 'id': 0}], [for (final x in r.members) {...x, 'id': 0}]);
    });
    test('every name comes back', () {
      for (final e in Pokedex.shared.entries) {
        expect(Showdown.pokemonNamed(Showdown.nameOf(e)), e.id, reason: Showdown.nameOf(e));
      }
      for (final (n, id) in [
        ('Ninetales-Alola', 10104), ('Tauros-Paldea-Combat', 10250), ('Urshifu-Rapid-Strike', 10191),
        ('Nidoran-F', 29), ('Nidoran-M', 32), ('Charizard-Mega-X', 6), ("Farfetch'd", 83), ('Farfetch’d-Galar', 10166),
        ('Ho-Oh', 250), ('Porygon-Z', 474), ('Flabebe', 669), ('Mr. Mime-Galar', 10168), ('Maushold-Four', 925),
        ('Gastrodon-East', 423), ('Meowstic-F', 10025), ('Calyrex-Shadow', 10194), ('Indeedee-F', 10186), //
      ]) {
        expect(Showdown.pokemonNamed(n), id, reason: n);
      }
      expect(Showdown.pokemonNamed('Missingno'), null);
    });
    test('unknown parts and old games', () {
      final r = Showdown.read(
        'Foomon @ Leftovers\n- Tackle\n\nPikachu @ Nothing Stone\r\nAbility: Static\r\n- Splashdance\r\n- Thunderbolt',
        Game.sword,
      );
      expect([r.found, r.members.single['pokemon']], [2, 25]);
      expect(r.members[0]['moves'], [move('Thunderbolt')]);
      expect(r.unknown, ['Foomon', 'Nothing Stone', 'Splashdance']);
      final old = Showdown.read('Pikachu\nEVs: 252 HP\nIVs: 30 HP / 20 Atk\n- Thunderbolt', Game.crystal);
      expect([old.members[0]['evs'], old.members[0]['ivs']], [
        null,
        [15, 10, 15, 15, 15, 15],
      ]);
      expect(Showdown.write(old.members, Game.crystal), contains('IVs: 20 Atk\n'));
    });
    test('types', () {
      final q = newMember(195)..['moves'] = [move('Earthquake'), move('Yawn')], e = newMember(196);
      final t = TeamTypes([q, e], Game.heartGold);
      expect(t.types.length, 17);
      expect([t.defense(q, 'grass'), t.defense(q, 'electric')], [4, 0]);
      expect([t.attack(q, 'fire'), t.attack(q, 'flying'), t.attack(e, 'fire'), t.hitHard], [2, 0, null, 5]);
      q['ability'] = 11;
      expect(t.defense(q, 'water'), 0);
      e['moves'] = [move('Hidden Power')];
      expect(t.attack(e, 'fire'), 1);
    });
    test('current team and owners', () {
      final p = {'id': newUUID(), 'game': 'heartGold', 'name': ''};
      final a = newTeam('A', Game.scarlet), b = newTeam('B', Game.heartGold);
      linkTeam(a, p, [a, b]);
      linkTeam(b, p, [a, b]);
      expect(a['game'], 'heartGold');
      expect(currentTeam(p['id'], [a, b])?['id'], a['id']);
      b['currentSince'] = formatDate(DateTime.now().add(const Duration(seconds: 5)));
      expect(currentTeam(p['id'], [a, b])?['id'], b['id']);
      expect(currentTeam(p['id'], [a])?['id'], a['id']);
      final one = caught(181, Game.heartGold, extra: {'profileID': p['id']}), other = caught(195, Game.heartGold);
      a['members'] = [newMember(181), newMember(181), newMember(181)..['shiny'] = true, newMember(195)];
      expect(teamOwners(a, [one, other]).keys, [a['members'][0]['id']]);
      linkTeam(a, null, [a, b]);
      expect(teamOwners(a, [one, other]).length, 2);
    });
    test('still to get and learn', () {
      const g = Game.heartGold;
      final file = shared('encounters/heartGold.json');
      final learnset = shared('learnsets/${facts['groups'][groupIndex(g)]['id']}.json');
      final items = shared('items/heartGold.json'), name = Pokedex.shared.name(133);
      expect(wayTo(newMember(196), g, [caught(133, g)], file).text, 'Evolve $name');
      final gift = wayTo(newMember(196), g, [], file);
      expect(gift.text, startsWith(name));
      expect(gift.place, isNotNull);
      expect(wayTo(newMember(169), g, [], file).text, 'Zubat: Walking · Dark Cave');
      expect(wayTo(newMember(214), g, [], file).place, isNot('Mt. Silver'));
      final one = newTeam('', g, [newMember(196)..['moves'] = [move('Bite')]]);
      expect([for (final l in stillToLearn(one, teamOwners(one, [caught(196, g)]), learnset, items)) l.how], [
        'Eevee: Level 29',
      ]);
      final q = caught(195, g, extra: {
        'moves': [for (final n in ['Surf', 'Slam', 'Mud Bomb', 'Yawn']) move(n)],
      });
      final want = [for (final n in ['Surf', 'Earthquake', 'Ice Beam', 'Yawn']) move(n)];
      final team = newTeam('', g, [newMember(195)..['moves'] = want]);
      final learn = stillToLearn(team, teamOwners(team, [q]), learnset, items);
      expect([for (final l in learn) l.move], [move('Earthquake'), move('Ice Beam')]);
      expect(learn[1].how, startsWith('TM13'));
      learn.forEach(learnMove);
      expect((q.extra['moves'] as List).toSet(), want.toSet());
    });
    test('filling and picking', () {
      final r = caught(214, Game.heartGold, shiny: true, extra: {'level': 40})..nickname = 'Beetle';
      final m = newMember(214)..addAll({'level': 50, 'moves': [move('Megahorn')]});
      fillMember(m, r);
      expect([m['level'], m['moves'], m['nickname'], m['shiny'], m['record']], [
        40, [move('Megahorn')], 'Beetle', true, r.id, //
      ]);
      final pick = TeamPick();
      for (int i = 1; i < 9; i++) {
        pick.toggle(i);
      }
      pick
        ..toggle(2)
        ..toggle(25);
      expect(pick.places, [1, 3, 4, 5, 6, 25]);
      final plain = caught(25, Game.soulSilver, shiny: true);
      final known = caught(25, Game.soulSilver, extra: {'level': 30, 'moves': [move('Thunderbolt')]});
      final l = TeamPick.members([25, 6], (p) => p, (p) => p == 25 ? [plain, known] : []);
      expect([l[0]['record'], l[0]['level'], l[1]['record']], [known.id, 30, null]);
      expect(TeamPick.game(l, [plain, known]), Game.soulSilver);
      expect(TeamPick.game([l[1]], [plain, known]), null);
    });
    test('only sent to devices that know teams', () {
      final team = newTeam('Johto', Game.heartGold, [newMember(214)]);
      expect(validItem('team', team), true);
      final items = <String, Map<String, dynamic>>{
        'team:A': {'kind': 'team', 'version': {'x': 1}},
        'wish:B': {'kind': 'wish', 'version': {'x': 1}},
      };
      expect([for (final e in Sync.missing(items, {}, {})) e.key], ['wish:B']);
      expect(Sync.missing(items, {}, {'team'}).length, 2);
    });
    test('sync, trash and undo', () async {
      final a = Device(Directory.systemTemp.createTempSync('ta')), b = Device(Directory.systemTemp.createTempSync('tb'));
      final team = newTeam('Johto', Game.heartGold, [newMember(214)]);
      a.store.data.teams.add(team);
      a.send(b);
      final copy = b.store.data.teams.single;
      expect(copy['members'], team['members']);
      copy['name'] = 'Kanto';
      a.store.data.teams.single['members'] = [...team['members'], newMember(181)];
      a.send(b);
      b.send(a);
      expect(a.store.data.teams.single['name'], 'Kanto');
      expect(b.store.data.teams.single['members'].length, 2);
      final p = <String, dynamic>{'id': newUUID(), 'game': 'heartGold', 'name': '', 'registered': <int>[], 'createdAt': formatDate(DateTime.now())};
      a.store.data.profiles.add(p);
      linkTeam(a.store.data.teams.single, p, a.store.data.teams);
      await a.store.save();
      await a.store.deleteProfile(p['id'] as String);
      expect(a.store.data.teams.single['profile'], null);
      await a.store.undo(a.store.deleted!);
      expect(a.store.data.teams.single['profile'], p['id']);
      a.store.data.teams.clear();
      a.send(b);
      expect(b.store.data.teams, isEmpty);
    });
  });

  group('Customize', () {
    test('default bar, saving and codes', () {
      final l = TabBarLayout();
      expect([for (final t in l.tabs) l.hex(t)], ['#ffe100', '#6bbf54', '#e04045', '#408cf2']);
      expect([l['strip'], l['shrink'], l['badge'], l['side'], l['icons']], ['count', 'never', 'off', 'search', 'drawn']);
      expect(l.raw, '');
      for (final (name, r) in TabBarLayout.ready) {
        expect(TabBarLayout.read(r.raw), r, reason: name);
        final back = TabBarLayout.fromCode(r.code)!;
        expect(back.code, r.code, reason: name);
        expect([for (final t in back.tabs) back.hex(t)], [for (final t in r.tabs) r.hex(t)]);
        expect(r.tabs.length + (r['side'] == 'off' ? 0 : 1), lessThanOrEqualTo(5));
      }
      l
        ..setSymbol(BarTab.dex, TabSymbol.egg)
        ..move(BarTab.stats, 0);
      expect(TabBarLayout.read(l.raw), l);
      final odd = TabBarLayout.read('{"icons":"new","tabs":["hunts","dex"],"names":false}');
      expect([odd['icons'], odd.tabs.length, odd.names], ['drawn', 4, false]);
      expect(TabBarLayout.read('nonsense'), TabBarLayout());
      final sent = TabBarLayout.fromCode('Badge: Off\nCode: TB1-2011111020049ac0123\n')!;
      expect([sent['coloring'], sent['color'], sent['strip'], sent['shrink'], sent['side']], [
        'one', TabBarLayout.plain, 'count', 'down', 'plus', //
      ]);
      expect([for (final t in sent.tabs) sent.symbol(t)], [
        TabSymbol.target, TabSymbol.ball, TabSymbol.dex, TabSymbol.badge, //
      ]);
      final each = TabBarLayout.fromCode('TB1-9111011001049ac0123-ff375f6bbf54ffd60a408cf29e66e6')!;
      expect([for (final t in each.tabs) each.hex(t)], ['#ff375f', '#6bbf54', '#ffd60a', '#408cf2']);
      for (final bad in [
        '', 'TB1-', 'TB1-9110110001049ac0123', 'TB1-0110110001049ac0122', 'TB1-0110110001049ac012',
        'TB1-0110110011049ac01234', 'TB1-0190110001049ac0123', //
        'TB1-9111000040049ac0123-ff375f6bbf54ffd60a408cf29e66e6',
      ]) {
        expect(TabBarLayout.fromCode(bad), null, reason: bad);
      }
    });
    test('extra button, five places and the strip', () {
      final l = TabBarLayout();
      for (final (s, side) in [('search', 'search'), ('count', 'plus'), ('newHunt', 'hunt'), ('tool.safari', 'own')]) {
        l.setButton(Shortcut(s));
        expect([l['side'], l.button], [side, Shortcut(s)]);
      }
      expect(TabBarLayout.read(l.raw), l);
      expect(TabBarLayout.fromCode(l.code)!['side'], 'search');
      l.setTeams(true);
      expect([l.tabs.length, l['side']], [5, 'off']);
      l.setSide('plus');
      expect(l.tabs.length, 4);

      Hunt hunt(int counted) =>
          Hunt(pokemonID: 1, game: Game.scarlet, method: HuntMethod.randomEncounter)
            ..lastEncounterAt = DateTime.fromMillisecondsSinceEpoch(counted);
      final a = hunt(100), b = hunt(200);
      expect(StripChoice.read('').hunt([]), null);
      expect(StripChoice.read('').hunt([a, b]), b);
      final c = StripChoice.read(StripChoice(a.id, DateTime.fromMillisecondsSinceEpoch(300)).raw);
      expect(c.hunt([a, b]), a);
      b.lastEncounterAt = DateTime.fromMillisecondsSinceEpoch(400);
      expect(c.hunt([a, b]), b);
    });
    test('shortcuts', () {
      final all = [for (final g in Shortcut.groups.values) ...g, Shortcut('save.${newUUID()}')];
      expect(all.toSet().length, all.length);
      for (final s in all) {
        expect(Shortcut.read(s.raw), s);
      }
      for (final bad in ['', 'tool', 'tool.new', 'save.1', 'plan.', 'other']) {
        expect(Shortcut.read(bad), null);
      }
      final s = ShortcutSettings();
      expect(s.raw, '');
      s
        ..setHold(BarTab.hunts, const [Shortcut('addShiny'), Shortcut('tool.eggs')])
        ..setHold(BarTab.stats, [])
        ..setAgain(BarTab.dex, const Shortcut('search'))
        ..atHome = const [Shortcut('count')];
      final back = ShortcutSettings.read(s.raw);
      expect(back.hold(BarTab.hunts), const [Shortcut('addShiny'), Shortcut('tool.eggs')]);
      expect(back.hold(BarTab.stats), isEmpty);
      expect([back.again(BarTab.dex), back.atHome.single], const [Shortcut('search'), Shortcut('count')]);
      s
        ..setHold(BarTab.hunts, ShortcutSettings.usual(BarTab.hunts))
        ..setHold(BarTab.stats, ShortcutSettings.usual(BarTab.stats))
        ..setAgain(BarTab.dex, null)
        ..atHome = ShortcutSettings.usualHome;
      expect(s.raw, '');
      expect(ShortcutSettings.read('broken').raw, '');
    });
    test('parts, steps and the start page', () {
      final l = PartList(PageParts.boxes);
      expect(l.raw, '');
      expect(l.shown, ['odds', 'now', 'hour', 'half', 'most']);
      l.hidden
        ..clear()
        ..add('odds');
      final back = PartList(PageParts.boxes, l.raw);
      expect([back.order, back.hidden], [l.order, l.hidden]);
      final odd = PartList(PageParts.hunts, 'plans,new,-active,plans,-onHold');
      expect(odd.order, ['plans', 'completed', 'active', 'tiles', 'onHold']);
      expect(odd.hidden, {'onHold'});
      expect(PartList(PageParts.boxes, 'odds').shown.contains('today'), false);
      expect([startStep('', 5), startStep('3', 5), startStep('0', 1)], [5, 3, 1]);
      expect([startTab('side'), startTab('dex')], [BarTab.hunts, BarTab.dex]);
    });
  });
}
