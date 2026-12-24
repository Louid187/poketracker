part of 'features.dart';

class Medal {
  Medal(this.id, this.title, this.goals, this.value, this.unit);
  final String id, title, unit;
  final List<int> goals;
  final int value;
  int get tier => goals.where((n) => value >= n).length;
  int get goal => tier == goals.length ? goals.last : goals[tier];

  /// The metal of each tier: grey while locked, bronze, silver, gold, then gem colors (MedalStyle).
  static const metals = [
    [Color(0xff8c8c8c), Color(0xff595959)],
    [Color(0xffedab73), Color(0xff99572b)],
    [Color(0xffebf0f7), Color(0xff8591a3)],
    [Color(0xffffe06b), Color(0xffd18c14)],
    [Color(0xff73edb8), Color(0xff0a8061)],
    [Color(0xff80ccff), Color(0xff1a52cc)],
    [Color(0xffd99eff), Color(0xff6b24c7)],
    [Color(0xffff99bf), Color(0xffcc1a59)],
  ];
  static const symbols = {
    'shinies': Icons.auto_awesome,
    'encounters': Icons.add_circle,
    'hours': Icons.hourglass_full,
    'species': Icons.apps,
    'families': Icons.groups,
    'luck': Icons.casino,
    'overodds': Icons.local_fire_department,
    'phases': Icons.nights_stay,
    'day': Icons.bolt,
    'games': Icons.public,
    'methods': Icons.gps_fixed,
    'generations': Icons.history,
    'bingo': Icons.grid_on,
    'wishes': Icons.star,
    'livingdex': Icons.menu_book,
    'regional': Icons.emoji_events,
  };
  List<Color> get colors => metals[math.min(tier, 7)];
  Color get color => colors.first;
  bool get complete => tier == goals.length;

  /// What the tier just reached stands for, such as "10 Shinies".
  String get reached {
    final n = goals[math.max(0, tier - 1)];
    return switch (id) {
      'luck' => 'Luckier than $n %',
      'overodds' => '$n× Odds',
      'day' => '$n Shinies in a Day',
      _ => '${Format.number(n)} ${n == 1 ? one : unit}',
    };
  }

  String get one => switch (unit) {
    'Shinies' => 'Shiny',
    'Wishes' => 'Wish',
    'Regional Dexes' => 'Regional Dex',
    'Species' => 'Species',
    _ => unit.substring(0, unit.length - 1),
  };
}

/// A round medal with the achievement's symbol; the ring shows the way to the next tier.
class MedalView extends StatelessWidget {
  const MedalView(this.medal, {super.key, this.size = 84, this.ring = true});
  final Medal medal;
  final double size;
  final bool ring;
  @override
  Widget build(BuildContext context) {
    final colors = medal.colors;
    return Opacity(
      opacity: medal.tier == 0 ? .6 : 1,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (ring && !medal.complete)
              CircularProgressIndicator(
                value: math.min(1, medal.value / medal.goal),
                strokeWidth: size * .05,
                strokeAlign: BorderSide.strokeAlignInside,
                strokeCap: StrokeCap.round,
                color: Medal.metals[math.min(medal.tier + 1, 7)].first,
                backgroundColor: Look.of(context).primary.withValues(alpha: .13),
              ),
            Padding(
              padding: EdgeInsets.all(size * .08),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors.reversed.toList(),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.all(size * .07),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                    ),
                    child: Icon(
                      Medal.symbols[medal.id],
                      size: size * .38,
                      color: Colors.white,
                      shadows: const [Shadow(color: Colors.black38, blurRadius: 1, offset: Offset(0, 1))],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen moment for newly reached tiers, one after the other: medal and confetti. Click to go on.
class MedalMoment extends StatefulWidget {
  const MedalMoment(this.medals, {super.key});
  final List<Medal> medals;
  @override
  State<MedalMoment> createState() => _MedalMomentState();
}

class _MedalMomentState extends State<MedalMoment> {
  int index = 0;

  void next() {
    if (index + 1 < widget.medals.length) {
      setState(() => index++);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.medals[index], still = MediaQuery.disableAnimationsOf(context);
    const palette = [Colors.yellow, Colors.orange, Colors.pink, Colors.tealAccent, Colors.cyan, Colors.purple];
    return CallbackShortcuts(
      bindings: {
        for (final k in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space, LogicalKeyboardKey.escape])
          SingleActivator(k): next,
      },
      child: Focus(
        autofocus: true,
        child: Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: next,
            child: Material(
              color: Colors.transparent,
              child: Stack(
                key: ValueKey(index),
                fit: StackFit.expand,
                children: [
                  if (!still)
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(seconds: 4),
                      builder: (_, v, _) => LayoutBuilder(
                        builder: (_, box) => Stack(
                          children: [
                            if (v < 1)
                              for (int i = 0; i < 90; i++)
                                Positioned(
                                  left: (i * 71 % 100) * box.maxWidth / 100 + math.sin(v * 12 + i) * 20,
                                  top: -20 + (v * (1.5 + i % 5 * .3) - i % 9 / 10) * (box.maxHeight + 40),
                                  child: Transform.rotate(
                                    angle: v * (8 + i % 6 * 4),
                                    child: Container(color: palette[i % 6], width: 6.0 + i % 6, height: 5),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                  Center(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: still ? 1 : 0, end: 1),
                      duration: const Duration(milliseconds: 900),
                      builder: (_, v, _) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, .001)
                              ..rotateY((1 - Curves.easeOut.transform(v)) * math.pi * 3),
                            child: Transform.scale(
                              scale: .2 + .8 * Curves.easeOutBack.transform(v),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [BoxShadow(color: m.color.withValues(alpha: .5), blurRadius: 50)],
                                ),
                                child: MedalView(m, size: 190, ring: false),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Opacity(
                            opacity: v,
                            child: Column(
                              spacing: 6,
                              children: [
                                Text(m.title, style: Txt.title.on(Colors.white)),
                                Text(m.reached, style: Txt.title3.on(Colors.white)),
                                if (widget.medals.length > 1)
                                  Text(
                                    '${index + 1} / ${widget.medals.length}',
                                    style: Txt.subheadline.on(Colors.white70),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

List<Medal> medals(AppStore s) {
  final list = s.records.where((r) => r.isShiny).toList(), hunted = list.where((r) => !r.isChance);
  final stats = ShinyStats(list, s.hunts);
  final caught = list.map((r) => dex(r.currentPokemonID)).toSet();
  final families = <int, Set<int>>{}, days = <String, int>{};
  for (final e in Pokedex.shared.entries) {
    var n = e.dex;
    final seen = <int>{};
    while (seen.add(n) && Pokedex.shared.entry(n)?.from != null) {
      n = Pokedex.shared.entry(n)!.from!;
    }
    (families[n] ??= {}).add(e.dex);
  }
  for (final r in list.where((r) => !r.dateUnknown)) {
    days.update(dayKey(r.date), (n) => n + 1, ifAbsent: () => 1);
  }
  int bingo = 0;
  for (final card in s.data.cards) {
    final ids = shinyIDs(list, game: card['game'], since: card['countFrom'])..add(0);
    bingo += lines(List<int>.from(card['cells']).map(ids.contains).toList(), card['size']);
  }
  final values = [
    list.length,
    stats.totalEncounters,
    stats.totalSeconds ~/ 3600,
    caught.length,
    families.values.where((v) => v.length > 1 && caught.containsAll(v)).length,
    (hunted.map(luck).whereType<double>().fold<double>(0, math.max) * 100).floor(),
    hunted.where((r) => luck(r) != null).fold<int>(0, (n, r) => math.max(n, overOdds(r).floor())),
    stats.phases,
    days.values.fold<int>(0, math.max),
    list.map((r) => r.gameRaw).toSet().length,
    hunted.map((r) => r.methodRaw).whereType<String>().toSet().length,
    list.map((r) => Pokedex.shared.entry(r.pokemonID)?.generation).whereType<int>().toSet().length,
    bingo,
    s.data.wishes.where((w) => fulfilled(w, list)).length,
    s.records.where((r) => !r.isShiny).map((r) => dex(r.currentPokemonID)).toSet().length,
    s.data.profiles.where((p) {
      if (regions[p['game']] == null) return false;
      final progress = Progress({...p, 'newOnly': false, 'goal': 'regional'}, s.records);
      return progress.total.isNotEmpty && progress.done == progress.total.length;
    }).length,
  ];
  return [
    Medal('shinies', 'Shiny Hunter', [1, 10, 25, 50, 100, 250, 500], values[0], 'Shinies'),
    Medal(
      'encounters',
      'One More Encounter',
      [1_000, 10_000, 50_000, 100_000, 250_000, 1_000_000],
      values[1],
      'Encounters',
    ),
    Medal('hours', 'Time Well Spent', [10, 50, 100, 250, 500, 1_000], values[2], 'Hours'),
    Medal('species', 'Shiny Dex', [10, 50, 100, 250, 500, 1_000], values[3], 'Species'),
    Medal('families', 'Family Portrait', [1, 5, 10, 25, 50], values[4], 'Shiny Evolution Lines'),
    Medal('luck', 'Lucky Find', [90, 95, 99], values[5], '% luck'),
    Medal('overodds', 'Never Give Up', [2, 3, 5], values[6], '× Odds'),
    Medal('phases', 'Just a Phase', [1, 10, 25, 50], values[7], 'Phases'),
    Medal('day', 'Hot Streak', [2, 3, 5], values[8], 'Shinies in a Day'),
    Medal('games', 'World Tour', [3, 5, 10, 20, 30], values[9], 'Games'),
    Medal('methods', 'All-Rounder', [3, 5, 8, 12], values[10], 'Methods'),
    Medal('generations', 'Through the Ages', [3, 6, 9], values[11], 'Generations'),
    Medal('bingo', 'Bingo!', [1, 5, 12, 25], values[12], 'Lines'),
    Medal('wishes', 'Wish Come True', [1, 5, 10, 25], values[13], 'Wishes'),
    Medal('livingdex', 'Living Dex', [100, 250, 500, 750, 1_000], values[14], 'Species'),
    Medal('regional', 'Regional Champion', [1, 3, 5, 10], values[15], 'Regional Dexes'),
  ];
}

Widget achievementsPage() => Builder(
  builder: (c) {
    final list = medals(AppScope.of(c)), look = Look.of(c);
    return OpenPage(
      title: 'Achievements',
      types: const ['electric'],
      topRoom: 34,
      top: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          const Expanded(child: OpenTitle('Achievements')),
          Text(
            '${list.fold(0, (n, m) => n + m.tier)} / ${list.fold(0, (n, m) => n + m.goals.length)}',
            style: Txt.title2,
          ),
        ],
      ),
      children: [
        TileGrid(
          min: 230,
          children: [
            for (final a in list)
              OpenCard(
                child: Row(
                  spacing: 12,
                  children: [
                    MedalView(a, size: 54),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.headline),
                          OpenBar(math.min(1, a.value / a.goal), color: a.color),
                          FittedBox(
                            child: Text(
                              '${Format.number(a.value)} / ${Format.number(a.goal)} ${a.unit}',
                              style: Txt.caption.on(look.secondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text('${a.tier} / ${a.goals.length}', style: Txt.subheadline.semibold),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  },
);

class Activity extends StatefulWidget {
  Activity({super.key, this.calendar = false, this.start});
  final bool calendar;
  final DateTime? start;
  @override
  State<Activity> createState() => _Activity();
}

class _Activity extends State<Activity> {
  late DateTime date = widget.start ?? DateTime.now();
  bool year = false;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), key = dayKey(date);
    final logged = <String, int>{}, stars = <String>{};
    final days = s.liveDays;
    for (final v in days) {
      logged[v['day']] = (logged[v['day']] ?? 0) + (v['encounters'] as int);
    }
    for (final r in s.records.where((r) => r.isShiny && !r.dateUnknown)) {
      stars.add(dayKey(r.date));
    }
    final rows = days.where((d) => d['day'] == key),
        catches = s.records.where((r) => !r.dateUnknown && dayKey(r.date) == key);
    void step(int n) => setState(() => date = year ? DateTime(date.year + n) : DateTime(date.year, date.month + n, 1));
    return AppPage(
      appBar: PageBar(
        title: Text(widget.calendar ? 'Hunting Calendar' : 'Done Today'),
        types: const ['grass', 'electric'],
        actions: [TextButton(onPressed: () => setState(() => year = !year), child: Text(year ? 'Month' : 'Year'))],
      ),
      body: ListView(
        children: [
          if (year)
            ExpansionTile(
              title: Text('Best Days'),
              children: [
                for (final e
                    in (logged.entries.where((e) => e.key.startsWith('${date.year}-')).toList()
                          ..sort((a, b) => b.value.compareTo(a.value)))
                        .take(10))
                  ValueRow(title: e.key, value: '${e.value}'),
              ],
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(onPressed: () => step(-1), icon: Icon(Sym.left)),
              Text(year ? '${date.year}' : key),
              IconButton(
                onPressed:
                    (year
                        ? date.year < DateTime.now().year
                        : DateTime(date.year, date.month).isBefore(DateTime(DateTime.now().year, DateTime.now().month)))
                    ? () => step(1)
                    : null,
                icon: Icon(Sym.forward),
              ),
            ],
          ),
          ...[
            for (int m = 1; m <= 12; m++)
              if (year || date.month == m) ...[
                SectionHeader(
                  [
                    'January',
                    'February',
                    'March',
                    'April',
                    'May',
                    'June',
                    'July',
                    'August',
                    'September',
                    'October',
                    'November',
                    'December',
                  ][m - 1],
                ),
                GridView.count(
                  crossAxisCount: 7,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  childAspectRatio: 1.25,
                  mainAxisSpacing: 5,
                  crossAxisSpacing: 5,
                  children: [
                    for (int i = 1; i < DateTime(date.year, m).weekday; i++) const SizedBox.shrink(),
                    for (int i = 1; i <= DateTime(date.year, m + 1, 0).day; i++)
                      Builder(
                        builder: (c) {
                          final t = DateTime(date.year, m, i), k = dayKey(t), n = logged[k] ?? 0;
                          return Tooltip(
                            message: '$k · $n',
                            child: InkWell(
                              onTap: () => setState(() {
                                date = t;
                                year = false;
                              }),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Look.of(c).colored && stars.contains(k)
                                      ? Look.of(c).gold
                                      : Theme.of(c).colorScheme.onSurface.withAlpha(
                                          n == 0 ? 18 : math.min(150, 40 + (math.log(n + 1) * 14).round()),
                                        ),
                                  borderRadius: BorderRadius.circular(9),
                                  border: !year && k == key
                                      ? Border.all(color: Theme.of(c).colorScheme.onSurface, width: 2)
                                      : null,
                                ),
                                child: Text(
                                  '$i',
                                  style: Txt.headline.on(
                                    Look.of(c).colored && stars.contains(k)
                                        ? Colors.black
                                        : Theme.of(c).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
          ],
          if (!year) ...[
            ValueRow(title: 'Logged encounters', value: '${logged[key] ?? 0}'),
            ValueRow(title: 'Time', value: Format.duration(rows.fold<double>(0, (n, v) => n + v['seconds']))),
            ValueRow(title: 'Shinies', value: '${catches.where((r) => r.isShiny).length}'),
            ValueRow(title: 'Catches', value: '${catches.length}'),
            for (final v in rows)
              ListTile(
                title: Text(Pokedex.shared.name(v['pokemonID'])),
                subtitle: Text("${v['encounters']} · ${Format.duration(v['seconds'].toDouble())}"),
                trailing: v['seconds'] > 0 ? Text("${(3600 * v['encounters'] / v['seconds']).round()}/h") : null,
              ),
            for (final r in catches)
              ListTile(
                title: RecordRow(record: r),
                onTap: () => openPage(context, RecordDetailScreen(recordID: r.id)),
              ),
          ],
        ],
      ),
    );
  }
}

void checkRewards(BuildContext c, AppStore s) {
  final saved = jsonDecode(s.local('tiers').isEmpty ? '{}' : s.local('tiers')) as Map;
  final list = medals(s), newly = <Medal>[];
  final before = jsonEncode(saved);
  for (final a in list) {
    if (!s.quiet && saved[a.id] != null && a.tier > saved[a.id]) newly.add(a);
    saved[a.id] = math.max<int>(a.tier, saved[a.id] ?? 0);
  }
  s.quiet = false;
  if (before != jsonEncode(saved)) s.setLocal('tiers', jsonEncode(saved));
  if (newly.isNotEmpty) {
    HapticFeedback.heavyImpact();
    showDialog<void>(
      context: c,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: .8),
      useSafeArea: false,
      builder: (_) => MedalMoment(newly),
    );
  }
}
