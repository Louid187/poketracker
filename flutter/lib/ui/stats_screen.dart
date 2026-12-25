import 'features.dart';
import 'record_detail_screen.dart';

// Port of apple/PokeTracker/Features/Stats/StatsView.swift.
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';

import '../data/app_store.dart';
import '../models/catalog.dart';
import '../models/caught_record.dart';
import '../models/game.dart';
import '../models/pokedex.dart';
import '../models/stats.dart';
import '../models/stats_layout.dart';
import '../models/terms.dart';
import 'pokemon_records_screen.dart';
import 'scope.dart';
import 'sprite_view.dart';

List<String> statsTypes(BuildContext c) => ownTypes(AppScope.of(c), 'stats', const ['electric', 'fire']);
const tileGreen = Color.fromRGBO(20, 107, 64, 1);
const tileBlue = Color.fromRGBO(31, 82, 158, 1);
const tileGold = Color.fromRGBO(140, 97, 13, 1);
const tilePurple = Color.fromRGBO(102, 51, 153, 1);
const tileGray = Color.fromRGBO(43, 43, 43, 1);

/// One color with a darker corner, behind white text.
class ColorTile extends StatelessWidget {
  const ColorTile({super.key, required this.color, required this.child, this.height, this.radius = 18, this.onTap});
  final Color color;
  final Widget child;
  final double? height;
  final double radius;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), text = look.colored ? Colors.white : look.primary;
    final box = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CustomPaint(
        painter: _Corner(look.colored ? color : look.card, look.colored),
        child: Container(
          height: height,
          padding: const EdgeInsets.all(13),
          alignment: Alignment.centerLeft,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: text),
            child: IconTheme.merge(
              data: IconThemeData(color: text),
              child: child,
            ),
          ),
        ),
      ),
    );
    return onTap == null ? box : Tap(radius: radius, onTap: onTap, child: box);
  }
}

class _Corner extends CustomPainter {
  _Corner(this.color, this.corner);
  final Color color;
  final bool corner;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    if (!corner) return;
    canvas.drawPath(
      Path()
        ..moveTo(size.width, size.height * .25)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width * .3, size.height)
        ..close(),
      Paint()..color = Colors.black.withValues(alpha: .18),
    );
  }

  @override
  bool shouldRepaint(_Corner old) => old.color != color || old.corner != corner;
}

/// A tile that already shows what is behind it.
class LiveTile extends StatelessWidget {
  const LiveTile(this.title, this.color, this.onTap, this.children, {super.key, this.height = 126});
  final String title;
  final Color color;
  final VoidCallback onTap;
  final List<Widget> children;
  final double height;
  @override
  Widget build(BuildContext context) => ColorTile(
    color: color,
    height: height,
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Opacity(
          opacity: .85,
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.subheadline.bold),
        ),
        const Spacer(),
        for (final c in children)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: c is Text ? FittedBox(fit: BoxFit.scaleDown, child: c) : c,
          ),
      ],
    ),
  );
}

const topNumbers = {
  'shinies': 'Shinies',
  'unique': 'Unique Shinies',
  'encounters': 'Encounters',
  'time': 'Time Hunted',
  'normal': 'Normal',
  'luck': 'Luck',
};
const topFaces = {'latest': 'Latest', 'luckiest': 'Luckiest', 'longest': 'Longest'};

List<String> pinnedGoals(AppStore s) => [
  for (final key in s.local('pinnedGoals').split(','))
    if (goalTitles[key.split('.').last] != null) key,
];

/// A row of the lists: By Game, By Ball and so on.
typedef StatRow = ({
  String title,
  Widget name,
  int count,
  Color color,
  Widget? picture,
  bool Function(CaughtRecord) matches,
});

/// Everything the tiles count.
class StatsData {
  StatsData(this.store)
    : excluded = {for (final raw in store.randomShinyExcludedGames) ?Game.fromRaw(raw)},
      shinies = store.records.where((r) => r.isShiny).toList();
  final AppStore store;
  final Set<Game> excluded;
  final List<CaughtRecord> shinies;
  late final stats = ShinyStats(shinies, store.hunts, randomShinyExcluded: excluded);
  late final int normal = {
    for (final r in store.records)
      if (!r.isShiny) r.currentPokemonID,
  }.length;
  late final double? lucky = () {
    final list = shinies.map(luck).whereType<double>().toList();
    return list.isEmpty ? null : list.reduce((a, b) => a + b) / list.length;
  }();
  (String, String) get luckText => lucky == null
      ? ('–', 'Luck')
      : (Format.percent(lucky! >= .5 ? lucky! : 1 - lucky!), lucky! >= .5 ? 'Luckier Than' : 'Unluckier Than');

  (String, String) top(String n) => switch (n) {
    'unique' => (Format.number(stats.uniquePokemon), 'Unique Shinies'),
    'encounters' => (Format.number(stats.totalEncounters), 'Encounters'),
    'time' => (Format.duration(stats.totalSeconds), 'Time Hunted'),
    'normal' => (Format.number(normal), 'Normal'),
    'luck' => luckText,
    _ => (Format.number(stats.totalShinies), stats.totalShinies == 1 ? 'Shiny' : 'Shinies'),
  };

  /// Nothing to show yet; the tile only stands there while editing.
  bool isEmpty(StatKind? kind) => switch (kind) {
    StatKind.luck => lucky == null,
    StatKind.average => stats.averageSeconds == null,
    StatKind.luckiest => stats.luckiest == null,
    StatKind.longest => stats.longest == null,
    StatKind.unluckiest => stats.unluckiest == null,
    StatKind.ranking => stats.ranking.isEmpty,
    StatKind.games || StatKind.places || StatKind.methods || StatKind.balls || StatKind.types => rows(kind!).isEmpty,
    _ => false,
  };

  static Color gameColor(Game g) => Color(0xff000000 | int.parse(g.table['color'].substring(1), radix: 16));
  static List<(String, int)> counted(Iterable<String> keys) {
    final m = <String, int>{};
    for (final k in keys) {
      m[k] = (m[k] ?? 0) + 1;
    }
    return [for (final e in m.entries) (e.key, e.value)]
      ..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1));
  }

  List<StatRow> rows(StatKind kind) => switch (kind) {
    StatKind.games => [
      for (final (g, n) in stats.byGame)
        (
          title: g.displayName,
          name: gameText(g),
          count: n,
          color: gameColor(g),
          picture: gameImage(g),
          matches: (r) => r.game == g,
        ),
    ],
    StatKind.places => [
      for (final (l, n) in stats.byLocation)
        () {
          final g = Game.values.where((g) => g.displayName == l).firstOrNull;
          return (
            title: l,
            name: g == null ? Text(l) : gameText(g),
            count: n,
            color: g == null ? Colors.white : gameColor(g),
            picture: null,
            matches: (CaughtRecord r) => r.location.displayName == l,
          );
        }(),
    ],
    StatKind.methods => [
      for (final (m, n) in stats.byMethod)
        (
          title: m,
          name: Text(m),
          count: n,
          color: systemYellow,
          picture: null,
          matches: (r) => r.methodName == m && !(r.isChance && excluded.contains(r.game)),
        ),
    ],
    StatKind.balls => [
      for (final (id, n) in counted([for (final r in shinies) ?(r.extra['ball'] as String?)]))
        () {
          final String name = balls.where((b) => b['id'] == id).firstOrNull?['name'] ?? id;
          return (
            title: name,
            name: Text(name),
            count: n,
            color: systemRed,
            picture: ballImage(id),
            matches: (CaughtRecord r) => r.extra['ball'] == id,
          );
        }(),
    ],
    StatKind.types => [
      for (final (t, n) in counted([for (final r in shinies) ...?Pokedex.shared.entry(r.currentPokemonID)?.types]))
        (
          title: typeName(t),
          name: Text(typeName(t)),
          count: n,
          color: typeColor(t),
          picture: null,
          matches: (r) => Pokedex.shared.entry(r.currentPokemonID)?.types.contains(t) == true,
        ),
    ],
    _ => const [],
  };
}

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsState();
}

class _StatsState extends State<StatsScreen> {
  bool editing = false;
  String? dragging;
  DateTime moved = DateTime(0);

  /// The corner being pulled: how far, from which size.
  Offset pulled = Offset.zero;
  TileSize? start;
  final keys = <String, GlobalKey>{};

  Widget number((String, String) n) => Expanded(child: TopNumber(n.$1, n.$2));

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), d = StatsData(s), pins = pinnedGoals(s);
    final layout = StatsLayout.read(s.local(StatsLayout.key)).withPins(pins);
    void save() => s.setLocal(StatsLayout.key, layout.raw);
    final top = topNumbers.containsKey(s.local('statsTopNumber')) ? s.local('statsTopNumber') : 'shinies';
    final face = topFaces.containsKey(s.local('statsTopPokemon')) ? s.local('statsTopPokemon') : 'latest';
    final dated = d.shinies.where((r) => !r.dateUnknown).toList()..sort((a, b) => a.date.compareTo(b.date));
    final shown = switch (face) {
      'luckiest' => d.stats.luckiest,
      'longest' => d.stats.longest,
      _ => dated.lastOrNull ?? d.shinies.lastOrNull,
    };
    void remove(StatTile t) {
      // A goal's own tile is its pin.
      if (t.goalID != null) s.setLocal('pinnedGoals', pins.where((p) => p != t.goalID).join(','));
      layout.tiles.removeWhere((x) => x.id == t.id);
      save();
    }

    final tiles = [
      for (final t in layout.tiles)
        if (editing || !d.isEmpty(t.kind)) t,
    ];
    final big = d.top(top);
    return OpenPage(
      title: 'Stats',
      types: statsTypes(context),
      topRoom: 34,
      pullsSearch: !editing,
      actions: [
        BarButton(
          editing ? 'Done' : 'Edit Stats',
          editing ? Sym.check : Sym.edit,
          () => setState(() => editing = !editing),
          on: editing,
        ),
      ],
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(big.$1, style: Txt.huge(104)),
                    ),
                    Text(big.$2, style: Txt.title2),
                  ],
                ),
              ),
              Column(
                children: [
                  if (shown != null)
                    Tap(
                      radius: 20,
                      label: '${topFaces[face]}, ${shown.displayName}',
                      onTap: editing ? null : () => openPage<void>(context, RecordDetailScreen(recordID: shown.id)),
                      child: SpriteView(id: recordSlot(shown), shiny: true, size: editing ? 104 : 144),
                    ),
                  if (editing)
                    OpenChip.text(
                      'Change',
                      items: () => [
                        const Item.heading('Number'),
                        for (final e in topNumbers.entries)
                          Item(e.value, null, () => s.setLocal('statsTopNumber', e.key), on: e.key == top),
                        const Item.line(),
                        const Item.heading('Pokémon'),
                        for (final e in topFaces.entries)
                          Item(e.value, null, () => s.setLocal('statsTopPokemon', e.key), on: e.key == face),
                      ],
                    ),
                ],
              ),
            ],
          ),
          Row(
            children: [
              // What is big doesn't stand here again.
              for (final n in ['encounters', 'time']) number(d.top(n == top ? 'shinies' : n)),
              if (d.stats.averageEncounters != null) number((Format.number(d.stats.averageEncounters!), 'Per Shiny')),
            ],
          ),
        ],
      ),
      children: [
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final gap = editing ? 14.0 : 8.0, unit = (box.maxWidth - gap * 5) / 6;
            Widget tile(StatTile t) {
              final width = unit * t.size.columns + gap * (t.size.columns - 1);
              final view = StatTileView(t, d);
              return SizedBox(
                width: width,
                child: editing ? edit(t, view, width, box.maxWidth, layout, save, remove) : view,
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: gap,
              children: [
                for (final (from, to) in StatsLayout.rows([for (final t in tiles) t.size.columns]))
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: gap,
                      children: [for (final t in tiles.sublist(from, to)) tile(t)],
                    ),
                  ),
              ],
            );
          },
        ),
        if (editing) ...[
          if (layout.missing.isNotEmpty) ...[
            const DexHeading('Add'),
            TileGrid(
              min: 150,
              children: [
                for (final k in layout.missing)
                  OpenCard(
                    radius: 14,
                    strength: .1,
                    onTap: () {
                      layout.tiles.add(StatTile.of(k));
                      save();
                    },
                    child: Row(
                      spacing: 8,
                      children: [
                        Icon(Sym.add, size: 18, color: systemGreen),
                        Expanded(
                          child: Text(
                            k.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Txt.subheadline.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextButton(
              onPressed: s.local(StatsLayout.key).isEmpty && top == 'shinies' && face == 'latest'
                  ? null
                  : () {
                      for (final k in [StatsLayout.key, 'statsTopNumber', 'statsTopPokemon']) {
                        s.setLocal(k, '');
                      }
                    },
              child: Text('Reset', style: TextStyle(color: systemRed)),
            ),
          ),
        ],
      ],
    );
  }

  /// A tile while the page is edited: drag it, the minus takes it away, the corner makes it bigger or smaller.
  Widget edit(
    StatTile t,
    Widget view,
    double width,
    double page,
    StatsLayout layout,
    VoidCallback save,
    void Function(StatTile) remove,
  ) {
    final title = t.kind?.title ?? goalTitles[t.goalID?.split('.').last] ?? '';
    Widget knob(IconData icon) => Container(
      width: 26,
      height: 26,
      margin: const EdgeInsets.all(5),
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 3)],
      ),
      child: Icon(icon, size: 13, color: Colors.black),
    );
    void size(TileSize to) {
      if (to == t.size) return;
      HapticFeedback.selectionClick();
      layout.resize(t.id, to);
      save();
    }

    final still = IgnorePointer(child: view);
    final feedback = Material(
      color: Colors.transparent,
      child: SizedBox(
        width: width,
        child: Opacity(opacity: .9, child: still),
      ),
    );
    final away = Opacity(opacity: .25, child: still);
    void ended([_]) => setState(() => dragging = null);
    final drag = onWindows
        ? Draggable<String>(
            data: t.id,
            feedback: feedback,
            childWhenDragging: away,
            onDragStarted: () => setState(() => dragging = t.id),
            onDragEnd: ended,
            child: still,
          )
        : LongPressDraggable<String>(
            data: t.id,
            delay: const Duration(milliseconds: 250),
            feedback: feedback,
            childWhenDragging: away,
            onDragStarted: () => setState(() => dragging = t.id),
            onDragEnd: ended,
            child: still,
          );
    return DragTarget<String>(
      key: keys[t.id] ??= GlobalKey(),
      onMove: (m) {
        // Tiles of different sizes would swap back and forth.
        if (m.data == t.id || DateTime.now().difference(moved).inMilliseconds < 300) return;
        moved = DateTime.now();
        layout.move(m.data, t.id);
        save();
      },
      builder: (_, _, _) => Semantics(
        label: '$title, ${t.size.title}',
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Move Up'): () {
            layout.moveBy(t.id, -1);
            save();
          },
          const CustomSemanticsAction(label: 'Move Down'): () {
            layout.moveBy(t.id, 1);
            save();
          },
        },
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.passthrough,
          children: [
            drag,
            if (dragging != t.id) ...[
              Positioned(
                left: -12,
                top: -12,
                child: Tap(
                  radius: 18,
                  tip: 'Remove',
                  label: 'Remove $title',
                  onTap: () => remove(t),
                  child: knob(Sym.minus),
                ),
              ),
              Positioned(
                right: -10,
                bottom: -10,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeUpLeftDownRight,
                  child: GestureDetector(
                    onTap: () => size(t.sizes[(t.sizes.indexOf(t.size) + 1) % t.sizes.length]),
                    onPanStart: (_) {
                      start = t.size;
                      pulled = Offset.zero;
                    },
                    onPanUpdate: (v) {
                      pulled += v.delta;
                      size(StatsLayout.sizeFrom(start ?? t.size, pulled.dx, pulled.dy, page, t.sizes));
                    },
                    onPanEnd: (_) => start = null,
                    child: Semantics(button: true, label: 'Size of $title', child: knob(Icons.open_in_full)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A number with its name below.
class TopNumber extends StatelessWidget {
  const TopNumber(this.value, this.title, {super.key});
  final String value, title;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(value, style: Txt.title2),
      ),
      Opacity(
        opacity: .7,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(title, style: Txt.caption.bold),
        ),
      ),
    ],
  );
}

/// One tile of the Stats page in its size.
class StatTileView extends StatelessWidget {
  const StatTileView(this.tile, this.data, {super.key});
  final StatTile tile;
  final StatsData data;
  TileSize get size => tile.size;
  bool get wide => size.index >= TileSize.wide.index;
  double get height => size == TileSize.small
      ? 92
      : size == TileSize.large
      ? 210
      : 126;

  @override
  Widget build(BuildContext context) => switch (tile.kind) {
    StatKind.today => today(context),
    StatKind.achievements => achievements(context),
    StatKind.calendar => calendar(context),
    StatKind.goals => goal(context, pinnedGoals(data.store).firstOrNull, () => openPage<void>(context, goalScreen())),
    StatKind.year => year(context),
    StatKind.luckiest => record(context, 'Luckiest', data.stats.luckiest, byLuck: true),
    StatKind.longest => record(context, 'Longest', data.stats.longest),
    StatKind.unluckiest => record(context, 'Unluckiest', data.stats.unluckiest, byLuck: true),
    StatKind.ranking => ranking(context),
    StatKind.games || StatKind.places || StatKind.methods || StatKind.balls || StatKind.types => list(context),
    null => goal(context, tile.goalID, () => openPage<void>(context, goalPage(tile.goalID!))),
    _ => fact(context),
  };

  Widget fit(Widget child) => Align(
    alignment: Alignment.centerLeft,
    child: FittedBox(fit: BoxFit.scaleDown, child: child),
  );
  Widget big(String text, [double points = 38]) =>
      fit(Text(text, style: Txt.huge(size == TileSize.small ? 28 : points)));
  Widget small(String text) => fit(Opacity(opacity: .8, child: Text(text, style: Txt.caption.bold)));

  Widget box(
    String title,
    Color color,
    VoidCallback? onTap,
    List<Widget> children, {
    double? min,
    List<String>? types,
  }) {
    final inner = ConstrainedBox(
      constraints: BoxConstraints(minHeight: math.max(0, (min ?? height) - 26)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: 6,
        children: [
          Opacity(
            opacity: .85,
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.subheadline.bold),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: children),
        ],
      ),
    );
    if (types != null) {
      return Tap(
        radius: 18,
        onTap: onTap,
        child: TypeTile(
          types: types,
          radius: 18,
          child: Padding(padding: const EdgeInsets.all(13), child: inner),
        ),
      );
    }
    return ColorTile(color: color, onTap: onTap, child: inner);
  }

  Widget row(List<(String, String)> numbers) =>
      Row(spacing: 6, children: [for (final (v, t) in numbers) Expanded(child: TopNumber(v, t))]);

  Widget today(BuildContext c) {
    final s = data.store, key = dayKey(DateTime.now());
    final now = s.liveDays.where((d) => d['day'] == key).toList();
    final count = now.fold<int>(0, (n, d) => n + (d['encounters'] as int));
    final seconds = now.fold<double>(0, (n, d) => n + d['seconds']);
    final caught = s.records.where((r) => !r.dateUnknown && dayKey(r.date) == key).toList();
    final shiny = caught.where((r) => r.isShiny).length, word = count == 1 ? 'Encounter' : 'Encounters';
    final hunts = <String, int>{};
    for (final d in now) {
      hunts['${d['huntID']}'] = (hunts['${d['huntID']}'] ?? 0) + (d['encounters'] as int);
    }
    final list = [
      for (final h in s.hunts)
        if ((hunts[h.id] ?? 0) > 0) (h, hunts[h.id]!),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return box('Done Today', tileGreen, () => openPage<void>(c, Activity()), [
      if (!wide) ...[
        big(Format.number(count)),
        small([word, if (size == TileSize.half && seconds >= 60) Format.duration(seconds)].join(' · ')),
      ] else ...[
        row([
          (Format.number(count), 'Encounters'),
          (Format.duration(seconds), 'Time'),
          (Format.number(shiny), shiny == 1 ? 'Shiny' : 'Shinies'),
          (Format.number(caught.length), 'Caught'),
        ]),
        if (size == TileSize.large)
          for (final (h, n) in list.take(4))
            Row(
              spacing: 10,
              children: [
                SpriteView(id: h.pokemonID, size: 40),
                Expanded(
                  child: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.headline),
                ),
                Text(Format.number(n), style: Txt.headline),
              ],
            ),
      ],
    ]);
  }

  Widget achievements(BuildContext c) {
    final list = medals(data.store), won = [...list]..sort((a, b) => b.tier.compareTo(a.tier));
    final count = '${list.fold(0, (n, m) => n + m.tier)} / ${list.fold(0, (n, m) => n + m.goals.length)}';
    final next = list.where((m) => m.tier < m.goals.length).toList()
      ..sort((a, b) => (b.value / b.goals[b.tier]).compareTo(a.value / a.goals[a.tier]));
    return box('Achievements', tileGold, () => openPage<void>(c, achievementsPage()), [
      if (size == TileSize.small)
        fit(Text(count, style: Txt.title3.heavy))
      else ...[
        fit(
          Row(
            children: [
              for (final m in won.take(wide ? 7 : 4))
                Align(widthFactor: wide ? 1.05 : .8, child: MedalView(m, size: 44, ring: false)),
            ],
          ),
        ),
        fit(Text(count, style: Txt.headline)),
      ],
      if (size == TileSize.large)
        for (final m in next.take(3))
          Row(
            spacing: 10,
            children: [
              MedalView(m, size: 38, ring: false),
              Expanded(
                child: Column(
                  spacing: 4,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(m.title, maxLines: 1, style: Txt.subheadline.bold)),
                        Text('${Format.number(m.value)} / ${Format.number(m.goals[m.tier])}', style: Txt.caption.bold),
                      ],
                    ),
                    OpenBar(m.value / m.goals[m.tier], color: Look.of(c).ink),
                  ],
                ),
              ),
            ],
          ),
    ]);
  }

  Widget calendar(BuildContext c) {
    final s = data.store, perDay = <String, int>{};
    for (final d in s.liveDays) {
      perDay[d['day']] = (perDay[d['day']] ?? 0) + (d['encounters'] as int);
    }
    final shinyDays = <String, int>{};
    for (final r in data.shinies) {
      if (!r.dateUnknown) shinyDays[dayKey(r.date)] = (shinyDays[dayKey(r.date)] ?? 0) + 1;
    }
    final most = perDay.values.fold<int>(1, math.max), end = DateTime.now();
    final cell = size == TileSize.small ? 4.0 : 10.0, gap = size == TileSize.small ? 2.0 : 3.0;
    Widget grid(double width) {
      final weeks = ((width + gap) / (cell + gap + 1)).floor().clamp(4, 60);
      final first = DateTime(end.year, end.month, end.day - end.weekday + 1 - 7 * (weeks - 1));
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (int w = 0; w < weeks; w++)
            Column(
              spacing: gap,
              children: [
                for (int d = 0; d < 7; d++)
                  () {
                    final date = DateTime(first.year, first.month, first.day + w * 7 + d), key = dayKey(date);
                    final n = perDay[key] ?? 0;
                    return Container(
                      width: cell,
                      height: cell,
                      decoration: BoxDecoration(
                        color: date.isAfter(end)
                            ? Colors.transparent
                            : shinyDays.containsKey(key)
                            ? systemYellow
                            : n == 0
                            ? Look.of(c).box(.12)
                            : systemGreen.withValues(alpha: .3 + .7 * (n / most)),
                        borderRadius: BorderRadius.circular(cell / 4),
                      ),
                    );
                  }(),
              ],
            ),
        ],
      );
    }

    final from = dayKey(DateTime(end.year, end.month, end.day - 7 * 20));
    final mine = perDay.entries.where((e) => e.key.compareTo(from) >= 0 && e.value > 0).toList();
    return box('Hunting Calendar', tileGray, () => openPage<void>(c, Activity(calendar: true)), [
      // The rows of the page measure their tiles first, which a LayoutBuilder can't do.
      SizedBox(
        height: 7 * cell + 6 * gap,
        child: _Measured(builder: grid),
      ),
      if (size == TileSize.large)
        row([
          (Format.number(mine.length), 'Days'),
          (Format.number(mine.fold<int>(0, (n, e) => n + e.value)), 'Encounters'),
          (
            Format.number(
              shinyDays.entries.where((e) => e.key.compareTo(from) >= 0).fold<int>(0, (n, e) => n + e.value),
            ),
            'Shinies',
          ),
        ]),
    ], min: size == TileSize.wide ? 138 : null);
  }

  Widget goal(BuildContext c, String? key, VoidCallback open) {
    if (key == null) {
      return box('Goals', tilePurple, open, [fit(Icon(Sym.flag, size: size == TileSize.small ? 28 : 38))]);
    }
    final shiny = key.startsWith('shiny'), items = goalTargets(key.split('.').last, shiny, data.store.records);
    final have = items.values.whereType<int>().toList(), n = size == TileSize.large ? 21 : 7;
    return box(goalTitles[key.split('.').last]!, tilePurple, open, [
      if (wide)
        for (int i = 0; i < math.min(n, have.length); i += 7)
          Row(
            children: [
              for (int j = i; j < i + 7; j++)
                Expanded(
                  child: j < have.length
                      ? SpriteView(id: have[have.length - 1 - j], shiny: shiny, size: 40)
                      : const SizedBox.shrink(),
                ),
            ],
          ),
      fit(
        Text(
          '${Format.number(have.length)} / ${Format.number(items.length)}',
          style: size == TileSize.small ? Txt.title3.heavy : Txt.title,
        ),
      ),
      OpenBar(have.length / math.max(1, items.length), color: shiny ? systemYellow : systemGreen),
    ]);
  }

  Widget year(BuildContext c) {
    final dated = data.shinies.where((r) => !r.dateUnknown).toList()..sort((a, b) => b.date.compareTo(a.date));
    final year = dated.firstOrNull?.date.year, found = dated.where((r) => r.date.year == year).toList();
    void open() => openPage<void>(c, Recap());
    if (year == null) {
      return box('Year in Shinies', tileBlue, open, [fit(Icon(Sym.sparkles, size: size == TileSize.small ? 28 : 38))]);
    }
    final months = [for (int m = 1; m <= 12; m++) found.where((r) => r.date.month == m).length];
    final most = months.fold(1, math.max);
    return box('Year in Shinies', tileBlue, open, [
      if (size == TileSize.small) ...[
        big(Format.number(found.length)),
        small('$year'),
      ] else ...[
        if (size == TileSize.large)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 6,
            children: [
              for (final (i, n) in months.indexed)
                Expanded(
                  child: Column(
                    spacing: 3,
                    children: [
                      Container(
                        height: math.max(4, 80 * n / most),
                        decoration: BoxDecoration(
                          color: n > 0 ? systemYellow : Look.of(c).box(.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      Text('JFMAMJJASOND'[i], style: Txt.caption2.bold),
                    ],
                  ),
                ),
            ],
          ),
        fit(
          Row(
            children: [
              for (final r in found.take(wide ? 7 : 4))
                Align(
                  widthFactor: wide ? 1 : .8,
                  child: SpriteView(id: recordSlot(r), shiny: true, size: 46),
                ),
            ],
          ),
        ),
        fit(Text('${Format.number(found.length)} in $year', style: Txt.headline)),
      ],
    ]);
  }

  Widget fact(BuildContext c) {
    final s = data.stats;
    final (value, title) = switch (tile.kind) {
      StatKind.unique => (Format.number(s.uniquePokemon), 'Unique Shinies'),
      StatKind.phases => (Format.number(s.phases), s.phases == 1 ? 'Phase' : 'Phases'),
      StatKind.active => (Format.number(s.activeHunts), s.activeHunts == 1 ? 'Active Hunt' : 'Active Hunts'),
      StatKind.luck => data.luckText,
      StatKind.average => (s.averageSeconds == null ? '–' : Format.duration(s.averageSeconds!), 'Average Hunt'),
      _ => ('${Format.number(data.normal)} / ${Format.number(Pokedex.shared.entries.length)}', 'Normal'),
    };
    final look = Look.of(c), little = size == TileSize.small;
    return Container(
      constraints: BoxConstraints(minHeight: little ? 62 : 96),
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      decoration: BoxDecoration(color: look.box(.09), borderRadius: BorderRadius.circular(14)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 2,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: little ? Txt.title3 : Txt.huge(38)),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title, style: (little ? Txt.caption : Txt.subheadline.bold).on(look.secondary)),
          ),
        ],
      ),
    );
  }

  Widget record(BuildContext c, String title, CaughtRecord? r, {bool byLuck = false}) {
    if (r == null) return box(title, tileGray, null, [fit(Text('–', style: Txt.title))], min: 70);
    final word = r.encounters == 1 ? 'Encounter' : 'Encounters', rare = byLuck ? luckOneIn(r) : null;
    final value = rare ?? Format.number(r.encounters);
    final unit = rare == null ? word : '${Format.number(r.encounters)} at ${r.oddsLabel}';
    void open() => openPage<void>(c, RecordDetailScreen(recordID: r.id));
    Widget sprite(double size) => SpriteView(id: recordSlot(r), shiny: true, size: size);
    final types = typesOf(r.pokemonID);
    if (size == TileSize.wide) {
      return Tap(
        radius: 16,
        onTap: open,
        child: TypeTile(
          types: types,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Row(
              spacing: 10,
              children: [
                sprite(60),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Opacity(opacity: .75, child: Text(title, style: Txt.caption.bold)),
                      Text(r.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.title3.bold),
                    ],
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(value, style: Txt.title2),
                        Opacity(opacity: .75, child: Text(unit, style: Txt.caption)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return box(title, tileGray, open, types: types, switch (size) {
      TileSize.small => [
        Align(alignment: Alignment.centerLeft, child: sprite(40)),
        fit(Text(value, style: Txt.headline)),
      ],
      TileSize.half => [
        Row(
          spacing: 6,
          children: [
            sprite(62),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [big(value, 28), small(unit)]),
            ),
          ],
        ),
        fit(Text(r.displayName, style: Txt.headline)),
      ],
      _ => [
        Row(
          spacing: 14,
          children: [
            sprite(136),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 2,
                children: [
                  fit(Text(r.displayName, style: Txt.title2)),
                  big(value, 44),
                  small(unit),
                  small(r.game.displayName),
                ],
              ),
            ),
          ],
        ),
      ],
    });
  }

  Widget ranking(BuildContext c) {
    final list = data.stats.ranking;
    final n = switch (size) {
      TileSize.small => 1,
      TileSize.half => 2,
      TileSize.wide => 3,
      TileSize.large => 8,
    };
    return box('Luck Ranking', tileGray, () => openPage<void>(c, const LuckPage()), [
      if (list.isEmpty) fit(Text('–', style: Txt.title)),
      for (final (i, (r, _)) in list.take(n).indexed)
        if (size == TileSize.small) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: SpriteView(id: recordSlot(r), size: 40),
          ),
          fit(Text(luckChance(r) ?? '', style: Txt.headline)),
        ] else
          LuckRow(i + 1, r, compact: size == TileSize.half),
    ]);
  }

  Widget list(BuildContext c) {
    final kind = tile.kind!, rows = data.rows(kind), most = rows.isEmpty ? 1 : rows.first.count;
    final large = size == TileSize.large;
    final shown = switch (size) {
      TileSize.small => rows.take(1),
      TileSize.half => rows.take(2),
      TileSize.wide => rows.take(3),
      TileSize.large => rows,
    };
    return box(kind.title, tileGray, null, [
      if (rows.isEmpty) fit(Text('–', style: Txt.title)),
      for (final r in shown)
        Tap(
          radius: 8,
          label: '${r.title}, ${r.count}',
          onTap: () => openPage<void>(c, _visit(r), mark: 'stat${r.title}'),
          child: switch (size) {
            TileSize.small => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                big(Format.number(r.count)),
                fit(DefaultTextStyle.merge(style: Txt.caption.bold, child: r.name)),
              ],
            ),
            TileSize.wide => Row(
              spacing: 10,
              children: [
                SizedBox(
                  width: 120,
                  child: DefaultTextStyle.merge(style: Txt.subheadline.bold, maxLines: 1, child: r.name),
                ),
                Expanded(child: OpenBar(r.count / most, color: r.color)),
                Text(Format.number(r.count), style: Txt.subheadline.bold),
              ],
            ),
            _ => Row(
              spacing: 10,
              children: [
                if (large && r.picture != null) SizedBox.square(dimension: 40, child: FittedBox(child: r.picture)),
                Expanded(
                  child: Column(
                    spacing: large ? 5 : 3,
                    children: [
                      Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: DefaultTextStyle.merge(
                              style: large ? Txt.headline : Txt.subheadline.bold,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              child: r.name,
                            ),
                          ),
                          Text(Format.number(r.count), style: large ? Txt.headline : Txt.subheadline.bold),
                        ],
                      ),
                      OpenBar(r.count / most, color: r.color),
                    ],
                  ),
                ),
              ],
            ),
          },
        ),
    ], min: large ? 0 : null);
  }
}

Widget _visit(StatRow row) => Builder(
  builder: (c) {
    final records = AppScope.of(c).records.where((r) => r.isShiny && row.matches(r)).toList();
    return OpenPage(
      title: row.title,
      types: statsTypes(c),
      slivers: [
        SliverList.builder(
          itemCount: records.length,
          itemBuilder: (c, i) => Tap(
            radius: 12,
            onTap: () => openPage<void>(c, RecordDetailScreen(recordID: records[i].id)),
            onMenu: (at) => quickMenu(c, at, records[i].currentPokemonID),
            child: RecordRow(record: records[i]),
          ),
        ),
      ],
    );
  },
);

/// Gives a child the width it gets, in a row that asks for heights first.
class _Measured extends StatelessWidget {
  const _Measured({required this.builder});
  final Widget Function(double width) builder;
  @override
  Widget build(BuildContext context) => _NoIntrinsics(child: LayoutBuilder(builder: (_, box) => builder(box.maxWidth)));
}

class _NoIntrinsics extends SingleChildRenderObjectWidget {
  const _NoIntrinsics({required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderNoIntrinsics();
}

class _RenderNoIntrinsics extends RenderProxyBox {
  @override
  double computeMinIntrinsicWidth(double height) => 0;
  @override
  double computeMaxIntrinsicWidth(double height) => 0;
  @override
  double computeMinIntrinsicHeight(double width) => 0;
  @override
  double computeMaxIntrinsicHeight(double width) => 0;
}

/// A shiny's place in the Luck Ranking, with the chance to have it by then.
class LuckRow extends StatelessWidget {
  const LuckRow(this.place, this.record, {super.key, this.compact = false});
  final int place;
  final CaughtRecord record;
  final bool compact;
  @override
  Widget build(BuildContext context) => Row(
    spacing: compact ? 6 : 10,
    children: [
      if (!compact)
        SizedBox(
          width: 28,
          child: Opacity(
            opacity: .6,
            child: Text('$place', textAlign: TextAlign.end, style: Txt.headline),
          ),
        ),
      SpriteView(id: recordSlot(record), size: compact ? 30 : 40),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              record.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: compact ? Txt.subheadline.bold : Txt.headline,
            ),
            if (!compact)
              Opacity(
                opacity: .7,
                child: Text('${Format.number(record.encounters)} at ${record.oddsLabel}', style: Txt.caption.bold),
              ),
          ],
        ),
      ),
      compact
          ? Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(luckChance(record) ?? '', style: Txt.subheadline.bold),
              ),
            )
          : Text(luckChance(record) ?? '', style: Txt.headline),
    ],
  );
}

/// Every hunted shiny from the luckiest to the unluckiest.
class LuckPage extends StatelessWidget {
  const LuckPage({super.key});
  @override
  Widget build(BuildContext context) {
    final list = luckRanking(AppScope.of(context).records);
    return OpenPage(
      title: 'Luck Ranking',
      types: statsTypes(context),
      slivers: [
        SliverList.builder(
          itemCount: list.length,
          itemBuilder: (c, i) => Tap(
            radius: 12,
            onTap: () => openPage<void>(c, RecordDetailScreen(recordID: list[i].$1.id)),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: LuckRow(i + 1, list[i].$1)),
          ),
        ),
      ],
    );
  }
}

/// Games whose chance finds count in Stats → By Method. Stored as the excluded games,
/// so new games count by default.
class ChanceGamesScreen extends StatelessWidget {
  ChanceGamesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final excluded = store.randomShinyExcludedGames;
    final tint = Theme.of(context).colorScheme.primary;
    return AppPage(
      appBar: PageBar(title: Text('Chance Games'), types: statsTypes(context)),
      body: ListView(
        children: [
          ListTile(
            enabled: excluded.isNotEmpty,
            title: Text('Include All', style: TextStyle(color: excluded.isNotEmpty ? tint : null)),
            onTap: () => store.randomShinyExcludedGames = {},
          ),
          ListTile(
            enabled: excluded.length != Game.values.length,
            title: Text('Include None', style: TextStyle(color: excluded.length != Game.values.length ? tint : null)),
            onTap: () => store.randomShinyExcludedGames = {for (final g in Game.values) g.raw},
          ),
          for (final (gen, games) in Game.byGeneration) ...[
            SectionHeader('Generation $gen'),
            for (final g in games)
              ListTile(
                title: gameText(g),
                trailing: excluded.contains(g.raw) ? null : Icon(Sym.check, color: tint),
                onTap: () {
                  final set = {...excluded};
                  if (!set.remove(g.raw)) set.add(g.raw);
                  store.randomShinyExcludedGames = set;
                },
              ),
          ],
        ],
      ),
    );
  }
}
