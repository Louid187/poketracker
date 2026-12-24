import 'features.dart';
import 'record_detail_screen.dart';

// Port of apple/PokeTracker/Features/Stats/StatsView.swift.
import 'package:material_ui/material_ui.dart';

import 'look.dart';

import '../data/app_store.dart' show dayKey;
import '../models/catalog.dart';
import '../models/caught_record.dart';
import '../models/game.dart';
import '../models/pokedex.dart';
import '../models/stats.dart';
import 'pokemon_records_screen.dart';
import 'scope.dart';
import 'sprite_view.dart';

const statsTypes = ['electric', 'fire'];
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

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final excluded = {for (final raw in store.randomShinyExcludedGames) ?Game.fromRaw(raw)};
    final shinies = store.records.where((r) => r.isShiny).toList();
    final s = ShinyStats(shinies, store.hunts, randomShinyExcluded: excluded);
    final normal = {
      for (final r in store.records)
        if (!r.isShiny) r.currentPokemonID,
    }.length;
    final dated = shinies.where((r) => !r.dateUnknown).toList()..sort((a, b) => a.date.compareTo(b.date));
    final latest = dated.lastOrNull ?? shinies.lastOrNull;
    final average = shinies.map(luck).whereType<double>().toList();
    final lucky = average.isEmpty ? null : average.reduce((a, b) => a + b) / average.length;

    void visit(String label, bool Function(CaughtRecord) matches) => openPage<void>(
      context,
      Builder(
        builder: (c) {
          final records = AppScope.of(c).records.where((r) => r.isShiny && matches(r)).toList();
          return OpenPage(
            title: label,
            types: statsTypes,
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
      ),
      mark: 'stat$label',
    );

    Widget number(String value, String title) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(child: Text(value, style: Txt.title2)),
          Opacity(
            opacity: .7,
            child: FittedBox(child: Text(title, style: Txt.caption.bold)),
          ),
        ],
      ),
    );

    Widget bar(String mark, Widget name, int count, int most, Color color, VoidCallback onTap, {Widget? leading}) =>
        Marked(
          mark,
          child: Tap(
            radius: 10,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                spacing: 10,
                children: [
                  if (leading != null) SizedBox.square(dimension: 40, child: FittedBox(child: leading)),
                  Expanded(
                    child: Column(
                      spacing: 5,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: DefaultTextStyle.merge(style: Txt.headline, child: name),
                            ),
                            Text(Format.number(count), style: Txt.headline),
                          ],
                        ),
                        OpenBar(count / most, color: color),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    Widget record(String title, CaughtRecord r) => Tap(
      radius: 16,
      onTap: () => openPage<void>(context, RecordDetailScreen(recordID: r.id)),
      child: TypeTile(
        types: Pokedex.shared.entry(r.pokemonID)?.types ?? const ['normal'],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Row(
            spacing: 10,
            children: [
              SpriteView(id: r.pokemonID, shiny: true, size: 60),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Opacity(opacity: .75, child: Text(title, style: Txt.caption.bold)),
                    Text(r.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.title3.bold),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(Format.number(r.encounters), style: Txt.title2),
                  Opacity(opacity: .75, child: Text('Encounters', style: Txt.caption)),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final facts = [
      ('Unique Shinies', Format.number(s.uniquePokemon)),
      (s.phases == 1 ? 'Phase' : 'Phases', Format.number(s.phases)),
      (s.activeHunts == 1 ? 'Active Hunt' : 'Active Hunts', Format.number(s.activeHunts)),
      if (lucky != null)
        (lucky >= .5 ? 'Luckier Than' : 'Unluckier Than', Format.percent(lucky >= .5 ? lucky : 1 - lucky)),
      if (s.averageSeconds != null) ('Average Hunt', Format.duration(s.averageSeconds!)),
      ('Normal', '${Format.number(normal)} / ${Format.number(Pokedex.shared.entries.length)}'),
    ];
    final columns = facts.length == 4 ? 2 : 3;

    return OpenPage(
      title: 'Stats',
      types: statsTypes,
      topRoom: 34,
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
                    FittedBox(child: Text(Format.number(s.totalShinies), style: Txt.huge(104))),
                    Text(s.totalShinies == 1 ? 'Shiny' : 'Shinies', style: Txt.title2),
                  ],
                ),
              ),
              if (latest != null)
                Tap(
                  radius: 20,
                  label: 'Latest Shiny, ${latest.displayName}',
                  onTap: () => openPage<void>(context, RecordDetailScreen(recordID: latest.id)),
                  child: SpriteView(id: recordSlot(latest), shiny: true, size: 144),
                ),
            ],
          ),
          Row(
            children: [
              number(Format.number(s.totalEncounters), 'Encounters'),
              number(Format.duration(s.totalSeconds), 'Time Hunted'),
              if (s.averageEncounters != null) number(Format.number(s.averageEncounters!), 'Per Shiny'),
            ],
          ),
        ],
      ),
      children: [
        ...statTiles(context),
        const SizedBox(height: 8),
        for (int i = 0; i < facts.length; i += columns)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: blocks([for (final (title, value) in facts.skip(i).take(columns)) OpenBlock(value, title)]),
          ),
        if (s.luckiest != null && s.unluckiest != null) ...[
          const DexHeading('Records'),
          record('Luckiest', s.luckiest!),
          const SizedBox(height: 8),
          record('Longest', s.unluckiest!),
        ],
        if (s.byGame.isNotEmpty) ...[
          const DexHeading('By Game'),
          for (final (g, n) in s.byGame)
            bar(
              'stat${g.displayName}',
              gameText(g),
              n,
              s.byGame.first.$2,
              Color(0xff000000 | int.parse(g.table['color'].substring(1), radix: 16)),
              () => visit(g.displayName, (r) => r.game == g),
              leading: gameImage(g),
            ),
        ],
        if (s.byLocation.isNotEmpty) ...[
          const DexHeading('Where They Are Now'),
          for (final (l, n) in s.byLocation)
            bar(
              'stat$l',
              switch (Game.values.where((g) => g.displayName == l).firstOrNull) {
                final Game g => gameText(g),
                null => Text(l),
              },
              n,
              s.byLocation.first.$2,
              switch (Game.values.where((g) => g.displayName == l).firstOrNull) {
                final Game g => Color(0xff000000 | int.parse(g.table['color'].substring(1), radix: 16)),
                null => Look.of(context).primary,
              },
              () => visit(l, (r) => r.location.displayName == l),
            ),
        ],
        if (s.byMethod.isNotEmpty) ...[
          const DexHeading('By Method'),
          for (final (m, n) in s.byMethod)
            bar(
              'stat$m',
              Text(m),
              n,
              s.byMethod.first.$2,
              systemYellow,
              () => visit(m, (r) => r.methodName == m && !(r.isChance && excluded.contains(r.game))),
            ),
        ],
      ],
    );
  }
}

/// Done Today, Achievements, Hunting Calendar, the pinned goals and Year in Shinies.
List<Widget> statTiles(BuildContext c) {
  final s = AppScope.of(c), today = dayKey(DateTime.now());
  final now = s.liveDays.where((d) => d['day'] == today);
  final count = now.fold<int>(0, (n, d) => n + (d['encounters'] as int));
  final seconds = now.fold<double>(0, (n, d) => n + d['seconds']);
  final list = medals(s), won = [...list]..sort((a, b) => b.tier.compareTo(a.tier));
  final perDay = <String, int>{};
  for (final d in s.liveDays) {
    perDay[d['day']] = (perDay[d['day']] ?? 0) + (d['encounters'] as int);
  }
  final shinyDays = {
    for (final r in s.records)
      if (r.isShiny && !r.dateUnknown) dayKey(r.date),
  };
  final most = perDay.values.fold<int>(1, (a, b) => a > b ? a : b);
  final shinies = s.records.where((r) => r.isShiny && !r.dateUnknown).toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  final year = shinies.firstOrNull?.date.year;
  final ofYear = shinies.where((r) => r.date.year == year).toList();
  final goals = [
    for (final key in s.local('pinnedGoals').split(','))
      if (goalTitles[key.split('.').last] != null) key,
  ];
  (int, int) progress(String key) {
    final items = goalTargets(key.split('.').last, key.startsWith('shiny'), s.records);
    return (items.values.whereType<int>().length, items.length);
  }

  Widget goal(String key) {
    final (have, all) = progress(key);
    return LiveTile(goalTitles[key.split('.').last]!, tilePurple, () => openPage<void>(c, goalScreen()), [
      Text('${Format.number(have)} / ${Format.number(all)}', style: Txt.title),
      OpenBar(have / (all == 0 ? 1 : all), color: key.startsWith('shiny') ? systemYellow : systemGreen),
    ]);
  }

  return [
    blocks([
      LiveTile('Done Today', tileGreen, () => openPage<void>(c, Activity()), [
        Text(Format.number(count), style: Txt.huge(38)),
        Text(
          [count == 1 ? 'Encounter' : 'Encounters', if (seconds >= 60) Format.duration(seconds)].join(' · '),
          style: Txt.caption.bold,
        ),
      ]),
      LiveTile('Achievements', tileGold, () => openPage<void>(c, achievementsPage()), [
        FittedBox(
          child: Row(
            children: [for (final m in won.take(4)) Align(widthFactor: .8, child: MedalView(m, size: 42, ring: false))],
          ),
        ),
        Text(
          '${list.fold(0, (n, m) => n + m.tier)} / ${list.fold(0, (n, m) => n + m.goals.length)}',
          style: Txt.headline,
        ),
      ]),
    ]),
    const SizedBox(height: 8),
    LiveTile('Hunting Calendar', tileGray, height: 138, () => openPage<void>(c, Activity(calendar: true)), [
      LayoutBuilder(
        builder: (c, size) {
          final weeks = ((size.maxWidth + 4) / 15).floor().clamp(8, 60);
          final end = DateTime.now(),
              first = DateTime(end.year, end.month, end.day - end.weekday + 1 - 7 * (weeks - 1));
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (int w = 0; w < weeks; w++)
                Column(
                  spacing: 3,
                  children: [
                    for (int d = 0; d < 7; d++)
                      Builder(
                        builder: (c) {
                          final date = DateTime(first.year, first.month, first.day + w * 7 + d), key = dayKey(date);
                          final n = perDay[key] ?? 0;
                          return Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: date.isAfter(end)
                                  ? Colors.transparent
                                  : shinyDays.contains(key)
                                  ? systemYellow
                                  : n == 0
                                  ? Look.of(c).box(.12)
                                  : systemGreen.withValues(alpha: .3 + .7 * (n / most)),
                              borderRadius: BorderRadius.circular(2.5),
                            ),
                          );
                        },
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    ]),
    const SizedBox(height: 8),
    blocks([
      if (goals.isEmpty)
        LiveTile('Goals', tilePurple, () => openPage<void>(c, goalScreen()), [Icon(Sym.flag, size: 38)])
      else
        goal(goals.first),
      LiveTile('Year in Shinies', tileBlue, () => openPage<void>(c, Recap()), [
        if (year == null)
          Icon(Sym.sparkles, size: 38)
        else ...[
          FittedBox(
            child: Row(
              children: [
                for (final r in ofYear.take(4))
                  Align(widthFactor: .8, child: SpriteView(id: recordSlot(r), shiny: true, size: 46)),
              ],
            ),
          ),
          Text('${ofYear.length} in $year', style: Txt.headline),
        ],
      ]),
    ]),
    for (int i = 1; i < goals.length; i += 2) ...[
      const SizedBox(height: 8),
      blocks([for (final key in goals.skip(i).take(2)) goal(key)]),
    ],
  ];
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
      appBar: PageBar(title: Text('Chance Games'), types: statsTypes),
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
