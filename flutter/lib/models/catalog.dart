import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'backup.dart';
import 'game_data.dart';
import 'game.dart';
import 'pokedex.dart';
import 'caught_record.dart';
import 'odds.dart';
import 'route_plan.dart';
import 'terms.dart';

Map prices = {}, abilityKinds = {}, donuts = {};
Map<int, Map> battleForms = {};
Map formsBook = {}, runningBook = {}, catchingBook = {}, herbaBook = {}, eventsBook = {};
Map ribbons = {};
Map facts = {}, goals = {}, itemBook = {}, transfers = {};
List characteristics = [];
List evolutions = [], natures = [];
Map regions = {}, availability = {}, locks = {}, species = {};
Map eggs = {}, logos = {};
Map recipes = {};
bool showLogos = true;
List balls = [];

/// Game → ids the other version of its pair doesn't have, and first stages that face each other.
Map exclusiveIDs = {}, safariBook = {};
List facingPairs = [];
List<int> exclusivesOf(Game g) => List<int>.from(exclusiveIDs[g.raw] ?? []);
Set<int> mythical = {};
Future<void> loadCatalog([Directory? folder]) async {
  Future<dynamic> file(String name) async => jsonDecode(await catalogText(folder, '$name.json'));
  prices = await file('prices');
  abilityKinds = await file('ability-kinds');
  donuts = await file('donuts');
  battleForms = {for (final f in (await file('dex-forms'))['forms']) f['id']: f};
  formsBook = await file('forms');
  runningBook = await file('running');
  catchingBook = await file('catching');
  herbaBook = await file('herba');
  eventsBook = await file('events');
  ribbons = await file('ribbons');
  facts = await file('facts');
  goals = await file('dex-goals');
  itemBook = await file('items');
  transfers = await file('transfers');
  evolutions = (await file('evolutions'))['evolutions'];
  final natureBook = await file('natures');
  natures = natureBook['natures'];
  characteristics = natureBook['characteristics'] ?? [];
  languages = {for (final l in (await file('names'))['languages']) l['code']: l};
  eggs = (await file('eggs'))['games'];
  logos = (await file('game-logos'))['logos'];
  recipes = (await file('sandwiches'))['recipes'];
  final regional = await file('regional-dexes');
  regions = regional['games'];
  mythical = Set<int>.from(regional['mythical']);
  final available = await file('availability');
  availability = available['games'];
  exclusiveIDs = available['exclusives'] ?? {};
  facingPairs = available['counterparts'] ?? [];
  safariBook = await file('safari');
  terms = {for (final l in (await file('terms'))['languages']) l['code']: l};
  locks = await file('shiny-locks');
  balls = (await file('balls'))['balls'];
  species = {for (final p in await file('pokedex')) p['id']: p};
  keepEnglish();
}

List<String> genders(int? id) => switch (species[id]?['gender']) {
  'm' => ['male'],
  'f' => ['female'],
  'n' => ['genderless'],
  _ => ['male', 'female'],
};
String? effectiveGender(CaughtRecord r) {
  final options = genders(r.pokemonID);
  return r.extra['gender'] ?? (options.length == 1 ? options.first : null);
}

String? warning(int id, Game game) {
  final name = Pokedex.shared.name(id);
  if (locks['always']?.contains(id) == true) return '$name can never be shiny.';
  final list = [
    for (final row in locks['games']?[game.raw] ?? [])
      if (row['id'] == id) row['where'],
  ];
  return list.isEmpty ? null : '$name is shiny locked in ${game.displayName}: ${list.join("; ")}.';
}

Payload fresh() => {'id': newUUID(), 'createdAt': formatDate(DateTime.now())};
int dex(int id) => Pokedex.shared.entry(id)?.dex ?? battleForms[id]?['dex'] ?? id;

int dexGen(Game g) => g.table['dexGeneration'] ?? g.generation;
bool inProfile(Payload p, int id) =>
    p['newOnly'] != true || Pokedex.shared.entry(id)?.generation == dexGen(Game.fromRaw(p['game'])!);

/// Gifts and set encounters, and the Ultra Beasts of Sun and Moon. Others of its kind in the wild aren't locked.
String? encounterWarning(int id, Game g, String method) =>
    locks['always']?.contains(id) == true ||
        method == 'static' ||
        method == 'gift' ||
        (g == Game.sun || g == Game.moon) && id >= 793 && id <= 806
    ? warning(id, g)
    : null;
bool lockApplies(HuntMethod m) =>
    [HuntMethod.randomEncounter, HuntMethod.softReset, HuntMethod.runAway, HuntMethod.hyperspace].contains(m);
String? huntWarning(int id, Game g, HuntMethod m) {
  if ([HuntMethod.breeding, HuntMethod.masuda].contains(m)) return null;
  if (availability[g.raw] != null &&
      !Pokedex.shared.entries.any((e) => e.dex == dex(id) && availability[g.raw].contains(e.id))) {
    return "${Pokedex.shared.name(id)} isn't found in ${g.displayName}.";
  }
  return lockApplies(m) ? warning(id, g) : null;
}

Map<String, String> goalNames(Game g) {
  final sections = regions[g.raw]['sections'] as List;
  final charm = goals['charm']?[g.raw];
  return {
    'regional': 'Regional Dex',
    if (charm != null) 'charm': 'Shiny Charm',
    if (sections.length > 1)
      for (final s in sections)
        if (s['id'] != charm) 'part:${s["id"]}': s['name'],
    'new': 'Only Generation ${dexGen(g)}',
    if ((goals['national']?[g.raw] ?? 0) > {for (final s in sections) ...s['species'] as List}.length)
      'national': 'National Dex',
  };
}

String goalOf(Payload p) => p['newOnly'] == true
    ? 'new'
    : p['goal'] == 'new'
    ? 'regional'
    : p['goal'] ?? 'regional';
List sectionsFor(Payload p) {
  final g = p['game'], sections = regions[g]['sections'] as List;
  var goal = goalOf(p);
  if (goal == 'charm') goal = goals['charm'][g] ?? 'regional';
  if (goal == 'national' && goals['national'][g] != null) {
    return [
      {
        'name': 'National Dex',
        'forms': {for (final s in sections) ...?s['forms'] as Map?},
        'species': List.generate(goals['national'][g], (i) => i + 1),
      },
    ];
  }
  final selected = sections.where((s) => s['id'] == goal.replaceFirst('part:', '')).toList();
  return selected.isEmpty ? sections : selected;
}

bool inGame(int id, Game g) =>
    availability[g.raw] == null ||
    Pokedex.shared.entries.any((e) => e.dex == dex(id) && availability[g.raw].contains(e.id));

class Progress {
  final owned = <int>{}, registered = <int>{}, total = <int>{};
  int get done => total.intersection({...owned, ...registered}).length;
  String get label => '$done / ${total.length}';
  Progress(Payload p, List<CaughtRecord> records, {String only = 'All'}) {
    for (final section in sectionsFor(p)) {
      total.addAll(
        List<int>.from(section['species'])
            .where((id) => (goalOf(p) != 'charm' || !mythical.contains(id)) && inProfile(p, id)),
      );
    }
    if (only != 'Shiny') registered.addAll(List<int>.from(p['registered']));
    for (final r in records.where((r) => r.extra['profileID'] == p['id'])) {
      if (only != 'All' && r.isShiny != (only == 'Shiny')) continue;
      final current = dex(r.currentPokemonID), original = dex(r.pokemonID);
      if (r.currentlyInRaw == null) owned.add(current);
      if (only == 'Shiny') continue;
      registered.addAll([original, current]);
      int? v = current;
      final path = <int>{};
      while (v != null && v != original && path.add(v)) {
        v = Pokedex.shared.entry(v)?.from;
      }
      if (v == original) registered.addAll(path);
    }
    if (only == 'Shiny') total.removeWhere((n) => neverShiny(n) && !owned.contains(n));
    registered.removeAll(owned);
  }
}

String? exclusive(Game g, int id) {
  final forms = Pokedex.shared.entries.where((p) => p.dex == id).map((p) => p.id);
  bool has(Game game) => forms.any((i) => availability[game.raw]?.contains(i) == true);
  if (availability[g.raw] == null || has(g)) return null;
  return counterparts(g).where(has).firstOrNull?.displayName;
}

Set<int> shinyIDs(Iterable<CaughtRecord> records, {String? game, String? since, bool strict = false}) {
  final date = since == null ? null : parseDate(since);
  return {
    for (final r in records)
      if (r.isShiny &&
          (game == null || game == r.gameRaw) &&
          (date == null || (!r.dateUnknown && (strict ? r.date.isAfter(date) : !r.date.isBefore(date))))) ...[
        r.pokemonID,
        r.currentPokemonID,
      ],
  };
}

bool fulfilled(Payload w, List<CaughtRecord> records) => shinyIDs(
  records.where((r) => (w['ball'] ?? '') == '' || r.extra['ball'] == w['ball']),
  game: w['game'],
  since: w['createdAt'],
  strict: true,
).contains(w['pokemonID']);
int lines(List<bool> hits, int size) {
  bool full(int start, int step) => List.generate(size, (i) => hits[start + i * step]).every((v) => v);
  return [
    for (int i = 0; i < size; i++) ...[full(i * size, 1), full(i, size)],
    full(0, size + 1),
    full(size - 1, size - 1),
  ].where((x) => x).length;
}

List<Payload> historyOf(CaughtRecord r) {
  final list = (r.extra['oddsSoFar'] as List? ?? [])
      .whereType<Payload>()
      .where((e) => e['odds'] is num && e['encounters'] is int)
      .toList();
  return list.fold<int>(0, (n, v) => n + (v['encounters'] as int)) == r.encounters ? list : [];
}

String oddsText(CaughtRecord r) => historyOf(r).isEmpty
    ? r.oddsLabel
    : historyOf(r)
          .map(
            (v) =>
                "${v['encounters']} × ${Odds(probability: v['odds'].toDouble(), isApproximate: v['approximate'] == true).label}",
          )
          .join(' · ');
double overOdds(CaughtRecord r) => historyOf(r).isEmpty
    ? r.encounters / (double.tryParse(r.oddsLabel.split('/').last) ?? double.infinity)
    : historyOf(r).fold<double>(0, (n, e) => n + e['odds'] * e['encounters']);

/// The shinies that have a luck, luckiest first.
List<(CaughtRecord, double)> luckRanking(Iterable<CaughtRecord> records) => [
  for (final r in records)
    if (luck(r) case final v?) (r, v),
]..sort((a, b) => a.$2 == b.$2 ? b.$1.date.compareTo(a.$1.date) : b.$2.compareTo(a.$2));

/// A reset in Legends: Arceus shows several Pokémon, nobody knows how many: the real chance was at least this high.
bool luckIsAtLeast(CaughtRecord r) =>
    r.game == Game.legendsArceus && ['massOutbreak', 'massiveMassOutbreak'].contains(r.methodRaw);

/// How rare a find this lucky is, or a hunt this unlucky: "1 in 2,048".
String? luckOneIn(CaughtRecord r) {
  final v = luck(r), rare = v == null ? 0 : (v >= .5 ? 1 - v : v);
  if (v == null || rare <= 0) return null;
  final n = (1 / rare).round().toString().replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => ',');
  return "${luckIsAtLeast(r) && v >= .5 ? '≤ ' : ''}1 in $n";
}

/// The chance to have it by then: "0.05 %", for a reset with several Pokémon "≥ 1.3 %".
String? luckChance(CaughtRecord r) {
  final v = luck(r);
  if (v == null) return null;
  final c = (1 - v) * 100;
  String text;
  if (c < 1 && c > 0) {
    text = double.parse(c.toStringAsPrecision(2)).toString();
    if (text.contains('e')) text = c.toStringAsFixed(10).replaceFirst(RegExp(r'0+$'), '');
  } else {
    text = c.toStringAsFixed(1);
    if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  }
  return "${luckIsAtLeast(r) ? '≥ ' : ''}$text %";
}

double? luck(CaughtRecord r) {
  if (r.isShiny && !r.isChance && historyOf(r).isNotEmpty) {
    return historyOf(r).fold<double>(1, (n, e) => n * pow(1 - e['odds'], e['encounters']));
  }
  if (!r.isShiny || r.isChance || r.encounters <= 0 || !RegExp(r'^≈?1/').hasMatch(r.oddsLabel)) return null;
  final n = double.tryParse(r.oddsLabel.split('/').last);
  return n == null || n <= 1 ? null : pow(1 - 1 / n, r.encounters).toDouble();
}

String luckLabel(double value) =>
    "${value >= .5 ? 'Luckier' : 'Unluckier'} than ${(100 * max(value, 1 - value)).toStringAsFixed(1)} %";
Odds best(Game g, HuntMethod m) => OddsCalculator.odds(
  g,
  m,
  HuntSettings(
    shinyCharm: true,
    lure: true,
    sparklingPower: 3,
    researchLevel: ResearchLevel.perfect,
    diglettBonus: true,
  ),
  9999,
);

class Encounters {
  Encounters(this.folder);
  final Directory folder;
  final loaded = <Game, Payload>{};
  File file(Game g) => File('${folder.path}/encounters/${g.raw}.json');
  bool has(Game g) => file(g).existsSync();
  Payload? read(Game g) {
    if (!has(g)) return null;
    try {
      return loaded[g] ??= jsonDecode(file(g).readAsStringSync());
    } catch (_) {
      return null;
    }
  }

  final pending = <Game, Future<void>>{};
  Future<void> download(Game g) => pending.putIfAbsent(
    g,
    () => _fetch(g).whenComplete(() {
      pending.remove(g);
    }),
  );
  Future<void> _fetch(Game g) async {
    if (read(g) != null) return;
    final bytes = await fetchData('encounters/${g.raw}.json');
    final Payload data = jsonDecode(utf8.decode(bytes));
    if (data['game'] != g.raw) throw const FormatException();
    await replaceFile(file(g), bytes);
    loaded[g] = data;
  }
}

List<Game> get encounterGames => Game.values.where((g) => availability.containsKey(g.raw)).toList();

/// Scarlet and Violet: rates are per habitat.
const habitat = 'Habitat';

class TableData {
  final Payload data, table;
  final options = <String, List<String>>{};
  final initial = <String, String>{};
  TableData(this.data, this.table) {
    for (final e in table['entries']) {
      for (final String c in e['c'] ?? []) {
        final group = data['conditions'][c]['group'];
        final list = options.putIfAbsent(group, () => []);
        if (!list.contains(c)) list.add(c);
      }
    }
    options.removeWhere((k, v) => v.every((c) => data['conditions'][c]['default'] == true));
    options.forEach((g, v) {
      v.sort();
      // Starts with the habitat most Pokémon are in.
      if (g == habitat && v.length > 1) {
        int count(String c) => {
          for (final e in table['entries'])
            if ((e['c'] ?? []).contains(c)) e['p'],
        }.length;
        initial[g] = v.reduce((a, b) => count(b) > count(a) ? b : a);
        return;
      }
      if (v.length == 1) v.insert(0, '');
      initial[g] = v.where((c) => data['conditions'][c]?['default'] == true).firstOrNull ?? v.first;
    });
  }
  bool get random => data['methods'][table['method']]['random'] == true;
  List<Payload> rows(Map<String, String> selected) {
    final active = <Payload>[];
    final slots = <int, List<Payload>>{};
    final entries = List<Payload>.from(table['entries']);
    final block = selected['Safari Zone'] ?? initial['Safari Zone'];
    if (block != null && data['conditions'][block]?['default'] == false) {
      final base = initial['Safari Zone'];
      final swapped = {
        for (final e in entries)
          if ((e['c'] ?? []).contains(block) &&
              (e['c'] as List).every((c) {
                final g = data['conditions'][c]['group'];
                return !options.containsKey(g) || (selected[g] ?? initial[g]) == c;
              }))
            e['s'],
      };
      for (final e in entries.toList()) {
        if ((e['c'] ?? []).contains(base) && !swapped.contains(e['s'])) {
          entries.add({
            ...e,
            'c': [
              for (final c in e['c'])
                if (c != base) c,
            ],
          });
        }
      }
    }
    for (final e in entries) {
      if ((e['c'] as List? ?? []).every((c) {
        final g = data['conditions'][c]['group'];
        return !options.containsKey(g) || (selected[g] ?? initial[g]) == c;
      })) {
        active.add(e);
        if (random && e["s"] != null && e["r"] != null) (slots[e['s']] ??= []).add(e);
      }
    }
    final results = <int, Payload>{};
    for (final e in active) {
      final row = results.putIfAbsent(e['p'], () => {'id': e['p'], 'min': e['min'], 'max': e['max'], 'rate': 0.0});
      row['min'] = min<int>(row['min'], e['min']);
      row['max'] = max<int>(row['max'], e['max']);
    }
    final total = slots.values.fold<double>(0, (n, list) => n + list.first['r']);
    if (total > 0) {
      for (final list in slots.values) {
        for (final e in list) {
          results[e['p']]!['rate'] += 100 * list.first['r'] / total / list.length;
        }
      }
    }
    return results.values.toList()..sort((a, b) => b['rate'].compareTo(a['rate']) as int);
  }
}

HuntMethod encounterMethod(Game g, String m) {
  final candidate = switch (m) {
    'sos' || 'sos-from-bubbling-spot' => HuntMethod.sosChain,
    'horde' => HuntMethod.horde,
    'island-scan' => HuntMethod.islandScan,
    'old-rod' || 'good-rod' || 'super-rod' || 'super-rod-spots' => HuntMethod.chainFishing,
    'tera-raid' => HuntMethod.teraRaid,
    'grand-underground' => HuntMethod.grandUnderground,
    'hyperspace' || 'hyperspace-alpha' => HuntMethod.hyperspace,
    'mass-outbreak' => HuntMethod.massOutbreak,
    'massive-mass-outbreak' => HuntMethod.massiveMassOutbreak,
    'max-raid' => HuntMethod.maxRaid,
    'dynamax-adventure' => HuntMethod.dynamaxAdventure,
    'gift' || 'gift-egg' || 'static' || 'roaming-grass' || 'roaming-water' => HuntMethod.softReset,
    _ => HuntMethod.randomEncounter,
  };
  return g.methods.contains(candidate)
      ? candidate
      : g.methods.contains(HuntMethod.randomEncounter)
      ? HuntMethod.randomEncounter
      : g.methods.first;
}

bool supports(String method, String m, bool random, List conditions) => switch (method) {
  'randomEncounter' || 'numberBattled' || 'catchCombo' || 'dexNav' =>
    (random || m == 'wild-tera') && !['tera-raid', 'grand-underground'].contains(m) && !m.startsWith('hyperspace'),
  'pokeRadar' => m == 'walk',
  'chainFishing' => m.endsWith('-rod') || m == 'super-rod-spots',
  'horde' => m == 'horde',
  'sosChain' => m.startsWith('sos'),
  'islandScan' => m == 'island-scan',
  'dynamaxAdventure' => m == 'dynamax-adventure',
  'teraRaid' => m == 'tera-raid',
  'grandUnderground' => m == 'grand-underground',
  'hyperspace' => m.startsWith('hyperspace'),
  'massOutbreak' => m == 'mass-outbreak',
  'massiveMassOutbreak' => m == 'massive-mass-outbreak',
  'maxRaid' => m == 'max-raid',
  'softReset' =>
    !random &&
        ![
          'wild-tera',
          'mass-outbreak',
          'massive-mass-outbreak',
          'npc-trade',
          'dynamax-adventure',
          'max-raid',
        ].contains(m),
  'runAway' => m.startsWith('roaming') || m == 'static',
  'fossil' => conditions.any((c) => c.contains('fossil')),
  'friendSafari' => conditions.any((c) => c.startsWith('friend-safari')),
  _ => false,
};

List<int> targets(int? id, String? gender, [String? game]) {
  if (id == null) return [];
  final d = Pokedex.shared, result = <int>[], queue = [id];
  while (queue.isNotEmpty) {
    final source = d.entry(queue.removeAt(0));
    if (source == null) continue;
    final children = d.entries.where((e) => e.from == source.dex).map((e) => e.dex).toSet();
    for (final n in children) {
      final rules = evolutions.where((v) => v['to'] == n);
      if (rules.isNotEmpty &&
          !rules.any(
            (v) =>
                v['from'].contains(source.id) &&
                (game == null || v['games']?.contains(game) != false) &&
                (gender == null || v['gender'] == null || (v['gender'] == 'f') == (gender == 'female')),
          )) {
        continue;
      }
      var forms = d.entries.where((e) => e.dex == n && e.id != 10272).toList();
      final same = forms.where((e) => e.form == source.form).toList();
      if (source.form != null && same.isNotEmpty) {
        forms = same;
      } else {
        final own = d.entries.where((e) => e.dex == source.dex).map((e) => e.form).whereType<String>().toSet();
        forms.removeWhere((e) => own.contains(e.form));
        if (gender != null && forms.any((e) => e.form == 'Female')) {
          forms.removeWhere((e) => (e.form == 'Female') != (gender == 'female'));
        }
        final regional = forms
            .where((e) => e.form == null || ['Alolan', 'Galarian', 'Hisuian', 'Paldean'].any(e.form!.startsWith))
            .toList();
        final there = regional.where((e) => availability[game]?.contains(e.id) == true).toList();
        if (there.isNotEmpty) forms.removeWhere((e) => regional.contains(e) && !there.contains(e));
      }
      for (final e in forms) {
        if (!result.contains(e.id)) {
          result.add(e.id);
          queue.add(e.id);
        }
      }
    }
  }
  return result;
}

extension Waiting on CaughtRecord {
  bool get canEvolve => targets(currentPokemonID, effectiveGender(this)).isNotEmpty;
  bool get waiting => needsEvolution && canEvolve;
  int? get targetID {
    if (!needsEvolution) return null;
    final all = targets(currentPokemonID, effectiveGender(this));
    if (all.contains(extra['evolvesTo'])) return extra['evolvesTo'];
    final here = targets(currentPokemonID, effectiveGender(this), location.raw);
    return (here.isEmpty ? all : here).singleOrNull;
  }
}

bool neverShiny(int id) => locks['always']?.contains(id) == true;

const slotStep = 1000000;
int sourceID(int id) => id % slotStep;
List cosmetics(int? id) => formsBook['forms']?['$id'] ?? [];
bool hasFemale(int id) => formsBook['genders']?.contains(id) == true;
Payload pickSlot(int slot) {
  final id = sourceID(slot), i = slot ~/ slotStep, items = cosmetics(id);
  return i == 0
      ? <String, dynamic>{}
      : i < items.length
      ? {'form': items[i]['id']}
      : {'gender': 'female'};
}

List<PokemonEntry> extras(PokemonEntry e, {bool forms = true, bool genders = true, int gen = 99}) {
  final list = cosmetics(e.id);
  final length = forms && list.isNotEmpty
      ? list.length
      : genders && gen >= 4 && hasFemale(e.id)
      ? 2
      : 1;
  return [
    for (int i = 1; i < length; i++)
      if (i >= list.length || (list[i]['gen'] ?? 0) <= gen)
        PokemonEntry(
          id: e.id + i * slotStep,
          dex: e.dex,
          name: e.name,
          form: i < list.length ? list[i]['name'] : 'Female',
          generation: e.generation,
          types: [493, 773].contains(e.id) && i < list.length ? [list[i]['id']] : e.types,
          from: e.from,
        ),
  ];
}
