// Port of apple/PokeTracker/Models/Safari.swift: how catching works in the Safari Zones and the Great Marsh (assets/safari.json).
import 'dart:convert';
import 'dart:math';

import 'catalog.dart';
import 'game.dart';

const safariBlocks = {'plains': 'grass', 'forest': 'bug', 'peak': 'rock', 'water': 'water'};
const throwNames = {
  'ball': 'Ball',
  'bait': 'Bait',
  'mud': 'Mud',
  'rock': 'Rock',
  'near': 'Go Near',
  'block': 'Pokéblock',
};

/// Oldest first.
List<Game> get safariGames => Game.values.where((g) => safariBook['games'][g.raw] != null).toList();
List<int> safariPokemon(Game g) => [
  for (final k in (safariBook['games'][g.raw]?['pokemon'] as Map? ?? {}).keys) int.parse(k),
];
SafariOdds? safariOdds(int id, Game g) {
  final zone = safariBook['games'][g.raw];
  final List? rate = zone?['pokemon']['$id'];
  return rate == null ? null : SafariOdds(safariBook['rules'][zone['rules']], rate[0], rate.length > 1 ? rate[1] : 0);
}

int safariBalls(Game g) => safariBook['rules'][safariBook['games'][g.raw]?['rules']]?['balls'] ?? 30;

/// What the zone is called in the encounter data.
String safariZone(Game g) => switch (g) {
  Game.diamond || Game.pearl || Game.platinum => 'Great Marsh',
  Game.heartGold || Game.soulSilver => 'Johto Safari Zone',
  _ => 'Safari Zone',
};

/// How often a block of this kind counts after so many days.
int blockTimes(String kind, int days) => max(
  1,
  (safariBook['johto']['days'][kind == 'water' ? 'waterside' : kind] as List? ?? []).where((d) => d <= days).length,
);

/// The points a Pokémon needs in Johto, the fewest first; empty if it is also there without blocks.
Map<String, int> blockNeeds(int pokemon, Map file) {
  Map<String, int>? best;
  int sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);
  for (final loc in file['locations']) {
    if (loc['name'] != 'Johto Safari Zone') continue;
    for (final area in loc['areas']) {
      for (final t in area['tables']) {
        for (final e in t['entries']) {
          if (e['p'] != pokemon) continue;
          final need = <String, int>{};
          for (final String c in e['c'] ?? []) {
            final m = RegExp(r'^johto-safari-blocks-(\w+)-min-(\d+)$').firstMatch(c);
            if (m != null && safariBlocks.containsKey(m[1])) need[m[1]!] = int.parse(m[2]!);
          }
          if (best == null || sum(need) < sum(best)) best = need;
        }
      }
    }
  }
  return best ?? {};
}

class SafariState {
  SafariState(
    this.hold,
    this.flee, {
    this.mood = 'watching',
    this.lasts = const [],
    this.nears = 0,
    this.blocks = 0,
    this.taste,
  });

  /// Hoenn and Kanto: the games' factors, 0 to 20. Sinnoh and Johto: stages, −6 to 6.
  final int hold, flee, nears, blocks;
  final String mood;

  /// Kanto: how likely the mood lasts 1 to 6 more turns, in percent.
  final List<int> lasts;

  /// Hoenn: how it took the last Pokéblock.
  final String? taste;
  SafariState copy({int? hold, int? flee, String? mood, List<int>? lasts, int? nears, int? blocks, String? taste}) =>
      SafariState(
        hold ?? this.hold,
        flee ?? this.flee,
        mood: mood ?? this.mood,
        lasts: lasts ?? this.lasts,
        nears: nears ?? this.nears,
        blocks: blocks ?? this.blocks,
        taste: taste ?? this.taste,
      );
  late final String key = '$hold,$flee,$mood,${lasts.join('.')},$nears,$blocks,$taste';
}

typedef Outcome = ({double chance, SafariState state, String? mood});

/// The chances against one Pokémon. It decides to flee before the throw counts, so a throw only changes the next turn.
class SafariOdds {
  SafariOdds(this.rules, this.rate, this.flee);
  final Map rules;
  final int rate, flee;
  bool get _staged => rules['stages'] != null;
  bool get _kanto => rules['rockFlee'] != null;
  int get _limit => rules['max'] ?? 20;
  int _factor(int rate) {
    final int a = rules['scale']?[0] ?? 100, b = rules['scale']?[1] ?? 1275;
    return rate * a ~/ b;
  }

  List<String> get throws => _staged
      ? const ['ball', 'bait', 'mud']
      : _kanto
      ? const ['ball', 'bait', 'rock']
      : const ['ball', 'block', 'near'];

  SafariState get start => _staged
      ? SafariState(0, 0)
      : SafariState(_factor(rate), _kanto ? max(rules['minFlee'] ?? 2, _factor(flee)) : rules['startFlee'] ?? 3);

  /// One ball. Four checks, as with every ball of that time.
  double catchChance(SafariState s) {
    final int r = _staged
        ? rate * (rules['stages'][s.hold + 6][0] as int) ~/ rules['stages'][s.hold + 6][1]
        : s.hold * ((rules['scale']?[1] ?? 1275) as int) ~/ (rules['scale']?[0] ?? 100);
    final odds = min(255, r) * 15 ~/ 10 ~/ 3;
    if (odds <= 0) return 0;
    if (odds > 254) return 1;
    int root(int n) => sqrt(n).toInt();
    return pow(min(1, (1048560 ~/ root(root(16711680 ~/ odds))) / 65536), 4).toDouble();
  }

  /// In one turn.
  double fleeChance(SafariState s) {
    if (_staged) {
      final List stage = rules['stages'][s.flee + 6];
      return min(1, (min(255, flee * (stage[0] as int) ~/ stage[1]) + 1) / 255);
    }
    final int f = switch (s.mood) {
      'angry' => min(_limit, s.flee * ((rules['rockFlee'] ?? 2) as int)),
      'eating' => max(1, s.flee ~/ ((rules['baitFlee'] ?? 4) as int)),
      _ => s.flee,
    };
    return min(1, f * (rules['fleePercent'] ?? 5) / 100);
  }

  /// Where a throw can lead if the Pokémon stays, the most likely first.
  List<Outcome> outcomes(SafariState s, String t) {
    if (_staged) {
      final rule = t == 'bait' || t == 'mud' ? rules[t] : null;
      if (rule == null) return [(chance: 1, state: s, mood: null)];
      SafariState moved(SafariState s, Map m) => SafariState(
        (s.hold + ((m['catch'] ?? 0) as int)).clamp(-6, 6),
        (s.flee + ((m['flee'] ?? 0) as int)).clamp(-6, 6),
      );
      final double often = (rules['oftenPercent'] ?? 90) / 100;
      final always = moved(s, rule['always']);
      return [
        (chance: often.toDouble(), state: moved(always, rule['often']), mood: null),
        (chance: 1 - often, state: always, mood: null),
      ];
    }
    if (_kanto) {
      var n = s;
      if (t != 'ball') {
        final turns = rules['turns'] ?? [2, 6], mood = t == 'bait' ? 'eating' : 'angry';
        // More throws of the same add up.
        final old = s.mood == mood ? [0, ...s.lasts] : [1, 0, 0, 0, 0, 0, 0], sum = List.filled(7, 0.0);
        for (final (i, p) in old.indexed) {
          if (p <= 0) continue;
          for (int more = turns[0]; more <= turns[1]; more++) {
            sum[min(6, i + more)] += p;
          }
        }
        n = s.copy(
          mood: mood,
          lasts: _percent(sum.sublist(1)),
          hold: t == 'bait' ? max(rules['baitMinCatch'] ?? 3, s.hold ~/ 2) : min(_limit, s.hold * 2),
        );
      }
      if (n.mood == 'watching') return [(chance: 1, state: n, mood: 'watching')];
      // Its turn takes one off.
      final ends = n.lasts[0] / max(1, n.lasts.fold(0, (a, b) => a + b));
      final over = n.copy(mood: 'watching', lasts: [], hold: n.mood == 'angry' ? _factor(rate) : null);
      final on = n.copy(lasts: _percent([...n.lasts.skip(1), 0]));
      final list = <Outcome>[
        (chance: 1 - ends, state: on, mood: n.mood),
        (chance: ends, state: over, mood: 'watching'),
      ].where((o) => o.chance > 0).toList();
      return list.length > 1 && list[1].chance > list[0].chance ? list.reversed.toList() : list;
    }
    if (t == 'near') {
      final i = min(s.nears, 3);
      return [
        (
          chance: 1,
          state: s.copy(
            hold: min(_limit, s.hold + ((rules['nearCatch']?[i] ?? 0) as int)),
            flee: min(_limit, s.flee + ((rules['nearFlee']?[i] ?? 0) as int)),
            nears: min(3, s.nears + 1),
          ),
          mood: null,
        ),
      ];
    }
    if (t == 'block') {
      // One taste: 17 of 25 natures don't mind it, 4 like it, 4 don't. The same one is always taken the same way,
      // and after one it ignores comes another taste.
      final ways = switch (s.taste) {
        null => [(.68, 'curious'), (.16, 'enthralled'), (.16, 'ignored')],
        'ignored' => [(.75, 'curious'), (.25, 'enthralled')],
        final same => [(1.0, same)],
      };
      return [for (final (c, m) in ways) (chance: c, state: _fed(s, m), mood: m)];
    }
    return [(chance: 1, state: s, mood: null)];
  }

  SafariState _fed(SafariState s, String mood) {
    final int off = rules['pokeblock']?[mood]?[min(s.blocks, 2)] ?? 0;
    // Taking off exactly what is left makes it 0: then it can't flee at all (a bug of the games).
    return s.copy(
      taste: mood,
      blocks: min(3, s.blocks + 1),
      flee: s.flee > 1
          ? s.flee < off
                ? 1
                : s.flee - off
          : s.flee,
    );
  }

  /// Any answer the game can give, also an unlikely one.
  SafariState after(String t, String? mood, SafariState s) {
    if (t == 'block' && mood != null) return _fed(s, mood);
    final all = outcomes(s, t);
    return (all.where((o) => o.mood == mood).firstOrNull ?? all[0]).state;
  }

  static List<int> _percent(List<num> list) {
    final sum = list.fold<double>(0, (a, b) => a + b);
    return [for (final v in list) sum > 0 ? (v / sum * 100).round() : 0];
  }

  /// Balls and nothing else.
  double onlyBalls(SafariState s, int balls) {
    final q = catchChance(s), stay = (1 - q) * (1 - fleeChance(s));
    return [for (int i = 0; i < balls; i++) q * pow(stay, i)].fold(0, (a, b) => a + b);
  }
}

class Advice {
  Advice(this.chances, this.best, this.plan);

  /// The chance to catch it in the end, if this is thrown now and the best after it.
  final Map<String, double> chances;
  final String best;
  double get chance => chances[best] ?? 0;

  /// The best throws if everything goes the likeliest way, the same ones in a row together.
  final List<(String thrown, int times)> plan;
}

/// Finds the best throw by going through everything that can happen.
class SafariSolver {
  SafariSolver(this.odds);
  final SafariOdds odds;
  final _known = <String, double>{};

  /// Throws without a ball that can follow each other. More never helps.
  static const _rest = 3;

  double _value(String t, int balls, SafariState s, int rest) {
    final stays = 1 - odds.fleeChance(s);
    if (t == 'ball') {
      final q = odds.catchChance(s);
      if (balls <= 1 || q >= 1 || stays <= 0) return balls > 0 ? q : 0;
      return q +
          (1 - q) * stays * odds.outcomes(s, t).fold(0.0, (n, o) => n + o.chance * _best(balls - 1, o.state, _rest));
    }
    if (stays <= 0 || balls <= 0) return 0;
    return stays * odds.outcomes(s, t).fold(0.0, (n, o) => n + o.chance * _best(balls, o.state, rest - 1));
  }

  double _best(int balls, SafariState s, int rest) {
    if (balls <= 0) return 0;
    final key = '$balls|$rest|${s.key}', old = _known[key];
    if (old != null) return old;
    double v = 0;
    for (final t in odds.throws) {
      if (t == 'ball' || rest > 0) v = max(v, _value(t, balls, s, rest));
    }
    return _known[key] = v;
  }

  (Map<String, double>, String) _chances(int balls, SafariState s, int rest) {
    final all = {
      for (final t in odds.throws)
        if (t == 'ball' || rest > 0) t: _value(t, balls, s, rest),
    };
    // A ball unless something else is really better.
    final top = all.entries.reduce((a, b) => b.value > a.value ? b : a);
    return (all, top.value > (all['ball'] ?? 0) + .0005 ? top.key : 'ball');
  }

  Advice advice(int balls, SafariState state, [int steps = 8]) {
    // Every ball count in turn, so that no call goes deep.
    for (int n = 1; n < balls; n++) {
      _best(n, state, _rest);
    }
    final now = _chances(balls, state, _rest), line = <String>[];
    var s = state, left = balls, free = _rest;
    while (line.length < steps && left > 0) {
      final t = line.isEmpty ? now.$2 : _chances(left, s, free).$2;
      line.add(t);
      if (t == 'ball') {
        left--;
        free = _rest;
      } else {
        free--;
      }
      s = odds.outcomes(s, t)[0].state;
    }
    final plan = <(String, int)>[];
    for (final t in line) {
      if (plan.isNotEmpty && plan.last.$1 == t) {
        plan.last = (t, plan.last.$2 + 1);
      } else {
        plan.add((t, 1));
      }
    }
    return Advice(now.$1, now.$2, plan);
  }
}

/// A visit to a game's Safari Zone: the balls left, and the Pokémon in front of you. Kept per device.
class SafariVisit {
  SafariVisit([this.balls = 30]);
  static const setting = 'safariVisits';
  int balls, caught = 0, fled = 0;
  int? pokemon, days;
  List<({String thrown, String? mood})> turns = [];

  /// Johto: the blocks placed, and the days they have been there.
  Map<String, int>? blocks;

  static Map _all(String saved) {
    try {
      return jsonDecode(saved) as Map;
    } catch (_) {
      return {};
    }
  }

  factory SafariVisit.of(Game g, String saved) {
    final j = _all(saved)[g.raw];
    if (j is! Map) return SafariVisit();
    return SafariVisit(j['balls'] ?? 30)
      ..caught = j['caught'] ?? 0
      ..fled = j['fled'] ?? 0
      ..pokemon = j['pokemon']
      ..days = j['days']
      ..blocks = j['blocks'] == null ? null : Map<String, int>.from(j['blocks'])
      ..turns = [for (final t in j['turns'] ?? []) (thrown: t['thrown'], mood: t['mood'])];
  }
  Map<String, dynamic> toJson() => {
    'balls': balls,
    'caught': caught,
    'fled': fled,
    'pokemon': ?pokemon,
    'days': ?days,
    'blocks': ?blocks,
    'turns': [
      for (final t in turns) {'thrown': t.thrown, 'mood': ?t.mood},
    ],
  };
  String saving(Game g, String saved) => jsonEncode({..._all(saved), g.raw: toJson()});

  List<({String thrown, String? mood})> against(int id) => pokemon == id ? turns : [];
  SafariState state(int id, SafariOdds odds) => against(id).fold(odds.start, (s, t) => odds.after(t.thrown, t.mood, s));

  void add(String t, int id, SafariOdds odds) {
    if (t == 'ball' && balls <= 0) return;
    if (pokemon != id) {
      pokemon = id;
      turns = [];
    }
    turns.add((thrown: t, mood: odds.outcomes(state(id, odds), t).first.mood));
    if (t == 'ball') balls--;
  }

  void undo() {
    if (turns.isNotEmpty && turns.removeLast().thrown == 'ball') balls++;
  }

  /// The ball that caught it is the last one thrown; without one, one more goes.
  void end(int id, bool got) {
    if (got) {
      if (against(id).lastOrNull?.thrown != 'ball') balls = max(0, balls - 1);
      caught++;
    } else {
      fled++;
    }
    pokemon = null;
    turns = [];
  }

  /// Blocks and days stay.
  void restart(int n) {
    balls = n;
    caught = 0;
    fled = 0;
    pokemon = null;
    turns = [];
  }
}
