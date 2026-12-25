// Sync protocol 4 item store (shared/formats/sync.md). Port of apple/PokeTracker/Sync/SyncStore.swift,
// SyncItem.swift, SyncFields.swift and SyncPreferences.swift.
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/caught_record.dart';
import '../models/backup.dart';

import '../models/collection_filter.dart';
import '../models/game.dart';
import '../models/hunt.dart';
import '../models/route_plan.dart';
import 'app_store.dart';

typedef Json = Map<String, dynamic>;
bool covers(Map a, Map b) => b.keys.every((k) => (a[k] ?? 0) >= b[k]);
Json join(Map a, Map b) => {
  ...a,
  for (final k in b.keys)
    if ((a[k] ?? 0) < b[k]) k: b[k],
};
bool sameVector(Map a, Map b) => covers(a, b) && covers(b, a);
String canonicalJson(Object? data) => jsonEncode(sortKeys(data));
String digest(Object? data) => sha256.convert(utf8.encode(canonicalJson(data))).toString();
bool same(Object? a, Object? b) => canonicalJson(a) == canonicalJson(b);
String keyOf(Json x) => "${x['kind']}:${x['id']}";

/// Join two maps of version vectors key by key.
Json joinStamps(Map? a, Map? b) => {...?a, for (final e in (b ?? {}).entries) e.key: join(a?[e.key] ?? {}, e.value)};

// MARK: Shared preferences

const preferenceSets = ['charmGames', 'randomShinyExcludedGames'];

/// First 16 bytes of SHA-256 of the key, formatted directly as an uppercase UUID.
String preferenceID(String key) {
  final h = sha256.convert(utf8.encode(key)).bytes.take(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  final u = h.toUpperCase();
  return '${u.substring(0, 8)}-${u.substring(8, 12)}-${u.substring(12, 16)}-${u.substring(16, 20)}-${u.substring(20)}';
}

Json preference(String key, String value) => {'id': preferenceID(key), 'key': key, 'value': value};

bool validPreference(Json p) {
  final key = p['key'], value = p['value'];
  if (key is! String || value is! String || p['id'] != preferenceID(key)) return false;
  if (key == 'lastGame') return Game.fromRaw(value) != null;
  final parts = key.split('/');
  return parts.length == 2 &&
      preferenceSets.contains(parts[0]) &&
      Game.fromRaw(parts[1]) != null &&
      (value == '0' || value == '1');
}

// MARK: Field stamps

int? _int(Object? v) => v is num ? v.toInt() : null;

bool _fieldEqual(Json a, Json b, String key) => key == 'elapsedSeconds'
    ? same(a[key], b[key]) && same(a['timerStartedAtMS'], b['timerStartedAtMS'])
    : same(a[key], b[key]);

Map<int, int> _slotCounts(Json o) => {
  for (final s in (o['slots'] as List? ?? const []))
    if (_int(s['pokemonID']) != null) _int(s['pokemonID'])!: _int(s['count']) ?? 0,
};

/// Stamps the keys that changed since [previous] (or all keys) with the item's version, and records
/// decreases to encounters, chain and slot counts.
void stamp(Json item, Object? previous, {bool all = false}) {
  final a = (previous as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
  final b = (item['payload'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
  final Json fields = item['fields'] = Json.of(item['fields'] ?? {});
  final Json decreases = item['decreases'] = Json.of(item['decreases'] ?? {});
  final keys = {...a.keys, ...b.keys, ...fields.keys}..remove('timerStartedAtMS');
  for (final key in keys) {
    if (!all && _fieldEqual(a, b, key)) continue;
    fields[key] = item['version'];
    if (key == 'encounters' || key == 'chain') {
      if ((_int(b[key]) ?? 0) < (_int(a[key]) ?? 0)) decreases[key] = item['version'];
    } else if (key == 'slots') {
      final counts = _slotCounts(b);
      if (_slotCounts(a).entries.any((e) => (counts[e.key] ?? 0) < e.value)) decreases[key] = item['version'];
    }
  }
}

/// Joins two concurrent revisions field by field, or returns null for a conflict.
Json? joinItems(Json local, Json other, Json Function(Json item) canonical) {
  final Json fields = local['fields'] ?? {}, otherFields = other['fields'] ?? {};
  final Json decreases = local['decreases'] ?? {}, otherDecreases = other['decreases'] ?? {};
  final result = <String, dynamic>{
    ...local,
    'version': join(local['version'], other['version']),
    'fields': joinStamps(fields, otherFields),
    'decreases': joinStamps(decreases, otherDecreases),
  };
  if (same(local['payload'], other['payload'])) return result;
  final Json? a = local['payload'], b = other['payload'];
  if (a == null || b == null) return null;
  final merged = Json.of(a);
  final record = local['kind'] == 'record';
  final clear = {...?a['cleared'] as List?, ...?b['cleared'] as List?};

  for (final key in {...a.keys, ...b.keys}) {
    if (record && key == 'cleared') {
      merged[key] = clear.toList()..sort();
      continue;
    }
    if (record && battleKeys.contains(key)) {
      if (b[key] == null && !(b['cleared'] ?? []).contains(key)) continue;
      if (a[key] == null && !(a['cleared'] ?? []).contains(key)) {
        if (b[key] != null) merged[key] = b[key];
        continue;
      }
    }
    if ([
          'trainer',
          'asRegion',
          'cover',
          'run',
          'lists',
          'event',
          'form',
          'spots',
          'collector',
          'evolvesTo',
          'newOnly',
          'goal',
          'machines',
          'profileIDs',
          'oddsSoFar',
        ].contains(key) ||
        local['kind'] == 'wish' && key == 'ball') {
      if (a[key] == null || b[key] == null) {
        merged[key] = a[key] ?? b[key];
        continue;
      }
    }
    // Two teams chosen at the same time: the later one is the save file's team.
    if (local['kind'] == 'team' && key == 'currentSince' && a[key] is String && b[key] is String) {
      merged[key] = DateTime.parse(b[key]).isAfter(DateTime.parse(a[key])) ? b[key] : a[key];
      continue;
    }
    if (key == 'timerStartedAtMS' || _fieldEqual(a, b, key)) continue;
    final Map left = fields[key] ?? (fields.isEmpty ? local['version'] : {});
    final Map right = otherFields[key] ?? (otherFields.isEmpty ? other['version'] : {});
    final differ = !sameVector(left, right);
    if (differ && covers(left, right)) continue;
    if (differ && covers(right, left)) {
      merged[key] = b[key];
      if (key == 'elapsedSeconds') {
        if (b['timerStartedAtMS'] == null) {
          merged.remove('timerStartedAtMS');
        } else {
          merged['timerStartedAtMS'] = b['timerStartedAtMS'];
        }
      }
      continue;
    }
    if (local['kind'] != 'hunt' ||
        !covers(local['version'], otherDecreases[key] ?? {}) ||
        !covers(other['version'], decreases[key] ?? {})) {
      return null;
    }
    switch (key) {
      case 'oddsSoFar':
        if (b[key] != null && b['encounters'] > a['encounters']) merged[key] = b[key];
      case 'encounters' || 'chain':
        final x = _int(a[key]), y = _int(b[key]);
        if (x == null || y == null) return null;
        merged[key] = x > y ? x : y;
      case 'lastEncounterAt':
        final x = a[key], y = b[key];
        if (x is! String || y is! String) return null;
        merged[key] = x.compareTo(y) >= 0 ? x : y;
      case 'slots':
        final x = a[key], y = b[key];
        if (x is! List || y is! List || x.length != y.length) return null;
        final out = [];
        for (int i = 0; i < x.length; i++) {
          final p = Json.of(x[i]), q = Json.of(y[i]);
          final count = [_int(p['count']) ?? 0, _int(q['count']) ?? 0].reduce((m, n) => m > n ? m : n);
          p['count'] = count;
          q['count'] = count;
          if (!same(p, q)) return null;
          out.add(p);
        }
        merged[key] = out;
      default:
        return null;
    }
  }
  if (merged['timerStartedAtMS'] != null && (merged['completedAt'] != null || merged['onHoldSince'] != null)) {
    return null;
  }
  result['payload'] = merged;
  return canonical(result);
}

class Ledger {
  Ledger(this.store, this.id);
  final AppStore store;
  final String id;
  Json get meta => store.sync['versions'] ??= <String, dynamic>{};
  Json get conflicts => store.sync['conflicts'] ??= <String, dynamic>{};
  final current = <String, Json>{};
  Json bump(Map v) => {...v, id: (v[id] ?? 0) + 1};

  /// The items this device has now, as sync payloads.
  Map<String, Json> _scan() {
    final all = <String, Json>{};
    void collect(String kind, Json p) {
      final item = {'kind': kind, 'id': p['id'], 'payload': p};
      all[keyOf(item)] = item;
    }

    for (final h in store.hunts) {
      collect('hunt', h.toJson(store: true));
    }
    for (final r in store.records) {
      collect('record', r.toJson());
    }
    for (final e in store.data.items.entries) {
      for (final row in e.value) {
        collect(e.key, Json.of(row));
      }
    }
    for (final p in store.plans) {
      collect('plan', p.toJson());
    }
    for (final f in store.savedFilters) {
      collect('filter', f.toJson());
    }
    final known = {
      for (final k in meta.keys)
        if (k.startsWith('preference:')) k.substring('preference:'.length),
    };
    final last = store.lastGameRaw;
    if (last != null && Game.fromRaw(last) != null) collect('preference', preference('lastGame', last));
    final sets = {'charmGames': store.charmGames, 'randomShinyExcludedGames': store.randomShinyExcludedGames};
    for (final key in preferenceSets) {
      for (final g in Game.values) {
        final on = sets[key]!.contains(g.raw);
        final p = preference('$key/${g.raw}', on ? '1' : '0');
        if (on || known.contains(p['id'])) collect('preference', p);
      }
    }
    return all;
  }

  bool refresh() {
    final all = _scan();
    for (final key in meta.keys) {
      all.putIfAbsent(key, () => {'kind': key.split(':').first, 'id': key.split(':').last});
    }
    bool changed = false;
    for (final e in all.entries) {
      final item = e.value;
      final Json? old = meta[e.key];
      final hash = digest(item['payload']);
      item['version'] = old?['version'] ?? <String, dynamic>{};
      item['fields'] = Json.of(old?['fields'] ?? {});
      item['decreases'] = Json.of(old?['decreases'] ?? {});
      if (old?['hash'] != hash) {
        item['version'] = bump(item['version']);
        stamp(item, old?['previous']);
      } else if (old?['fields'] == null) {
        // Upgrade from protocol 1: seed the field stamps without a new version.
        stamp(item, null, all: true);
      } else {
        continue;
      }
      changed = true;
      _remember(e.key, item);
    }
    current
      ..clear()
      ..addAll(all);
    return changed;
  }

  void _remember(String k, Json item) => meta[k] = {
    'hash': digest(item['payload']),
    'version': item['version'],
    'fields': item['fields'],
    'decreases': item['decreases'],
    'previous': item['payload'] == null ? null : Json.of(item['payload']),
  };

  Json summary(bool deleted) => {
    for (final e in current.entries)
      if ((e.value['payload'] == null) == deleted) e.key: e.value['version'],
  };

  /// Parses the payload into the app's own model and back, so equal data compares equal.
  Json canonical(Json item) {
    final Json? p = item['payload'];
    if (p == null) return item;
    final Json payload = switch (item['kind']) {
      'hunt' => Hunt.fromJson(p).toJson(store: true),
      'record' => CaughtRecord.fromJson(p).toJson(),
      'profile' || 'wish' || 'bingo' || 'team' => canonicalItem(item['kind'], p),
      'plan' => RoutePlan.fromJson(p).toJson(),
      'filter' => SavedFilter.fromJson(p).toJson(),
      'preference' => preference(p['key'], p['value']),
      _ => throw const FormatException(),
    };
    return {...item, 'payload': payload};
  }

  void apply(Json item) {
    final k = keyOf(item);
    final p = item['payload'] as Json?;
    if (p != null) {
      final Map? oldPayload = current[k]?['payload'];
      final keep = switch (item['kind']) {
        'profile' => ['goal', 'machines', 'newOnly', 'trainer', 'asRegion', 'cover', 'run'],
        'wish' => ['ball', 'lists'],
        'record' => ['event', 'form', 'spots', 'collector', 'evolvesTo', 'oddsSoFar'],
        'plan' => ['profileIDs'],
        _ => const <String>[],
      };
      if (item['kind'] == 'record') {
        final cleared = {...?oldPayload?['cleared'] as List?, ...?p['cleared'] as List?};
        for (final key in battleKeys) {
          if (p[key] != null) {
            cleared.remove(key);
          } else if (!cleared.contains(key) && oldPayload?[key] != null) {
            p[key] = oldPayload![key];
          }
        }
        if (cleared.isNotEmpty) {
          p['cleared'] = cleared.toList()..sort();
        } else {
          p.remove('cleared');
        }
      }
      for (final field in keep) {
        if (!p.containsKey(field) && oldPayload?[field] != null) p[field] = oldPayload![field];
      }
      if (item['kind'] == 'profile' && p['newOnly'] == null) {
        final flag = store.data.profiles.where((v) => v['id'] == item['id']).firstOrNull?['newOnly'];
        if (flag != null) p['newOnly'] = flag;
      }
      if (item['kind'] == 'hunt' && p['oddsSoFar'] == null) {
        final old = store.hunts.where((v) => v.id == item['id']).firstOrNull;
        if (old != null &&
            (p['game'] != old.gameRaw || p['method'] != old.methodRaw || !same(p['settings'], old.settings.toJson()))) {
          old.settle();
        }
        if (old?.extra['oddsSoFar'] != null && old!.phaseStartEncounters == p['phaseStartEncounters']) {
          p['oddsSoFar'] = old.extra['oddsSoFar'];
        }
      }
    }
    void replace<T>(List<T> list, T Function(Json) parse, String Function(T) uuid) {
      final next = p == null ? null : parse(p);
      final i = list.indexWhere((v) => uuid(v) == item['id']);
      if (next == null) {
        if (i >= 0) list.removeAt(i);
      } else if (i >= 0) {
        list[i] = next;
      } else {
        list.add(next);
      }
    }

    switch (item['kind']) {
      case 'hunt':
        replace(store.hunts, Hunt.fromJson, (v) => v.id);
      case 'record':
        replace(store.records, CaughtRecord.fromJson, (v) => v.id);
      case 'profile':
      case 'wish':
      case 'bingo':
      case 'team':
        replace<Json>(store.data.items[item['kind']]!, (v) => v, (v) => v['id']);
      case 'plan':
        replace(store.plans, RoutePlan.fromJson, (v) => v.id);
      case 'filter':
        final list = store.savedFilters;
        replace(list, SavedFilter.fromJson, (v) => v.id);
        store.savedFilters = list;
      case 'preference':
        if (p == null) throw const FormatException();
        final String key = p['key'], value = p['value'];
        if (key == 'lastGame') {
          store.lastGame = Game.fromRaw(value)!;
        } else {
          final parts = key.split('/');
          final games = parts[0] == 'charmGames' ? store.charmGames : store.randomShinyExcludedGames;
          if (value == '1') {
            games.add(parts[1]);
          } else {
            games.remove(parts[1]);
          }
          if (parts[0] == 'charmGames') {
            store.charmGames = games;
          } else {
            store.randomShinyExcludedGames = games;
          }
        }
      default:
        throw const FormatException();
    }
    final stored = {'fields': <String, dynamic>{}, 'decreases': <String, dynamic>{}, ...item};
    _remember(k, stored);
    current[k] = stored;
    if (covers(item['version'], conflicts[k]?['version'] ?? {})) {
      conflicts.remove(k);
    }
  }

  static final _uuid = RegExp(r'^[A-F0-9]{8}-(?:[A-F0-9]{4}-){3}[A-F0-9]{12}$');
  static bool _validVector(Object? v) =>
      v is Map &&
      v.entries.every(
        (e) =>
            e.key is String && _uuid.hasMatch(e.key) && e.value is int && e.value > 0 && e.value < 0x7fffffffffffffff,
      );

  void validate(Json x) {
    final Map? version = x['version'];
    final Json? p = x['payload'];
    final ok =
        const {'hunt', 'record', 'plan', 'profile', 'wish', 'bingo', 'team', 'filter', 'preference'}.contains(x['kind']) &&
        x['id'] is String &&
        _uuid.hasMatch(x['id']) &&
        _validVector(version) &&
        version!.isNotEmpty &&
        [
          ...(x['fields'] as Map? ?? {}).values,
          ...(x['decreases'] as Map? ?? {}).values,
        ].every((s) => _validVector(s) && covers(version, s)) &&
        (p == null || p['id'] == x['id']) &&
        (p == null || !sections.containsKey(x['kind']) || validItem(x['kind'], p)) &&
        (p == null || x['kind'] != 'preference' || validPreference(p)) &&
        (x['kind'] != 'preference' || p != null) &&
        (p == null ||
            x['kind'] != 'hunt' ||
            p['timerStartedAtMS'] == null ||
            (p['completedAt'] == null && p['onHoldSince'] == null));
    if (!ok) throw const FormatException();
  }

  void receive(Json raw) {
    validate(raw);
    final x = canonical({
      ...raw,
      'fields': raw['fields'] ?? <String, dynamic>{},
      'decreases': raw['decreases'] ?? <String, dynamic>{},
    });
    final k = keyOf(x);
    final local = current[k];
    final Map a = local?['version'] ?? {};
    final Map b = x['version'];
    if (covers(a, b)) return;
    if (local == null || covers(b, a)) {
      apply(x);
      return;
    }
    final merged = joinItems(local, x, canonical);
    if (merged != null) {
      apply(merged);
    } else if (!covers(conflicts[k]?['version'] ?? {}, b)) {
      conflicts[k] = x;
    }
  }

  Future<void> resolve(String k, String choice) async {
    refresh();
    final Json other = conflicts[k], mine = current[k]!;
    if (choice == 'Both' &&
        (other['kind'] == 'hunt' || other['kind'] == 'record') &&
        other['payload'] != null &&
        mine['payload'] != null) {
      final uuid = newUUID();
      final copy = <String, dynamic>{
        'kind': other['kind'],
        'id': uuid,
        'payload': <String, dynamic>{...other['payload'], 'id': uuid},
        'version': bump({}),
        'fields': <String, dynamic>{},
        'decreases': <String, dynamic>{},
      };
      stamp(copy, null);
      apply(copy);
    }
    final local = <String, dynamic>{
      ...mine,
      if (choice == 'Other') 'payload': other['payload'],
      'version': bump(join(mine['version'], other['version'])),
      'fields': joinStamps(mine['fields'], other['fields']),
      'decreases': joinStamps(mine['decreases'], other['decreases']),
    };
    stamp(local, mine['payload'], all: true);
    apply(local);
    conflicts.remove(k);
    await store.save();
  }
}
