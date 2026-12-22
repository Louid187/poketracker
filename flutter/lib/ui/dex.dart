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
  String status = '', type = '', generation = '', available = '';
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
    final list = Pokedex.shared.entries
        .where(
          (e) =>
              (forms || e.id == e.dex) &&
              (generation == '' || generation == '${e.generation}') &&
              (type == '' || e.types.contains(type)) &&
              (available == '' || availability[available]?.contains(e.id) == true) &&
              (status == '' ||
                  status == 'caught' && owned.contains(e.id) ||
                  status == 'missing' && !owned.contains(e.id) ||
                  status == 'shiny' && !shinies.contains(e.id)),
        )
        .where((e) => '${e.english} ${e.displayName} ${e.dexLabel}'.toLowerCase().contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(
        leading: PopupMenuButton<String>(
          tooltip: 'Tools',
          icon: const Icon(Icons.build_outlined),
          itemBuilder: (_) => [
            for (final t in ['Odds Calculator', 'Type Check']) PopupMenuItem(value: t, child: Text(t)),
          ],
          onSelected: (v) => openPage(context, v == 'Type Check' ? typeCheck() : const Calculator()),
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
                            status = type = generation = available = '';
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
          if (tab == 0)
            TextFormField(
              initialValue: query,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Name or number'),
              onChanged: (v) => setState(() => query = v.toLowerCase()),
            ),
          Expanded(
            child: tab >= 2
                ? KeyedSubtree(key: ValueKey(tab), child: referenceList(tab == 2))
                : places
                ? ListView(
                    children: [
                      for (final (gen, games) in Game.byGeneration)
                        if (games.any(encounterGames.contains)) ...[
                          SectionHeader('Generation $gen'),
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
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final e = list[i];
                      return ListTile(
                        leading: SpriteView(id: e.id, shiny: false, size: 44),
                        title: Text(e.displayName),
                        trailing: Text(e.dexLabel),
                        onTap: () => openPage(c, PokemonPage(e.id)),
                        onLongPress: () => quickActions(c, e.id),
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
                  if (loc['name'].toLowerCase().contains(query))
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
  const LocationPage(this.game, this.data, this.location, {super.key});
  final Game game;
  final Data data, location;
  @override
  State<LocationPage> createState() => _LocationState();
}

class _LocationState extends State<LocationPage> {
  int area = 0;
  final selected = <int, Map<String, String>>{};
  @override
  Widget build(BuildContext context) {
    final areas = widget.location['areas'] as List;
    final tables = areas[area]['tables'] as List;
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
                selected.clear();
              }),
            ),
          for (int i = 0; i < tables.length; i++) ...table(TableData(data, tables[i]), selected[i] ??= {}),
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
          title: Text(Pokedex.shared.name(r['id'])),
          subtitle: Text(levels(r)),
          trailing: r["rate"] > 0 ? Text(Format.percent(r['rate'] / 100)) : null,
          onTap: () => openPage(context, PokemonPage(r['id'], game: g)),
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

List<(Game, HuntMethod, Odds)> ranking(Encounters files, PokemonEntry e) {
  final rows = <(Game, HuntMethod, Odds)>[];
  if (locks['always']?.contains(e.id) == true) return rows;
  for (final g in Game.values) {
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
  const PokemonPage(this.id, {super.key, this.game, this.profile, this.initialShiny = false});
  final Data? profile;
  final bool initialShiny;
  final int id;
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
                onTap: e.id == widget.id ? null : () => openPage(context, PokemonPage(e.id, game: game)),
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
    final forms = d.entries.where((v) => v.dex == e.dex).toList();
    var root = e;
    while (root.from != null && d.entry(root.from!) != null) {
      root = d.entry(root.from!)!;
    }
    final chain = [root, ...d.evolutions(root.id)];
    final rows = ranking(files, e);
    final hide = s.local('hideDynamax') == '1';
    final filtered = rows.where((r) => !hide || r.$2 != HuntMethod.dynamaxAdventure).toList();
    final groups = <(HuntMethod, String, Odds, bool), List<Game>>{};
    for (final (g, m, o) in filtered) {
      (groups[(m, m.nameIn(g), o, lockApplies(m) && warning(id, g) != null)] ??= []).add(g);
    }
    return Scaffold(
      appBar: AppBar(title: Text(e.displayName)),
      body: ListView(
        children: [
          Center(
            child: SpriteView(id: id, shiny: shiny, size: 160),
          ),
          Center(
            child: Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(e.dexLabel),
                for (final type in e.types)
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
          actionsFor(context, id, game: widget.game, profile: widget.profile),
          factsPanel(id, widget.game),
          if (widget.profile != null && exclusive(game, dex(id)) != null)
            ListTile(title: const Text('Version Exclusive'), subtitle: Text(exclusive(game, dex(id))!)),
          ...helpers(context, id),
          if (locks['always']?.contains(id) == true) const Center(child: Text('Never Shiny')),
          SwitchRow(title: 'Shiny', value: shiny, onChanged: (v) => setState(() => shiny = v)),
          const SectionHeader('Your Catches'),
          for (final r in s.records)
            if (r.currentPokemonID == id || r.pokemonID == id)
              ListTile(
                title: RecordRow(record: r),
                onTap: () => openPage(context, RecordDetailScreen(recordID: r.id)),
              ),
          if (chain.length > 1) strip('Evolutions', chain),
          if (forms.length > 1) strip('Forms', forms),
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
                  final places = matches(file, id).toList();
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
          if (rows.isNotEmpty) ...[
            const SectionHeader('Best Odds'),
            if (rows.any((r) => r.$2 == HuntMethod.dynamaxAdventure))
              SwitchRow(
                title: 'Hide Dynamax Adventures',
                value: hide,
                onChanged: (v) => s.setLocal('hideDynamax', v ? '1' : ''),
              ),
            for (final group in groups.entries.take(all ? groups.length : 8))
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
            if (groups.length > 8)
              TextButton(onPressed: () => setState(() => all = !all), child: Text(all ? 'Show Less' : 'Show All')),
          ],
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
          onTap: () => openPage(context, LocationPage(Game.fromRaw(data['game']) ?? game, data, loc)),
        ),
    ];
  }
}
