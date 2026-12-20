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

class AppStore extends ChangeNotifier {
  AppStore(this.folder, {Backup? data, Map<String, dynamic>? settings})
    : data = data ?? Backup(),
      _settings = settings ?? {};

  /// Loads from [folder], creating nothing until the first save.
  static Future<AppStore> open(Directory folder) async {
    final dataFile = File('${folder.path}${Platform.pathSeparator}data.json');
    final settingsFile = File('${folder.path}${Platform.pathSeparator}settings.json');
    final raw = await dataFile.exists() ? jsonDecode(await dataFile.readAsString()) : null;
    final data = raw == null ? null : Backup.fromJson(raw);
    final settings = await settingsFile.exists()
        ? jsonDecode(await settingsFile.readAsString()) as Map<String, dynamic>
        : null;
    return AppStore(folder, data: data, settings: settings)..sync = raw?['sync'] ?? <String, dynamic>{};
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
    final next = pending.then((_) => _writeAtomic(_file(name), text));
    pending = next.catchError((_) {});
    return next;
  }

  final Map<String, dynamic> _settings;

  List<CaughtRecord> get records => data.shinies;

  File _file(String name) => File('${folder.path}${Platform.pathSeparator}$name');

  /// Writes data.json (atomically) and notifies listeners.
  Future<void> save() async {
    notifyListeners();
    await folder.create(recursive: true);
    data.exportedAt = DateTime.now();
    await write('data.json', jsonEncode({...data.toJson(store: true), if (sync.isNotEmpty) 'sync': sync}));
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
    final added = data.restore(incoming);
    await save();
    return added;
  }

  /// A backup of everything now.
  String exportBackup() =>
      Backup(items: data.items, hunts: data.hunts, shinies: data.shinies, plans: data.plans).encode();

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
    data.profiles.removeWhere((p) => p['id'] == id);
    for (final extra in [...hunts.map((h) => h.extra), ...records.map((r) => r.extra)]) {
      if (extra['profileID'] == id) extra.remove('profileID');
    }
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
