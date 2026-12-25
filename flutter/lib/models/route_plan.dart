// Port of apple/PokeTracker/Models/RoutePlan.swift: plan file, stored plan, progress, plan
// request and the Obsidian Markdown export. Formats: shared/formats/README.md.
import 'dart:convert';

import 'caught_record.dart';
import 'game.dart';
import 'pokedex.dart';

// MARK: - Plan file (the JSON an agent writes)

/// A route plan as written by an agent: steps → stops → Pokémon and plain tasks.
/// Every field but the titles is optional, so hand-written or older plans still load.
class PlanFile {
  PlanFile({required this.title, required this.game, this.scope, this.allowedGames, this.note, required this.steps});

  String title;
  String game;
  String? scope;

  /// Other games the player allows the route to use (e.g. Omega Ruby for an Alpha Sapphire plan).
  List<String>? allowedGames;
  String? note;
  List<PlanStep> steps;

  factory PlanFile.fromJson(Map<String, dynamic> j) => PlanFile(
    title: j['title'] as String? ?? 'Plan',
    game: j['game'] as String? ?? '',
    scope: j['scope'] as String?,
    allowedGames: (j['allowedGames'] as List?)?.map((e) => e as String).toList(),
    note: j['note'] as String?,
    steps: [for (final s in j['steps'] as List? ?? const []) PlanStep.fromJson(s as Map<String, dynamic>)],
  );

  /// As Swift's synthesized encoder writes it (nil left out, every other field present).
  Map<String, dynamic> toJson() => {
    'title': title,
    'game': game,
    if (scope != null) 'scope': scope,
    if (allowedGames != null) 'allowedGames': allowedGames,
    if (note != null) 'note': note,
    'steps': [for (final s in steps) s.toJson()],
  };

  Game? get gameValue => parseGame(game);

  /// The plan's game first, then the allowed ones.
  List<Game> get gameChoices {
    final out = <Game>[?gameValue];
    for (final g in (allowedGames ?? const <String>[]).map(parseGame)) {
      if (g != null && !out.contains(g)) out.add(g);
    }
    return out;
  }
}

class PlanStep {
  PlanStep({required this.title, this.note, required this.stops});

  String title;
  String? note;
  List<PlanStop> stops;

  factory PlanStep.fromJson(Map<String, dynamic> j) => PlanStep(
    title: j['title'] as String? ?? 'Step',
    note: j['note'] as String?,
    stops: [for (final s in j['stops'] as List? ?? const []) PlanStop.fromJson(s as Map<String, dynamic>)],
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    if (note != null) 'note': note,
    'stops': [for (final s in stops) s.toJson()],
  };
}

class PlanStop {
  PlanStop({
    required this.title,
    this.note,
    this.items = const [],
    this.tasks = const [],
    this.sources = const [],
    this.unverified = false,
  });

  String title;
  String? note;
  List<PlanItem> items;
  List<String> tasks;
  List<PlanSource> sources;
  bool unverified;

  factory PlanStop.fromJson(Map<String, dynamic> j) => PlanStop(
    title: j['title'] as String? ?? 'Stop',
    note: j['note'] as String?,
    items: [for (final s in j['items'] as List? ?? const []) PlanItem.fromJson(s as Map<String, dynamic>)],
    tasks: [for (final t in j['tasks'] as List? ?? const []) t as String],
    sources: [for (final s in j['sources'] as List? ?? const []) PlanSource.fromJson(s as Object)],
    unverified: j['unverified'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    if (note != null) 'note': note,
    'items': [for (final i in items) i.toJson()],
    'tasks': tasks,
    'sources': [for (final s in sources) s.toJson()],
    'unverified': unverified,
  };
}

/// Where a plan item is recorded when ticked.
sealed class PlanTarget {
  const PlanTarget();
}

/// The plan's own game.
class PlanGameTarget extends PlanTarget {
  const PlanGameTarget();
}

/// A game the app knows.
class GameTarget extends PlanTarget {
  const GameTarget(this.game);
  final Game game;
}

/// "other", "Pokémon GO", an event: the app asks.
class UnknownTarget extends PlanTarget {
  const UnknownTarget();
}

class PlanItem {
  PlanItem({required this.pokemon, this.action, this.role, this.note, this.game, this.unverified});

  /// PokeAPI Pokémon id (the national dex number for the main form).
  int pokemon;

  /// catch, breed, evolve, trade, gift, fossil, legendary, transfer…
  String? action;

  /// "helper": caught to use (Day Care Ditto, Scyther for Scizor), never added to the collection.
  String? role;
  String? note;

  /// Where it's caught if not in the plan's game (e.g. a HeartGold exclusive).
  String? game;
  bool? unverified;

  factory PlanItem.fromJson(Map<String, dynamic> j) => PlanItem(
    pokemon: (j['pokemon'] as num).toInt(),
    action: j['action'] as String?,
    role: j['role'] as String?,
    note: j['note'] as String?,
    game: j['game'] as String?,
    unverified: j['unverified'] as bool?,
  );

  Map<String, dynamic> toJson() => {
    'pokemon': pokemon,
    if (action != null) 'action': action,
    if (role != null) 'role': role,
    if (note != null) 'note': note,
    if (game != null) 'game': game,
    if (unverified != null) 'unverified': unverified,
  };

  bool get isHelper => role?.toLowerCase() == 'helper';

  /// The game to record it in: no game = the plan's game; a game the app knows = that game;
  /// anything else ("other", "Pokémon GO", an event) = unknown, so the app asks.
  PlanTarget get target {
    final g = game;
    if (g == null || g.isEmpty) return const PlanGameTarget();
    final parsed = parseGame(g);
    return parsed == null ? const UnknownTarget() : GameTarget(parsed);
  }
}

/// A source link; plans may give it as a plain URL string or as `{ "title", "url" }`.
class PlanSource {
  PlanSource({this.title, required this.url});

  String? title;
  String url;

  factory PlanSource.fromJson(Object j) {
    if (j is String) return PlanSource(url: j);
    final m = j as Map<String, dynamic>;
    return PlanSource(url: m['url'] as String, title: m['title'] as String?);
  }

  Map<String, dynamic> toJson() => {if (title != null) 'title': title, 'url': url};

  /// The link's label: its title, or the site's host.
  String get label {
    final t = title;
    if (t != null && t.isNotEmpty) return t;
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isEmpty ? url : host.replaceAll('www.', '');
  }
}

/// The other versions of the same generation pair or trio, offered as allowed games by default.
List<Game> counterparts(Game game) {
  const groups = [
    [Game.gold, Game.silver, Game.crystal],
    [Game.ruby, Game.sapphire, Game.emerald],
    [Game.fireRed, Game.leafGreen],
    [Game.colosseum, Game.xd],
    [Game.diamond, Game.pearl, Game.platinum],
    [Game.heartGold, Game.soulSilver],
    [Game.black, Game.white],
    [Game.black2, Game.white2],
    [Game.x, Game.y],
    [Game.omegaRuby, Game.alphaSapphire],
    [Game.sun, Game.moon],
    [Game.ultraSun, Game.ultraMoon],
    [Game.letsGoPikachu, Game.letsGoEevee],
    [Game.sword, Game.shield],
    [Game.brilliantDiamond, Game.shiningPearl],
    [Game.scarlet, Game.violet],
  ];
  final group = groups.where((g) => g.contains(game)).firstOrNull;
  return group == null ? const [] : group.where((g) => g != game).toList();
}

/// Accepts the app's raw value ("soulSilver"), the name ("SoulSilver", "Pokémon SoulSilver") or
/// a squashed form ("soulsilver", "soul_silver").
Game? parseGame(String text) {
  final exact = Game.fromRaw(text);
  if (exact != null) return exact;
  String squash(String s) => s
      .toLowerCase()
      .replaceAll('pokémon', '')
      .replaceAll('pokemon', '')
      .split('')
      .where((c) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(c))
      .join();
  final key = squash(text);
  return Game.values
      .where((g) => squash(g.raw) == key || squash(g.english) == key || squash(g.displayName) == key)
      .firstOrNull;
}

// MARK: - Stored plan

class RoutePlan {
  RoutePlan({String? id, required this.file, DateTime? importedAt, Set<String>? checked, this.profileIDs})
    : id = id ?? newUUID(),
      importedAt = importedAt ?? DateTime.now(),
      checked = checked ?? {};

  String id;
  PlanFile file;
  DateTime importedAt;

  /// Keys of ticked tasks and helper Pokémon (Dex Pokémon are ticked by the collection instead).
  Set<String> checked;
  List<String>? profileIDs;
  Set<Game> get planGames => {
    ...file.gameChoices,
    for (final step in file.steps)
      for (final stop in step.stops)
        for (final item in stop.items)
          if (item.target case GameTarget(:final game)) game,
  };

  void toggle(String key) {
    if (!checked.remove(key)) checked.add(key);
  }

  static String taskKey(int step, int stop, int task) => '$step.$stop.t$task';
  static String helperKey(int step, int stop, int item) => '$step.$stop.h$item';

  factory RoutePlan.fromJson(Map<String, dynamic> j) => RoutePlan(
    id: (j['id'] as String).toUpperCase(),
    file: PlanFile.fromJson(j['file'] as Map<String, dynamic>),
    importedAt: parseDate(j['importedAt'] as String),
    profileIDs: (j['profileIDs'] as List?)?.cast<String>(),
    checked: {for (final c in j['checked'] as List? ?? const []) c as String},
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'file': file.toJson(),
    'importedAt': formatDate(importedAt),
    'profileIDs': ?profileIDs,
    'checked': checked.toList()..sort(),
  };
}

// MARK: - Progress (Dex Pokémon ticks come from the Normal collection)

class PlanProgress {
  PlanProgress({required this.file, required this.checked, required this.caught});

  final PlanFile file;
  final Set<String> checked;

  /// Pokémon listed in the Normal collection (by current form).
  final Set<int> caught;

  bool isItemDone(PlanItem item, int step, int stop, int index) =>
      item.isHelper ? checked.contains(RoutePlan.helperKey(step, stop, index)) : caught.contains(item.pokemon);

  bool isStopDone(int step, int stop) {
    final s = file.steps[step].stops[stop];
    for (var i = 0; i < s.items.length; i++) {
      if (!isItemDone(s.items[i], step, stop, i)) return false;
    }
    for (var t = 0; t < s.tasks.length; t++) {
      if (!checked.contains(RoutePlan.taskKey(step, stop, t))) return false;
    }
    return true;
  }

  /// The Pokémon the plan adds to the Dex (helpers left out), each counted once.
  Set<int> dexPokemon([int? step]) {
    final steps = step == null ? file.steps : [file.steps[step]];
    return {
      for (final st in steps)
        for (final stop in st.stops)
          for (final item in stop.items)
            if (!item.isHelper) item.pokemon,
    };
  }

  (int have, int total) count([int? step]) {
    final dex = dexPokemon(step);
    return (dex.intersection(caught).length, dex.length);
  }

  bool get isComplete {
    final (have, total) = count();
    return total > 0 && have == total;
  }

  /// The first stop with something left to do.
  (int step, int stop)? get nextStop {
    for (var i = 0; i < file.steps.length; i++) {
      for (var j = 0; j < file.steps[i].stops.length; j++) {
        if (!isStopDone(i, j)) return (i, j);
      }
    }
    return null;
  }
}

// MARK: - Plan request (what the app hands the agent)

class PlanRequest {
  PlanRequest({
    required this.game,
    required this.gameName,
    required this.scope,
    required this.allowedGames,
    required this.missing,
    required this.owned,
  });

  static const kind = 'poketracker.plan-request';
  static const version = 1;
  final String game;
  final String gameName;
  final String scope;

  /// Other games the route may use, by name; anything they can't provide is listed, not planned.
  final List<String> allowedGames;
  final List<(int id, String name)> missing;
  final List<(int id, String name)> owned;

  /// Missing = Pokémon in the chosen generations without a Normal record (by current form).
  static PlanRequest make({
    required Game game,
    required Set<int> generations,
    required bool includeForms,
    required Set<int> caught,
    List<Game> allowed = const [],
  }) {
    final pool = Pokedex.shared.entries
        .where((e) => generations.contains(e.generation) && (includeForms || e.form == null))
        .toList();
    final gens = generations.toList()..sort();
    final contiguous = gens.length > 1 && gens.last - gens.first == gens.length - 1;
    final scope = contiguous ? 'Gen ${gens.first}–${gens.last}' : 'Gen ${gens.join(', ')}';
    return PlanRequest(
      game: game.raw,
      gameName: game.english,
      scope: scope,
      allowedGames: [
        for (final g in allowed)
          if (g != game) g.english,
      ],
      missing: [
        for (final e in pool)
          if (e.evolves && !caught.contains(e.id)) (e.id, e.english),
      ],
      owned: [
        for (final e in pool)
          if (caught.contains(e.id)) (e.id, e.english),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'version': version,
    'game': game,
    'gameName': gameName,
    'scope': scope,
    'allowedGames': allowedGames,
    'missing': [
      for (final (id, name) in missing) {'id': id, 'name': name},
    ],
    'owned': [
      for (final (id, name) in owned) {'id': id, 'name': name},
    ],
    'instructions': PlanInstructions.text,
    'planFormat': PlanInstructions.example.toJson(),
  };

  /// Pretty-printed with sorted keys, like the iOS encoder.
  String encode() => const JsonEncoder.withIndent('  ').convert(sortKeys(toJson()));
}

Object? sortKeys(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => k as String).toList()..sort();
    return {for (final k in keys) k: sortKeys(v[k])};
  }
  if (v is List) return [for (final x in v) sortKeys(x)];
  return v;
}

class PlanInstructions {
  static const text = '''
You are planning a living Dex route for the player. This request lists the game, the Pokémon the player is missing (`missing`) and the ones they already own (`owned`, usable for breeding or evolving). It contains no encounter data on purpose: research every location, method, time of day, season, item, gift, trade and evolution yourself.

Rules:
1. Accuracy first. Check each fact against a reliable source (Serebii first, then Bulbapedia or other well-known references) and add the links to the stop's `sources`.
2. If you can't confirm something, keep it but set `"unverified": true` on the stop or item. Never guess silently.
3. Order the stops as an efficient route through a finished save of the game, grouping nearby catches, and put preparation (Day Care partner, Flame Body, items, stones) in a first step.
4. Every missing Pokémon the game can provide gets an item: `pokemon` is the id from `missing`, `action` one of catch, breed, evolve, trade, gift, fossil, legendary. Use `note` for level, time, rod or condition.
5. Pokémon caught only to use (a Day Care Ditto, a Scyther to become Scizor, a parent to breed from) get `"role": "helper"`. If the player also needs one for the Dex, add a second, normal item.
6. Non-Pokémon jobs (collect a King's Rock, set up Safari Zone areas) go in the stop's `tasks` as plain text.
7. Plan only with `game` and the games in `allowedGames`. A Pokémon caught in an allowed game (e.g. a version exclusive) gets `game` set to that game's name exactly as written in `allowedGames`; items in the main game leave `game` out.
8. Pokémon that neither `game` nor any allowed game can provide go in a last step called "Not available", with `"game": "other"` and a `note` saying where they can come from instead. Don't plan a route for them.
9. Choices where one save gets only one option (starters, fossils, gifts or legendaries that differ per version): put each option in the game where it is actually obtained. One option stays in `game`, one from an allowed game gets that game's name, and an option no allowed game provides goes under Not available with `"game": "other"`. Never put all options in `game`.
10. Answer with the plan JSON only, in the shape of `planFormat`. Copy `game` and `allowedGames` from this request.''';

  static PlanFile get example => PlanFile(
    title: 'Gen 1–2 SoulSilver Plan',
    game: 'soulSilver',
    scope: 'Gen 1–2',
    allowedGames: ['HeartGold'],
    note: 'Assumes a finished save.',
    steps: [
      PlanStep(
        title: 'Step 0: Prep',
        stops: [
          PlanStop(
            title: 'Route 34 Day Care',
            note: 'One Ditto stays in the Day Care, one for the Dex.',
            items: [
              PlanItem(pokemon: 132, action: 'catch', role: 'helper'),
              PlanItem(pokemon: 132, action: 'catch'),
            ],
            tasks: ["Collect 2 King's Rocks"],
            sources: [PlanSource(title: 'Serebii', url: 'https://www.serebii.net/heartgoldsoulsilver/')],
          ),
        ],
      ),
      PlanStep(
        title: 'Step 1: Johto loop',
        stops: [
          PlanStop(
            title: 'Route 32',
            note: 'Wooper at night',
            items: [
              PlanItem(pokemon: 194, action: 'catch', note: 'Night'),
              PlanItem(pokemon: 195, action: 'evolve', note: 'Lv 20'),
            ],
          ),
        ],
      ),
      PlanStep(
        title: 'HeartGold exclusives',
        stops: [
          PlanStop(
            title: 'Route 2 (HeartGold)',
            items: [PlanItem(pokemon: 167, action: 'catch', note: 'Night', game: 'HeartGold')],
          ),
        ],
      ),
      PlanStep(
        title: 'Not available',
        stops: [
          PlanStop(
            title: 'Event only',
            items: [PlanItem(pokemon: 251, action: 'gift', note: 'Pokémon GO research, then HOME', game: 'other')],
          ),
        ],
      ),
    ],
  );
}

// MARK: - Obsidian / Markdown export

class PlanMarkdown {
  static String make(PlanFile file, PlanProgress progress) {
    final out = StringBuffer(
      '---\ntags:\n  - pokemon\n  - living-dex\ngame: ${file.gameValue?.english ?? file.game}\n',
    );
    if (file.scope != null) out.write('scope: ${file.scope}\n');
    out.write('---\n\n# ${file.title}\n\n');
    if (file.note != null) out.write('> ${file.note}\n\n');
    final (have, total) = progress.count();
    out.write('**$have / $total** caught\n');
    for (var i = 0; i < file.steps.length; i++) {
      final step = file.steps[i];
      out.write('\n## ${step.title}\n\n');
      if (step.note != null) out.write('${step.note}\n\n');
      for (var j = 0; j < step.stops.length; j++) {
        final stop = step.stops[j];
        final box = progress.isStopDone(i, j) ? 'x' : ' ';
        var line = '- [$box] **${stop.title}**';
        if (stop.note != null) line += ' — ${stop.note}';
        if (stop.unverified) line += ' ⚠️ unverified';
        out.write('$line\n');
        for (var k = 0; k < stop.items.length; k++) {
          final item = stop.items[k];
          final b = progress.isItemDone(item, i, j, k) ? 'x' : ' ';
          var l = '    - [$b] ${Pokedex.shared.name(item.pokemon)}';
          final gameLabel = switch (item.target) {
            PlanGameTarget() => null,
            GameTarget(:final game) => game.english,
            UnknownTarget() => 'other game',
          };
          final extra = [if (item.isHelper) 'helper', ?item.action, ?gameLabel, ?item.note];
          if (extra.isNotEmpty) l += ' (${extra.join(', ')})';
          if (item.unverified == true) l += ' ⚠️';
          out.write('$l\n');
        }
        for (var k = 0; k < stop.tasks.length; k++) {
          final b = progress.checked.contains(RoutePlan.taskKey(i, j, k)) ? 'x' : ' ';
          out.write('    - [$b] ${stop.tasks[k]}\n');
        }
        if (stop.sources.isNotEmpty) {
          out.write('    - Sources: ${stop.sources.map((s) => '[${s.label}](${s.url})').join(', ')}\n');
        }
      }
    }
    return out.toString();
  }
}

// MARK: - Import

class PlanImportException implements Exception {
  const PlanImportException();
  @override
  String toString() => "This file isn't a PokeTracker plan.";
}

class PlanImport {
  /// Reads a plan from text. Agents sometimes wrap JSON in a Markdown code fence, so only the part
  /// from the first `{` to the last `}` is read.
  static PlanFile load(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start >= 0 && end > start) text = text.substring(start, end + 1);
    try {
      final file = PlanFile.fromJson(jsonDecode(text) as Map<String, dynamic>);
      if (file.steps.isEmpty || file.gameValue == null) throw const PlanImportException();
      return file;
    } on PlanImportException {
      rethrow;
    } catch (_) {
      throw const PlanImportException();
    }
  }
}
