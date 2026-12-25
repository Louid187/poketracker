// Port of the evaluation in apple/PokeTracker/Models/Encounters.swift: what has to hold to meet a Pokémon, and its best rate.
import 'catalog.dart';
import 'pokedex.dart';
import 'terms.dart';

typedef PlaceData = Map<String, dynamic>;
typedef Need = ({
  double? rate,
  List<(String group, String text)> conditions,
  ({double rate, List<String> conditions})? best,
});

const _safari = 'Safari Zone';
const _telling = {
  habitat, 'Time', 'Weather', 'Stars', 'Honey Tree', 'Coins', 'Trade', 'Item', 'Trash Can', 'Friend Safari', //
};

const _shortMethods = {
  'old-rod': 'Old Rod', 'good-rod': 'Good Rod', 'super-rod': 'Super Rod', 'super-rod-spots': 'Rod, Dark Spots',
  'surf-spots': 'Surf, Dark Spots', 'bubbling-spots': 'Bubbling Spots', 'feebas-tile-fishing': 'Feebas Tile',
  'dark-grass': 'Dark Grass',
  'grass-spots': 'Rustling Grass',
  'cave-spots': 'Dust Clouds',
  'bridge-spots': 'Bridge Shadows',
  'yellow-flowers': 'Yellow Flowers', 'purple-flowers': 'Purple Flowers', 'red-flowers': 'Red Flowers',
  'rough-terrain': 'Rough Terrain', 'seaweed': 'Seaweed', 'horde': 'Hordes', 'static': 'Static', 'gift': 'Gift',
  'gift-egg': 'Gift Egg', 'npc-trade': 'Trade', 'max-raid': 'Max Raid', 'dynamax-adventure': 'Dynamax Adventure',
  'tera-raid': 'Tera Raid', 'wild-tera': 'Wild Tera', 'sos': 'SOS', 'sos-from-bubbling-spot': 'SOS, Bubbling Spots',
  'alpha': 'Alpha', 'dexnav': 'DexNav', 'headbutt': 'Headbutt', 'headbutt-low': 'Headbutt, Low',
  'headbutt-normal': 'Headbutt, Normal', 'headbutt-high': 'Headbutt, High', 'rock-smash': 'Rock Smash',
  'berry-trees': 'Berry Trees', 'honey-tree': 'Honey Tree', 'landmark': 'Trees and Ore', 'wanderer': 'Fixed Spots',
  'wanderer-water': 'Fixed Spots, Water', 'chase-water': 'Chases in Water', 'overworld': 'Overworld',
  'overworld-water': 'Water', 'overworld-flying': 'Sky', 'overworld-dirt': 'Underground',
  'overworld-special': 'Rare Spawns', 'overworld-flying-special': 'Rare, Sky', 'overworld-water-special': 'Rare, Water',
  'soaring': 'Soaring', 'hidden-grotto': 'Hidden Grotto', 'snag': 'Snag', 'snag-rematch': 'Snag, Rematch',
  'pokespot': 'Poké Spots', 'roaming-grass': 'Roaming, Grass', 'roaming-water': 'Roaming, Water',
  'pokeflute': 'Poké Flute', 'devon-scope': 'Devon Scope', 'squirt-bottle': 'Squirt Bottle',
  'wailmer-pail': 'Wailmer Pail', 'daily': 'Daily', 'ceiling-ambush': 'Ambush, Ceiling',
  'trash-can-ambush': 'Ambush, Trash Can', 'rustling-bush-ambush': 'Ambush, Bush', 'ground-ambush': 'Ambush, Ground',
  'sky-ambush': 'Ambush, Sky', //
};

String methodName(PlaceData file, String id) => switch (id) {
  'walk' => 'Walking',
  'horde' => 'Horde Encounter',
  _ => file['methods'][id]?['name'] ?? id,
};
String shortMethodName(PlaceData file, String id) => _shortMethods[id] ?? methodName(file, id);

/// Starts from the usual conditions and changes as few as possible.
Need needOf(PlaceData file, PlaceData table, int id) {
  final model = TableData(file, table), conditions = file['conditions'] as Map;
  final hits = [
    for (final e in table['entries'])
      if (e['p'] == id) e as PlaceData,
  ];
  final groups = model.options.keys.toList()..sort();
  final usual = {for (final g in groups) g: model.initial[g]!};
  bool applies(PlaceData e, Map<String, String> chosen) => (e['c'] as List? ?? []).every((c) {
    final g = conditions[c]['group'];
    return !model.options.containsKey(g) || chosen[g] == c;
  });
  bool present(Map<String, String> chosen) => hits.any((e) => applies(e, chosen));
  double? rate(Map<String, String> chosen) {
    if (!model.random) return null;
    final r = model.rows(chosen).where((r) => r['id'] == id).firstOrNull;
    return r == null ? null : (r['rate'] as num).toDouble();
  }

  List<String> changes(Map<String, String> a, Map<String, String> b) => [
    for (final g in groups)
      if (a[g] != b[g]) g,
  ];
  final tried = <Map<String, String>>[if (present(usual)) usual];
  for (final e in hits) {
    final c = {...usual};
    for (final x in e['c'] ?? []) {
      final g = conditions[x]['group'];
      if (model.options.containsKey(g)) c[g] = x;
    }
    if (present(c) && !tried.any((t) => changes(t, c).isEmpty)) tried.add(c);
  }
  final rated = [
    for (final t in tried) (chosen: t, rate: rate(t), n: changes(t, usual).where((g) => g != habitat).length),
  ];
  if (rated.isEmpty) {
    final all = {for (final e in hits) ...(e['c'] as List? ?? [])};
    return (
      rate: null,
      conditions: [for (final c in all) (conditions[c]['group'] as String, conditions[c]['name'] as String)]
        ..sort((a, b) => a.$2.compareTo(b.$2)),
      best: null,
    );
  }
  var start = rated.first;
  for (final r in rated.skip(1)) {
    if (r.n < start.n || r.n == start.n && (r.rate ?? 0) > (start.rate ?? 0)) start = r;
  }

  const order = [
    'time-morning', 'time-day', 'time-evening', 'time-night', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday',
    'saturday', 'sunday', //
  ];
  String either(Iterable<String> options) {
    int place(String o) {
      final i = order.indexWhere(o.endsWith);
      return i < 0 ? order.length : i;
    }

    final list = options.where((o) => o != '').toList()
      ..sort((a, b) => place(a) != place(b) ? place(a) - place(b) : a.compareTo(b));
    return [
      for (final (i, o) in list.indexed)
        switch (conditions[o]['name'] as String) {
          final n when i > 0 && RegExp('^(In|At|During) ').hasMatch(n) => n[0].toLowerCase() + n.substring(1),
          final n => n,
        },
    ].join(' or ');
  }

  final needed = <(String, String)>[];
  for (final g in groups) {
    final options = model.options[g]!;
    final fine = [
      for (final o in options)
        if (present({...start.chosen, g: o})) o,
    ];
    // The usual state of things (no swarm, radio off) goes without saying.
    final usualIsFine = fine.any((o) => o == '' || conditions[o]['default'] == true);
    if (fine.length == options.length ? g != 'Weekday' || usualIsFine : usualIsFine && !_telling.contains(g)) continue;
    needed.add((g, either(g == _safari || g == habitat ? [start.chosen[g]!] : fine)));
  }
  // Conditions every way has, though the table offers no choice.
  for (final g in _telling.where((g) => !model.options.containsKey(g)).toList()..sort()) {
    final each = [
      for (final e in hits)
        [
          for (final c in e['c'] ?? [])
            if (conditions[c]['group'] == g) c as String,
        ],
    ];
    if (each.isNotEmpty && each.every((l) => l.isNotEmpty)) needed.add((g, either({for (final l in each) ...l})));
  }
  ({double rate, List<String> conditions})? best;
  var top = rated.first;
  for (final r in rated) {
    if ((r.rate ?? 0) > (top.rate ?? 0)) top = r;
  }
  if (top.rate != null && top.rate! > (start.rate ?? 0) + .5) {
    final what = [
      for (final g in changes(top.chosen, start.chosen))
        if (top.chosen[g] != '') conditions[top.chosen[g]]['name'] as String,
    ];
    if (what.isNotEmpty) best = (rate: top.rate!, conditions: what);
  }
  return (rate: start.rate, conditions: needed, best: best);
}

typedef Place = ({
  String location,
  String area,
  String method,
  double? rate,
  int min,
  int max,
  List<String> conditions,
  double? best,
  bool certain,
});

List<Place> placesOf(PlaceData file, int id) => [
  for (final loc in file['locations'])
    for (final area in loc['areas'])
      for (final table in area['tables'])
        if ([
              for (final e in table['entries'])
                if (e['p'] == id) e,
            ]
            case final hits when hits.isNotEmpty)
          () {
            final need = needOf(file, table, id);
            return (
              location: loc['name'] as String,
              area: area['name'] as String,
              method: methodName(file, table['method']),
              rate: need.rate,
              min: hits.map((e) => e['min'] as int).reduce((a, b) => a < b ? a : b),
              max: hits.map((e) => e['max'] as int).reduce((a, b) => a > b ? a : b),
              conditions: [for (final c in need.conditions) c.$2],
              best: need.best?.rate,
              certain: file['methods'][table['method']]['random'] != true,
            );
          }(),
];

typedef PlaceMon = ({int id, double? rate, int min, int max});
typedef PlaceWay = ({String id, String name, List<PlaceMon> pokemon});

/// The Pokémon of a place by the way they are met: walking first, then in the file's order.
List<PlaceWay> waysAt(PlaceData file, String place) {
  final loc = (file['locations'] as List).where((l) => l['name'] == place).firstOrNull;
  if (loc == null) return [];
  final found = <String, Map<int, PlaceMon>>{};
  for (final area in loc['areas']) {
    for (final table in area['tables']) {
      final String m = table['method'];
      final list = found[m] ??= {};
      final random = file['methods'][m]['random'] == true;
      final by = <int, List>{};
      for (final e in table['entries']) {
        (by[e['p']] ??= []).add(e);
      }
      for (final e in by.entries) {
        final rate = random ? needOf(file, table, e.key).rate : null, old = list[e.key];
        list[e.key] = (
          id: e.key,
          rate: [?rate, ?old?.rate].fold<double?>(null, (a, b) => a == null || b > a ? b : a),
          min: [for (final x in e.value) x['min'] as int, ?old?.min].reduce((a, b) => a < b ? a : b),
          max: [for (final x in e.value) x['max'] as int, ?old?.max].reduce((a, b) => a > b ? a : b),
        );
      }
    }
  }
  final order = found.keys.toList();
  if (order.remove('walk')) order.insert(0, 'walk');
  return [
    for (final m in order)
      (
        id: m,
        name: shortMethodName(file, m),
        pokemon: found[m]!.values.toList()
          ..sort((a, b) => a.rate == b.rate ? a.id - b.id : (b.rate ?? 101).compareTo(a.rate ?? 101)),
      ),
  ];
}

String placeTitle(Place p) => p.area.isEmpty ? placeName(p.location) : '${placeName(p.location)} · ${p.area}';

/// The species of the first stage's line, itself included.
Set<int> familyOf(Iterable<int> pokemon) {
  final d = Pokedex.shared, out = <int>{};
  for (final species in {for (final p in pokemon) ?d.entry(p)?.dex}) {
    if (out.contains(species)) continue;
    var first = species;
    while (d.parent(first) != null) {
      first = d.parent(first)!;
    }
    final next = [first];
    while (next.isNotEmpty) {
      final s = next.removeLast();
      if (out.add(s)) next.addAll(d.children(s));
    }
  }
  return out;
}

const _noGrass = {
  'Great Marsh', 'Iron Island', 'Lost Tower', 'Maniac Tunnel', 'Old Chateau', 'Oreburgh Gate', 'Oreburgh Mine',
  'Ravaged Path', 'Ruin Maniac Cave', 'Snowpoint Temple', 'Solaceon Ruins', 'Turnback Cave', 'Victory Road',
  'Wayward Cave', 'Connecting Cave', 'Friend Safari', 'Frost Cavern', 'Glittering Cave', 'Lost Hotel',
  'Reflection Cave', 'Terminus Cave', //
};

/// The Poké Radar needs grass; the data calls walking in a cave or a building the same.
bool hasGrass(Map loc, Map area) => ['Mt. Coronet', 'Stark Mountain'].contains(loc['name'])
    ? (area['tables'] as List).any((t) => (t['entries'] as List).any((e) => (e['c'] ?? []).contains('radar-on')))
    : !_noGrass.contains(loc['name']);

/// If a hunting method works for a Pokémon somewhere in this game.
bool fileSupports(PlaceData file, String method, int id) => (file['locations'] as List).any(
  (loc) => (loc['areas'] as List).any(
    (a) =>
        (method != 'pokeRadar' || hasGrass(loc, a)) &&
        (a['tables'] as List).any(
          (t) => (t['entries'] as List).any(
            (e) => e['p'] == id && supports(method, t['method'], file['methods'][t['method']]['random'], e['c'] ?? []),
          ),
        ),
  ),
);
