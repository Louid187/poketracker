// Port of apple/PokeTracker/Models/CaughtRecord.swift. JSON = a backup's `shinies` item
// (shared/formats/README.md). Unknown keys are kept and written back unchanged.
import 'dart:math';

import 'game.dart';
import 'pokedex.dart';

const battleKeys = {'level', 'nature', 'ability', 'heldItem', 'moves', 'ivs', 'evs'};

/// A Pokémon in your collection: a shiny (from a hunt, a phase, or found at random) or a normal one.
class CaughtRecord {
  CaughtRecord({
    String? id,
    required this.pokemonID,
    this.isShiny = true,
    String? gameRaw,
    this.methodRaw,
    this.encounters = 0,
    this.totalHuntEncounters = 0,
    this.oddsLabel = '',
    DateTime? date,
    this.dateUnknown = false,
    this.elapsedSeconds = 0,
    this.durationUnknown = false,
    this.huntID,
    this.isPhase = false,
    this.phaseOfPokemonID,
    this.needsEvolution = false,
    this.shinyCharm = false,
    this.evolvedToPokemonID,
    this.currentlyInRaw,
    this.foundByChance = false,
    this.speciesEncounters = 0,
    this.nickname = '',
    this.notes = '',
    Map<String, dynamic>? extra,
  }) : id = id ?? newUUID(),
       gameRaw = gameRaw ?? Game.scarlet.raw,
       date = date ?? DateTime.now(),
       extra = extra ?? {};

  String id;
  int pokemonID;
  bool isShiny;
  String gameRaw;

  /// The hunt method, or null for a random shiny / a normal catch.
  String? methodRaw;

  /// Encounters for this shiny (since the previous phase, for hunts).
  int encounters;

  /// The hunt's whole encounter count when this shiny was found.
  int totalHuntEncounters;
  String oddsLabel;
  DateTime date;

  /// The catch date isn't known; `date` is then only used for sorting.
  bool dateUnknown;
  double elapsedSeconds;

  /// The hunt time isn't known: left out of time stats.
  bool durationUnknown;
  String? huntID;
  bool isPhase;
  int? phaseOfPokemonID;

  /// Reminder: this one still needs to be evolved.
  bool needsEvolution;
  bool shinyCharm;

  /// The Pokémon this one has evolved into since it was caught. `pokemonID` stays the caught form.
  int? evolvedToPokemonID;

  /// Where it is now, if not in the game it was caught in: a game's raw value or "home".
  String? currentlyInRaw;

  /// Found by chance rather than in a hunt (method optional).
  bool foundByChance;

  /// Area Hunt: encounters with this Pokémon itself in the hunt.
  int speciesEncounters;
  String nickname;
  String notes;

  /// Keys this app doesn't know (from a newer iOS version), kept for round trips.
  final Map<String, dynamic> extra;

  static const chanceName = 'Chance';

  Game get game => Game.fromRaw(gameRaw) ?? Game.scarlet;
  set game(Game g) {
    if (gameRaw != g.raw) extra.remove('profileID');
    gameRaw = g.raw;
  }

  HuntMethod? get method => HuntMethod.fromRaw(methodRaw);

  /// "Masuda Method", "Overworld (Chance)", "Chance", or null for normal catches.
  String? get methodName {
    if (!isShiny) return null;
    final m = method;
    if (isChance) return m == null ? chanceName : '${m.nameIn(game)} ($chanceName)';
    return m?.nameIn(game) ?? chanceName;
  }

  String get pokemonName => Pokedex.shared.name(pokemonID);

  /// A shiny found by chance, not in a hunt. Shinies added by hand without a method count as chance too.
  bool get isChance => isShiny && huntID == null && (foundByChance || method == null);

  /// Hunt time that counts for stats, or null if unknown / not recorded / found by chance.
  double? get knownDuration => durationUnknown || isChance || elapsedSeconds <= 0 ? null : elapsedSeconds;

  /// Where it is now, or null when it's still in the game it was caught in.
  Location? get currentlyIn => Location.fromRaw(currentlyInRaw);
  set currentlyIn(Location? l) => currentlyInRaw = (l == null || l == Location.game(game)) ? null : l.raw;

  /// Where it is now (the caught game unless moved).
  Location get location => currentlyIn ?? Location.game(game);

  /// "Scarlet" or "Scarlet → Pokémon HOME".
  String get gameLabel {
    final moved = currentlyIn;
    return moved == null ? game.displayName : '${game.displayName} → ${moved.displayName}';
  }

  /// Where it's listed in the collection: the evolved form if set, otherwise the caught form.
  int get currentPokemonID => evolvedToPokemonID ?? pokemonID;

  String get displayName => nickname.isEmpty ? pokemonName : nickname;

  static const _known = {
    'id',
    'pokemonID',
    'game',
    'method',
    'encounters',
    'totalHuntEncounters',
    'oddsLabel',
    'date',
    'elapsedSeconds',
    'huntID',
    'isPhase',
    'nickname',
    'notes',
    'isShiny',
    'needsEvolution',
    'dateUnknown',
    'durationUnknown',
    'phaseOfPokemonID',
    'shinyCharm',
    'evolvedToPokemonID',
    'currentlyIn',
    'foundByChance',
    'speciesEncounters',
  };

  /// Reads a backup item. Missing optional fields get the same defaults as iOS `Backup.restore`.
  factory CaughtRecord.fromJson(Map<String, dynamic> j) {
    final isShiny = j['isShiny'] as bool? ?? true;
    final huntID = (j['huntID'] as String?)?.toUpperCase();
    final methodRaw = j['method'] as String?;
    return CaughtRecord(
      id: (j['id'] as String).toUpperCase(),
      pokemonID: (j['pokemonID'] as num).toInt(),
      isShiny: isShiny,
      gameRaw: j['game'] as String,
      methodRaw: methodRaw,
      encounters: (j['encounters'] as num? ?? 0).toInt(),
      totalHuntEncounters: (j['totalHuntEncounters'] as num? ?? 0).toInt(),
      oddsLabel: j['oddsLabel'] as String? ?? '',
      date: parseDate(j['date'] as String),
      elapsedSeconds: (j['elapsedSeconds'] as num? ?? 0).toDouble(),
      huntID: huntID,
      isPhase: j['isPhase'] as bool? ?? false,
      nickname: j['nickname'] as String? ?? '',
      notes: j['notes'] as String? ?? '',
      needsEvolution: j['needsEvolution'] as bool? ?? false,
      dateUnknown: j['dateUnknown'] as bool? ?? false,
      durationUnknown: j['durationUnknown'] as bool? ?? false,
      phaseOfPokemonID: (j['phaseOfPokemonID'] as num?)?.toInt(),
      shinyCharm: j['shinyCharm'] as bool? ?? false,
      evolvedToPokemonID: (j['evolvedToPokemonID'] as num?)?.toInt(),
      currentlyInRaw: j['currentlyIn'] as String?,
      foundByChance:
          j['foundByChance'] as bool? ?? (isShiny && huntID == null && HuntMethod.fromRaw(methodRaw) == null),
      speciesEncounters: (j['speciesEncounters'] as num? ?? 0).toInt(),
      extra: {
        for (final e in j.entries)
          if (!_known.contains(e.key) && e.key != 'tags') e.key: e.value,
        if (j['tags'] is List && cleanTags(j['tags']).isNotEmpty) 'tags': cleanTags(j['tags']),
      },
    );
  }

  /// Writes a backup item, the way iOS does (nil optionals left out).
  Map<String, dynamic> toJson() => {
    ...extra,
    'id': id,
    'pokemonID': pokemonID,
    'game': gameRaw,
    if (methodRaw != null) 'method': methodRaw,
    'encounters': encounters,
    'totalHuntEncounters': totalHuntEncounters,
    'oddsLabel': oddsLabel,
    'date': formatDate(date),
    'elapsedSeconds': elapsedSeconds,
    if (huntID != null) 'huntID': huntID,
    'isPhase': isPhase,
    'nickname': nickname,
    'notes': notes,
    'isShiny': isShiny,
    'needsEvolution': needsEvolution,
    'dateUnknown': dateUnknown,
    'durationUnknown': durationUnknown,
    if (phaseOfPokemonID != null) 'phaseOfPokemonID': phaseOfPokemonID,
    'shinyCharm': shinyCharm,
    if (evolvedToPokemonID != null) 'evolvedToPokemonID': evolvedToPokemonID,
    if (currentlyInRaw != null) 'currentlyIn': currentlyInRaw,
    'foundByChance': foundByChance,
    'speciesEncounters': speciesEncounters,
  };
}

/// ISO 8601 as Swift's `.iso8601` strategy reads it: UTC, whole seconds, "Z".
String formatDate(DateTime d) {
  final s = d.toUtc().toIso8601String(); // 2026-12-20T10:15:30.123Z
  final dot = s.indexOf('.');
  return dot < 0 ? s : '${s.substring(0, dot)}Z';
}

DateTime parseDate(String s) => DateTime.parse(s).toLocal();

final _random = Random.secure();

/// A random (v4) UUID in the uppercase form Swift's `UUID` writes.
String newUUID() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

List<String> cleanTags(Iterable values) {
  final seen = <String>{};
  return [
    for (final v in values.map((v) => v.toString().trim()))
      if (v.isNotEmpty && seen.add(v.toLowerCase())) v,
  ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}
