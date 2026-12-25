// Port of apple/PokeTracker/Models/Team.swift. A team is a JSON map of data.items['team'] (shared/formats/README.md → Teams);
// planned Pokémon never count as caught.
import 'backup.dart';
import 'battle_facts.dart';
import 'catalog.dart';
import 'caught_record.dart';
import 'game.dart';
import 'places.dart';
import 'pokedex.dart';
import 'terms.dart';

const teamSize = 6;

Payload newTeam(String name, Game game, [List<Payload> members = const []]) => {
  'id': newUUID(),
  'name': name,
  'game': game.raw,
  'members': members.take(teamSize).toList(),
  'createdAt': formatDate(DateTime.now()),
};
Game teamGame(Payload t) => Game.fromRaw(t['game']) ?? Game.scarlet;
List<Payload> teamMembers(Payload t) => List<Payload>.from(t['members'] ?? []);
String teamName(Payload t) => (t['name'] ?? '') == '' ? 'Team' : t['name'];

DateTime _date(Object? v) => v is String ? DateTime.tryParse(v) ?? DateTime(1) : DateTime(1);

/// The team a save file is played with now: the latest `currentSince`, without any the newest one.
Payload? currentTeam(String? profile, Iterable<Payload> teams) {
  Payload? best;
  if (profile == null) return null;
  for (final t in teams.where((t) => t['profile'] == profile)) {
    if (best == null) {
      best = t;
      continue;
    }
    int c = _date(t['currentSince']).compareTo(_date(best['currentSince']));
    if (c == 0) c = _date(t['createdAt']).compareTo(_date(best['createdAt']));
    if (c == 0) c = (t['id'] as String).compareTo(best['id']);
    if (c > 0) best = t;
  }
  return best;
}

bool isCurrentTeam(Payload t, Iterable<Payload> teams) => currentTeam(t['profile'], teams)?['id'] == t['id'];

/// Links it to a save file, or none. The first team of a save file is its current one.
void linkTeam(Payload t, Payload? profile, Iterable<Payload> teams) {
  if (profile?['id'] == t['profile']) return;
  t.remove('currentSince');
  if (profile == null) {
    t.remove('profile');
    return;
  }
  t['profile'] = profile['id'];
  t['game'] = profile['game'];
  if (currentTeam(profile['id'], teams.where((x) => x['id'] != t['id'])) == null) {
    t['currentSince'] = formatDate(DateTime.now());
  }
}

Payload newMember(int pokemon) => {'id': newUUID(), 'pokemon': pokemon};
Payload memberOf(CaughtRecord r) => fillMember(newMember(r.currentPokemonID), r);

/// Takes what is known of a catch and keeps the rest.
Payload fillMember(Payload m, CaughtRecord r) {
  final x = r.extra;
  void take(String key, Object? v) {
    if (v != null && !(v is List && v.isEmpty)) m[key] = v is List ? List.of(v) : v;
  }

  for (final k in ['level', 'nature', 'ability', 'moves', 'ivs', 'evs', 'gender']) {
    take(k, x[k]);
  }
  take('item', x['heldItem']);
  take('tera', x['collector']?['teraType']);
  if (r.nickname.isNotEmpty) m['nickname'] = r.nickname;
  r.isShiny ? m['shiny'] = true : m.remove('shiny');
  m['record'] = r.id;
  return m;
}

String memberName(Payload m) => (m['nickname'] ?? '') == '' ? Pokedex.shared.name(m['pokemon']) : m['nickname'];
List<int> memberMoves(Payload m) => List<int>.from(m['moves'] ?? []);

/// What a team is weak to and what it hits hard.
class TeamTypes {
  TeamTypes(this.members, this.game);
  final List<Payload> members;
  final Game game;
  List<String> get types => typesIn(game.generation);

  double defense(Payload m, String type) {
    if (m['ability'] != null && immunity(m['ability'], game.generation) == type) return 0;
    final own = battleFacts(m['pokemon'], game.generation)['t'];
    return own == null ? 1 : damage(type, List<String>.from(own), game.generation);
  }

  /// The most its moves do to a type; null without a move that does damage.
  double? attack(Payload m, String type) {
    double? best;
    for (final id in memberMoves(m)) {
      final f = moveDamage(id, type, game);
      if (f != null && (best == null || f > best)) best = f;
    }
    return best;
  }

  int get hitHard => types.where((t) => members.any((m) => (attack(m, t) ?? 0) > 1)).length;
  List<String> get shared => types.where((t) => members.where((m) => defense(m, t) > 1).length > 1).toList();
}

/// The catch of each member that is there. Without a save file the whole collection counts.
Map<String, CaughtRecord> teamOwners(Payload team, Iterable<CaughtRecord> records) {
  final pool = [
    for (final r in records)
      if (r.currentlyIn == null && (team['profile'] == null || r.extra['profileID'] == team['profile'])) r,
  ];
  final out = <String, CaughtRecord>{}, used = <String>{};
  void take(Payload m, bool Function(CaughtRecord) fits) {
    if (out.containsKey(m['id'])) return;
    final r = pool.where((r) => !used.contains(r.id) && r.currentPokemonID == m['pokemon'] && fits(r)).firstOrNull;
    if (r == null) return;
    out[m['id']] = r;
    used.add(r.id);
  }

  for (final m in teamMembers(team)) {
    take(m, (r) => r.id == m['record']);
  }
  for (final m in teamMembers(team)) {
    take(m, (r) => r.isShiny || m['shiny'] != true);
  }
  return out;
}

/// A Pokémon that is there and can become the species, and what it needs.
({int source, int count, String how})? evolveGap(
  int target,
  Iterable<CaughtRecord> records,
  Game game, {
  bool shiny = false,
}) {
  final owned = <int, List<CaughtRecord>>{};
  for (final r in records) {
    if (r.isShiny == shiny && r.currentlyIn == null && r.extra['evolvesTo'] == null) {
      (owned[r.currentPokemonID] ??= []).add(r);
    }
  }
  if (owned.isEmpty) return null;
  final d = Pokedex.shared;
  List<Map> ways(int to) => [
    for (final v in evolutions)
      if (v['to'] == to && (v['games']?.contains(game.raw) ?? (d.base(to)?.generation ?? 0) <= game.generation)) v,
  ];
  bool fits(Map w, CaughtRecord r) =>
      w['gender'] == null || r.extra['gender'] == null || r.extra['gender'] == (w['gender'] == 'f' ? 'female' : 'male');
  String joined(Iterable<Map> list) => {
    for (final w in list)
      w['how'] +
          switch (w['gender']) {
            'f' => ' (female)',
            'm' => ' (male)',
            _ => '',
          },
  }.join(' or ');
  ({int source, int count, String how})? pick(List<Map> list) {
    ({int source, int count, String how})? best;
    for (final id in ({for (final w in list) ...List<int>.from(w['from'])}.toList()..sort())) {
      final own = owned[id] ?? [];
      final fitting = list.where((w) => w['from'].contains(id) && own.any((r) => fits(w, r))).toList();
      if (fitting.isEmpty) continue;
      final count = own.where((r) => fitting.any((w) => fits(w, r))).length;
      if (count > (best?.count ?? 0)) best = (source: id, count: count, how: joined(fitting));
    }
    return best;
  }

  final last = ways(target), direct = pick(last);
  if (direct != null) return direct;
  // Two stages away: the middle one must be of the same region.
  for (final middle in ({for (final w in last) ...List<int>.from(w['from'])}.toList()..sort())) {
    final entry = d.entry(middle);
    if (entry == null) continue;
    final first = [
      for (final w in ways(entry.dex))
        if ([
              for (final int f in w['from'])
                if (d.entry(f)?.form == entry.form) f,
            ]
            case final from when from.isNotEmpty)
          {...w, 'from': from},
    ];
    final start = pick(first);
    if (start != null) {
      return (
        source: start.source,
        count: start.count,
        how: '${start.how}, then ${joined(last.where((w) => w['from'].contains(middle)))}',
      );
    }
  }
  return null;
}

typedef Get = ({Payload member, String text, String? place, bool evolves});

/// How to get one that is missing: evolve what is there, or the earliest place for it or an earlier stage.
Get wayTo(Payload m, Game game, Iterable<CaughtRecord> records, Map<String, dynamic>? file) {
  final d = Pokedex.shared, entry = d.entry(m['pokemon']);
  final gap = entry == null ? null : evolveGap(entry.dex, records, game, shiny: m['shiny'] == true);
  if (gap != null) return (member: m, text: 'Evolve ${d.name(gap.source)}', place: null, evolves: true);
  double rate(Place p) => p.certain ? 101 : p.best ?? p.rate ?? 0;
  // The lowest level comes first in a playthrough. One nobody meets (under 5 %) only when nothing else is there.
  final stages = [?entry];
  while (stages.isNotEmpty) {
    final up = d.parent(stages.last.dex), before = up == null ? null : d.base(up);
    if (before == null) break;
    stages.add(before);
  }
  final all = [
    if (file != null)
      for (final s in stages)
        for (final p in placesOf(file, s.id)) (s, p),
  ];
  final often = all.where((v) => rate(v.$2) >= 5).toList(), list = often.isEmpty ? all : often;
  if (list.isEmpty) {
    return (member: m, text: file == null ? 'Not Caught' : 'No Known Place', place: null, evolves: false);
  }
  int level(Place p) => p.max == 0 ? 100 : p.min;
  final (stage, place) = list.reduce(
    (a, b) => level(b.$2) < level(a.$2) || level(b.$2) == level(a.$2) && rate(b.$2) > rate(a.$2) ? b : a,
  );
  final text = '${place.method} · ${placeName(place.location)}';
  return (
    member: m,
    text: stage.id == m['pokemon'] ? text : '${stage.displayName}: $text',
    place: place.location,
    evolves: false,
  );
}

typedef Learn = ({Payload member, CaughtRecord record, int move, String how});

/// The team's moves the caught ones don't have yet.
List<Learn> stillToLearn(Payload team, Map<String, CaughtRecord> owners, Map? learnset, Map? items) => [
  for (final m in teamMembers(team))
    if (owners[m['id']] case final r?)
      for (final move in memberMoves(m))
        if (!(r.extra['moves'] as List? ?? []).contains(move))
          (member: m, record: r, move: move, how: _how(move, m, learnset, items)),
];

/// "Level 34", "TM24 · Goldenrod City"; earlier stages count too.
String _how(int move, Payload m, Map? learnset, Map? items) {
  final d = Pokedex.shared, own = d.entry(m['pokemon']);
  if (learnset == null || own == null) return '';
  final all = learnset['pokemon'] as Map, machines = learnset['machines'] as Map? ?? {};
  var entry = own;
  while (true) {
    final row = all['${entry.id}'] ?? all['${entry.dex}'];
    var root = entry.dex;
    while (d.parent(root) != null) {
      root = d.parent(root)!;
    }
    final level = (row?['l'] as List? ?? []).where((v) => v[1] == move).firstOrNull;
    if (level != null) {
      final text = level[0] == 0 ? 'When It Evolves' : 'Level ${level[0]}';
      return entry.dex == own.dex ? text : '${entry.displayName}: $text';
    }
    bool has(String k) => (row?[k] as List? ?? []).contains(move);
    if (has('r')) return 'Move Reminder';
    if (has('m')) {
      final name = (machines.keys.where((k) => machines[k] == move).toList()..sort()).firstOrNull ?? '';
      final spot = items?['machines']?[name], places = [...?spot?['l'] as List?, ...?spot?['s'] as List?];
      return places.isEmpty ? name : '$name · ${placeName(places.first)}';
    }
    if ((row?['e'] ?? all['${d.base(root)?.id}']?['e'] as List? ?? []).contains(move)) return 'Egg Move';
    if (has('t')) return 'Move Tutor';
    if (has('f')) return 'Form Change';
    if (has('s')) return 'Shadow';
    final up = d.parent(entry.dex), before = up == null ? null : d.base(up);
    if (before == null) return '';
    entry = before;
  }
}

/// Marks a move as learned on the catch; a move the team doesn't use makes room.
void learnMove(Learn l) {
  final moves = List<int>.from(l.record.extra['moves'] ?? []);
  if (moves.length >= 4) {
    final i = moves.indexWhere((m) => !memberMoves(l.member).contains(m));
    if (i < 0) return;
    moves.removeAt(i);
  }
  l.record.extra['moves'] = [...moves, l.move];
}

/// Picking up to six Pokémon in the Collection or a save file for a new team.
class TeamPick {
  bool active = false;
  final places = <int>[];
  void toggle(int place) {
    if (!places.remove(place) && places.length < teamSize) places.add(place);
  }

  void stop() {
    active = false;
    places.clear();
  }

  /// From the catch that says the most, otherwise only planned.
  static List<Payload> members(List<int> places, int Function(int) pokemon, List<CaughtRecord> Function(int) catches) =>
      [
        for (final p in places)
          switch (catches(p)) {
            [] => newMember(pokemon(p)),
            final list => memberOf(
              list.where((r) => (r.extra['moves'] as List? ?? []).isNotEmpty).firstOrNull ??
                  list.where((r) => r.extra['level'] != null).firstOrNull ??
                  list.first,
            ),
          },
      ];

  /// The game most of the catches are from.
  static Game? game(List<Payload> members, Iterable<CaughtRecord> records) {
    final ids = {for (final m in members) ?m['record']}, count = <Game, int>{};
    for (final r in records.where((r) => ids.contains(r.id))) {
      count[r.game] = (count[r.game] ?? 0) + 1;
    }
    if (count.isEmpty) return null;
    return (count.entries.toList()
          ..sort((a, b) => a.value == b.value ? a.key.raw.compareTo(b.key.raw) : b.value - a.value))
        .first
        .key;
  }
}
