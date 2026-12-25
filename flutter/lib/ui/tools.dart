part of 'features.dart';

Widget gameText(Game g, {String? text}) => Builder(
  builder: (c) {
    final bg = Theme.of(c).colorScheme.surface;
    var color = Color(0xff000000 | int.parse(g.table['color'].substring(1), radix: 16));
    final l = bg.computeLuminance();
    for (int i = 0; i < 20; i++) {
      final x = color.computeLuminance();
      if ((math.max(l, x) + .05) / (math.min(l, x) + .05) >= 4.5) break;
      color = Color.lerp(color, l > .18 ? Colors.black : Colors.white, .16)!;
    }
    return Text(
      text ?? g.displayName,
      style: TextStyle(color: color, fontWeight: FontWeight.w600),
    );
  },
);

List<Widget> extraSettings(BuildContext c) {
  final s = AppScope.of(c);
  return [
    SectionHeader('Names and Pictures'),
    choice('Names', language, {'': 'English', for (final k in languages.keys) k: languages[k]['name']}, (v) {
      setLanguage(v);
      s.setLocal('language', v);
    }),
    ToggleRow(
      title: Text('Game Logos'),
      value: showLogos,
      onChanged: (v) {
        showLogos = v;
        s.setLocal('logos', v ? 'on' : 'off');
      },
    ),
    ToggleRow(
      title: Text('Milestones'),
      value: s.local('milestones') != 'off',
      onChanged: (v) => s.setLocal('milestones', v ? 'on' : 'off'),
    ),
    ListTile(
      title: Text('Trash'),
      subtitle: Text('Deleted items stay here for 30 days.'),
      onTap: () => openPage(c, trashPage()),
    ),
    ToggleRow(
      title: Text('Test Mode'),
      subtitle: Text('Separate data, settings and linked devices'),
      value: s.testing,
      onChanged: (v) => switchMode?.call(v, false),
    ),
    if (s.testing)
      ListTile(
        title: Text('Delete Test Data'),
        onTap: () async {
          if (await confirm(c, 'Delete all test data and test links?', ['Delete']) != null) {
            await switchMode?.call(true, true);
          }
        },
      ),
  ];
}

Future<void> shareCard(BuildContext c, CaughtRecord r) {
  final key = GlobalKey(), s = AppScope.of(c);
  final hasStats = r.encounters > 0 || r.oddsLabel.isNotEmpty || r.knownDuration != null;
  return showDialog<void>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final stats = hasStats && s.local('shareHuntStats') != 'off';
        return AlertDialog(
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: key,
                child: Container(
                  width: 300,
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Theme.of(c).colorScheme.primaryContainer, Theme.of(c).colorScheme.surface],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(child: Text(r.displayName, style: Theme.of(c).textTheme.headlineSmall)),
                          if (r.extra['ball'] != null) ballImage(r.extra['ball']),
                        ],
                      ),
                      if (r.currentPokemonID == 327 && validSpot(r.extra['spots']))
                        pattern(int.parse(r.extra['spots'], radix: 16), r.isShiny, 160)
                      else
                        SpriteView(
                          id: recordSlot(r),
                          shiny: r.isShiny,
                          size: 160,
                          fixedStyle: SpriteStyle.fromRaw(AppScope.of(c).spriteStyle).still,
                        ),
                      gameText(r.game),
                      if (!r.dateUnknown) Text(Format.date(r.date)),
                      if (stats && r.encounters > 0) Text('${Format.number(r.encounters)} encounters'),
                      if (stats && r.oddsLabel.isNotEmpty) Text(oddsText(r)),
                      if (stats && r.knownDuration != null) Text(Format.duration(r.knownDuration!)),
                      SizedBox(height: 14),
                      Text('PokeTracker'),
                    ],
                  ),
                ),
              ),
              if (hasStats)
                ToggleRow(
                  title: const Text('Hunt Stats'),
                  value: stats,
                  onChanged: (v) {
                    s.setLocal('shareHuntStats', v ? '' : 'off');
                    set(() {});
                  },
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Close')),
            FilledButton(
              onPressed: () async {
                final image = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(
                  pixelRatio: 3,
                );
                final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
                image.dispose();
                if (bytes != null) {
                  await exportBytes(
                    'PokeTracker-${r.pokemonID}.png',
                    bytes.buffer.asUint8List(),
                    mimeType: 'image/png',
                    extension: 'png',
                  );
                }
              },
              child: Text('Share'),
            ),
          ],
        );
      },
    ),
  );
}

Widget timeline(BuildContext c, String id) {
  final s = AppScope.of(c), h = s.hunts.where((h) => h.id == id).firstOrNull;
  final list = s.records.where((r) => r.huntID == id && r.isShiny).toList()
    ..sort(
      (a, b) => a.totalHuntEncounters == b.totalHuntEncounters
          ? a.date.compareTo(b.date)
          : a.totalHuntEncounters.compareTo(b.totalHuntEncounters),
    );
  return list.isEmpty
      ? SizedBox.shrink()
      : ExpansionTile(
          title: Text('Phase Timeline'),
          children: [
            for (final r in list)
              ListTile(
                leading: SpriteView(id: r.pokemonID, shiny: true, size: 40),
                title: Text(r.displayName),
                subtitle: Text('${r.encounters} · ${Format.duration(r.elapsedSeconds)}'),
                onTap: () => openPage(c, RecordDetailScreen(recordID: r.id)),
              ),
            if (h != null && h.isActive)
              ListTile(
                title: Text('Now'),
                subtitle: Text('${h.phaseEncounters} · ${Format.duration(h.elapsed() - h.lastShinyElapsed)}'),
              ),
          ],
        );
}

List<Widget> oddsDetails(BuildContext c, Hunt h) => [
  SectionHeader('Odds So Far'),
  for (final v in h.stretches)
    ValueRow(
      title: Odds(probability: v['odds'].toDouble(), isApproximate: v['approximate'] == true).label,
      value: '${v['encounters']}',
    ),
  TextButton(
    onPressed: () {
      h.extra.remove('oddsSoFar');
      AppScope.of(c).save();
      Navigator.pop(c);
    },
    child: Text('Use Current Odds for All'),
  ),
];

double? pace(AppStore s, Hunt h) {
  final rows = s.liveDays.where((v) => v['huntID'] == h.id);
  final seconds = rows.fold<double>(0, (n, v) => n + v['seconds']);
  final count = rows.fold<int>(0, (n, v) => n + (v['encounters'] as int));
  if (seconds >= 300 && count > 0) return 3600 * count / seconds;
  return h.elapsed() >= 300 && h.encounters > 0 ? 3600 * h.encounters / h.elapsed() : null;
}

Widget huntTools(BuildContext c, Hunt h) {
  final s = AppScope.of(c);
  final conflict = s.sync['conflicts']?['hunt:${h.id}'] != null;
  return BarButton(
    conflict ? 'Sync Conflict' : 'Hunt Tools',
    Sym.more,
    () => openPage(
      c,
      StreamBuilder(
        stream: Stream.periodic(Duration(seconds: 1)),
        builder: (ctx, _) {
          final current = AppScope.of(ctx).hunts.where((v) => v.id == h.id).firstOrNull;
          return AppPage(
            appBar: PageBar(
              title: Text('Hunt Tools'),
              types: Pokedex.shared.entry(h.pokemonID)?.types ?? const ['normal'],
            ),
            body: ListView(
              children: [
                if (conflict && syncService != null)
                  ListTile(
                    title: Text('Sync Conflict'),
                    onTap: () => openPage(ctx, SyncScreen(sync: syncService!)),
                  ),
                if (current != null) ...[
                  if (pace(s, current) case final double speed) ...[
                    SectionHeader('Time Left at Your Pace'),
                    ValueRow(title: 'Encounters per Hour', value: speed.toStringAsFixed(1)),
                    for (final n in [50, 90])
                      ValueRow(
                        title: '$n %',
                        value: Format.duration(
                          math.max(0, current.threshold(n / 100, targets: true) - current.phaseEncounters) *
                              3600 /
                              speed,
                        ),
                      ),
                  ],
                  timeline(ctx, h.id),
                  ...helpers(ctx, current.pokemonID, current),
                  SectionHeader('Odds Curve'),
                  ...curve(ctx, current.odds, current.phaseEncounters, current),
                  ...oddsDetails(ctx, current),
                ],
              ],
            ),
          );
        },
      ),
    ),
  );
}

int? eggSteps(int id, Game g, bool ability) {
  final cycles = species[id]?['cycles'], info = eggs[g.raw];
  if (cycles == null || info == null) return null;
  return (ability && info['hatchAbility'] ? (cycles + 1) ~/ 2 : cycles) * info['stepsPerCycle'];
}

List<Widget> helpers(BuildContext c, int id, [Hunt? h]) {
  final s = AppScope.of(c), entry = Pokedex.shared.entry(id);
  final games = Game.values
      .where(
        (g) =>
            eggSteps(id, g, false) != null &&
            g.generation >= (entry?.generation ?? 1) &&
            (availability[g.raw] == null ||
                [g, ...counterparts(g)].any(
                  (v) => Pokedex.shared.entries.any(
                    (e) => e.dex == entry?.dex && availability[v.raw]?.contains(e.id) == true,
                  ),
                )),
      )
      .toList();
  final types = <String>{
    for (final n in h?.isArea == true ? (h!.hasTargets ? h.openTargets : h.slots).map((v) => v.pokemonID) : [id])
      ...Pokedex.shared.entry(n)?.types ?? <String>[],
  };
  return [
    if ((h == null && games.isNotEmpty) ||
        (h != null &&
            !h.isArea &&
            [HuntMethod.masuda, HuntMethod.breeding].contains(h.method) &&
            eggSteps(id, h.game, false) != null))
      ExpansionTile(
        title: Text('Egg Helper'),
        children: [
          Builder(
            builder: (ctx) {
              AppScope.of(ctx);
              final g = h?.game ?? games.where((g) => g.raw == s.local('eggGame')).firstOrNull ?? games.first;
              final current =
                  h ??
                  currentHunts(s)
                      .where(
                        (v) =>
                            v.game == g &&
                            v.pokemonID == id &&
                            [HuntMethod.breeding, HuntMethod.masuda].contains(v.method),
                      )
                      .firstOrNull;
              final ability = s.local('ability') != 'off', steps = eggSteps(id, g, ability)!;
              var root = entry;
              while (root?.from != null) {
                root = Pokedex.shared.entry(root!.from!);
              }
              return Column(
                children: [
                  if (h == null) choice('Game', g.raw, gameNames(games), (v) => s.setLocal('eggGame', v)),
                  if (eggs[g.raw]['hatchAbility'])
                    ToggleRow(
                      title: Text('Flame Body / Magma Armor'),
                      value: ability,
                      onChanged: (v) => s.setLocal('ability', v ? 'on' : 'off'),
                    ),
                  ValueRow(title: 'Hatches', value: root?.displayName ?? ''),
                  ValueRow(title: 'Steps · 1 or 5 eggs', value: Format.number(steps)),
                  if (current == null)
                    TextButton(
                      onPressed: () => startHunt(
                        ctx,
                        NewHuntScreen(
                          target: id,
                          initialGame: g,
                          initialMethod: g.methods.contains(HuntMethod.masuda)
                              ? HuntMethod.masuda
                              : HuntMethod.breeding,
                        ),
                      ),
                      child: Text('Start Hunt'),
                    ),
                  for (final h in [?current]) ...[
                    eggBox(h),
                    ValueRow(title: 'Eggs', value: '${h.encounters ~/ 30} boxes + ${h.encounters % 30}'),
                    if (h.elapsed() > 0)
                      ValueRow(title: 'Eggs per Hour', value: (3600 * h.encounters / h.elapsed()).toStringAsFixed(1)),
                    for (final n in [50, 90])
                      Builder(
                        builder: (_) {
                          final left = math.max(0, h.threshold(n / 100) - h.phaseEncounters);
                          return ListTile(
                            title: Text('$n % · $left eggs left'),
                            subtitle: Text(
                              '${Format.number(left * steps)} steps alone · ${Format.number(((left + 4) ~/ 5) * steps)} in fives',
                            ),
                          );
                        },
                      ),
                    if (h.isActive)
                      FilledButton(
                        onPressed: () {
                          h.addEncounters(30);
                          h.startTimer();
                          s.save();
                        },
                        child: Text('Add Box · 30 eggs'),
                      ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    if (recipes.isNotEmpty &&
        (h == null ||
            [Game.scarlet, Game.violet].contains(h.game) &&
                OddsCalculator.options(h.game, h.method).contains(SettingOption.sparklingPower)))
      ExpansionTile(
        title: Text('Sandwich Helper'),
        children: [
          ListTile(title: Text('Where to Get Herba Mystica'), onTap: () => openPage(c, herbaPage())),
          StreamBuilder(
            stream: Stream.periodic(Duration(seconds: 1)),
            builder: (ctx, _) {
              final type = recipes.containsKey(s.local('recipe')) ? s.local('recipe') : types.firstOrNull ?? 'normal';
              final settings = h == null ? HuntSettings() : HuntSettings.fromJson(h.settings.toJson());
              String odds(int power) => OddsCalculator.odds(
                h?.game ?? Game.scarlet,
                h?.method ?? HuntMethod.randomEncounter,
                settings..sparklingPower = power,
                h?.chain ?? 0,
              ).label;
              return Column(
                children: [
                  choice('Type', type, {for (final k in recipes.keys) k: k}, (v) => s.setLocal('recipe', v)),
                  ListTile(
                    title: Text('Sparkling, Encounter and Title Power Lv. 3'),
                    subtitle: Text('${odds(0)} → ${odds(3)}'),
                  ),
                  if (s.remaining > 0)
                    ListTile(
                      title: Text('${s.local("timerType")} · ${Format.duration(s.remaining.toDouble())}'),
                      trailing: TextButton(onPressed: s.stopSandwich, child: Text('Stop')),
                    ),
                  FilledButton(
                    onPressed: () {
                      s.stopSandwich();
                      s.setLocal('timerType', type);
                      s.setLocal('sandwichEnd', '${DateTime.now().millisecondsSinceEpoch + 1800000}');
                      if (h != null && h.isActive && types.contains(type)) {
                        h.settle();
                        s.setLocal('sandwichHunt', h.id);
                        s.setLocal('beforePower', '${h.settings.sparklingPower}');
                        h.settings.sparklingPower = 3;
                        s.save();
                      }
                    },
                    child: Text('Start 30 Minutes'),
                  ),
                  for (final r in recipes[type] ?? [])
                    ListTile(
                      title: Text(
                        [for (final f in r['fillings']) "${f['servings']} × ${f['name']} (${f['pieces']} pieces)"]
                            .join(', '),
                      ),
                      subtitle: Text(r['seasonings'].join(', ')),
                    ),
                ],
              );
            },
          ),
        ],
      ),
  ];
}

Future<void> sharePoster(BuildContext c, int year, List<CaughtRecord> list) {
  final key = GlobalKey();
  return showDialog<void>(
    context: c,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      content: RepaintBoundary(
        key: key,
        child: Container(
          width: 360,
          padding: EdgeInsets.all(14),
          color: Color(0xff171629),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$year  ·  ${list.length} Shinies',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 23),
              ),
              Wrap(
                children: [
                  for (final r in list) SpriteView(id: recordSlot(r), shiny: true, size: list.length > 120 ? 26 : 44),
                ],
              ),
              Text('PokeTracker', style: TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Close')),
        FilledButton(
          onPressed: () async {
            final image = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(
              pixelRatio: list.length > 500 ? 1 : 2,
            );
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            if (bytes != null) {
              await exportBytes(
                'PokeTracker-$year.png',
                bytes.buffer.asUint8List(),
                mimeType: 'image/png',
                extension: 'png',
              );
            }
          },
          child: Text('Share'),
        ),
      ],
    ),
  );
}
