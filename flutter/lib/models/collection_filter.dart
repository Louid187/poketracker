// Port of apple/PokeTracker/Features/Collection/CollectionFilter.swift (the model and matching).
import 'caught_record.dart';
import 'catalog.dart';
import 'pokedex.dart';

enum CollectionMode {
  shiny('Shiny'),
  normal('Normal');

  const CollectionMode(this.displayName);
  final String displayName;
  bool get isShiny => this == shiny;
}

enum FilterStatus {
  all('All'),
  caught('Caught'),
  missing('Missing'),
  needsEvolution('Needs Evolution'),
  evolved('Evolved');

  const FilterStatus(this.displayName);
  final String displayName;
}

enum FoundBy {
  any('Any'),
  hunt('Hunt'),
  chance(CaughtRecord.chanceName);

  const FoundBy(this.displayName);
  final String displayName;
}

enum FilterFlag {
  phase('Phase'),
  shinyCharm('Shiny Charm'),
  nickname('Has Nickname'),
  noDate('No Date'),
  noDuration('No Duration');

  const FilterFlag(this.displayName);
  final String displayName;

  bool matches(CaughtRecord r) => switch (this) {
    phase => r.isPhase,
    shinyCharm => r.shinyCharm,
    nickname => r.nickname.isNotEmpty,
    noDate => r.dateUnknown,
    noDuration => r.durationUnknown,
  };
}

class CollectionFilter {
  CollectionFilter();
  final advanced = <String, dynamic>{};
  static const keys = [
    'eggGroups',
    'profiles',
    'natures',
    'abilities',
    'heldItems',
    'moves',
    'minLevel',
    'maxLevel',
    'perfectIVs',
    'minMinutes',
    'maxMinutes',
    'hasNotes',
    'marks',
    'ribbons',
    'teraTypes',
    'sizes',
    'isAlpha',
    'isEvent',
  ];
  bool matchesAdvanced(CaughtRecord r) {
    final a = advanced, d = r.extra, c = d['collector'] ?? {};
    if (a['isEvent'] == true && (d['event'] ?? '') == '') return false;
    if (a['hasNotes'] == true && r.notes.trim().isEmpty || a['isAlpha'] == true && c['alpha'] != true) return false;
    for (final (key, value) in [
      ('profiles', d['profileID']),
      ('natures', d['nature']),
      ('abilities', d['ability']),
      ('heldItems', d['heldItem']),
      ('moves', d['moves']),
      ('marks', c['marks']),
      ('ribbons', c['ribbons']),
      ('teraTypes', c['teraType']),
      ('sizes', c['size']),
    ]) {
      final List? options = a[key];
      if (options == null) continue;
      final List values = value is List ? value : [?value];
      if (values.isEmpty ? !options.contains('none') : !values.any((x) => options.contains(x.toString()))) return false;
    }
    for (final (suffix, v) in [
      ('Level', d['level']),
      ('Minutes', r.knownDuration == null ? null : r.knownDuration! / 60),
    ]) {
      if (a['min$suffix'] != null && (v == null || v < a['min$suffix']) ||
          a['max$suffix'] != null && (v == null || v > a['max$suffix'])) {
        return false;
      }
    }
    if (a['perfectIVs'] != null &&
        (d['ivs'] as List? ?? []).where((n) => n == (r.game.generation <= 2 ? 15 : 31)).length < a['perfectIVs']) {
      return false;
    }
    return true;
  }

  /// Method value for shinies without a method.
  static const noMethod = 'none';

  FilterStatus status = FilterStatus.all;
  Set<int> generations = {};
  bool includeForms = true;
  Set<String> types = {};
  Set<String> caughtIn = {};
  Set<String> currentlyIn = {};
  FoundBy foundBy = FoundBy.any;
  Set<String> balls = {};
  Set<String> genders = {};
  Set<String> tags = {};
  Set<String> methods = {};
  Set<FilterFlag> flags = {};
  DateTime? dateFrom;
  DateTime? dateTo;
  int? minEncounters;
  int? maxEncounters;

  CollectionFilter copy() => CollectionFilter.fromJson(toJson());

  bool get hasRecordFilters =>
      advanced.keys.any((k) => k != "eggGroups") ||
      caughtIn.isNotEmpty ||
      currentlyIn.isNotEmpty ||
      foundBy != FoundBy.any ||
      balls.isNotEmpty ||
      genders.isNotEmpty ||
      tags.isNotEmpty ||
      methods.isNotEmpty ||
      flags.isNotEmpty ||
      dateFrom != null ||
      dateTo != null ||
      minEncounters != null ||
      maxEncounters != null;

  /// How many sections are set (for the filter button).
  int get activeCount =>
      advanced.length +
      [
        status != FilterStatus.all,
        generations.isNotEmpty,
        !includeForms,
        types.isNotEmpty,
        caughtIn.isNotEmpty,
        currentlyIn.isNotEmpty,
        foundBy != FoundBy.any,
        balls.isNotEmpty,
        genders.isNotEmpty,
        tags.isNotEmpty,
        methods.isNotEmpty,
        flags.isNotEmpty,
        dateFrom != null || dateTo != null,
        minEncounters != null || maxEncounters != null,
      ].where((x) => x).length;

  bool get isEmpty => activeCount == 0;

  bool matchesEntry(PokemonEntry e) {
    if (advanced['eggGroups'] case final List groups) {
      if (!(facts['pokemon']?['${e.id}']?['e'] as List? ?? []).any(groups.contains)) return false;
    }
    if (generations.isNotEmpty && !generations.contains(e.generation)) return false;
    if (!includeForms && e.form != null) return false;
    if (types.isNotEmpty && !e.types.any(types.contains)) return false;
    return true;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  bool matchesRecord(CaughtRecord r) {
    if (advanced.isNotEmpty && !matchesAdvanced(r)) return false;
    if (balls.isNotEmpty && !balls.contains(r.extra['ball'] ?? 'none')) return false;
    if (genders.isNotEmpty && !genders.contains(effectiveGender(r) ?? 'none')) return false;
    final labels = r.extra['tags'] as List? ?? [];
    if (tags.isNotEmpty &&
        !(labels.isEmpty
            ? tags.contains('none')
            : labels.any((label) => tags.any((tag) => tag.toLowerCase() == label.toString().toLowerCase())))) {
      return false;
    }
    if (caughtIn.isNotEmpty && !caughtIn.contains(r.gameRaw)) return false;
    if (currentlyIn.isNotEmpty && !currentlyIn.contains(r.location.raw)) return false;
    if (r.isShiny) {
      switch (foundBy) {
        case FoundBy.any:
          break;
        case FoundBy.hunt:
          if (r.isChance) return false;
        case FoundBy.chance:
          if (!r.isChance) return false;
      }
      if (methods.isNotEmpty && !methods.contains(r.methodRaw ?? noMethod)) return false;
    }
    if (!flags.every((f) => f.matches(r))) return false;
    if (dateFrom != null || dateTo != null) {
      if (r.dateUnknown) return false;
      final day = _day(r.date);
      if (dateFrom != null && day.isBefore(_day(dateFrom!))) return false;
      if (dateTo != null && day.isAfter(_day(dateTo!))) return false;
    }
    if (minEncounters != null && r.encounters < minEncounters!) return false;
    if (maxEncounters != null && r.encounters > maxEncounters!) return false;
    return true;
  }

  bool matchesProfile(PokemonEntry entry, List<CaughtRecord> owned, {required bool registered}) {
    if (status == FilterStatus.missing && registered) return false;
    final f = includeForms ? this : (copy()..includeForms = true);
    return f.entries([entry], {entry.id: owned}).isNotEmpty;
  }

  /// The Pokémon to show. [byPokemon] holds every record of the current collection by listed form.
  List<PokemonEntry> entries(List<PokemonEntry> candidates, Map<int, List<CaughtRecord>> byPokemon) {
    return candidates.where((e) {
      if (!matchesEntry(e)) return false;
      final all = byPokemon[e.id] ?? const <CaughtRecord>[];
      if (status == FilterStatus.missing) return all.isEmpty;
      final matched = hasRecordFilters ? all.where(matchesRecord).toList() : all;
      return switch (status) {
        FilterStatus.all => !hasRecordFilters || matched.isNotEmpty,
        FilterStatus.caught => matched.isNotEmpty,
        FilterStatus.needsEvolution => matched.any((r) => r.waiting),
        FilterStatus.evolved => matched.any((r) => r.evolvedToPokemonID != null),
        FilterStatus.missing => false,
      };
    }).toList();
  }

  /// Caught / total among Pokémon that match the Pokémon sections, counting caught ones by the record sections.
  (int have, int total) progress(List<PokemonEntry> dex, Map<int, List<CaughtRecord>> byPokemon) {
    final pool = dex.where(matchesEntry).toList();
    final have = pool.where((e) {
      final recs = byPokemon[e.id] ?? const <CaughtRecord>[];
      return hasRecordFilters ? recs.any(matchesRecord) : recs.isNotEmpty;
    }).length;
    return (have, pool.length);
  }

  // Missing keys fall back to defaults, so saved filters survive new sections.
  factory CollectionFilter.fromJson(Map<String, dynamic> j) {
    T byName<T extends Enum>(List<T> values, Object? raw, T fallback) =>
        values.where((v) => v.name == raw).firstOrNull ?? fallback;
    DateTime? date(Object? s) => s == null ? null : parseDate(s as String);
    return CollectionFilter()
      ..advanced.addAll({
        for (final k in keys)
          if (j[k] != null) k: j[k],
      })
      ..status = byName(FilterStatus.values, j['status'], FilterStatus.all)
      ..generations = {for (final g in j['generations'] as List? ?? const []) (g as num).toInt()}
      ..includeForms = j['includeForms'] as bool? ?? true
      ..types = {for (final t in j['types'] as List? ?? const []) t as String}
      ..caughtIn = {for (final t in j['caughtIn'] as List? ?? const []) t as String}
      ..currentlyIn = {for (final t in j['currentlyIn'] as List? ?? const []) t as String}
      ..foundBy = byName(FoundBy.values, j['foundBy'], FoundBy.any)
      ..balls = {for (final v in j['balls'] ?? []) v as String}
      ..genders = {for (final v in j['genders'] ?? []) v as String}
      ..tags = {for (final v in j['tags'] ?? []) v as String}
      ..methods = {for (final t in j['methods'] as List? ?? const []) t as String}
      ..flags = {
        for (final f in j['flags'] as List? ?? const []) ?FilterFlag.values.where((v) => v.name == f).firstOrNull,
      }
      ..dateFrom = date(j['dateFrom'])
      ..dateTo = date(j['dateTo'])
      ..minEncounters = (j['minEncounters'] as num?)?.toInt()
      ..maxEncounters = (j['maxEncounters'] as num?)?.toInt();
  }

  Map<String, dynamic> toJson() => {
    'status': status.name,
    'generations': generations.toList()..sort(),
    ...advanced,
    'includeForms': includeForms,
    'types': types.toList()..sort(),
    'caughtIn': caughtIn.toList()..sort(),
    'currentlyIn': currentlyIn.toList()..sort(),
    'foundBy': foundBy.name,
    if (balls.isNotEmpty) 'balls': balls.toList()..sort(),
    if (genders.isNotEmpty) 'genders': genders.toList()..sort(),
    if (tags.isNotEmpty) 'tags': tags.toList()..sort(),
    'methods': methods.toList()..sort(),
    'flags': [for (final f in flags) f.name]..sort(),
    if (dateFrom != null) 'dateFrom': formatDate(dateFrom!),
    if (dateTo != null) 'dateTo': formatDate(dateTo!),
    if (minEncounters != null) 'minEncounters': minEncounters,
    if (maxEncounters != null) 'maxEncounters': maxEncounters,
  };
}

/// A named filter the user saved.
class SavedFilter {
  SavedFilter({String? id, required this.name, required this.filter}) : id = id ?? newUUID();

  final String id;
  String name;
  CollectionFilter filter;

  factory SavedFilter.fromJson(Map<String, dynamic> j) => SavedFilter(
    id: j['id'] as String,
    name: j['name'] as String,
    filter: CollectionFilter.fromJson(j['filter'] as Map<String, dynamic>),
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'filter': filter.toJson()};
}
