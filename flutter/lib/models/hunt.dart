// Port of apple/PokeTracker/Models/Hunt.swift. JSON = a backup's `hunts` item
// (shared/formats/README.md); unknown keys are kept and written back unchanged.
import 'dart:math' as math;

import 'caught_record.dart';
import 'game.dart';
import 'odds.dart';
import 'pokedex.dart';

/// One Pokémon in an Area Hunt: whether it's a target, its encounter rate and how often you met it.
class AreaSlot {
  AreaSlot({
    required this.pokemonID,
    this.isTarget = false,
    this.rate,
    this.count = 0,
    this.found = false,
    this.priorSeconds = 0,
  });

  int pokemonID;
  bool isTarget;

  /// Encounter rate in percent, entered by hand; null = not known.
  double? rate;

  /// Encounters with this Pokémon.
  int count;

  /// A target already found as a shiny in this hunt.
  bool found;

  /// Time already spent on this Pokémon before the hunt was added (from another counter).
  double priorSeconds;

  AreaSlot copy() => AreaSlot.fromJson(toJson());

  // Missing keys fall back to defaults, so slots saved by older versions still load.
  factory AreaSlot.fromJson(Map<String, dynamic> j) => AreaSlot(
    pokemonID: (j['pokemonID'] as num).toInt(),
    isTarget: j['isTarget'] as bool? ?? false,
    rate: (j['rate'] as num?)?.toDouble(),
    count: (j['count'] as num? ?? 0).toInt(),
    found: j['found'] as bool? ?? false,
    priorSeconds: (j['priorSeconds'] as num? ?? 0).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'pokemonID': pokemonID,
    'isTarget': isTarget,
    if (rate != null) 'rate': rate,
    'count': count,
    'found': found,
    'priorSeconds': priorSeconds,
  };
}

/// A shiny hunt: one game, one method and a counter, for one target or for an area with several
/// Pokémon (`slots`), some of them targets.
class Hunt {
  Hunt({
    String? id,
    required this.pokemonID,
    required Game game,
    required HuntMethod method,
    HuntSettings? settings,
    DateTime? startedAt,
    Map<String, dynamic>? extra,
  }) : id = id ?? newUUID(),
       gameRaw = game.raw,
       methodRaw = method.raw,
       settings = settings ?? HuntSettings(),
       increment = method.defaultIncrement,
       startedAt = startedAt ?? DateTime.now(),
       extra = extra ?? {};

  String id;
  int pokemonID;
  String gameRaw;
  String methodRaw;
  HuntSettings settings;

  /// All encounters in this hunt, across phases.
  int encounters = 0;

  /// Encounters at the moment the last phase shiny was found.
  int phaseStartEncounters = 0;

  /// Chain / combo / battled / cleared count, for methods that use one.
  int chain = 0;
  int increment;
  DateTime startedAt;
  DateTime? lastEncounterAt;

  /// Time on the timer before the current run.
  double elapsedSeconds = 0;

  /// Set while the timer runs.
  DateTime? timerStartedAt;
  DateTime? completedAt;
  String notes = '';

  /// Set while the hunt is on hold (paused, listed greyed out at the bottom of Hunts).
  DateTime? onHoldSince;

  /// Timer value when the previous shiny of this hunt was found: each shiny gets the time since then.
  double lastShinyElapsed = 0;

  /// Area Hunt: the area's name (optional).
  String areaName = '';
  List<AreaSlot> _slots = [];

  /// Keys this app doesn't know (from a newer iOS version), kept for round trips.
  final Map<String, dynamic> extra;

  Game get game => Game.fromRaw(gameRaw) ?? Game.scarlet;
  set game(Game g) => gameRaw = g.raw;

  HuntMethod get method => HuntMethod.fromRaw(methodRaw) ?? HuntMethod.randomEncounter;
  set method(HuntMethod m) => methodRaw = m.raw;

  bool get isActive => completedAt == null;
  bool get isOnHold => onHoldSince != null;

  /// Puts the hunt on hold (stopping its timer) or takes it off hold.
  void setOnHold(bool hold) {
    if (hold) {
      pauseTimer();
      onHoldSince = DateTime.now();
    } else {
      onHoldSince = null;
    }
  }

  String get pokemonName => Pokedex.shared.name(pokemonID);

  // MARK: Area Hunt

  /// A copy of the slots; assign to change them.
  List<AreaSlot> get slots => [for (final s in _slots) s.copy()];

  set slots(List<AreaSlot> value) {
    _slots = [for (final s in value) s.copy()];
    final first = value.where((s) => s.isTarget).firstOrNull ?? value.firstOrNull;
    if (first != null) pokemonID = first.pokemonID;
  }

  bool get isArea => _slots.isNotEmpty;

  /// The hunt's name: the area (or its targets, or its Pokémon) for an Area Hunt, otherwise the target.
  String get title {
    if (!isArea) return pokemonName;
    if (areaName.isNotEmpty) return areaName;
    final named = hasTargets ? _slots.where((s) => s.isTarget).toList() : _slots;
    final names = named.take(3).map((s) => Pokedex.shared.name(s.pokemonID));
    return names.join(', ') + (named.length > 3 ? '…' : '');
  }

  /// An Area Hunt can run without targets (counting everything in the area).
  bool get hasTargets => _slots.any((s) => s.isTarget);

  /// Targets not found yet (all targets once every one is found).
  List<AreaSlot> get openTargets {
    final targets = _slots.where((s) => s.isTarget).toList();
    final open = targets.where((s) => !s.found).toList();
    return [for (final s in open.isEmpty ? targets : open) s.copy()];
  }

  /// Each Pokémon's share of encounters (0…1). Rates you entered are scaled to 100 %; Pokémon
  /// without a rate share what's left (or count equally when no rate is known).
  static Map<int, double> shares(List<AreaSlot> slots) {
    if (slots.isEmpty) return {};
    final known = [
      for (final s in slots)
        if (s.rate != null && s.rate! > 0) s.rate!,
    ];
    final knownSum = known.fold<double>(0, (a, b) => a + b);
    final unknown = slots.where((s) => (s.rate ?? 0) <= 0).toList();
    final weights = <int, double>{};
    if (known.isEmpty) {
      for (final s in slots) {
        weights[s.pokemonID] = 1;
      }
    } else {
      // Unknown ones split what's left of 100 %, or get the average known rate if nothing is left.
      final rest = unknown.isEmpty ? 0.0 : math.max(100 - knownSum, 0) / unknown.length;
      final fill = rest > 0 ? rest : knownSum / known.length;
      for (final s in slots) {
        weights[s.pokemonID] = (s.rate ?? 0) > 0 ? s.rate! : fill;
      }
    }
    final total = weights.values.fold<double>(0, (a, b) => a + b);
    return weights.map((k, v) => MapEntry(k, v / total));
  }

  /// Share of encounters that are an open target.
  double get targetShare {
    final sh = shares(_slots);
    return openTargets.fold(0.0, (a, s) => a + (sh[s.pokemonID] ?? 0));
  }

  /// Odds per encounter that the shiny is one of the open targets; null without targets.
  Odds? get targetOdds {
    final share = targetShare;
    if (!hasTargets || share <= 0) return null;
    final o = odds;
    return Odds(probability: o.probability * share, isApproximate: o.isApproximate);
  }

  /// Change one Pokémon's count by hand; the hunt total moves by the same amount.
  void setCount(int count, int pokemonID) {
    final s = slots;
    final i = s.indexWhere((x) => x.pokemonID == pokemonID);
    if (i < 0) return;
    final delta = math.max(count, 0) - s[i].count;
    s[i].count += delta;
    slots = s;
    encounters = math.max(0, encounters + delta);
  }

  /// Count an encounter with one Pokémon of the area.
  void tap(int pokemonID, [int n = 1]) {
    final s = slots;
    final i = s.indexWhere((x) => x.pokemonID == pokemonID);
    if (i < 0) return;
    final step = n < 0 ? -math.min(math.max(0, phaseEncounters), math.min(-n, s[i].count)) : n;
    if (step == 0) return;
    s[i].count += step;
    slots = s;
    addEncounters(step);
  }

  /// Starting point for a hunt carried over from another counter: total encounters and time.
  void carryOver(int encounters, double seconds) {
    this.encounters = math.max(encounters, 0);
    if (chainLabel != null) chain = 0;
    correctTime(seconds);
  }

  void addSlot(int pokemonID) {
    if (_slots.any((s) => s.pokemonID == pokemonID)) return;
    slots = [...slots, AreaSlot(pokemonID: pokemonID)];
  }

  Odds get odds => OddsCalculator.odds(game, method, settings, chain);

  String? get chainLabel => method.chainLabelIn(game);

  /// Encounters since the last phase (or since the start).
  int get phaseEncounters => encounters - phaseStartEncounters;

  double elapsed([DateTime? now]) {
    final start = timerStartedAt;
    if (start == null) return elapsedSeconds;
    return elapsedSeconds + math.max(0, (now ?? DateTime.now()).difference(start).inMicroseconds / 1e6);
  }

  bool get isTimerRunning => timerStartedAt != null;

  // MARK: Counter

  final runs = <(DateTime, DateTime)>[];
  int counted = 0;
  List<Map<String, dynamic>> get stretches {
    final out = [
      for (final v in extra['oddsSoFar'] is List ? extra['oddsSoFar'] : [])
        if (v is Map<String, dynamic> &&
            v['encounters'] is int &&
            v['encounters'] > 0 &&
            v['odds'] is num &&
            v['odds'] > 0 &&
            v['odds'] <= 1)
          Map<String, dynamic>.of(v),
    ];
    var gap = math.max(phaseEncounters, 0) - out.fold<int>(0, (n, v) => n + (v['encounters'] as int));
    final o = odds;
    final i = out.lastIndexWhere((v) => (v['odds'] - o.probability).abs() < 1e-12);
    if (gap > 0) {
      if (i < 0) {
        out.add({'odds': o.probability, 'encounters': gap, if (o.isApproximate) 'approximate': true});
      } else {
        out[i]['encounters'] += gap;
      }
    } else if (gap < 0) {
      for (final j in [if (i >= 0) i, ...List.generate(out.length, (k) => k).reversed]) {
        final n = math.min<int>(-gap, out[j]['encounters']);
        out[j]['encounters'] -= n;
        gap += n;
        if (gap == 0) break;
      }
      out.removeWhere((v) => v['encounters'] == 0);
    }
    return out;
  }

  void settle() {
    final v = stretches;
    if (v.isEmpty) {
      extra.remove('oddsSoFar');
    } else {
      extra['oddsSoFar'] = v;
    }
  }

  // The last segment continues indefinitely after the chain reaches its cap.
  (double, double) forecast(int n, {double share = 1}) {
    final points = OddsCalculator.points(game, method, chain);
    double miss = 1, expected = 0, open = 1;
    for (final (i, start) in points.indexed) {
      final p = OddsCalculator.odds(game, method, settings, start).probability * share;
      final count = i + 1 < points.length ? points[i + 1] - start : null;
      final used = math.min(n, count ?? n);
      miss *= math.pow(1 - p, used);
      n -= used;
      final tail = count == null ? 0.0 : math.pow(1 - p, count).toDouble();
      expected += open * (1 - tail) / p;
      open *= tail;
    }
    return (1 - miss, expected);
  }

  double chance(int n, {bool targets = false}) {
    final share = targets && targetOdds != null ? targetShare : 1.0;
    double miss = 1;
    for (final v in stretches) {
      if (n <= 0) break;
      final used = math.min<int>(v['encounters'], n);
      miss *= math.pow(1 - v['odds'] * share, used);
      n -= used;
    }
    return 1 - miss * (1 - forecast(math.max(0, n), share: share).$1);
  }

  int threshold(double level, {bool targets = false}) {
    int lo = 0, hi = math.max(phaseEncounters, 1);
    while (hi < 1 << 40 && chance(hi, targets: targets) < level) {
      hi *= 2;
    }
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (chance(mid, targets: targets) < level) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  Set<String> get milestones {
    final p = (targetOdds ?? odds).probability;
    if (p <= 0 || p >= 1) return {};
    final c = chance(phaseEncounters, targets: true);
    final eq = c >= 1 ? 1 << 40 : (math.log(1 - c) / math.log(1 - p)).round();
    return {
      for (final n in [50, 90])
        if (c >= n / 100) '$n % Chance',
      for (final n in [1, 2, 3])
        if (eq >= (n / p).round()) '$n× Odds',
    };
  }

  void addEncounters(int n) {
    if (n < 0) n = math.max(n, -math.max(phaseEncounters, 0));
    counted += math.max(0, encounters + n) - encounters;

    encounters = math.max(0, encounters + n);
    settle();
    if (chainLabel != null) chain = math.max(0, chain + n);
    if (n > 0) lastEncounterAt = DateTime.now();
  }

  void breakChain() {
    settle();
    chain = 0;
  }

  /// Sync carries the start in whole milliseconds, so keep it at that precision.
  static DateTime _ms(DateTime d) => DateTime.fromMillisecondsSinceEpoch(d.millisecondsSinceEpoch, isUtc: true);

  void startTimer([DateTime? now]) {
    if (timerStartedAt != null || !isActive || isOnHold) return;
    timerStartedAt = _ms(now ?? DateTime.now());
  }

  void pauseTimer([DateTime? now]) {
    final start = timerStartedAt;
    if (start == null) return;
    runs.add((start, now ?? DateTime.now()));
    elapsedSeconds += math.max(0, (now ?? DateTime.now()).difference(start).inMicroseconds / 1e6);
    timerStartedAt = null;
  }

  /// Sets the total time; a running timer keeps running from [now].
  void correctTime(double seconds, [DateTime? now]) {
    elapsedSeconds = math.max(seconds, 0);
    if (isTimerRunning) timerStartedAt = _ms(now ?? DateTime.now());
  }

  /// Record a shiny found during this hunt. Non-targets are phases. [complete] ends the hunt
  /// (default: when it's the target); otherwise it goes on and the next shiny's encounters and time
  /// start from here.
  CaughtRecord recordShiny({
    required int pokemonID,
    required bool isTarget,
    bool? complete,
    String nickname = '',
    String notes = '',
  }) {
    final done = complete ?? isTarget;
    if (done) pauseTimer();
    final now = elapsed();
    final speciesCount = _slots.where((s) => s.pokemonID == pokemonID).firstOrNull?.count ?? 0;
    final record = CaughtRecord(
      pokemonID: pokemonID,
      gameRaw: gameRaw,
      methodRaw: methodRaw,
      encounters: phaseEncounters,
      totalHuntEncounters: encounters,
      oddsLabel: odds.label,
      date: DateTime.now(),
      elapsedSeconds: math.max(now - lastShinyElapsed, 0),
      huntID: id,
      isPhase: !isTarget && (!isArea || hasTargets),
      nickname: nickname,
      notes: notes,
    );
    if (stretches.length > 1) record.extra['oddsSoFar'] = stretches;
    record.speciesEncounters = isArea ? speciesCount : 0;
    if (record.isPhase) {
      final targets = isArea ? openTargets : [AreaSlot(pokemonID: this.pokemonID, isTarget: true)];
      record.phaseOfPokemonID = targets.length == 1 ? targets[0].pokemonID : null;
    }
    record.shinyCharm = settings.shinyCharm && game.hasShinyCharm;
    lastShinyElapsed = now;
    if (isTarget && isArea) {
      final s = slots;
      for (final x in s) {
        if (x.pokemonID == pokemonID) x.found = true;
      }
      slots = s;
    }
    if (done) {
      completedAt = DateTime.now();
    } else {
      phaseStartEncounters = encounters;
      extra.remove('oddsSoFar');
    }
    return record;
  }

  // MARK: JSON

  static const _known = {
    'id',
    'pokemonID',
    'game',
    'method',
    'settings',
    'encounters',
    'phaseStartEncounters',
    'chain',
    'increment',
    'startedAt',
    'lastEncounterAt',
    'elapsedSeconds',
    'completedAt',
    'notes',
    'lastShinyElapsed',
    'areaName',
    'slots',
    'onHoldSince',
    'timerStartedAt',
    'timerStartedAtMS',
  };

  factory Hunt.fromJson(Map<String, dynamic> j) {
    DateTime? date(Object? v) => v == null ? null : parseDate(v as String);
    final h =
        Hunt(
            id: (j['id'] as String).toUpperCase(),
            pokemonID: (j['pokemonID'] as num).toInt(),
            game: Game.scarlet,
            method: HuntMethod.randomEncounter,
            settings: HuntSettings.fromJson(j['settings'] as Map<String, dynamic>?),
            startedAt: date(j['startedAt']),
            extra: {
              for (final e in j.entries)
                if (!_known.contains(e.key)) e.key: e.value,
            },
          )
          ..gameRaw = j['game'] as String
          ..methodRaw = j['method'] as String
          ..encounters = (j['encounters'] as num? ?? 0).toInt()
          ..phaseStartEncounters = (j['phaseStartEncounters'] as num? ?? 0).toInt()
          ..chain = (j['chain'] as num? ?? 0).toInt()
          ..increment = (j['increment'] as num? ?? 1).toInt()
          ..lastEncounterAt = date(j['lastEncounterAt'])
          ..elapsedSeconds = (j['elapsedSeconds'] as num? ?? 0).toDouble()
          ..completedAt = date(j['completedAt'])
          ..notes = j['notes'] as String? ?? ''
          ..lastShinyElapsed = (j['lastShinyElapsed'] as num? ?? 0).toDouble()
          ..areaName = j['areaName'] as String? ?? ''
          ..onHoldSince = date(j['onHoldSince'])
          ..timerStartedAt = j['timerStartedAtMS'] is num
              ? DateTime.fromMillisecondsSinceEpoch((j['timerStartedAtMS'] as num).toInt(), isUtc: true)
              : date(j['timerStartedAt']);
    final slots = j['slots'] as List?;
    if (slots != null) {
      h._slots = [for (final s in slots) AreaSlot.fromJson(s as Map<String, dynamic>)];
    }
    return h;
  }

  /// A backup item, as iOS writes it: the running timer folded into `elapsedSeconds`.
  /// [store] (this app's data file and sync protocol 2) keeps the base `elapsedSeconds` and the
  /// start as `timerStartedAtMS` (UTC Unix milliseconds) instead.
  Map<String, dynamic> toJson({bool store = false}) => {
    ...extra,
    'id': id,
    'pokemonID': pokemonID,
    'game': gameRaw,
    'method': methodRaw,
    'settings': settings.toJson(),
    'encounters': encounters,
    'phaseStartEncounters': phaseStartEncounters,
    'chain': chain,
    'increment': increment,
    'startedAt': formatDate(startedAt),
    if (lastEncounterAt != null) 'lastEncounterAt': formatDate(lastEncounterAt!),
    'elapsedSeconds': store ? elapsedSeconds : elapsed(),
    if (completedAt != null) 'completedAt': formatDate(completedAt!),
    'notes': notes,
    'lastShinyElapsed': lastShinyElapsed,
    'areaName': areaName,
    if (isArea) 'slots': [for (final s in _slots) s.toJson()],
    if (onHoldSince != null) 'onHoldSince': formatDate(onHoldSince!),
    if (store && timerStartedAt != null) 'timerStartedAtMS': timerStartedAt!.millisecondsSinceEpoch,
  };
}
