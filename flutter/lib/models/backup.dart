// Port of apple/PokeTracker/Models/Backup.swift and DataMigration.splitShinyTimes.
// Format: shared/formats/README.md.
import 'dart:convert';

import 'caught_record.dart';
import 'hunt.dart';
import 'route_plan.dart';

/// Everything the app stores, in the backup format. The app's own data file uses it too.
const sections = {'profile': 'profiles', 'wish': 'wishes', 'bingo': 'bingoCards', 'team': 'teams'};
typedef Payload = Map<String, dynamic>;
bool validItem(String kind, Payload v) {
  if (v['id'] is! String || v['createdAt'] is! String || DateTime.tryParse(v['createdAt']) == null) return false;
  return switch (kind) {
    'profile' =>
      v['name'] is String &&
          v['game'] is String &&
          v['registered'] is List &&
          (v['registered'] as List).every((n) => n is int),
    'bingo' =>
      v['name'] is String &&
          [3, 4, 5].contains(v['size']) &&
          v['cells'] is List &&
          v['cells'].length == v['size'] * v['size'] &&
          (v['cells'] as List).every((n) => n is int && n >= 0),
    'wish' => v['pokemonID'] is int && ['high', 'medium', 'low'].contains(v['priority']) && v['notes'] is String,
    'team' =>
      v['name'] is String &&
          v['game'] is String &&
          v['members'] is List &&
          v['members'].length <= 6 &&
          (v['members'] as List).every((m) => m is Map && m['id'] is String && m['pokemon'] is int),
    _ => false,
  };
}

Payload canonicalItem(String kind, Payload v) => {
  ...v,
  'id': (v['id'] as String).toUpperCase(),
  if (kind == 'profile') 'registered': Set<int>.from(v['registered']).toList()..sort(),
  if (kind == 'team') ...{
    if (v['profile'] is String) 'profile': (v['profile'] as String).toUpperCase(),
    'members': [
      for (final m in v['members'])
        <String, dynamic>{
          ...m,
          'id': (m['id'] as String).toUpperCase(),
          if (m['record'] is String) 'record': (m['record'] as String).toUpperCase(),
        },
    ],
  },
};

class Backup {
  final List<Payload> days;
  final Map<String, List<Payload>> items;
  List<Payload> get profiles => items['profile']!;
  List<Payload> get wishes => items['wish']!;
  List<Payload> get cards => items['bingo']!;
  List<Payload> get teams => items['team']!;

  Backup({
    this.version = currentVersion,
    List<Payload>? days,
    Map<String, List<Payload>>? items,
    DateTime? exportedAt,
    List<Hunt>? hunts,
    List<CaughtRecord>? shinies,
    List<RoutePlan>? plans,
  }) : days = days ?? [],
       items = items ?? {for (final k in sections.keys) k: <Payload>[]},
       exportedAt = exportedAt ?? DateTime.now(),
       hunts = hunts ?? [],
       shinies = shinies ?? [],
       plans = plans ?? [];

  /// 1 up to iOS 0.1.6 (a hunt's shinies stored the whole hunt time), 2 from 0.2.0.
  static const currentVersion = 2;

  int version;
  DateTime exportedAt;
  List<Hunt> hunts;
  List<CaughtRecord> shinies;
  List<RoutePlan> plans;

  factory Backup.fromJson(Map<String, dynamic> j) => Backup(
    days: [
      for (final v in j['huntDays'] ?? [])
        if (v is Payload) v,
    ],
    items: {
      for (final e in sections.entries)
        e.key: [
          for (final v in j[e.value] ?? [])
            if (v is Payload && validItem(e.key, v)) canonicalItem(e.key, v),
        ],
    },
    version: (j['version'] as num? ?? 1).toInt(),
    exportedAt: j['exportedAt'] == null ? null : parseDate(j['exportedAt'] as String),
    hunts: [for (final h in j['hunts'] as List? ?? const []) Hunt.fromJson(h as Map<String, dynamic>)],
    shinies: [for (final s in j['shinies'] as List? ?? const []) CaughtRecord.fromJson(s as Map<String, dynamic>)],
    plans: [for (final p in j['plans'] as List? ?? const []) RoutePlan.fromJson(p as Map<String, dynamic>)],
  );

  static Backup load(String text) => Backup.fromJson(jsonDecode(text) as Map<String, dynamic>);

  /// [store] = this app's own data file (keeps running timers); otherwise a backup as iOS writes it.
  Map<String, dynamic> toJson({bool store = false}) => {
    'version': currentVersion,
    if (days.isNotEmpty) 'huntDays': days,
    for (final e in sections.entries)
      if (items[e.key]!.isNotEmpty) e.value: items[e.key],
    'exportedAt': formatDate(exportedAt),
    'hunts': [for (final h in hunts) h.toJson(store: store)],
    'shinies': [for (final s in shinies) s.toJson()],
    'plans': [for (final p in plans) p.toJson()],
  };

  /// Pretty-printed with sorted keys, like the iOS encoder.
  String encode({bool store = false}) => const JsonEncoder.withIndent('  ').convert(sortKeys(toJson(store: store)));

  /// Adds everything in [incoming] that isn't in this store yet (matched by id); never overwrites.
  /// Returns how many items were added.
  int restore(Backup incoming) {
    final huntIDs = {for (final h in hunts) h.id};
    final recordIDs = {for (final r in shinies) r.id};
    final planIDs = {for (final p in plans) p.id};
    final newHunts = [
      for (final h in incoming.hunts)
        if (!huntIDs.contains(h.id)) h,
    ];
    final newRecords = [
      for (final r in incoming.shinies)
        if (!recordIDs.contains(r.id)) r,
    ];
    final newPlans = [
      for (final p in incoming.plans)
        if (!planIDs.contains(p.id)) p,
    ];
    if (incoming.version < 2) splitShinyTimes(newHunts, newRecords);
    hunts.addAll(newHunts);
    shinies.addAll(newRecords);
    plans.addAll(newPlans);
    int added = 0;
    final seen = {for (final d in days) (d['day'], d['huntID'])};
    for (final d in incoming.days) {
      if (seen.add((d['day'], d['huntID']))) {
        days.add(d);
        added++;
      }
    }
    for (final k in sections.keys) {
      final list = items[k]!;
      final ids = list.map((v) => v['id']).toSet();
      for (final v in incoming.items[k]!) {
        if (ids.add(v['id'])) {
          list.add(v);
          added++;
        }
      }
    }
    return added + newHunts.length + newRecords.length + newPlans.length;
  }

  /// Up to iOS 0.1.6 every shiny of a hunt stored the hunt's whole timer at that moment. Turn that
  /// into the time since the previous shiny of the same hunt, and remember the last value on the hunt.
  static void splitShinyTimes(List<Hunt> hunts, List<CaughtRecord> records) {
    for (final hunt in hunts) {
      final shinies = records.where((r) => r.huntID == hunt.id).toList()..sort((a, b) => a.date.compareTo(b.date));
      var previous = 0.0;
      for (final r in shinies) {
        final total = r.elapsedSeconds;
        r.elapsedSeconds = total - previous < 0 ? 0 : total - previous;
        if (total > previous) previous = total;
      }
      hunt.lastShinyElapsed = previous;
    }
  }
}
