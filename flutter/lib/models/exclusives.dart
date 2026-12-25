// Port of apple/PokeTracker/Models/Exclusives.swift: two versions and what only one of them has.
import 'catalog.dart';
import 'game.dart';
import 'pokedex.dart';
import 'route_plan.dart';

/// The versions of a game's pair or trio in their usual order.
List<Game> versionGroup(Game g) => [g, ...counterparts(g)]..sort((a, b) => a.index.compareTo(b.index));

typedef VersionRow = ({List<int>? left, List<int>? right});

class VersionPair {
  const VersionPair(this.left, this.right, this.third);
  final Game left, right;

  /// The generation's third version (Crystal, Emerald, Platinum). It has much of both.
  final Game? third;
  List<Game> get games => [left, right];
  String get name => '${left.displayName} · ${right.displayName}';

  /// Oldest first.
  static List<VersionPair> get all {
    final seen = <Game>{}, pairs = <VersionPair>[];
    for (final g in Game.values) {
      if (seen.contains(g)) continue;
      final group = versionGroup(g);
      seen.addAll(group);
      if (group.length < 2 || exclusivesOf(group[0]).isEmpty) continue;
      pairs.add(VersionPair(group[0], group[1], group.length > 2 ? group[2] : null));
    }
    return pairs;
  }

  /// The pair of the game played last, else the newest one.
  static VersionPair? start(Game? game) =>
      all.where((p) => p.games.contains(game) || p.third == game && game != null).firstOrNull ?? all.lastOrNull;

  /// Ids that belong together by evolution, earliest stage first, in Dex order.
  static List<List<int>> lines(List<int> ids) {
    final all = ids.toSet(), d = Pokedex.shared;
    int? before(int id) {
      final e = d.entry(id);
      if (e == null) return null;
      for (final v in evolutions) {
        if (v['to'] != id && v['to'] != e.dex) continue;
        for (final int f in v['from']) {
          if (all.contains(f) && f != id) return f;
        }
      }
      int? from = e.from;
      final path = <int>{};
      while (from != null && path.add(from)) {
        if (all.contains(from)) return from;
        from = d.entry(from)?.from;
      }
      return null;
    }

    final found = <int, List<(int, int)>>{};
    for (final id in ids) {
      var root = id, stage = 0;
      while (stage < 3) {
        final earlier = before(root);
        if (earlier == null) break;
        root = earlier;
        stage++;
      }
      (found[root] ??= []).add((id, stage));
    }
    int order(List<int> a, List<int> b) {
      for (int i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return a[i].compareTo(b[i]);
      }
      return 0;
    }

    return [
      for (final l in found.values)
        [
          for (final (id, _) in l..sort((a, b) => order([a.$2, dex(a.$1), a.$1], [b.$2, dex(b.$1), b.$1]))) id,
        ],
    ]..sort((a, b) => order([dex(a[0]), a[0]], [dex(b[0]), b[0]]));
  }

  static final _known = <Game, List<List<int>>>{};
  static List<List<int>> linesOf(Game g) => _known[g] ??= lines(exclusivesOf(g));

  /// Both versions side by side, counterparts in the same row, in the left version's Dex order. What has none comes last.
  static List<VersionRow> rows(List<List<int>> left, List<List<int>> right) {
    final facing = <int, List<int>>{};
    final openLeft = {for (final l in left) l[0]: l}, openRight = {for (final l in right) l[0]: l};
    for (final pair in facingPairs) {
      for (final (int a, int b) in [(pair[0], pair[1]), (pair[1], pair[0])]) {
        if (openLeft[a] != null && openRight[b] != null) {
          facing[a] = openRight.remove(b)!;
          openLeft.remove(a);
        }
      }
    }
    final aloneL = left.where((l) => openLeft[l[0]] != null).toList();
    final aloneR = right.where((l) => openRight[l[0]] != null).toList();
    return [
      for (final l in left)
        if (facing[l[0]] case final List<int> r) (left: l, right: r),
      for (int i = 0; i < aloneL.length || i < aloneR.length; i++)
        (left: aloneL.elementAtOrNull(i), right: aloneR.elementAtOrNull(i)),
    ];
  }
}
