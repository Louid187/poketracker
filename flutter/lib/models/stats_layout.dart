// Port of apple/PokeTracker/Models/StatsLayout.swift: the tiles of the Stats page, in order and with their sizes. Per device.
enum TileSize {
  small('s', 'Small', 2),
  half('h', 'Medium', 3),
  wide('w', 'Wide', 6),
  large('l', 'Large', 6);

  const TileSize(this.raw, this.title, this.columns);
  final String raw, title;

  /// Of six.
  final int columns;
}

enum StatKind {
  today('Done Today', TileSize.half),
  achievements('Achievements', TileSize.half),
  calendar('Hunting Calendar', TileSize.wide),
  goals('Goals', TileSize.half),
  year('Year in Shinies', TileSize.half),
  unique('Unique Shinies', TileSize.small),
  phases('Phases', TileSize.small),
  active('Active Hunts', TileSize.small),
  luck('Luck', TileSize.small),
  average('Average Hunt', TileSize.small),
  normal('Normal', TileSize.small),
  luckiest('Luckiest', TileSize.wide),
  longest('Longest', TileSize.wide),
  unluckiest('Unluckiest', TileSize.wide),
  ranking('Luck Ranking', TileSize.large),
  games('By Game', TileSize.large),
  places('Where They Are Now', TileSize.large),
  methods('By Method', TileSize.large),
  balls('By Ball', TileSize.large),
  types('By Type', TileSize.large);

  const StatKind(this.title, this.usual);
  final String title;
  final TileSize usual;

  /// Not on the usual page.
  bool get isExtra => const [balls, types, unluckiest, ranking].contains(this);

  /// Just a number: nothing more to show in a large tile.
  bool get isNumber => const [unique, phases, active, luck, average, normal].contains(this);
  List<TileSize> get sizes => isNumber ? TileSize.values.sublist(0, 3) : TileSize.values;
}

class StatTile {
  const StatTile(this.id, this.size);
  StatTile.of(StatKind kind, [TileSize? size]) : this(kind.name, size ?? kind.usual);
  StatTile.goal(String goal, [TileSize size = TileSize.wide]) : this('goal/$goal', size);

  /// A kind, or "goal/" and the id of a pinned goal.
  final String id;
  final TileSize size;
  StatKind? get kind => StatKind.values.where((k) => k.name == id).firstOrNull;
  String? get goalID => id.startsWith('goal/') ? id.substring(5) : null;
  List<TileSize> get sizes => kind?.sizes ?? TileSize.values;
  @override
  bool operator ==(Object other) => other is StatTile && other.id == id && other.size == size;
  @override
  int get hashCode => Object.hash(id, size);
  @override
  String toString() => '$id=${size.raw}';
}

class StatsLayout {
  StatsLayout(this.tiles);
  static const key = 'statsLayout';
  final List<StatTile> tiles;

  static StatsLayout get usual => StatsLayout([
    for (final k in StatKind.values)
      if (!k.isExtra) StatTile.of(k),
  ]);

  /// Nothing saved = the usual page. What this version doesn't know is left out.
  factory StatsLayout.read(String raw) {
    if (!raw.startsWith('1;')) return usual;
    final seen = <String>{}, tiles = <StatTile>[];
    for (final part in raw.substring(2).split(',')) {
      final p = part.split('=');
      final size = p.length == 2 ? TileSize.values.where((s) => s.raw == p[1]).firstOrNull : null;
      if (size == null || !seen.add(p[0])) continue;
      final t = StatTile(p[0], size);
      if ((t.kind != null || t.goalID != null) && t.sizes.contains(size)) tiles.add(t);
    }
    return StatsLayout(tiles);
  }
  String get raw => '1;${tiles.join(',')}';

  /// With a tile for every pinned goal. The Goals tile already shows the first one.
  StatsLayout withPins(List<String> pins) {
    final own = tiles.any((t) => t.kind == StatKind.goals) ? pins.skip(1).toList() : pins;
    final list = [
      for (final t in tiles)
        if (t.goalID == null || own.contains(t.goalID)) t,
    ];
    for (final id in own) {
      if (list.any((t) => t.goalID == id)) continue;
      var after = list.lastIndexWhere((t) => t.goalID != null);
      if (after < 0) after = list.indexWhere((t) => t.kind == StatKind.year);
      if (after < 0) after = list.indexWhere((t) => t.kind == StatKind.goals);
      list.insert(after < 0 ? list.length : after + 1, StatTile.goal(id));
    }
    return StatsLayout(list);
  }

  List<StatKind> get missing => [
    for (final k in StatKind.values)
      if (!tiles.any((t) => t.kind == k)) k,
  ];
  void move(String id, String target) {
    final from = tiles.indexWhere((t) => t.id == id), to = tiles.indexWhere((t) => t.id == target);
    if (from != to && from >= 0 && to >= 0) tiles.insert(to, tiles.removeAt(from));
  }

  void moveBy(String id, int steps) {
    final from = tiles.indexWhere((t) => t.id == id), to = from + steps;
    if (from >= 0 && to >= 0 && to < tiles.length) tiles.insert(to, tiles.removeAt(from));
  }

  void resize(String id, TileSize size) {
    final i = tiles.indexWhere((t) => t.id == id);
    if (i >= 0 && tiles[i].sizes.contains(size)) tiles[i] = StatTile(id, size);
  }

  /// The size a corner dragged this far gives. Down counts like to the right, for tiles that already touch the edge.
  static TileSize sizeFrom(TileSize start, double x, double y, double width, List<TileSize> allowed) {
    double edge(TileSize s) => s == TileSize.large ? width + 110 : width * s.columns / 6;
    final to = edge(start) + (x.abs() > y.abs() ? x : y);
    return allowed.reduce((a, b) => (edge(b) - to).abs() < (edge(a) - to).abs() ? b : a);
  }

  /// The tiles of each row for these column counts: (first, one after the last).
  static List<(int, int)> rows(List<int> columns) {
    final rows = <(int, int)>[];
    int start = 0, used = 0;
    for (final (i, c) in columns.indexed) {
      if (used + c > 6) {
        rows.add((start, i));
        start = i;
        used = 0;
      }
      used += c;
    }
    if (start < columns.length) rows.add((start, columns.length));
    return rows;
  }
}
