part of 'features.dart';

final _stores = Expando<Encounters>();
Encounters encounters(BuildContext c) {
  final s = AppScope.of(c);
  return _stores[s] ??= Encounters(s.folder);
}

class EncounterSettings extends StatefulWidget {
  const EncounterSettings({super.key, this.onComplete});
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
        if (busy) const LinearProgressIndicator(),
        OverflowBar(
          children: [
            TextButton(onPressed: busy ? null : () => run(true), child: const Text('Download All')),
            TextButton(onPressed: busy || n + count == 0 ? null : () => run(false), child: const Text('Delete')),
          ],
        ),
      ],
    );
  }
}

class DexScreen extends StatefulWidget {
  const DexScreen({super.key});
  @override
  State<DexScreen> createState() => _DexState();
}

class _DexState extends State<DexScreen> {
  int tab = 0;
  String ability = '', egg = '', status = '', type = '', generation = '', available = '';
  bool forms = true;
  bool get places => tab == 1;
  String query = '';
  @override
  Widget build(BuildContext context) {
    final files = encounters(context);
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
    final tiles = AppScope.of(context).local('dexTiles') == '1';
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
    return Scaffold(
      appBar: AppBar(
        leading: PopupMenuButton<String>(
          tooltip: 'Tools',
          icon: const Icon(Icons.build_outlined),
          itemBuilder: (_) => [
            for (final group in [
              ['Odds Calculator', 'Catch Chance', 'Egg Helper', 'Sandwich Helper'],
              ['Effectiveness', 'Donuts', 'IV Calculator', 'EV Training'],
              ['Abilities', 'Natures', 'Events'],
            ]) ...[
              if (group.first != 'Odds Calculator') const PopupMenuDivider(),
              for (final v in group) PopupMenuItem(value: v, child: Text(v)),
            ],
          ],
          onSelected: (v) async {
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
              'Sandwich Helper' || 'Egg Helper' => Scaffold(
                appBar: AppBar(title: Text(v)),
                body: Builder(
                  builder: (ctx) {
                    final tiles = helpers(ctx, id).whereType<ExpansionTile>().where((w) => (w.title as Text).data == v);
                    return ListView(
                      children: [
                        if (tiles.isEmpty)
                          const ListTile(title: Text('Not available'))
                        else
                          for (final w in tiles) ...w.children,
                      ],
                    );
                  },
                ),
              ),
              _ => const Calculator(),
            });
          },
        ),
        actions: [
          if (tab == 0)
            IconButton(
              icon: const Icon(Icons.filter_list),
              tooltip: 'Filters',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => StatefulBuilder(
                  builder: (c, set) {
                    void update(VoidCallback f) {
                      setState(f);
                      set(() {});
                    }

                    return AlertDialog(
                      title: const Text('Dex Filters'),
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
                              title: const Text('Ability'),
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
                            SwitchListTile(
                              title: const Text('Forms'),
                              value: forms,
                              onChanged: (v) => update(() => forms = v),
                            ),
                          ],
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => update(() {
                            forms = true;
                            ability = egg = status = type = generation = available = '';
                          }),
                          child: const Text('Reset'),
                        ),
                        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done')),
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
        flexibleSpace: facets(context, [Colors.blue, Colors.green, Colors.deepOrange, Colors.purple][tab]),
        title: const Text('Dex'),
      ),
      body: Column(
        children: [
          FittedBox(
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (final (i, label) in ['Pokémon', 'Places', 'Moves', 'Items'].indexed)
                  ButtonSegment(value: i, label: Text(label)),
              ],
              selected: {tab},
              onSelectionChanged: (v) => setState(() => tab = v.first),
            ),
          ),
          if (tab == 0 || tab == 1)
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: query,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: tab == 0 ? 'Name or number' : 'Region or game',
                    ),
                    onChanged: (v) => setState(() => query = v.toLowerCase()),
                  ),
                ),
                if (tab == 0)
                  IconButton(
                    icon: Icon(tiles ? Icons.list : Icons.grid_view),
                    onPressed: () => AppScope.of(context).setLocal('dexTiles', tiles ? '' : '1'),
                  ),
              ],
            ),
          Expanded(
            child: tab >= 2
                ? KeyedSubtree(key: ValueKey(tab), child: referenceList(tab == 2))
                : places
                ? ListView(
                    children: [
                      for (final gen in gameRegions.keys)
                        for (final games in [
                          gameRegions[gen]!.where(
                            (g) => gen.matchesSearch(query) || g.displayName.matchesSearch(query),
                          ),
                        ])
                          if (games.any(encounterGames.contains)) ...[
                            SectionHeader(gen),
                            for (final g in games.where(encounterGames.contains))
                              ListTile(
                                leading: gameImage(g),
                                title: gameText(g),
                                trailing: Icon(files.has(g) ? Icons.check : Icons.download),
                                onTap: () async {
                                  await openPage(context, Places(g));
                                  if (mounted) setState(() {});
                                },
                              ),
                          ],
                    ],
                  )
                : tiles
                ? GridView.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 185,
                      mainAxisExtent: 185,
                    ),
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final e = list[i];
                      return coloredPanel(
                        c,
                        typeColor(e.types.firstOrNull),
                        InkWell(
                          onTap: () => openPage(c, PokemonPage(e.id)),
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(e.dexLabel),
                                SpriteView(id: e.id, size: 88, shiny: false),
                                Text(e.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                                if (counts[e.dex]! > 1) Text('${counts[e.dex]} Forms'),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  )
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final e = list[i];
                      return ListTile(
                        leading: SpriteView(id: e.id, shiny: false, size: 44),
                        title: Text(e.displayName),
                        trailing: Text(e.dexLabel),
                        subtitle: counts[e.dex]! > 1 ? Text("${counts[e.dex]} Forms") : null,
                        onTap: () => openPage(c, PokemonPage(e.id)),
                        onLongPress: () => quickActions(c, battleForms[e.id]?['of'] ?? e.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class Places extends StatefulWidget {
  const Places(this.game, {super.key});
  final Game game;
  @override
  State<Places> createState() => _PlacesState();
}

class _PlacesState extends State<Places> {
  String query = '';
  bool failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  Future<void> load() async {
    final files = encounters(context);
    setState(() => failed = false);
    try {
      await files.download(widget.game);
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final data = encounters(context).read(widget.game);
    return Scaffold(
      appBar: AppBar(title: gameText(widget.game)),
      body: data == null
          ? Center(
              child: failed
                  ? TextButton(onPressed: load, child: const Text('Download Failed · Try Again'))
                  : const CircularProgressIndicator(),
            )
          : ListView(
              children: [
                TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Location'),
                  onChanged: (v) => setState(() => query = v.toLowerCase()),
                ),
                for (final Data loc in data['locations'])
                  if (loc['name'].toString().matchesSearch(query))
                    ListTile(
                      title: Text(loc['name']),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openPage(context, LocationPage(widget.game, data, loc)),
                    ),
              ],
            ),
    );
  }
}

String levels(Data row) => row['min'] == 0
    ? ''
    : row['min'] == row['max']
    ? 'Lv. ${row['min']}'
    : 'Lv. ${row['min']}–${row['max']}';

class LocationPage extends StatefulWidget {
  const LocationPage(this.game, this.data, this.location, {super.key, this.index = 0, this.profile});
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
    return Scaffold(
      appBar: AppBar(title: Text(widget.location['name'])),
      body: ListView(
        children: [
          if (widget.location['weather'] != null)
            ListTile(title: const Text('Weather'), subtitle: Text(widget.location['weather'].join(', '))),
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
            const SectionHeader('Shiny Locked'),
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
          leading: const Icon(Icons.track_changes),
          title: const Text('Start Area Hunt'),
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
  const PokemonPage(this.slot, {super.key, this.game, this.profile, this.initialShiny = false});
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
  bool all = false, loading = false;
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

  Widget strip(String label, List<PokemonEntry> list) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeader(label),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final e in list)
              InkWell(
                onTap: e.id == widget.slot
                    ? null
                    : () {
                        final next = PokemonPage(e.id, game: game, profile: widget.profile, initialShiny: shiny);
                        if (label == 'Forms' && Navigator.canPop(context)) {
                          Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => next));
                        } else {
                          openPage(context, next);
                        }
                      },
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    children: [
                      SpriteView(id: e.id, size: 68, shiny: shiny),
                      Text(e.displayName),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), files = encounters(context), id = widget.id, d = Pokedex.shared;
    final e = d.entry(id);
    if (e == null) return Scaffold(appBar: AppBar(title: Text(d.name(id))));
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
    return Scaffold(
      backgroundColor: !colorful(context)
          ? null
          : Color.alphaBlend(
              typeColor(look.types.firstOrNull).withValues(alpha: .13),
              Theme.of(context).colorScheme.surface,
            ),
      appBar: AppBar(flexibleSpace: facets(context, typeColor(look.types.firstOrNull)), title: Text(look.displayName)),
      body: ListView(
        children: [
          Center(
            child: InkWell(
              onTap: () => openPage(context, spriteViewer(widget.slot, shiny)),
              child: Stack(
                children: [
                  SpriteView(id: widget.slot, shiny: shiny, size: 160),
                  const Positioned(right: 0, bottom: 0, child: Icon(Icons.open_in_full)),
                ],
              ),
            ),
          ),
          Center(
            child: Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(e.dexLabel),
                for (final type in look.types)
                  Chip(
                    backgroundColor: typeColor(type),
                    label: Text(
                      type,
                      style: TextStyle(
                        color: ThemeData.estimateBrightnessForColor(typeColor(type)) == Brightness.light
                            ? Colors.black
                            : Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (forms.length > 1) strip('Forms', forms),
          actionsFor(context, battle ? id : widget.slot, game: widget.game, profile: widget.profile),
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
              icon: const Icon(Icons.arrow_upward),
              label: const Text('Evolve'),
            ),
          if (rows.isNotEmpty) ...[
            const SectionHeader('Best Odds'),
            for (final group in groups.entries.take(all ? groups.length : 3))
              ListTile(
                leading: gameImage(group.value.first),
                title: Wrap(
                  spacing: 6,
                  children: [
                    for (final g in group.value) ...[if (g != group.value.first) const Text('·'), gameText(g)],
                  ],
                ),
                subtitle: Text(
                  [group.key.$2, bestNeed(group.value.first, group.key.$1)].where((v) => v.isNotEmpty).join(' · '),
                ),
                trailing: Text('${group.key.$4 ? "🔒 " : ""}${group.key.$3.label}'),
                onTap: () async {
                  Game? g = group.value.first;
                  if (group.value.length > 1) {
                    g = await showDialog<Game>(
                      context: context,
                      builder: (c) => SimpleDialog(
                        title: const Text('Which game?'),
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
          if (id == 327)
            ExpansionTile(
              title: const Text('Your Patterns'),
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
          if (era(game) >= 0 || e.generation <= 9)
            ListTile(title: const Text('Catch Chance'), onTap: () => openPage(context, catchPage(id, game))),
          ListTile(title: const Text('IV Calculator'), onTap: () => openPage(context, ivPage(id, game))),
          if ((eventsBook['events'] as List).any((v) => v['p'] == id))
            ListTile(
              title: const Text('Events'),
              onTap: () => openPage(context, eventsPage(id: id)),
            ),
          const SectionHeader('Your Catches'),
          for (final (i, r)
              in (s.records.where((r) => r.currentPokemonID == id || r.pokemonID == id).toList()
                    ..sort((a, b) => b.date.compareTo(a.date)))
                  .indexed)
            ExpansionTile(
              key: ValueKey(r.id),
              initiallyExpanded: i == 0,
              title: Text(r.dateUnknown ? r.displayName : Format.date(r.date)),
              leading: Icon(r.isShiny ? Icons.auto_awesome : Icons.circle_outlined),
              children: [
                ListTile(
                  title: RecordRow(record: r),
                  onTap: () => openPage(context, RecordDetailScreen(recordID: r.id)),
                ),
              ],
            ),
          factsPanel(shown, widget.game),
          dexText(e.dex),
          ...moreFacts(context, shown, game, chain.map((v) => v.dex).toSet()),
          if (widget.profile != null && exclusive(game, dex(id)) != null)
            ListTile(title: const Text('Version Exclusive'), subtitle: Text(exclusive(game, dex(id))!)),
          ...helpers(context, id),
          if (locks['always']?.contains(id) == true) const Center(child: Text('Never Shiny')),
          SwitchRow(title: 'Shiny', value: shiny, onChanged: (v) => setState(() => shiny = v)),
          if (chain.length > 1) strip('Evolutions', chain),

          const SectionHeader('Where to Find'),
          if (encounterGames.any((g) => !files.has(g)))
            ExpansionTile(
              title: const Text('Download All Games'),
              children: [EncounterSettings(onComplete: () => setState(() {}))],
            ),
          if (loading) const LinearProgressIndicator(),
          if (error != null) ListTile(title: Text(error!), onTap: load),
          for (final g in {game, ...encounterGames})
            if (files.read(g) case final Data file)
              Builder(
                builder: (c) {
                  final places = matches(file, id).toList()..sort((a, b) => outbreak(a.$3).compareTo(outbreak(b.$3)));
                  if (places.isEmpty && g != game) return const SizedBox.shrink();
                  return ExpansionTile(
                    key: PageStorageKey(g),
                    leading: gameImage(g),
                    title: gameText(g),
                    subtitle: Text('${places.map((v) => v.$1["name"]).toSet().length} places'),
                    children: [
                      if (warning(id, g) != null) ListTile(title: Text(warning(id, g)!)),
                      for (final (loc, area, t) in places) ...whereRows(file, loc, area, t, id),
                      TextButton(
                        onPressed: () => startHunt(context, NewHuntScreen(target: id, initialGame: g)),
                        child: Text('Hunt in ${g.displayName}'),
                      ),
                    ],
                  );
                },
              ),
        ],
      ),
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
      ? Icons.check
      : profile != null && Progress(profile, s.records).registered.contains(dex(id))
      ? Icons.book
      : null;
  return icon == null ? const SizedBox.shrink() : Icon(icon, size: 17);
}

Widget naturePage() => Scaffold(
  appBar: AppBar(title: const Text('Natures')),
  body: SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: SingleChildScrollView(
      child: DataTable(
        columns: [
          const DataColumn(label: Text('↑ / ↓')),
          for (final s in statNames.skip(1))
            DataColumn(
              label: Text(s, style: const TextStyle(color: Colors.blue)),
            ),
        ],
        rows: [
          for (int u = 1; u <= 5; u++)
            DataRow(
              cells: [
                DataCell(Text(statNames[u], style: const TextStyle(color: Colors.red))),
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
    ExpansionTile(
      title: const Text('Details'),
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
          title: const Text('Names'),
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
        title: const Text('Held in the Wild'),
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
        title: const Text('How to Evolve'),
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
    title: const Text('Best Odds'),
    children: [
      for (final (g, m, o) in rows)
        ListTile(title: gameText(g), subtitle: Text(m.nameIn(g)), trailing: Text(o.label), onTap: () => pick(g, m)),
    ],
  );
}
