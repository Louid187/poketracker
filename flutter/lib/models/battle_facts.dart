// Port of the calculations of apple/PokeTracker/Models/Facts.swift.
import 'catalog.dart';
import 'game.dart';
import 'pokedex.dart';

typedef Facts = Map<String, dynamic>;

const fixedDamage = {
  12, 32, 90, 329, 49, 69, 82, 101, 68, 243, 149, 162, 283, 515, 86, 368, 717, 877, 894, //
};

bool hasAbilities(Game g) =>
    g.generation >= 3 && ![Game.letsGoPikachu, Game.letsGoEevee, Game.legendsArceus, Game.legendsZA].contains(g);
int groupIndex(Game g) => (facts['groups'] as List).indexWhere((v) => v['games'].contains(g.raw));
Facts battleFacts(int id, int gen) {
  final raw = facts['pokemon']['$id'] ?? facts['pokemon']['${dex(id)}'];
  if (raw == null) return {};
  final stats = List<int>.from(raw['s']), slots = Map.of(raw['a'] ?? {});
  var types = Pokedex.shared.entry(id)?.types ?? List<String>.from(battleForms[id]?['types'] ?? []);
  for (final old in (raw['past'] as List? ?? []).reversed) {
    if (gen > old['g']) continue;
    for (final k in (old['s'] ?? {}).keys) {
      stats[int.parse(k)] = old['s'][k];
    }
    slots.addAll(old['a'] ?? {});
    if (old['t'] != null) types = List<String>.from(old['t']);
  }
  slots.removeWhere((k, v) => v == 0 || gen < 3 || (facts['abilities']['$v']?['g'] ?? 10) > gen || k == '3' && gen < 5);
  return {'s': stats, 'a': slots, 't': types};
}

Facts moveInfo(int id, Game g) {
  final m = Facts.of(facts['moves']['$id']);
  final index = groupIndex(g);
  for (final old in (m['past'] as List? ?? []).reversed) {
    if (index >= 0 && index < old['u']) m.addAll(old);
  }
  if (g.generation < 4 && m['c'] != 'status') {
    m['c'] = ['normal', 'fighting', 'flying', 'poison', 'ground', 'rock', 'bug', 'ghost', 'steel'].contains(m['t'])
        ? 'physical'
        : 'special';
  }
  return m;
}

double damage(String type, List<String> targets, int gen) {
  double result = 1;
  for (final t in targets) {
    final old = (facts['chartPast'] as List).where((v) => v[0] == type && v[1] == t && gen <= v[3]).firstOrNull;
    result *= (old?[2] ?? facts['chart'][type]?[t] ?? 100) / 100;
  }
  return result;
}

List<Game> groupGames(List? indexes) => [
  for (final int i in indexes ?? [])
    for (final g in facts['groups'][i]['games']) ?Game.fromRaw(g),
];
String learnPath(Game g) => 'learnsets/${facts['groups'][groupIndex(g)]['id']}.json';

bool hasEVs(Game g) => ![Game.letsGoPikachu, Game.letsGoEevee, Game.legendsArceus].contains(g);
int maxEV(Game g) => g.generation < 3
    ? 65535
    : g.generation < 6
    ? 255
    : 252;
List<String> typesIn(int gen) => [
  for (final e in (facts['types'] as Map).entries)
    if (e.value <= gen) e.key,
];

const _immunities = {
  26: ('ground', 3), 10: ('electric', 3), 11: ('water', 3), 18: ('fire', 3), 87: ('water', 4), 78: ('electric', 4),
  31: ('electric', 5), 114: ('water', 5), 157: ('grass', 5), 297: ('ground', 9), 273: ('fire', 9), //
};

/// The type an ability stops completely.
String? immunity(int ability, int gen) {
  final v = _immunities[ability];
  return v != null && v.$2 <= gen ? v.$1 : null;
}

/// How much damage a move does to a type; null for a status move.
double? moveDamage(int id, String target, Game g) {
  final m = moveInfo(id, g);
  if (m['c'] == null || m['c'] == 'status') return null;
  if (const {165, 237, 363, 686, 117}.contains(id)) return 1;
  final f = damage(m['t'], [target], g.generation);
  return switch ((id, target)) {
    (573, 'water') => 2, // Freeze-Dry
    (614, 'flying') => 1, // Thousand Arrows
    (329, 'ice') => g.generation >= 7 ? 0 : 1, // Sheer Cold
    (560, _) => f * damage('flying', [target], g.generation), // Flying Press
    _ => fixedDamage.contains(id) && f != 0 ? 1 : f,
  };
}
