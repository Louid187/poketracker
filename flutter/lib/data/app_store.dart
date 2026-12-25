import 'dart:math' as math;
// The app's data: records, hunts and plans in the backup format (data.json), plus settings
// (settings.json, the iOS app's UserDefaults/AppStorage values), in the app support folder.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/backup.dart';
import '../models/caught_record.dart';
import '../models/collection_filter.dart';
import '../models/game.dart';
import '../models/hunt.dart';
import '../models/route_plan.dart';

String dayKey(DateTime date) => date.toLocal().toIso8601String().substring(0, 10);

class AppStore extends ChangeNotifier {
  bool testing = false, quiet = false, closed = false;
  Map<String, Payload> previous = {};
  List<Payload> trash = [];
  Payload? deleted;
  Map<String, Payload> snapshot() {
    final out = <String, Payload>{};
    void keep(String kind, Payload v) {
      out[v['id']] = {'kind': kind, 'item': v};
    }

    for (final r in records) {
      keep('record', r.toJson());
    }
    for (final h in hunts) {
      keep('hunt', h.toJson());
    }
    for (final p in plans) {
      keep('plan', p.toJson());
    }
    for (final e in data.items.entries) {
      for (final v in e.value) {
        keep(e.key, Map.of(v));
      }
    }
    return out;
  }

  void prune() {
    trash.removeWhere((v) => DateTime.now().difference(DateTime.parse(v['deleted'])).inDays >= 30);
  }

  Future<void> undo(Payload v) async {
    final Payload row = v['item'];
    if (!snapshot().containsKey(row['id'])) {
      final links = v['links'] as Map?;
      if (links != null) {
        // Deleting a save file unlinked these.
        for (final (id, extra) in [for (final h in hunts) (h.id, h.extra), for (final r in records) (r.id, r.extra)]) {
          if ((links['own'] as List).contains(id) && extra['profileID'] == null) extra['profileID'] = row['id'];
        }
        for (final t in data.teams) {
          final since = links['teams'][t['id']];
          if (since == null || t['profile'] != null) continue;
          t['profile'] = row['id'];
          if (since != '') t['currentSince'] = since;
        }
      }
      if (v['kind'] == 'team' && !data.profiles.any((p) => p['id'] == row['profile'])) {
        row
          ..remove('profile')
          ..remove('currentSince');
      }
      switch (v['kind']) {
        case 'record':
          records.add(CaughtRecord.fromJson(row));
        case 'hunt':
          hunts.add(Hunt.fromJson(row));
        case 'plan':
          plans.add(RoutePlan.fromJson(row));
        default:
          data.items[v['kind']]!.add(row);
      }
    }
    trash.remove(v);
    await save();
  }

  void logRun(Hunt h, DateTime start, DateTime stop, List<Payload> rows) {
    var t = start.toLocal();
    while (t.isBefore(stop)) {
      final next = DateTime(t.year, t.month, t.day + 1);
      final end = next.isBefore(stop) ? next : stop;
      final row = day(h, t, rows);
      row['seconds'] += end.difference(t).inMilliseconds / 1000;
      t = end;
    }
  }

  Payload day(Hunt h, DateTime t, List<Payload> rows) {
    final key = dayKey(t);
    final old = rows.where((v) => v['day'] == key && v['huntID'] == h.id).firstOrNull;
    if (old != null) return old;
    final v = <String, dynamic>{'day': key, 'huntID': h.id, 'pokemonID': h.pokemonID, 'encounters': 0, 'seconds': 0.0};
    rows.add(v);
    return v;
  }

  List<Payload> get liveDays {
    final list = [for (final v in data.days) Payload.of(v)];
    for (final h in hunts) {
      if (h.isTimerRunning) logRun(h, h.timerStartedAt!, DateTime.now(), list);
    }
    return list;
  }

  void stopSandwich() {
    for (final h in hunts.where((h) => h.id == local('sandwichHunt') && h.settings.sparklingPower == 3)) {
      h.settle();
      h.settings.sparklingPower = int.tryParse(local('beforePower')) ?? 0;
    }
    _settings.remove('sandwichHunt');
    _settings.remove('sandwichEnd');
    _saveSettings();
    save();
  }

  int get remaining => ((int.tryParse(local('sandwichEnd')) ?? 0) - DateTime.now().millisecondsSinceEpoch) ~/ 1000;
  void expire() {
    if (local('sandwichEnd').isNotEmpty && remaining <= 0) stopSandwich();
  }

  AppStore(this.folder, {Backup? data, Map<String, dynamic>? settings})
    : data = data ?? Backup(),
      _settings = settings ?? {} {
    for (final plan in plans) {
      for (final k in plan.checked) {
        final match = RegExp(r'^e([0-9]+)\.(.+)$').firstMatch(k);
        if (match == null) continue;
        final r = records.where((r) => r.id == match[2]!.toUpperCase() && r.needsEvolution).firstOrNull;
        r?.extra.putIfAbsent('evolvesTo', () => int.parse(match[1]!));
      }
    }
    previous = snapshot();
  }

  /// Loads from [folder], creating nothing until the first save.
  static Future<AppStore> open(Directory folder) async {
    final dataFile = File('${folder.path}${Platform.pathSeparator}data.json');
    final settingsFile = File('${folder.path}${Platform.pathSeparator}settings.json');
    final raw = await dataFile.exists() ? jsonDecode(await dataFile.readAsString()) : null;
    final data = raw == null ? null : Backup.fromJson(raw);
    final settings = await settingsFile.exists()
        ? jsonDecode(await settingsFile.readAsString()) as Map<String, dynamic>
        : null;
    return AppStore(folder, data: data, settings: settings)
      ..tapHistory = Map<String, dynamic>.from(raw?['areaTaps'] ?? {})
      ..trash = List<Payload>.from(raw?['trash'] ?? [])
      ..prune()
      ..sync = raw?['sync'] ?? <String, dynamic>{};
  }

  final Directory folder;
  final Backup data;
  Map<String, dynamic> sync = {};
  bool get checks => _get('checkUpdates', true);
  set checks(bool v) => _set('checkUpdates', v);
  String get seen => _get('seen', '');
  Future<void> markSeen(String v) => _set('seen', v);
  Future<void> pending = Future.value();
  Future<void> write(String name, String text) {
    if (closed) return pending;
    final next = pending.then((_) => _writeAtomic(_file(name), text));
    pending = next.catchError((_) {});
    return next;
  }

  final Map<String, dynamic> _settings;

  List<CaughtRecord> get records => data.shinies;

  File _file(String name) => File('${folder.path}${Platform.pathSeparator}$name');

  /// Writes data.json (atomically) and notifies listeners.
  Future<void> save() async {
    if (closed) return;
    for (final h in hunts) {
      if (h.counted != 0) {
        final d = day(h, DateTime.now(), data.days);
        d['encounters'] = (d['encounters'] + h.counted).clamp(0, 1 << 52);
        h.counted = 0;
      }
      for (final r in h.runs) {
        logRun(h, r.$1, r.$2, data.days);
      }
      h.runs.clear();
    }
    final now = snapshot();
    for (final e in previous.entries) {
      if (!now.containsKey(e.key)) {
        deleted = {...e.value, 'deleted': DateTime.now().toUtc().toIso8601String()};
        trash.insert(0, deleted!);
      }
    }
    previous = now;
    prune();

    notifyListeners();
    await folder.create(recursive: true);
    data.exportedAt = DateTime.now();
    await write(
      'data.json',
      jsonEncode({
        ...data.toJson(store: true),
        if (tapHistory.isNotEmpty) 'areaTaps': tapHistory,
        if (trash.isNotEmpty) 'trash': trash,
        if (sync.isNotEmpty) 'sync': sync,
      }),
    );
  }

  Future<void> _saveSettings() async {
    notifyListeners();
    await folder.create(recursive: true);
    await write('settings.json', const JsonEncoder.withIndent('  ').convert(_settings));
  }

  static Future<void> _writeAtomic(File file, String text) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(file.path);
  }

  // MARK: Records

  Future<void> add(CaughtRecord r) async {
    data.shinies.add(r);
    await save();
  }

  Future<void> delete(CaughtRecord r) async {
    data.shinies.removeWhere((x) => x.id == r.id);
    await save();
  }

  /// Merges a backup; returns how many items were added.
  Future<int> restore(Backup incoming) async {
    quiet = true;
    final added = data.restore(incoming);
    await save();
    return added;
  }

  Map<String, dynamic> tapHistory = {};
  List areaTaps(Hunt h) {
    final row = tapHistory[h.id];
    return row?['phase'] == h.phaseStartEncounters ? List.of(row['taps']) : [];
  }

  void areaTap(Hunt h, int? id) {
    final taps = areaTaps(h);
    if (id == null) {
      if (taps.isEmpty) return;
      final tap = taps.removeLast();
      final slot = h.slots.where((v) => v.pokemonID == tap[0]).firstOrNull;
      if (slot != null) h.tap(tap[0], -(tap[1] as int));
    } else {
      taps.add([id, h.increment]);
      h.tap(id, h.increment);
    }
    final old = Map<String, dynamic>.from(tapHistory)..remove(h.id);
    tapHistory = {
      h.id: {'phase': h.phaseStartEncounters, 'taps': taps.skip(math.max(0, taps.length - 200)).toList()},
      ...Map.fromEntries(old.entries.take(9)),
    };
  }

  String get backupFolder => '${folder.path}/Backups';
  Future<void> dailyBackup(DateTime now) async {
    if (testing) return;
    final date = now.toLocal().toIso8601String().substring(0, 10);
    final file = File('$backupFolder/PokeTracker-$date.json');
    if (await file.exists()) return;
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(exportBackup(), flush: true);
    await temp.rename(file.path);
  }

  /// A backup of everything now.
  String exportBackup() =>
      Backup(days: data.days, items: data.items, hunts: data.hunts, shinies: data.shinies, plans: data.plans).encode();

  List<Hunt> get hunts => data.hunts;
  List<RoutePlan> get plans => data.plans;

  // MARK: Settings (iOS AppStorage keys)

  T _get<T>(String key, T fallback) => _settings[key] is T ? _settings[key] as T : fallback;

  Future<void> _set(String key, Object? value) async {
    if (value == null) {
      _settings.remove(key);
    } else {
      _settings[key] = value;
    }
    await _saveSettings();
  }

  String local(String key) => _get(key, '');
  void setLocal(String key, String value) => _set(key, value);
  Future<void> deleteProfile(String id) async {
    final links = {
      'own': [
        for (final h in hunts)
          if (h.extra['profileID'] == id) h.id,
        for (final r in records)
          if (r.extra['profileID'] == id) r.id,
      ],
      'teams': {
        for (final t in data.teams)
          if (t['profile'] == id) t['id']: t['currentSince'] ?? '',
      },
    };
    data.profiles.removeWhere((p) => p['id'] == id);
    for (final extra in [...hunts.map((h) => h.extra), ...records.map((r) => r.extra)]) {
      if (extra['profileID'] == id) extra.remove('profileID');
    }
    for (final t in data.teams.where((t) => t['profile'] == id)) {
      t
        ..remove('profile')
        ..remove('currentSince');
    }
    await save();
    if (deleted?['item']['id'] == id) deleted!['links'] = links;
    await save();
  }

  Game get lastGame => Game.fromRaw(_get<String>('lastGame', '')) ?? Game.scarlet;
  set lastGame(Game g) => _set('lastGame', g.raw);

  /// The stored raw value, if one was ever saved (sync shares it only then).
  String? get lastGameRaw => _settings['lastGame'] as String?;

  CollectionMode get collectionMode =>
      _get<String>('collectionMode', 'shiny') == 'normal' ? CollectionMode.normal : CollectionMode.shiny;
  set collectionMode(CollectionMode m) => _set('collectionMode', m.name);

  /// "grid" or "list".
  String get collectionLayout => _get<String>('collectionLayout', 'grid');
  set collectionLayout(String v) => _set('collectionLayout', v);

  /// Games where you have the Shiny Charm (New Hunt remembers it per game).
  Set<String> get charmGames => {
    for (final g in _get<String>('charmGames', '').split(','))
      if (g.isNotEmpty) g,
  };
  set charmGames(Set<String> games) => _set('charmGames', (games.toList()..sort()).join(','));

  /// Games whose chance finds count in Stats → By Method (stored as the excluded ones).
  Set<String> get randomShinyExcludedGames => {
    for (final g in _get<String>('randomShinyExcludedGames', '').split(','))
      if (g.isNotEmpty) g,
  };
  set randomShinyExcludedGames(Set<String> games) =>
      _set('randomShinyExcludedGames', (games.toList()..sort()).join(','));

  String get spriteStyle => _get<String>('spriteStyle', 'home');
  set spriteStyle(String v) => _set('spriteStyle', v);

  CollectionFilter filter(CollectionMode mode) {
    final raw = _settings['filter.${mode.name}'];
    return raw is Map<String, dynamic> ? CollectionFilter.fromJson(raw) : CollectionFilter();
  }

  void setFilter(CollectionMode mode, CollectionFilter f) => _set('filter.${mode.name}', f.isEmpty ? null : f.toJson());

  List<SavedFilter> get savedFilters => [
    for (final s in _settings['savedFilters'] as List? ?? const []) SavedFilter.fromJson(s as Map<String, dynamic>),
  ];
  set savedFilters(List<SavedFilter> list) => _set('savedFilters', [for (final s in list) s.toJson()]);
}
