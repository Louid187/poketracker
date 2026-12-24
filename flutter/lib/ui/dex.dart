part of 'features.dart';

final _stores = Expando<Encounters>();
Encounters encounters(BuildContext c) {
  final s = AppScope.of(c);
  return _stores[s] ??= Encounters(s.folder);
}

class EncounterSettings extends StatefulWidget {
  EncounterSettings({super.key, this.onComplete});
  final VoidCallback? onComplete;
  @override
  State<EncounterSettings> createState() => _DownloadState();
}

class _DownloadState extends State<EncounterSettings> {
  bool busy = false;
  int failed = 0;
  Future<void> run(bool download) async {
    final files = encounters(context);
    if (!download && await confirm(context, 'Delete downloaded game data?', ['Delete']) == null) return;
    if (!mounted) return;
    setState(() {
      busy = true;
      failed = 0;
    });
    for (final game in encounterGames) {
      try {
        if (download) {
          await files.download(game);
        } else {
          files.loaded.remove(game);
          if (files.has(game)) await files.file(game).delete();
        }
      } catch (_) {
        failed++;
      }
      if (mounted) setState(() {});
    }
    if (!mounted) return;
    final folder = AppScope.of(context).folder;
    for (final String name in (bundled['files'] as Map? ?? {}).keys.where(
      (v) => v.startsWith('learnsets/') || v.startsWith('items/'),
    )) {
      if (!mounted) return;
      try {
        if (download) {
          await gameFile(folder, name);
        } else {
          final f = File('${folder.path}/$name');
          if (await f.exists()) await f.delete();
        }
      } catch (_) {
        failed++;
      }
    }
    if (mounted) {
      setState(() => busy = false);
      widget.onComplete?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = encounterGames.where(encounters(context).has).length;
    final folder = AppScope.of(context).folder;
    final other = (bundled['files'] as Map? ?? {}).keys.where(
      (v) => v.startsWith('learnsets/') || v.startsWith('items/'),
    );
    final count = other.where((name) => File('${folder.path}/$name').existsSync()).length;
    return Column(
      children: [
        ListTile(
          title: Text('$n / ${encounterGames.length} games'),
          subtitle: Text('$count / ${other.length} moves and item files${failed > 0 ? " · $failed failed" : ""}'),
        ),
        if (busy) LinearProgressIndicator(),
        OverflowBar(
          children: [
            TextButton(onPressed: busy ? null : () => run(true), child: Text('Download All')),
            TextButton(onPressed: busy || n + count == 0 ? null : () => run(false), child: Text('Delete')),
          ],
        ),
      ],
    );
  }
}

const dexModes = [('Pokémon', 'fire'), ('Places', 'grass'), ('Moves', 'psychic'), ('Items', 'water')];

class DexScreen extends StatefulWidget {
  const DexScreen({super.key});
  @override
  State<DexScreen> createState() => _DexTab();
}

/// The Dex tab (DexPage.swift): name, tabs and search on the tab's color, the list below.
class _DexTab extends State<DexScreen> {
  String ability = '', egg = '', status = '', type = '', generation = '', available = '';
  bool forms = true;
  String query = '', kind = '', moveType = '';

  Future<void> tool(String v) async {
    final id = ['IV Calculator', 'Catch Chance', 'Egg Helper'].contains(v) ? await pickPokemon(context) : 25;
    if (id == null || !context.mounted) return;
    final g = AppScope.of(context).lastGame;
    openPage(context, switch (v) {
      'IV Calculator' => ivPage(id, g),
      'EV Training' => trainingPage(),
      'Catch Chance' => catchPage(id, g),
      'Events' => eventsPage(),
      'Abilities' => abilityPage(),
      'Natures' => naturePage(),
      'Effectiveness' => effectiveness(),
      'Donuts' => donutPage(),
      'Sandwich Helper' || 'Egg Helper' => AppPage(
        appBar: PageBar(title: Text(v)),
        body: Builder(
          builder: (ctx) {
            final tiles = helpers(ctx, id).whereType<ExpansionTile>().where((w) => (w.title as Text).data == v);
            return ListView(
              children: [
                if (tiles.isEmpty) ListTile(title: Text('Not available')) else for (final w in tiles) ...w.children,
              ],
            );
          },
        ),
      ),
      _ => Calculator(),
    });
  }

  void filters() => showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) {
        void update(VoidCallback f) {
          setState(f);
          set(() {});
        }

        return AlertDialog(
          title: Text('Dex Filters'),
          scrollable: true,
          content: SizedBox(
            width: 360,
            child: Column(
              children: [
                choice('Collection', status, {
                  '': 'All',
                  'caught': 'Caught',
                  'missing': 'Not Caught',
                  'shiny': 'No Shiny Yet',
                }, (v) => update(() => status = v)),
                choice('Egg Group', egg, {
                  '': 'All',
                  for (final e in facts['eggGroups'].entries) e.key: e.value,
                }, (v) => update(() => egg = v)),
                ListTile(
                  title: Text('Ability'),
                  subtitle: Text(facts['abilities'][ability]?['n'] ?? 'All'),
                  onTap: () async {
                    final v = await searchFact(c, 'Ability', {
                      for (final e in facts['abilities'].entries) int.parse(e.key): e.value['n'],
                    });
                    if (v != null && c.mounted) update(() => ability = v == 0 ? '' : v.toString());
                  },
                ),
                choice('Generation', generation, {
                  '': 'All',
                  for (int i = 1; i <= 9; i++) '$i': '$i',
                }, (v) => update(() => generation = v)),
                choice('Type', type, {
                  '': 'All',
                  for (final t in facts['types'].keys) t: t,
                }, (v) => update(() => type = v)),
                choice('Game', available, {
                  '': 'All',
                  ...gameNames(encounterGames),
                }, (v) => update(() => available = v)),
                ToggleRow(title: Text('Forms'), value: forms, onChanged: (v) => update(() => forms = v)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => update(() {
                forms = true;
                ability = egg = status = type = generation = available = '';
              }),
              child: Text('Reset'),
            ),
            TextButton(onPressed: () => Navigator.pop(c), child: Text('Done')),
          ],
        );
      },
    ),
  );

  int get active =>
      [ability, egg, status, type, generation, available].where((v) => v.isNotEmpty).length + (forms ? 0 : 1);

  List<Item> tools() => [
    for (final (i, group) in const [
      [
        ('Effectiveness', Icons.grid_on),
        ('Natures', Icons.eco),
        ('Abilities', Icons.auto_awesome),
        ('IV Calculator', Icons.bar_chart),
        ('EV Training', Icons.fitness_center),
      ],
      [('Catch Chance', Icons.catching_pokemon), ('Egg Helper', Icons.egg)],
      [
        ('Odds Calculator', Icons.calculate),
        ('Sandwich Helper', Icons.restaurant),
        ('Donuts', Icons.donut_large),
        ('Events', Icons.card_giftcard),
      ],
    ].indexed) ...[
      if (i > 0) const Item.line(),
      for (final (title, icon) in group) Item(title == 'Sandwich Helper' ? 'Sandwich' : title, icon, () => tool(title)),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), mode = (int.tryParse(s.local('dexMode')) ?? 0).clamp(0, 3);
    final (name, color) = dexModes[mode];
    final tiles = s.local('dexTiles') == '1';
    return OpenPage(
      key: ValueKey(mode),
      title: 'Dex',
      types: [color],
      barTitle: name,
      bigTitle: 'Dex',
      actions: [
        BarButton('Tools', Sym.tools, null, items: tools),
        if (mode == 0) BarButton('Filters', Sym.filter, filters, on: active > 0, badge: active),
        if (mode == 2)
          BarButton(
            'Filter',
            Sym.filter,
            null,
            on: kind.isNotEmpty || moveType.isNotEmpty,
            items: () => [
              const Item.heading('Kind'),
              for (final k in [
                '',
                ...{for (final m in (facts['moves'] as Map).values) m['c'].toString()},
              ])
                Item(k.isEmpty ? 'All' : _capital(k), null, () => setState(() => kind = k), on: kind == k),
              const Item.line(),
              const Item.heading('Type'),
              for (final t in ['', ...facts['types'].keys])
                Item(
                  t.isEmpty ? 'All Types' : _capital(t),
                  null,
                  () => setState(() => moveType = t),
                  on: moveType == t,
                ),
            ],
          ),
      ],
      topRoom: 34,
      top: Builder(
        builder: (c) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            OpenSegments<int>(
              options: [for (final (i, m) in dexModes.indexed) (i, m.$1)],
              shown: mode,
              onColors: true,
              choose: (i) {
                setState(() => query = '');
                s.setLocal('dexMode', '$i');
              },
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: OpenSearch(
                    hint: const ['Name or number', 'Region or game', 'Move', 'Item'][mode],
                    text: query,
                    change: (v) => setState(() => query = v.toLowerCase()),
                  ),
                ),
                if (mode == 0)
                  RoundIcon(
                    tiles ? Sym.list : Sym.grid,
                    tip: tiles ? 'List' : 'Tiles',
                    onTap: () => s.setLocal('dexTiles', tiles ? '' : '1'),
                  ),
              ],
            ),
          ],
        ),
      ),
      slivers: switch (mode) {
        0 => pokemon(context, tiles),
        1 => places(context),
        2 => moves(context),
        _ => items(context),
      },
    );
  }

  List<Widget> empty(String title, IconData icon) => [SliverToBoxAdapter(child: OpenEmpty(title, icon))];

  List<Widget> pokemon(BuildContext context, bool tiles) {
    final records = AppScope.of(context).records;
    final owned = {for (final r in records) r.currentPokemonID},
        shinies = {
          for (final r in records)
            if (r.isShiny) r.currentPokemonID,
        };
    final allForms = [
      ...Pokedex.shared.entries,
      for (final row in battleForms.values) PokemonEntry.fromJson(Data.from(row)),
    ];
    final counts = <int, int>{};
    for (final e in allForms) {
      counts[e.dex] = (counts[e.dex] ?? 0) + 1;
    }
    final seen = <int>{};
    final list = allForms
        .where(
          (e) =>
              (forms || e.id == e.dex) &&
              (!battleForms.containsKey(e.id) || status == '' && available == '') &&
              (egg.isEmpty || facts['pokemon']['${e.id}']?['e']?.contains(int.tryParse(egg)) == true) &&
              (ability.isEmpty || facts['pokemon']['${e.id}']?['a']?.values.contains(int.tryParse(ability)) == true) &&
              (generation == '' || generation == '${e.generation}') &&
              (type == '' || e.types.contains(type)) &&
              (available == '' || availability[available]?.contains(e.id) == true) &&
              (status == '' ||
                  status == 'caught' && owned.contains(e.id) ||
                  status == 'missing' && !owned.contains(e.id) ||
                  status == 'shiny' && !neverShiny(e.id) && !shinies.contains(e.id)),
        )
        .where((e) => '${e.english} ${e.displayName} ${e.dexLabel}'.matchesSearch(query))
        .where((e) => seen.add(e.dex))
        .toList();
    if (list.isEmpty) return empty('No Pokémon', Sym.filter);
    void open(PokemonEntry e) => openPage<void>(context, PokemonPage(e.id), mark: 'd${e.id}');
    final look = Look.of(context);
    if (tiles) {
      return [
        SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 134,
            mainAxisExtent: 134,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: list.length,
          itemBuilder: (c, i) {
            final e = list[i], n = counts[e.dex] ?? 1;
            return Marked(
              'd${e.id}',
              radius: 16,
              child: Tap(
                radius: 16,
                label: e.displayName,
                onTap: () => open(e),
                onMenu: (at) => quickMenu(c, at, battleForms[e.id]?['of'] ?? e.id),
                child: TypeTile(
                  types: e.types,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SpriteView(id: e.id, shiny: false, size: 74),
                        FittedBox(child: Text(e.displayName, style: Txt.subheadline.bold)),
                        FittedBox(
                          child: Text(
                            n > 1 ? '${e.dexLabel} · $n Forms' : e.dexLabel,
                            style: Txt.caption2.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ];
    }
    return [
      SliverFixedExtentList.builder(
        itemExtent: 53,
        itemCount: list.length,
        itemBuilder: (c, i) {
          final e = list[i], n = counts[e.dex] ?? 1;
          return Marked(
            'd${e.id}',
            child: Tap(
              radius: 10,
              onTap: () => open(e),
              onMenu: (at) => quickMenu(c, at, battleForms[e.id]?['of'] ?? e.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    SpriteView(id: e.id, shiny: false, size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Txt.body.copyWith(fontWeight: FontWeight.w500),
                          ),
                          if (n > 1) Text('$n Forms', style: Txt.caption.on(look.secondary)),
                        ],
                      ),
                    ),
                    for (final t in e.types) Padding(padding: const EdgeInsets.only(left: 6), child: TypeBadge(t)),
                    const SizedBox(width: 12),
                    Text(
                      e.dexLabel,
                      style: Txt.subheadline
                          .on(look.secondary)
                          .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ];
  }

  List<Widget> places(BuildContext context) {
    final rows = [
      for (final region in gameRegions.keys)
        if (gameRegions[region]!.where(encounterGames.contains).toList() case final List<Game> games
            when games.isNotEmpty &&
                (region.matchesSearch(query) || games.any((g) => g.displayName.matchesSearch(query))))
          (region, games),
    ];
    if (rows.isEmpty) return empty('No Regions', Sym.place);
    return [
      SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (c, i) {
          final (region, games) = rows[i];
          return Marked(
            'region$region',
            child: Tap(
              radius: 12,
              onTap: () => openPage<void>(c, RegionPage(region, games), mark: 'region$region'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Row(
                  spacing: 14,
                  children: [
                    SizedBox(
                      width: 76,
                      child: Row(
                        children: [
                          for (final g in games.take(2))
                            Align(
                              widthFactor: .78,
                              child: SizedBox.square(dimension: 42, child: FittedBox(child: gameImage(g))),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 3,
                        children: [
                          Text(region, style: Txt.title3.bold),
                          for (final set in gameSets(games)) gameNames2(set),
                        ],
                      ),
                    ),
                    const OpenArrow(),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ];
  }

  List<Widget> moves(BuildContext context) {
    final rows = [
      for (final e in (facts['moves'] as Map).entries)
        if (e.value['n'].toString().matchesSearch(query) &&
            (kind.isEmpty || e.value['c'] == kind) &&
            (moveType.isEmpty || e.value['t'] == moveType))
          (int.parse(e.key), e.value as Map),
    ]..sort((a, b) => a.$2['n'].compareTo(b.$2['n']));
    if (rows.isEmpty) return empty('No Moves', Sym.filter);
    final look = Look.of(context), small = Txt.caption.semibold.on(look.secondary);
    Widget cell(Object? v, TextStyle style) => SizedBox(
      width: 44,
      child: Text('${v ?? '–'}', textAlign: TextAlign.end, style: style),
    );
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Row(
            children: [
              Expanded(child: Text('Move', style: small)),
              cell('Power', small),
              cell('Acc.', small),
              cell('PP', small),
            ],
          ),
        ),
      ),
      SliverFixedExtentList.builder(
        itemExtent: 44,
        itemCount: rows.length,
        itemBuilder: (c, i) {
          final (id, m) = rows[i];
          final number = Txt.subheadline.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
          return Marked(
            'move$id',
            child: Tap(
              radius: 10,
              onTap: () => openPage<void>(c, movePage(id, null), mark: 'move$id'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 78,
                      child: Align(alignment: Alignment.centerLeft, child: TypeBadge(m['t'])),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        m['n'],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Txt.body.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                    cell(m['p'], number),
                    cell(m['a'], number),
                    cell(m['pp'], number),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ];
  }

  List<Widget> items(BuildContext context) {
    final kinds = <String, List<Data>>{};
    for (final e in List<Data>.from(itemBook['items'])) {
      if (e['n'].toString().matchesSearch(query)) (kinds[e['k'].toString()] ??= []).add(e);
    }
    if (kinds.isEmpty) return empty('No Items', Sym.boxes);
    if (query.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: TileGrid(
            min: 150,
            spacing: 10,
            children: [
              for (final (i, k) in kinds.entries.indexed)
                Tap(
                  radius: 18,
                  onTap: () => openPage<void>(context, ItemKindPage(k.key, k.value, itemType(i)), mark: 'kind${k.key}'),
                  child: TypeTile(
                    types: [itemType(i)],
                    radius: 18,
                    child: SizedBox(
                      height: 104,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            itemPicture(k.value.first),
                            const Spacer(),
                            FittedBox(child: Text(_capital(k.key), style: Txt.headline)),
                            Text('${k.value.length}', style: Txt.caption.semibold),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ];
    }
    return [
      for (final k in kinds.entries) ...[
        SliverToBoxAdapter(child: DexHeading(_capital(k.key), count: k.value.length)),
        itemRows(k.value),
      ],
    ];
  }
}

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).replaceAll('-', ' ');
String itemType(int i) => const [
  'water',
  'grass',
  'fire',
  'psychic',
  'electric',
  'ghost',
  'steel',
  'ice',
  'ground',
  'dragon',
  'fairy',
  'rock',
  'poison',
][i % 13];

/// Versions of the same games together: "X · Y".
List<List<Game>> gameSets(List<Game> games) {
  final out = <List<Game>>[];
  for (final g in games) {
    if (out.any((s) => s.contains(g))) continue;
    out.add([g, ...counterparts(g).where((v) => v != g && games.contains(v))]);
  }
  return out;
}

Widget gameNames2(List<Game> games) => Wrap(
  spacing: 5,
  children: [
    for (final (i, g) in games.indexed) ...[if (i > 0) const Text('·'), gameText(g)],
  ],
);

Widget itemRows(List<Data> list) => SliverFixedExtentList.builder(
  itemExtent: 50,
  itemCount: list.length,
  itemBuilder: (c, i) => Marked(
    'item${list[i]['id']}',
    child: Tap(
      radius: 10,
      onTap: () => openPage<void>(c, itemPage(list[i], null), mark: 'item${list[i]['id']}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          spacing: 12,
          children: [
            itemPicture(list[i]),
            Expanded(
              child: Text(
                list[i]['n'],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Txt.body.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            const OpenArrow(),
          ],
        ),
      ),
    ),
  ),
);

/// The items of one kind, as a list or as tiles.
class ItemKindPage extends StatefulWidget {
  const ItemKindPage(this.kind, this.items, this.type, {super.key});
  final String kind, type;
  final List<Data> items;
  @override
  State<ItemKindPage> createState() => _ItemKind();
}

class _ItemKind extends State<ItemKindPage> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), tiles = s.local('itemTiles') == '1', title = _capital(widget.kind);
    final list = widget.items.where((e) => e['n'].toString().matchesSearch(query)).toList()
      ..sort((a, b) => a['n'].compareTo(b['n']));
    return OpenPage(
      title: title,
      types: [widget.type],
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: OpenTitle(title)),
              Opacity(opacity: .7, child: Text('${list.length}', style: Txt.title2)),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: OpenSearch(hint: 'Item', text: query, change: (v) => setState(() => query = v.toLowerCase())),
              ),
              RoundIcon(
                tiles ? Sym.list : Sym.grid,
                tip: tiles ? 'List' : 'Tiles',
                onTap: () => s.setLocal('itemTiles', tiles ? '' : '1'),
              ),
            ],
          ),
        ],
      ),
      slivers: [
        if (list.isEmpty) SliverToBoxAdapter(child: OpenEmpty('No Items', Sym.boxes)),
        if (!tiles)
          itemRows(list)
        else
          SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 134,
              mainAxisExtent: 108,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: list.length,
            itemBuilder: (c, i) => OpenCard(
              onTap: () => openPage<void>(c, itemPage(list[i], null), mark: 'item${list[i]['id']}'),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4,
                children: [
                  itemPicture(list[i]),
                  Text(
                    list[i]['n'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Txt.caption.semibold,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A region's places. Older and newer games of a region have their own.
class RegionPage extends StatefulWidget {
  const RegionPage(this.region, this.games, {super.key});
  final String region;
  final List<Game> games;
  @override
  State<RegionPage> createState() => _RegionState();
}

class _RegionState extends State<RegionPage> {
  String query = '';
  bool failed = false;
  late final sets = gameSets(widget.games);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  List<Game> get games {
    final chosen = AppScope.of(context).local('regionGames-${widget.region}');
    return sets.where((s) => s.first.raw == chosen).firstOrNull ?? sets.first;
  }

  Future<void> load() async {
    if (!mounted) return;
    final files = encounters(context), list = games;
    setState(() => failed = false);
    try {
      await Future.wait([for (final g in list) files.download(g)]);
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), files = encounters(context), look = Look.of(context), shown = games;
    final data = {
      for (final g in shown)
        if (files.read(g) case final Data d) g: d,
    };
    final places = <String, Map<Game, Data>>{};
    for (final MapEntry(key: g, value: d) in data.entries) {
      for (final Data loc in d['locations']) {
        if (loc['name'].toString().matchesSearch(query)) (places[loc['name']] ??= {})[g] = loc;
      }
    }
    final rows = places.entries.toList();
    return OpenPage(
      title: widget.region,
      types: const ['grass'],
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          OpenTitle(widget.region),
          OpenSearch(hint: 'Location', text: query, change: (v) => setState(() => query = v.toLowerCase())),
        ],
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                if (sets.length == 1)
                  gameNames2(sets.first)
                else
                  for (final set in sets)
                    Tap(
                      radius: 20,
                      onTap: () {
                        s.setLocal('regionGames-${widget.region}', set.first.raw);
                        WidgetsBinding.instance.addPostFrameCallback((_) => load());
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: look.box(set == shown ? .16 : .06),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            Expanded(child: gameNames2(set)),
                            if (set == shown) Icon(Sym.check, size: 16),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
        if (data.length < shown.length)
          SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(30),
                child: failed
                    ? TextButton(onPressed: load, child: const Text('Download Failed · Try Again'))
                    : const CircularProgressIndicator(),
              ),
            ),
          )
        else if (rows.isEmpty)
          SliverToBoxAdapter(child: OpenEmpty('No Locations', Sym.place))
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (c, i) {
              final MapEntry(key: name, value: at) = rows[i];
              final g = at.keys.first;
              return Marked(
                'place$name',
                child: Tap(
                  radius: 10,
                  onTap: () => openPage<void>(c, LocationPage(g, data[g]!, at[g]!), mark: 'place$name'),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: Text(name, style: Txt.body.copyWith(fontWeight: FontWeight.w500)),
                        ),
                        if (at.length < shown.length) gameNames2(at.keys.toList()),
                        const OpenArrow(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

String levels(Data row) => row['min'] == 0
    ? ''
    : row['min'] == row['max']
    ? 'Lv. ${row['min']}'
    : 'Lv. ${row['min']}–${row['max']}';

class LocationPage extends StatefulWidget {
  LocationPage(this.game, this.data, this.location, {super.key, this.index = 0, this.profile});
  final int index;
  final Data? profile;
  final Game game;
  final Data data, location;
  @override
  State<LocationPage> createState() => _LocationState();
}

class _LocationState extends State<LocationPage> {
  late int area = widget.index;
  int methodIndex = 0;
  final selected = <int, Map<String, String>>{};
  @override
  Widget build(BuildContext context) {
    final areas = widget.location['areas'] as List;
    final tables = List.of(areas[area]['tables'])..sort((a, b) => outbreak(a).compareTo(outbreak(b)));
    final data = widget.data, g = widget.game;
    final ids = <int>{
      for (final t in tables)
        for (final e in t['entries']) e['p'],
    };
    return AppPage(
      appBar: PageBar(title: Text(widget.location['name'])),
      body: ListView(
        children: [
          if (widget.location['weather'] != null)
            ListTile(title: Text('Weather'), subtitle: Text(widget.location['weather'].join(', '))),
          if (areas.length > 1)
            choice(
              'Area',
              '$area',
              {for (int i = 0; i < areas.length; i++) '$i': areas[i]['name'] == '' ? 'All' : areas[i]['name']},
              (v) => setState(() {
                area = int.parse(v);
                methodIndex = 0;
                selected.clear();
              }),
            ),
          if (tables.length > 1)
            choice('Method', '$methodIndex', {
              for (final (i, t) in tables.indexed) '$i': data['methods'][t['method']]['name'],
            }, (v) => setState(() => methodIndex = int.parse(v))),
          if (tables.isNotEmpty) ...table(TableData(data, tables[methodIndex]), selected[methodIndex] ??= {}),
          if (ids.any((id) => warning(id, g) != null)) ...[
            SectionHeader('Shiny Locked'),
            for (final id in ids)
              if (warning(id, g) != null) ListTile(title: Text(warning(id, g)!)),
          ],
        ],
      ),
    );
  }

  List<Widget> table(TableData t, Map<String, String> picks) {
    final g = widget.game;
    final rows = t.rows(picks);
    final m = t.table['method'];
    final name = [widget.location['name'], widget.location['areas'][area]['name']].where((s) => s != '').join(' · ');
    return [
      SectionHeader(t.data['methods'][m]['name']),
      for (final e in t.options.entries)
        choice(e.key, picks[e.key] ?? t.initial[e.key], {
          for (final v in e.value) v: v.isEmpty ? 'None' : t.data['conditions'][v]['name'],
        }, (v) => setState(() => picks[e.key] = v)),
      for (final r in rows)
        ListTile(
          leading: SpriteView(id: r['id'], shiny: false, size: 42),
          title: Wrap(children: [Text(Pokedex.shared.name(r['id'])), placeMark(context, r['id'], widget.profile)]),
          subtitle: Text([levels(r), ?warning(r['id'], g)].join(' · ')),
          trailing: r["rate"] > 0 ? Text(Format.percent(r['rate'] / 100)) : null,
          onTap: () => openPage(context, PokemonPage(r['id'], game: g, profile: widget.profile)),
          onLongPress: () => quickActions(context, r['id'], game: g),
        ),
      if (t.random && rows.length > 1)
        ListTile(
          leading: Icon(Sym.scope),
          title: Text('Start Area Hunt'),
          onTap: () => startHunt(
            context,
            NewHuntScreen(
              initialGame: g,
              initialMethod: encounterMethod(g, m),
              area: name,
              initialSlots: [
                for (final r in rows) AreaSlot(pokemonID: r['id'], rate: r["rate"] > 0 ? r["rate"] : null),
              ],
            ),
          ),
        ),
    ];
  }
}

Iterable<(Data, Data, Data)> matches(Data data, int id) sync* {
  for (final Data loc in data['locations']) {
    for (final Data area in loc['areas']) {
      for (final Data t in area['tables']) {
        if (t['entries'].any((e) => e['p'] == id)) yield (loc, area, t);
      }
    }
  }
}

List<(Game, HuntMethod, Odds)> ranking(Encounters files, PokemonEntry e, {Game? only}) {
  final rows = <(Game, HuntMethod, Odds)>[];
  if (locks['always']?.contains(e.id) == true) return rows;
  for (final g in Game.values) {
    if (only != null && only != g) continue;
    final file = files.read(g);
    final found = file == null ? <(Data, Data, Data)>[] : matches(file, e.id).toList();
    if (found.isEmpty &&
        regions[g.raw]?['sections'].any((section) => section['species'].contains(e.dex) == true) != true) {
      continue;
    }
    for (final m in g.methods) {
      if ([HuntMethod.ultraWormhole, HuntMethod.pokePelago].contains(m)) continue;
      if ([HuntMethod.breeding, HuntMethod.masuda].contains(m) && species[e.id]?['eggs'] == false) continue;
      const limited = [
        'softReset',
        'runAway',
        'fossil',
        'friendSafari',
        'horde',
        'sosChain',
        'islandScan',
        'dynamaxAdventure',
        'maxRaid',
        'teraRaid',
        'grandUnderground',
        'hyperspace',
        'pokeRadar',
        'chainFishing',
      ];
      if (file == null && limited.contains(m.raw)) continue;
      if (file != null &&
          [
            ...limited,
            if (file['methods']['mass-outbreak'] != null) 'massOutbreak',
            if (file['methods']['massive-mass-outbreak'] != null) 'massiveMassOutbreak',
            'randomEncounter',
            'numberBattled',
            'catchCombo',
            'dexNav',
          ].contains(m.raw) &&
          !found.any((match) {
            final t = match.$3;
            return t['entries'].any(
              (entry) =>
                  entry['p'] == e.id &&
                  supports(m.raw, t['method'], file['methods'][t['method']]['random'], entry['c'] ?? []),
            );
          })) {
        continue;
      }
      rows.add((g, m, best(g, m)));
    }
  }
  rows.sort((a, b) {
    final cmp = b.$3.probability.compareTo(a.$3.probability);
    return cmp != 0 ? cmp : b.$1.generation.compareTo(a.$1.generation);
  });
  return rows;
}

class PokemonPage extends StatefulWidget {
  PokemonPage(this.slot, {super.key, this.game, this.profile, this.initialShiny = false});
  final Data? profile;
  final int slot;
  int get id => battleForms[slot]?['of'] ?? sourceID(slot);
  final bool initialShiny;
  final Game? game;
  @override
  State<PokemonPage> createState() => _PokemonState();
}

class _PokemonState extends State<PokemonPage> {
  late bool shiny = widget.initialShiny;
  bool all = false, loading = false, allPlaces = false;
  late Game game;
  String? error;
  @override
  void initState() {
    super.initState();
    game = widget.game ?? Game.scarlet;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        game = widget.game ?? AppScope.of(context).lastGame;
        load();
      }
    });
  }

  Future<void> load() async {
    final g = game;
    setState(() {
      loading = encounterGames.contains(g);
      error = null;
    });
    if (!loading) return;
    try {
      await encounters(context).download(g);
    } catch (_) {
      if (game == g) error = 'Download Failed';
    }
    if (mounted && game == g) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), files = encounters(context), id = widget.id, d = Pokedex.shared;
    final e = d.entry(id);
    if (e == null) return AppPage(appBar: PageBar(title: Text(d.name(id))));
    final forms = [
      for (final v in d.entries.where((v) => v.dex == e.dex)) ...[v, ...extras(v)],
      for (final f in battleForms.values)
        if (f['dex'] == e.dex) PokemonEntry.fromJson(Data.from(f)),
    ];
    final look = forms.where((v) => v.id == widget.slot).firstOrNull ?? e;
    final battle = battleForms.containsKey(widget.slot);
    final shown = battle ? widget.slot : id;
    var root = e;
    while (root.from != null && d.entry(root.from!) != null) {
      root = d.entry(root.from!)!;
    }
    final chain = [root, ...d.evolutions(root.id)];
    final rows = ranking(files, e);
    final filtered = rows;
    final groups = <(HuntMethod, String, Odds, bool), List<Game>>{};
    for (final (g, m, o) in filtered) {
      (groups[(m, m.nameIn(g), o, lockApplies(m) && warning(id, g) != null)] ??= []).add(g);
    }
    final looks = <PokemonEntry>[], names = <int>{};
    for (final v in forms) {
      if (names.add(v.id)) looks.add(v);
    }
    void turn(int to) => Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        settings: ModalRoute.of(context)?.settings,
        pageBuilder: (_, _, _) => PokemonPage(to, game: widget.game, profile: widget.profile, initialShiny: shiny),
      ),
    );
    Widget lookButton(PokemonEntry v, bool wide) => Builder(
      builder: (c) {
        final on = v.id == widget.slot, tint = Look.of(c);
        return Tap(
          radius: 12,
          onTap: on ? null : () => turn(v.id),
          child: Container(
            width: wide ? null : 92,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: on ? tint.primary.withValues(alpha: .18) : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              spacing: 2,
              children: [
                SpriteView(id: v.id, shiny: shiny, size: 52),
                Text(
                  v.id > slotStep ? slotLabel(v.id).replaceFirst(d.name(id), '').trim() : v.form ?? v.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Txt.caption2,
                ),
              ],
            ),
          ),
        );
      },
    );
    final mine = s.records.where((r) => r.currentPokemonID == id || r.pokemonID == id).toList()
      ..sort((a, b) {
        final p = widget.profile?['id'], x = a.extra['profileID'] == p, y = b.extra['profileID'] == p;
        return p != null && x != y ? (x ? -1 : 1) : b.date.compareTo(a.date);
      });
    final found = {
      for (final g in {if (widget.game != null) game, ...encounterGames})
        if (files.read(g) case final Data file)
          if (matches(file, id).toList()..sort((a, b) => outbreak(a.$3).compareTo(outbreak(b.$3))) case final places
              when places.isNotEmpty)
            g: (file, places),
    };
    return OpenPage(
      title: look.displayName,
      types: look.types,
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: OpenTitle(look.displayName)),
              Opacity(opacity: .85, child: Text(e.dexLabel, style: Txt.body)),
            ],
          ),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final t in look.types) TypeBadge(t)]),
          Stack(
            alignment: Alignment.center,
            children: [
              Tap(
                radius: 20,
                label: 'Enlarge',
                onTap: () => openPage(context, spriteViewer(widget.slot, shiny)),
                child: SpriteView(id: widget.slot, shiny: shiny, size: 200),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: RoundIcon(
                  Icons.open_in_full,
                  tip: 'Enlarge',
                  onTap: () => openPage(context, spriteViewer(widget.slot, shiny)),
                ),
              ),
            ],
          ),
          Center(
            child: SizedBox(
              width: 220,
              child: OpenSegments<bool>(
                options: const [(false, 'Normal'), (true, 'Shiny')],
                shown: shiny,
                onColors: true,
                choose: (v) => setState(() => shiny = v),
              ),
            ),
          ),
          if (looks.length > 4)
            SideScroll(children: [for (final v in looks) lookButton(v, false)])
          else if (looks.length > 1)
            Row(children: [for (final v in looks) Expanded(child: lookButton(v, true))]),
          actionsFor(context, battle ? id : widget.slot, game: widget.game, profile: widget.profile),
        ],
      ),
      children: [
        if (locks['always']?.contains(id) == true)
          OpenFact('Can never be shiny', '', leading: Icon(Sym.lock, color: systemOrange, size: 20)),
        if (s.records.any(
          (r) => r.targetID == id && (widget.profile == null || r.extra['profileID'] == widget.profile?['id']),
        ))
          FilledButton.icon(
            onPressed: () => evolveCatch(
              context,
              id,
              s.records
                  .where(
                    (r) =>
                        r.targetID == id && (widget.profile == null || r.extra['profileID'] == widget.profile?['id']),
                  )
                  .toList(),
            ),
            icon: Icon(Icons.arrow_upward),
            label: Text('Evolve'),
          ),
        if (id == 327)
          ExpansionTile(
            title: Text('Your Patterns'),
            children: [
              Wrap(
                children: [
                  for (final r in s.records)
                    if (r.currentPokemonID == 327 && validSpot(r.extra['spots']))
                      InkWell(
                        onTap: () => openPage(context, RecordDetailScreen(recordID: r.id)),
                        child: pattern(int.parse(r.extra['spots'], radix: 16), r.isShiny, 96),
                      ),
                ],
              ),
            ],
          ),
        if (mine.isNotEmpty) ...[
          DexHeading('Your Catches', count: mine.length),
          for (final r in mine)
            OpenCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              onTap: () => openPage<void>(context, RecordDetailScreen(recordID: r.id)),
              child: RecordRow(record: r),
            ),
        ],
        factsPanel(shown, widget.game),
        if (chain.length > 1) ...[
          const DexHeading('Evolutions'),
          SideScroll(
            children: [
              for (final (i, v) in chain.indexed) ...[
                if (i > 0) Icon(Sym.forward, size: 16, color: Look.of(context).label(look.types.first)),
                Tap(
                  radius: 12,
                  onTap: v.id == id
                      ? null
                      : () => openPage<void>(
                          context,
                          PokemonPage(v.id, game: widget.game, profile: widget.profile, initialShiny: shiny),
                        ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      children: [
                        SpriteView(id: v.id, shiny: shiny, size: 72),
                        Text(v.displayName, style: v.id == id ? Txt.caption.bold : Txt.caption),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        ...moreFacts(context, shown, game, chain.map((v) => v.dex).toSet()),
        dexText(e.dex),
        if (rows.isNotEmpty) ...[
          DexHeading('Best Odds'),
          for (final group in groups.entries.take(all ? groups.length : 3))
            ListTile(
              leading: gameImage(group.value.first),
              title: Wrap(
                spacing: 6,
                children: [
                  for (final g in group.value) ...[if (g != group.value.first) Text('·'), gameText(g)],
                ],
              ),
              subtitle: Text(
                [group.key.$2, bestNeed(group.value.first, group.key.$1)].where((v) => v.isNotEmpty).join(' · '),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  if (group.key.$4) Icon(Sym.lock, size: 16, color: systemOrange),
                  Text(group.key.$3.label, style: Txt.headline),
                ],
              ),
              onTap: () async {
                Game? g = group.value.first;
                if (group.value.length > 1) {
                  g = await showDialog<Game>(
                    context: context,
                    builder: (c) => SimpleDialog(
                      title: Text('Which game?'),
                      children: [
                        for (final v in group.value) ListTile(title: gameText(v), onTap: () => Navigator.pop(c, v)),
                      ],
                    ),
                  );
                }
                if (g != null && context.mounted) {
                  startHunt(context, NewHuntScreen(target: id, initialGame: g, initialMethod: group.key.$1));
                }
              },
            ),
          if (groups.length > 3)
            TextButton(onPressed: () => setState(() => all = !all), child: Text(all ? 'Show Less' : 'Show All')),
        ],
        const DexHeading('Where to Find'),
        if (loading) const LinearProgressIndicator(),
        if (error != null) ListTile(title: Text(error!), onTap: load),
        if (encounterGames.any((g) => !files.has(g)))
          ExpansionTile(
            title: const Text('Download All Games'),
            children: [EncounterSettings(onComplete: () => setState(() {}))],
          )
        else if (found.isEmpty)
          Text('Not found in the wild', style: Txt.body.on(Look.of(context).secondary)),
        for (final MapEntry(key: g, value: (file, places)) in found.entries.take(allPlaces ? 99 : 3))
          ExpansionTile(
            key: PageStorageKey(g),
            leading: SizedBox.square(dimension: 32, child: FittedBox(child: gameImage(g))),
            title: gameText(g),
            subtitle: Text(
              places.map((v) => v.$1['name']).toSet().length == 1
                  ? '1 place'
                  : '${places.map((v) => v.$1['name']).toSet().length} places',
            ),
            children: [
              if (warning(id, g) != null)
                ListTile(
                  leading: Icon(Sym.lock, color: systemOrange),
                  title: Text(warning(id, g)!),
                ),
              for (final (loc, area, t) in places) ...whereRows(file, loc, area, t, id),
            ],
          ),
        if (found.length > 3)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => allPlaces = !allPlaces),
              child: Text(allPlaces ? 'Show Less' : 'Show All ${found.length}'),
            ),
          ),
        if (widget.profile != null && exclusive(game, dex(id)) != null)
          ListTile(title: const Text('Version Exclusive'), subtitle: Text(exclusive(game, dex(id))!)),
        ...helpers(context, id),
        if (era(game) >= 0 || e.generation <= 9)
          ListTile(title: Text('Catch Chance'), onTap: () => openPage(context, catchPage(id, game))),
        ListTile(title: Text('IV Calculator'), onTap: () => openPage(context, ivPage(id, game))),
        if ((eventsBook['events'] as List).any((v) => v['p'] == id))
          ListTile(
            title: Text('Events'),
            onTap: () => openPage(context, eventsPage(id: id)),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  List<Widget> whereRows(Data data, Data loc, Data area, Data t, int id) {
    return [
      for (final v in placeDetails(data, loc, area, t, id))
        ListTile(
          title: Text(v['name']),
          subtitle: Text(v['info']),
          onTap: () => openPage(
            context,
            LocationPage(
              Game.fromRaw(data['game']) ?? game,
              data,
              loc,
              index: (loc['areas'] as List).indexOf(area),
              profile: widget.profile,
            ),
          ),
        ),
    ];
  }
}

int outbreak(Map table) => table['method'] == 'mass-outbreak' ? 0 : 1;
Widget placeMark(BuildContext c, int id, Data? profile) {
  final s = AppScope.of(c);
  final records = s.records.where(
    (r) =>
        r.currentPokemonID == id &&
        (profile == null || r.extra['profileID'] == profile['id'] && r.currentlyInRaw == null),
  );
  final icon = records.any((r) => r.isShiny)
      ? Icons.auto_awesome
      : records.isNotEmpty
      ? Sym.check
      : profile != null && Progress(profile, s.records).registered.contains(dex(id))
      ? Sym.book
      : null;
  return icon == null ? SizedBox.shrink() : Icon(icon, size: 17);
}

Widget naturePage() => AppPage(
  appBar: PageBar(title: Text('Natures'), types: const ['psychic', 'fairy']),
  body: SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: SingleChildScrollView(
      child: DataTable(
        columns: [
          DataColumn(label: Text('↑ / ↓')),
          for (final s in statNames.skip(1))
            DataColumn(
              label: Text(s, style: TextStyle(color: Colors.blue)),
            ),
        ],
        rows: [
          for (int u = 1; u <= 5; u++)
            DataRow(
              cells: [
                DataCell(Text(statNames[u], style: TextStyle(color: Colors.red))),
                for (int d = 1; d <= 5; d++)
                  DataCell(
                    Text(
                      u == d
                          ? natures.where((n) => n['up'] == null).elementAt(u - 1)['name']
                          : natures.firstWhere((n) => n['up'] == u && n['down'] == d)['name'],
                    ),
                  ),
              ],
            ),
        ],
      ),
    ),
  ),
);
List<Widget> moreFacts(BuildContext c, int id, Game game, Set<int> family) {
  final f = facts['pokemon']['$id'];
  if (f == null) return [];
  final female = f['f'];
  final familySteps = evolutions
      .where((v) => Pokedex.shared.entry(id)?.evolves == true && family.contains(v['to']))
      .toList();
  final localSteps = familySteps.where((v) => v['games']?.contains(game.raw) != false).toList();
  final scoped = localSteps.isNotEmpty && localSteps.length < familySteps.length;
  return [
    const DexHeading('Details'),
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (f['k'] != null)
          ValueRow(title: 'Category', value: languages[language]?['categories']?['${dex(id)}'] ?? f['k']),
        ValueRow(
          title: 'Generation',
          value: (Pokedex.shared.entry(id)?.generation ?? battleForms[id]?['gen']).toString(),
        ),
        if (eggSteps(id, game, false) != null)
          ValueRow(title: 'Hatch Time', value: '${eggSteps(id, game, false)} steps'),
        if (f['r'] != null)
          ValueRow(title: 'Leveling Rate', value: facts['growthRates']['${f["r"]}'] ?? f['r'].toString()),
        if (f['x'] != null) ValueRow(title: 'Base Experience', value: f['x'].toString()),
        ExpansionTile(
          title: Text('Names'),
          children: [
            for (final l in languages.values)
              if (l['species']?['${dex(id)}'] != null)
                ValueRow(title: l['name'] ?? l['code'], value: l['species']['${dex(id)}']),
          ],
        ),
        if (f['c'] != null) ValueRow(title: 'Catch Rate', value: f['c'].toString()),
        if (female != null)
          ValueRow(
            title: 'Gender',
            value: female < 0 ? 'Genderless' : '${female * 12.5}% female · ${100 - female * 12.5}% male',
          ),
        if (f['e'] != null)
          ValueRow(title: 'Egg Groups', value: (f['e'] as List).map((i) => facts['eggGroups']['$i']).join(', ')),
        if (f['h'] != null)
          ValueRow(title: 'Height', value: '${f["h"] / 10} m · ${(f["h"] * 0.328084).toStringAsFixed(2)} ft'),
        if (f['w'] != null)
          ValueRow(title: 'Weight', value: '${f["w"] / 10} kg · ${(f["w"] * 0.220462).toStringAsFixed(1)} lb'),
        for (final e in (f['y'] as Map? ?? {}).entries)
          ValueRow(title: 'EV · ${statNames[int.parse(e.key)]}', value: e.value.toString()),
      ],
    ),
    if (f['i'] != null)
      ExpansionTile(
        title: Text('Held in the Wild'),
        children: [
          for (final row in f['i'])
            if ((itemBook['items'] as List).where((v) => v['id'] == row[0]).firstOrNull case final Data item)
              ListTile(
                title: Text('${item["n"]} · ${row[1]}%'),
                subtitle: Wrap(
                  spacing: 6,
                  children: [
                    for (final i in row[2])
                      if (Game.fromRaw(facts['games'][i]) case final Game g) gameText(g),
                  ],
                ),
                onTap: () => openPage(c, itemPage(item, game)),
              ),
        ],
      ),
    if (familySteps.isNotEmpty)
      ExpansionTile(
        title: Text('How to Evolve'),
        children: [
          if (scoped) ListTile(title: gameText(game), subtitle: Text(localSteps.map((v) => v['how']).join(' · '))),
          for (final rule in familySteps)
            ListTile(
              title: Text('${Pokedex.shared.name(rule["from"].first)} → ${Pokedex.shared.name(rule["to"])}'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rule['how']),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final raw in rule['games'] ?? [])
                        if (Game.fromRaw(raw) case final Game g) gameText(g),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
  ];
}

Widget bestHunt(BuildContext c, int id, void Function(Game, HuntMethod) pick) {
  final e = Pokedex.shared.entry(id);
  if (e == null) return const SizedBox.shrink();
  final rows = ranking(encounters(c), e);
  if (rows.isEmpty) return const SizedBox.shrink();
  return ExpansionTile(
    title: Text('Best Odds'),
    children: [
      for (final (g, m, o) in rows)
        ListTile(title: gameText(g), subtitle: Text(m.nameIn(g)), trailing: Text(o.label), onTap: () => pick(g, m)),
    ],
  );
}
