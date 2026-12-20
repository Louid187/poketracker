import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'backup.dart';
import 'game.dart';
import 'pokedex.dart';
import 'caught_record.dart';
import 'odds.dart';
import 'route_plan.dart';

Map regions = {}, availability = {}, locks = {}, species = {};
List balls = [];
Set<int> mythical = {};
Future<void> loadCatalog() async {
  Future<dynamic> file(String name) async => jsonDecode(await rootBundle.loadString('assets/$name.json'));
  final regional = await file('regional-dexes');
  regions = regional['games'];
  mythical = Set<int>.from(regional['mythical']);
  availability = (await file('availability'))['games'];
  locks = await file('shiny-locks');
  balls = (await file('balls'))['balls'];
  species = {for (final p in await file('pokedex')) p['id']: p};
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
int dex(int id) => Pokedex.shared.entry(id)?.dex ?? id;

class Progress {
  final owned = <int>{}, registered = <int>{}, total = <int>{};
  int get done => total.intersection({...owned, ...registered}).length;
  String get label => '$done / ${total.length}';
  Progress(Payload p, List<CaughtRecord> records) {
    for (final section in regions[p['game']]['sections']) {
      total.addAll(List<int>.from(section['species']).where((id) => !mythical.contains(id)));
    }
    registered.addAll(List<int>.from(p['registered']));
    for (final r in records.where((r) => r.extra['profileID'] == p['id'])) {
      final current = dex(r.currentPokemonID), original = dex(r.pokemonID);
      if (r.currentlyInRaw == null) owned.add(current);
      registered.addAll([original, current]);
      int? v = current;
      final path = <int>{};
      while (v != null && v != original && path.add(v)) {
        v = Pokedex.shared.entry(v)?.from;
      }
      if (v == original) registered.addAll(path);
    }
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

bool fulfilled(Payload w, List<CaughtRecord> records) =>
    shinyIDs(records, game: w['game'], since: w['createdAt'], strict: true).contains(w['pokemonID']);
int lines(List<bool> hits, int size) {
  bool full(int start, int step) => List.generate(size, (i) => hits[start + i * step]).every((v) => v);
  return [
    for (int i = 0; i < size; i++) ...[full(i * size, 1), full(i, size)],
    full(0, size + 1),
    full(size - 1, size - 1),
  ].where((x) => x).length;
}

double? luck(CaughtRecord r) {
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

  Future<void> download(Game g) async {
    if (read(g) != null) return;
    final res = await http
        .get(
          Uri.parse('https://raw.githubusercontent.com/Louid187/poketracker/main/shared/data/encounters/${g.raw}.json'),
        )
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) throw const HttpException('Download failed');
    final Payload data = jsonDecode(utf8.decode(res.bodyBytes));
    if (data['game'] != g.raw || data['locations'] is! List) throw const FormatException();
    await file(g).parent.create(recursive: true);
    await file(g).writeAsBytes(res.bodyBytes, flush: true);
    loaded[g] = data;
  }
}

List<Game> get encounterGames => Game.values.where((g) => availability.containsKey(g.raw)).toList();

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
      if (v.length == 1) v.insert(0, '');
      initial[g] = v.where((c) => data['conditions'][c]?['default'] == true).firstOrNull ?? v.first;
    });
  }
  bool get random => data['methods'][table['method']]['random'] == true;
  List<Payload> rows(Map<String, String> selected) {
    final active = <Payload>[];
    final slots = <int, List<Payload>>{};
    for (final Payload e in table['entries']) {
      if ((e['c'] as List? ?? []).every((c) {
        final g = data['conditions'][c]['group'];
        return !options.containsKey(g) || (selected[g] ?? initial[g]) == c;
      })) {
        active.add(e);
        if (random) (slots[e['s']] ??= []).add(e);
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
  'randomEncounter' || 'numberBattled' || 'catchCombo' || 'dexNav' => random,
  'pokeRadar' => m == 'walk',
  'chainFishing' => m.endsWith('-rod') || m == 'super-rod-spots',
  'horde' => m == 'horde',
  'sosChain' => m.startsWith('sos'),
  'islandScan' => m == 'island-scan',
  'dynamaxAdventure' => m == 'dynamax-adventure',
  'maxRaid' => m == 'max-raid',
  'softReset' => !random && !['npc-trade', 'dynamax-adventure', 'max-raid'].contains(m),
  'runAway' => m.startsWith('roaming') || m == 'static',
  'fossil' => conditions.any((c) => c.contains('fossil')),
  'friendSafari' => conditions.any((c) => c.startsWith('friend-safari')),
  _ => false,
};
