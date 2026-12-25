// Port of apple/PokeTracker/Models/Run.swift: a Nuzlocke or Soul Link of a save file, kept in the profile's `run`
// (shared/formats/README.md → Runs). Its catches are normal catches; the run only says where each came from and what became of it.
import 'dart:convert';

import 'caught_record.dart';
import 'places.dart';

typedef RunMap = Map<String, dynamic>;

const runRules = {
  'first': 'First Encounter Only',
  'faint': 'Fainted Is Lost',
  'nicknames': 'Nicknames for All',
  'duplicates': 'No Duplicates',
  'shinies': 'Shinies Always Count',
  'levelCap': 'Level Cap',
  'noItems': 'No Items in Battle',
  'setMode': 'Battle Style Set',
  'types': 'No Shared Types',
};

class Run {
  Run(this.json);
  factory Run.start(String kind) =>
      Run({'kind': kind, 'rules': runRules.keys.take(5).toList()..sort(), 'team': [], 'encounters': []});

  /// The profile's run; a deleted one stays as one without a kind.
  static Run? of(Map profile) => profile['run']?['kind'] == null ? null : Run(jsonDecode(jsonEncode(profile['run'])));
  static void put(Map profile, Run? run) {
    if (run != null) {
      profile['run'] = run.json;
    } else if (profile['run'] != null) {
      profile['run'] = {'encounters': [], 'rules': [], 'team': []};
    }
  }

  static const size = 6;
  final RunMap json;
  String get kind => json['kind'];
  bool get isSoulLink => kind == 'soulLink';
  String get name => isSoulLink ? 'Soul Link' : 'Nuzlocke';
  List<RunMap> get encounters => List<RunMap>.from(json['encounters'] ?? []);
  set encounters(List<RunMap> v) => json['encounters'] = v;
  List<String> get team => List<String>.from(json['team'] ?? []);
  List<String> get rules => List<String>.from(json['rules'] ?? []);
  RunMap? get partner => json['partner'];
  String get partnerName => (partner?['name'] ?? '') == '' ? 'Partner' : partner!['name'];

  /// Two players' teams without a type twice: only with a partner.
  static Iterable<String> rulesFor(String kind) => runRules.keys.where((r) => r != 'types' || kind == 'soulLink');
  int get rulesOn => rulesFor(kind).where(rules.contains).length;
  bool has(String rule) => rules.contains(rule);
  void set(String rule, bool on) =>
      json['rules'] = ({...rules, rule}..removeWhere((r) => !on && r == rule)).toList()..sort();
  int? get levelCap => has('levelCap') ? json['cap'] : null;

  /// A pair without one half is no pair. A side not typed in yet still counts.
  bool isAlive(RunMap e) =>
      e['result'] == 'caught' &&
      e['lost'] == null &&
      !(isSoulLink && e['partner'] != null && e['partner']['result'] != 'caught');
  List<RunMap> get alive => encounters.where(isAlive).toList();
  List<RunMap> get graveyard => encounters.reversed.where((e) => e['lost'] != null).toList();
  List<RunMap> get inTeam => [
    for (final id in team)
      if (encounter(id) case final e? when isAlive(e)) e,
  ];
  List<RunMap> get inBox {
    final ids = {for (final e in inTeam) e['id']};
    return alive.where((e) => !ids.contains(e['id'])).toList();
  }

  Set<String> get places => {for (final e in encounters) e['place']};
  RunMap? encounter(String id) => encounters.where((e) => e['id'] == id).firstOrNull;

  /// Adds an encounter, or changes the one with its id. Only the living are in the team.
  void save(RunMap e, bool wanted) {
    final list = encounters, i = list.indexWhere((x) => x['id'] == e['id']);
    if (i < 0) {
      list.add(e);
    } else {
      list[i] = e;
    }
    encounters = list;
    setTeam(e['id'], wanted);
  }

  void setTeam(String id, bool on) {
    // Those who died or are gone make room.
    final now = [for (final e in inTeam) e['id'] as String], e = encounter(id);
    if (!on || e == null || !isAlive(e)) {
      now.remove(id);
    } else if (!now.contains(id) && now.length < size) {
      now.add(id);
    }
    json['team'] = now;
  }

  void lose(String id, RunMap? loss) {
    final e = encounter(id);
    if (e == null) return;
    if (loss == null) {
      e.remove('lost');
    } else {
      e['lost'] = loss;
    }
    json['team'] = team..remove(id);
  }

  void remove(String id) {
    encounters = encounters..removeWhere((e) => e['id'] == id);
    json['team'] = team..remove(id);
  }

  static int? _route(String place) => place.startsWith('Route ') ? int.tryParse(place.substring(6)) : null;

  /// The route after the last one, if the game has it and nothing was met there. No list says in which order a story goes.
  String? nextPlace(List<String> all) {
    final last = encounters.reversed.map((e) => _route(e['place'])).nonNulls.firstOrNull;
    if (last == null) return null;
    final done = places;
    return all.where((p) => _route(p) == last + 1 && !done.contains(p)).firstOrNull;
  }

  /// Species that would be a duplicate: the whole family of everything caught, also of what was lost.
  Set<int> duplicates(Map<String, CaughtRecord> records, {String? except}) => familyOf([
    for (final e in encounters)
      if (e['result'] == 'caught' && e['id'] != except) ?(records[e['record']]?.currentPokemonID ?? e['pokemon']),
  ]);

  static RunMap newEncounter(String place, {int? pokemon}) => {
    'id': newUUID(),
    'place': place,
    'result': 'caught',
    'pokemon': ?pokemon,
  };

  /// "Lost to Falkner, Lv. 9"
  static String lossText(RunMap l) => [
    switch ((l['to'], l['name'] ?? '')) {
      (_, final String n) when n != '' => 'Lost to $n',
      ('wild', _) => 'Lost to a wild Pokémon',
      ('other', _) => 'Lost',
      _ => 'Lost to a Trainer',
    },
    if (l['level'] != null) 'Lv. ${l['level']}',
  ].join(', ');

  /// "SoulSilver Nuzlocke"
  String titleOf(String profile) => isSoulLink
      ? name
      : profile.toLowerCase().contains(name.toLowerCase())
      ? profile
      : '$profile $name';
}
