// Port of apple/PokeTracker/Models/PlanMaker.swift: a route from tapped or filled places, and a plan while it is edited.
import 'dart:convert';

import 'catalog.dart';
import 'game.dart';
import 'places.dart';
import 'pokedex.dart';
import 'route_plan.dart';

/// What a place of a game offers for a plan. `value`: gifts and set encounters first, then by rate.
/// `usual`: nothing special is needed, such as a swarm or a raid.
typedef PlanSpot = ({String place, int pokemon, String action, double value, double? rate, bool usual});

const _specialMethods = {
  'dynamax-adventure', 'max-raid', 'tera-raid', 'mass-outbreak', 'massive-mass-outbreak', 'distortion', 'island-scan',
  'sos', 'sos-from-bubbling-spot', 'feebas-tile-fishing', 'hidden-grotto', 'npc-trade', 'hyperspace',
  'hyperspace-alpha', //
};
const _specialGroups = {
  'Swarm', 'Radio', 'Safari Zone', 'Poké Radar', 'Slot 2', 'Backlot', 'Great Marsh', 'Honey Tree', 'Coins', 'Trade',
  'Item', 'Stars', 'Max Raid Den', 'Max Raid Rating', 'Special', 'Save Data', 'Friend Safari',
  'Bug-Catching Contest', //
};

int _order(PlanSpot a, PlanSpot b) => a.value == b.value ? a.pokemon - b.pokemon : b.value.compareTo(a.value);
bool _better(PlanSpot a, PlanSpot b) => a.usual != b.usual ? a.usual : a.value > b.value;

/// The Pokémon you still need at every place, each with its best way there.
List<PlanSpot> spotsOf(Map<String, dynamic> file, Set<int> caught) {
  final d = Pokedex.shared, all = <int>{};
  for (final l in file['locations']) {
    for (final a in l['areas']) {
      for (final t in a['tables']) {
        for (final e in t['entries']) {
          all.add(e['p']);
        }
      }
    }
  }
  final have = {for (final id in caught) ?d.entry(id)?.dex};
  final wanted = all.where((id) {
    final e = d.entry(id);
    if (caught.contains(id) || e == null) return false;
    if (e.form == null) return true;
    // Regional forms are Pokémon of their own; of the others one is enough.
    if (RegExp('^(Alolan|Galarian|Hisuian|Paldean)').hasMatch(e.form!)) return true;
    return !have.contains(e.dex) && !all.contains(e.dex);
  }).toSet();
  final out = <PlanSpot>[];
  for (final loc in file['locations']) {
    final best = <int, PlanSpot>{}, tables = [for (final a in loc['areas']) ...a['tables'] as List];
    // Not all of a Safari Zone's areas are there at once.
    final isSafari = tables.any((t) => TableData(file, t).options.containsKey('Safari Zone'));
    for (final t in tables) {
      final String m = t['method'];
      for (final id in {for (final e in t['entries']) e['p'] as int}.intersection(wanted)) {
        final need = needOf(file, t, id), random = file['methods'][m]?['random'] == true;
        final PlanSpot spot = (
          place: loc['name'],
          pokemon: id,
          action: m == 'npc-trade'
              ? 'trade'
              : m.startsWith('gift')
              ? 'gift'
              : 'catch',
          value: random ? need.rate ?? 0 : 101,
          rate: random ? need.rate : null,
          usual:
              !isSafari && !_specialMethods.contains(m) && !need.conditions.any((c) => _specialGroups.contains(c.$1)),
        );
        final old = best[id];
        if (old == null || _better(spot, old)) best[id] = spot;
      }
    }
    out.addAll(best.values.toList()..sort(_order));
  }
  return out;
}

/// The stops chosen for a new plan, in order. Every Pokémon is at one of them only.
class PlanRoute {
  final List<({String place, List<PlanSpot> spots})> stops = [];
  Set<int> get pokemon => {
    for (final s in stops)
      for (final p in s.spots) p.pokemon,
  };

  /// 1-based; null if it isn't a stop.
  int? number(String place) {
    final i = stops.indexWhere((s) => s.place == place);
    return i < 0 ? null : i + 1;
  }

  /// Adds a place with what isn't at an earlier stop, or takes it out: then the other stops get what they have too.
  void toggle(String place, List<PlanSpot> spots) {
    final n = number(place);
    if (n == null) {
      final taken = pokemon;
      stops.add((
        place: place,
        spots: [
          for (final s in spots)
            if (s.place == place && !taken.contains(s.pokemon)) s,
        ],
      ));
      return;
    }
    for (final gone in stops.removeAt(n - 1).spots) {
      for (final stop in stops) {
        final other = spots.where((s) => s.place == stop.place && s.pokemon == gone.pokemon).firstOrNull;
        if (other == null) continue;
        stop.spots
          ..add(other)
          ..sort(_order);
        break;
      }
    }
  }

  /// Every Pokémon of the game that is missing, places with the most first.
  static PlanRoute filled(bool fewestPlaces, List<PlanSpot> spots) {
    final route = PlanRoute();
    Map<String, List<PlanSpot>> byPlace(Iterable<PlanSpot> list) {
      final out = <String, List<PlanSpot>>{};
      for (final s in list) {
        (out[s.place] ??= []).add(s);
      }
      return out;
    }

    int most(MapEntry<String, List<PlanSpot>> a, MapEntry<String, List<PlanSpot>> b) =>
        a.value.length == b.value.length ? a.key.compareTo(b.key) : b.value.length - a.value.length;
    if (fewestPlaces) {
      // What needs something special only decides about a place where nothing else is left.
      for (final usual in [true, false]) {
        while (true) {
          final taken = route.pokemon,
              left = byPlace(spots.where((s) => s.usual == usual && !taken.contains(s.pokemon)));
          if (left.isEmpty) break;
          final next = (left.entries.toList()..sort(most)).first, n = route.number(next.key);
          if (n == null) {
            route.stops.add((place: next.key, spots: next.value));
          } else {
            route.stops[n - 1].spots.addAll(next.value);
          }
        }
      }
    } else {
      final size = byPlace(spots).map((k, v) => MapEntry(k, v.length)), best = <int, PlanSpot>{};
      for (final s in spots) {
        final old = best[s.pokemon];
        final a = size[s.place]!, b = old == null ? 0 : size[old.place]!;
        if (old == null ||
            _better(s, old) ||
            !_better(old, s) && (a > b || a == b && s.place.compareTo(old.place) < 0)) {
          best[s.pokemon] = s;
        }
      }
      for (final e in byPlace(best.values).entries.toList()..sort(most)) {
        route.stops.add((place: e.key, spots: e.value));
      }
    }
    for (final s in route.stops) {
      s.spots.sort(_order);
    }
    return route;
  }

  /// In English, as every plan file.
  PlanFile file(String title, Game game) => PlanFile.fromJson({
    'title': title,
    'game': game.raw,
    if (counterparts(game).isNotEmpty) 'allowedGames': [for (final g in counterparts(game)) g.english],
    'steps': [
      {
        'title': 'Route',
        'stops': [
          for (final s in stops)
            {
              'title': s.place,
              'items': [
                for (final p in s.spots) {'pokemon': p.pokemon, 'action': p.action},
              ],
            },
        ],
      },
    ],
  });
}

class DraftItem {
  DraftItem(this.value, [this.checked = false]);
  final PlanItem value;
  bool checked;
}

class DraftTask {
  DraftTask([this.text = '', this.checked = false]);
  String text;
  bool checked;
}

class DraftStop {
  DraftStop([this.title = '']);
  String title, note = '';
  final items = <DraftItem>[];
  final tasks = <DraftTask>[];
  List<PlanSource> sources = [];
  bool unverified = false;
  bool get _empty =>
      title.trim().isEmpty && note.trim().isEmpty && items.isEmpty && tasks.every((t) => t.text.trim().isEmpty);
}

class DraftStep {
  DraftStep([this.title = '']);
  String title, note = '';
  final stops = <DraftStop>[];
}

/// A plan while it is edited. Its parts keep their ticks wherever they go.
class PlanDraft {
  PlanDraft(PlanFile file, Set<String> checked) : _original = jsonEncode(file.toJson()) {
    title = file.title;
    note = file.note ?? '';
    allowed = _given;
    for (final (i, step) in file.steps.indexed) {
      final s = DraftStep(step.title)..note = step.note ?? '';
      for (final (j, stop) in step.stops.indexed) {
        final d = DraftStop(stop.title)
          ..note = stop.note ?? ''
          ..sources = stop.sources
          ..unverified = stop.unverified;
        for (final (k, item) in stop.items.indexed) {
          d.items.add(DraftItem(item, checked.contains('$i.$j.h$k')));
        }
        for (final (k, text) in stop.tasks.indexed) {
          d.tasks.add(DraftTask(text, checked.contains('$i.$j.t$k')));
        }
        s.stops.add(d);
      }
      steps.add(s);
    }
    // Marks of catches that wait to evolve; they don't belong to a place in the plan.
    _others = checked.where((k) => k.startsWith('e')).toSet();
  }
  final String _original;
  late String title, note;
  late Set<Game> allowed;
  final steps = <DraftStep>[];
  late final Set<String> _others;

  PlanFile get _start => PlanFile.fromJson(jsonDecode(_original));
  Set<Game> get _given => {for (final g in _start.allowedGames ?? <String>[]) ?parseGame(g)};
  Game? get game => _start.gameValue;

  /// The plan's game first, then the allowed ones.
  List<Game> get games => [?game, ...Game.values.where((g) => allowed.contains(g) && g != game)];
  Set<int> get pokemon => {
    for (final s in steps)
      for (final t in s.stops)
        for (final i in t.items) i.value.pokemon,
  };

  PlanFile get file {
    final j = _start.toJson(), given = _given;
    String or(String s, String other) => s.trim().isEmpty ? other : s.trim();
    j['title'] = or(title, j['title']);
    note.trim().isEmpty ? j.remove('note') : j['note'] = note.trim();
    if (allowed.length != given.length || !allowed.containsAll(given)) {
      final names = [
        for (final g in Game.values)
          if (allowed.contains(g) && g != game) g.english,
      ];
      names.isEmpty ? j.remove('allowedGames') : j['allowedGames'] = names;
    }
    j['steps'] = [
      for (final s in steps)
        {
          'title': or(s.title, 'Step'),
          if (s.note.trim().isNotEmpty) 'note': s.note.trim(),
          'stops': [
            for (final t in s.stops)
              if (!t._empty)
                {
                  'title': or(t.title, 'Stop'),
                  if (t.note.trim().isNotEmpty) 'note': t.note.trim(),
                  'items': [for (final i in t.items) i.value.toJson()],
                  'tasks': [
                    for (final k in t.tasks)
                      if (k.text.trim().isNotEmpty) k.text.trim(),
                  ],
                  'sources': [for (final x in t.sources) x.toJson()],
                  'unverified': t.unverified,
                },
          ],
        },
    ];
    return PlanFile.fromJson(jsonDecode(jsonEncode(j)));
  }

  Set<String> get checked => {
    ..._others,
    for (final (i, s) in steps.indexed)
      for (final (j, t) in s.stops.where((t) => !t._empty).indexed) ...[
        for (final (k, x) in t.items.indexed)
          if (x.checked && x.value.isHelper) '$i.$j.h$k',
        for (final (k, x) in t.tasks.where((x) => x.text.trim().isNotEmpty).indexed)
          if (x.checked) '$i.$j.t$k',
      ],
  };

  // MARK: Moving

  DraftStep? _stepOf(DraftStop stop) => steps.where((s) => s.stops.contains(stop)).firstOrNull;
  DraftStop? stopOf(DraftItem item) =>
      [for (final s in steps) ...s.stops].where((t) => t.items.contains(item)).firstOrNull;

  /// Puts a stop where another one is; the others make room.
  void moveStop(DraftStop stop, DraftStop other) {
    final from = _stepOf(stop), to = _stepOf(other);
    if (stop == other || from == null || to == null) return;
    final at = to.stops.indexOf(other);
    from.stops.remove(stop);
    to.stops.insert(at.clamp(0, to.stops.length), stop);
  }

  /// Puts a stop at the end of another step.
  void moveToStep(DraftStop stop, DraftStep step) {
    final from = _stepOf(stop);
    if (from == null || from == step) return;
    from.stops.remove(stop);
    step.stops.add(stop);
  }

  void moveStep(DraftStep step, DraftStep other) {
    if (step == other) return;
    final at = steps.indexOf(other);
    steps
      ..remove(step)
      ..insert(at, step);
  }

  /// Puts a Pokémon where another one is.
  void moveItem(DraftItem item, DraftItem other) {
    final from = stopOf(item), to = stopOf(other);
    if (item == other || from == null || to == null) return;
    final at = to.items.indexOf(other);
    from.items.remove(item);
    to.items.insert(at.clamp(0, to.items.length), item);
  }

  /// Puts a Pokémon at the end of another stop.
  void moveToStop(DraftItem item, DraftStop stop) {
    final from = stopOf(item);
    if (from == null || from == stop) return;
    from.items.remove(item);
    stop.items.add(item);
  }

  /// One place up or down, into the next step at an end.
  void nudge(DraftStop stop, int way) {
    final step = _stepOf(stop);
    if (step == null) return;
    final i = step.stops.indexOf(stop) + way, k = steps.indexOf(step) + way;
    if (i >= 0 && i < step.stops.length) {
      step.stops
        ..remove(stop)
        ..insert(i, stop);
    } else if (k >= 0 && k < steps.length) {
      step.stops.remove(stop);
      steps[k].stops.insert(way > 0 ? 0 : steps[k].stops.length, stop);
    }
  }
}
