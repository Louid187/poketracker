// Port of apple/PokeTracker/Models/Backup.swift and DataMigration.splitShinyTimes.
// Format: shared/formats/README.md. Hunts and plans are kept as raw JSON until their screens are
// ported, so nothing in them is lost on a round trip.
import 'dart:convert';

import 'caught_record.dart';

/// Everything the app stores, in the backup format. The app's own data file uses it too.
class Backup {
  Backup({
    this.version = currentVersion,
    DateTime? exportedAt,
    List<Map<String, dynamic>>? hunts,
    List<CaughtRecord>? shinies,
    List<Map<String, dynamic>>? plans,
  })  : exportedAt = exportedAt ?? DateTime.now(),
        hunts = hunts ?? [],
        shinies = shinies ?? [],
        plans = plans ?? [];

  /// 1 up to iOS 0.1.6 (a hunt's shinies stored the whole hunt time), 2 from 0.2.0.
  static const currentVersion = 2;

  int version;
  DateTime exportedAt;
  List<Map<String, dynamic>> hunts;
  List<CaughtRecord> shinies;
  List<Map<String, dynamic>> plans;

  factory Backup.fromJson(Map<String, dynamic> j) => Backup(
        version: (j['version'] as num? ?? 1).toInt(),
        exportedAt: j['exportedAt'] == null ? null : parseDate(j['exportedAt'] as String),
        hunts: [
          for (final h in j['hunts'] as List? ?? const [])
            {...h as Map<String, dynamic>, 'id': (h['id'] as String).toUpperCase()},
        ],
        shinies: [
          for (final s in j['shinies'] as List? ?? const [])
            CaughtRecord.fromJson(s as Map<String, dynamic>),
        ],
        plans: [
          for (final p in j['plans'] as List? ?? const [])
            {...p as Map<String, dynamic>, 'id': (p['id'] as String).toUpperCase()},
        ],
      );

  static Backup load(String text) => Backup.fromJson(jsonDecode(text) as Map<String, dynamic>);

  Map<String, dynamic> toJson() => {
        'version': currentVersion,
        'exportedAt': formatDate(exportedAt),
        'hunts': hunts,
        'shinies': [for (final s in shinies) s.toJson()],
        'plans': plans,
      };

  /// Pretty-printed with sorted keys, like the iOS encoder.
  String encode() => const JsonEncoder.withIndent('  ').convert(_sorted(toJson()));

  static Object? _sorted(Object? v) {
    if (v is Map) {
      final keys = v.keys.map((k) => k as String).toList()..sort();
      return {for (final k in keys) k: _sorted(v[k])};
    }
    if (v is List) return [for (final x in v) _sorted(x)];
    return v;
  }

  /// Adds everything in [incoming] that isn't in this store yet (matched by id); never overwrites.
  /// Returns how many items were added.
  int restore(Backup incoming) {
    final huntIDs = {for (final h in hunts) h['id']};
    final recordIDs = {for (final r in shinies) r.id};
    final planIDs = {for (final p in plans) p['id']};
    final newHunts = [for (final h in incoming.hunts) if (!huntIDs.contains(h['id'])) h];
    final newRecords = [for (final r in incoming.shinies) if (!recordIDs.contains(r.id)) r];
    final newPlans = [for (final p in incoming.plans) if (!planIDs.contains(p['id'])) p];
    if (incoming.version < 2) splitShinyTimes(newHunts, newRecords);
    hunts.addAll(newHunts);
    shinies.addAll(newRecords);
    plans.addAll(newPlans);
    return newHunts.length + newRecords.length + newPlans.length;
  }

  /// Up to iOS 0.1.6 every shiny of a hunt stored the hunt's whole timer at that moment. Turn that
  /// into the time since the previous shiny of the same hunt, and remember the last value on the hunt.
  static void splitShinyTimes(List<Map<String, dynamic>> hunts, List<CaughtRecord> records) {
    for (final hunt in hunts) {
      final shinies = records.where((r) => r.huntID == hunt['id']).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      var previous = 0.0;
      for (final r in shinies) {
        final total = r.elapsedSeconds;
        r.elapsedSeconds = total - previous < 0 ? 0 : total - previous;
        if (total > previous) previous = total;
      }
      hunt['lastShinyElapsed'] = previous;
    }
  }
}
