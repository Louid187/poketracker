import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/caught_record.dart';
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
String digest(Object? data) =>
    sha256.convert(utf8.encode(jsonEncode(sortKeys(data)))).toString();
String keyOf(Json x) => "${x['kind']}:${x['id']}";

Json? counters(Json a, Json b) {
  final result = jsonDecode(jsonEncode(a)) as Json;
  Json strip(Json p) {
    final q = jsonDecode(jsonEncode(p)) as Json;
    for (final k in [
      'encounters',
      'chain',
      'elapsedSeconds',
      'lastShinyElapsed',
      'lastEncounterAt',
    ]) {
      q.remove(k);
    }
    for (final slot in q['slots'] ?? []) {
      slot.remove('count');
    }
    return q;
  }

  if (digest(strip(a)) != digest(strip(b))) return null;
  void higher(Map x, Map y, String k) {
    if (y[k] != null && (x[k] == null || y[k].compareTo(x[k]) > 0)) x[k] = y[k];
  }

  for (final k in [
    'encounters',
    'chain',
    'elapsedSeconds',
    'lastShinyElapsed',
    'lastEncounterAt',
  ]) {
    higher(result, b, k);
  }
  for (int i = 0; i < (result['slots']?.length ?? 0); i++) {
    higher(result['slots'][i], b['slots'][i], 'count');
  }
  return result;
}

class Ledger {
  Ledger(this.store, this.id);
  final AppStore store;
  final String id;
  Json get meta => store.sync['versions'] ??= <String, dynamic>{};
  Json get conflicts => store.sync['conflicts'] ??= <String, dynamic>{};
  final current = <String, Json>{};
  Json bump(Map v) => {...v, id: (v[id] ?? 0) + 1};
  bool refresh() {
    final all = <String, Json>{};
    void collect(String kind, Json p) {
      final item = {'kind': kind, 'id': p['id'], 'payload': p};
      all[keyOf(item)] = item;
    }

    for (final h in store.hunts) {
      collect('hunt', h.toJson());
    }
    for (final r in store.records) {
      collect('record', r.toJson());
    }
    for (final p in store.plans) {
      collect('plan', p.toJson());
    }
    for (final key in meta.keys) {
      all.putIfAbsent(
        key,
        () => {'kind': key.split(':').first, 'id': key.split(':').last},
      );
    }
    bool changed = false;
    for (final e in all.entries) {
      final old = meta[e.key];
      final hash = digest(e.value['payload']);
      final same = old?['hash'] == hash;
      e.value['version'] = same ? old['version'] : bump(old?['version'] ?? {});
      if (!same) {
        changed = true;
        meta[e.key] = {'hash': hash, 'version': e.value['version']};
      }
    }
    current
      ..clear()
      ..addAll(all);
    return changed;
  }

  Json summary(bool deleted) => {
    for (final e in current.entries)
      if ((e.value['payload'] == null) == deleted) e.key: e.value['version'],
  };
  void apply(Json item) {
    final k = keyOf(item);
    final p = item['payload'] as Json?;
    void replace<T>(
      List<T> list,
      T Function(Json) parse,
      String Function(T) uuid,
      Json Function(T) encode,
    ) {
      final next = p == null ? null : parse(p);
      final i = list.indexWhere((v) => uuid(v) == item['id']);
      if (next == null) {
        if (i >= 0) list.removeAt(i);
      } else {
        if (i >= 0) {
          list[i] = next;
        } else {
          list.add(next);
        }
        item['payload'] = encode(next);
      }
    }

    switch (item['kind']) {
      case 'hunt':
        replace(store.hunts, Hunt.fromJson, (v) => v.id, (v) => v.toJson());
      case 'record':
        replace(
          store.records,
          CaughtRecord.fromJson,
          (v) => v.id,
          (v) => v.toJson(),
        );
      case 'plan':
        replace(
          store.plans,
          RoutePlan.fromJson,
          (v) => v.id,
          (v) => v.toJson(),
        );
      default:
        throw const FormatException();
    }
    meta[k] = {'hash': digest(item['payload']), 'version': item['version']};
    current[k] = item;
    if (covers(item['version'], conflicts[k]?['version'] ?? {})) {
      conflicts.remove(k);
    }
  }

  void receive(Json x) {
    final k = keyOf(x);
    final local = current[k];
    final Map a = local?['version'] ?? {};
    final Map b = x['version'];
    final uuid = RegExp(r'^[A-F0-9]{8}-(?:[A-F0-9]{4}-){3}[A-F0-9]{12}$');
    if (!uuid.hasMatch(x['id']) ||
        b.isEmpty ||
        b.entries.any(
          (e) =>
              !uuid.hasMatch(e.key) ||
              e.value is! int ||
              e.value <= 0 ||
              e.value >= 0x7fffffffffffffff,
        ) ||
        x['payload'] != null && x['payload']['id'] != x['id']) {
      throw const FormatException();
    }
    if (covers(a, b)) return;
    if (covers(b, a)) {
      apply(x);
      return;
    }
    final p = local?['payload'], q = x['payload'];
    final merged = p != null && q != null && x['kind'] == 'hunt'
        ? counters(p, q)
        : null;
    if (merged != null || digest(p) == digest(q)) {
      apply({
        ...x,
        'version': join(a, b),
        'payload': ?merged,
      });
    } else if (!covers(conflicts[k]?['version'] ?? {}, b)) {
      conflicts[k] = x;
    }
  }

  Future<void> resolve(String k, String choice) async {
    refresh();
    final Json other = conflicts[k], mine = current[k]!;
    if (choice == 'Both' &&
        other['kind'] != 'plan' &&
        other['payload'] != null &&
        mine['payload'] != null) {
      final uuid = newUUID();
      apply({
        ...other,
        'id': uuid,
        'payload': <String, dynamic>{...other['payload'], 'id': uuid},
        'version': bump({}),
      });
    }
    final version = bump(join(mine['version'], other['version']));
    if (choice == 'Other') {
      apply({...other, 'version': version});
    } else {
      meta[k]['version'] = version;
      mine['version'] = version;
      conflicts.remove(k);
    }
    await store.save();
  }
}
