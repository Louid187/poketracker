part of 'features.dart';

class Medal {
  Medal(this.id, this.title, this.goals, this.value, this.unit);
  final String id, title, unit;
  final List<int> goals;
  final int value;
  int get tier => goals.where((n) => value >= n).length;
  int get goal => tier == goals.length ? goals.last : goals[tier];
  Color get color => [
    Colors.grey,
    Colors.brown,
    Colors.blueGrey,
    Colors.amber,
    Colors.teal,
    Colors.blue,
    Colors.purple,
    Colors.pink,
  ][tier];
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

List<Widget> activityLinks(BuildContext c) => [
  for (final (title, icon, view) in <(String, IconData, Widget)>[
    ('Done Today', Icons.today, const Activity()),
    ('Hunting Calendar', Icons.calendar_month, const Activity(calendar: true)),
    (
      'Achievements',
      Icons.emoji_events,
      Builder(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Achievements')),
          body: ListView(
            children: [
              for (final a in medals(AppScope.of(ctx)))
                ListTile(
                  leading: Icon(Icons.workspace_premium, size: 38, color: a.color),
                  title: Text(a.title),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${a.value} / ${a.goal} ${a.unit}'),
                      LinearProgressIndicator(value: math.min(1, a.value / a.goal)),
                    ],
                  ),
                  trailing: Text('${a.tier} / ${a.goals.length}'),
                ),
            ],
          ),
        ),
      ),
    ),
  ])
    ListTile(title: Text(title), leading: Icon(icon), onTap: () => openPage(c, view)),
];

class Activity extends StatefulWidget {
  const Activity({super.key, this.calendar = false, this.start});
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hunting Calendar'),
        actions: [TextButton(onPressed: () => setState(() => year = !year), child: Text(year ? 'Month' : 'Year'))],
      ),
      body: ListView(
        children: [
          if (year)
            ExpansionTile(
              title: const Text('Best Days'),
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
              IconButton(onPressed: () => step(-1), icon: const Icon(Icons.chevron_left)),
              Text(year ? '${date.year}' : key),
              IconButton(
                onPressed:
                    (year
                        ? date.year < DateTime.now().year
                        : DateTime(date.year, date.month).isBefore(DateTime(DateTime.now().year, DateTime.now().month)))
                    ? () => step(1)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          ...[
            const Center(child: Text('Logged encounters · ★ Shiny')),
            for (int m = 1; m <= 12; m++)
              if (year || date.month == m) ...[
                SectionHeader(
                  const [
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
                Wrap(
                  spacing: 3,
                  runSpacing: 3,
                  children: [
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
                                width: 42,
                                height: 36,
                                color: Theme.of(c).colorScheme.primary
                                    .withAlpha(n == 0 ? 12 : math.min(195, 40 + (math.log(n + 1) * 20).round())),
                                child: Text('$i${stars.contains(k) ? "★" : ""}'),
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
      builder: (ctx) => Dialog.fullscreen(
        child: Stack(
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(seconds: 3),
              builder: (c, v, _) => LayoutBuilder(
                builder: (_, box) => Stack(
                  children: [
                    for (int i = 0; i < 70; i++)
                      Positioned(
                        left: (i * 71 % 100) * box.maxWidth / 100,
                        top: (v * 1.6 - (i % 10) / 18) * box.maxHeight,
                        child: Transform.rotate(
                          angle: i * v,
                          child: Container(color: Colors.primaries[i % Colors.primaries.length], width: 6, height: 12),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final a in newly) ...[
                      Icon(Icons.workspace_premium, size: 120, color: a.color),
                      Text(a.title, style: Theme.of(ctx).textTheme.headlineSmall),
                      Text('Tier ${a.tier} · ${a.value} ${a.unit}'),
                    ],
                    FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
