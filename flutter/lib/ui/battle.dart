part of 'features.dart';

const statNames = ['HP', 'Attack', 'Defense', 'Sp. Atk', 'Sp. Def', 'Speed'];
bool hasAbilities(Game g) =>
    g.generation >= 3 && ![Game.letsGoPikachu, Game.letsGoEevee, Game.legendsArceus, Game.legendsZA].contains(g);
int groupIndex(Game g) => (facts['groups'] as List).indexWhere((v) => v['games'].contains(g.raw));
Data battleFacts(int id, int gen) {
  final raw = facts['pokemon']['$id'] ?? facts['pokemon']['${dex(id)}'];
  if (raw == null) return {};
  final stats = List<int>.from(raw['s']), slots = Map.of(raw['a'] ?? {});
  var types = Pokedex.shared.entry(id)?.types ?? List<String>.from(battleForms[id]?['types'] ?? []);
  for (final old in (raw['past'] as List? ?? []).reversed) {
    if (gen > old['g']) continue;
    for (final k in (old['s'] ?? {}).keys) {
      stats[int.parse(k)] = old['s'][k];
    }
    slots.addAll(old['a'] ?? {});
    if (old['t'] != null) types = List<String>.from(old['t']);
  }
  slots.removeWhere((k, v) => v == 0 || gen < 3 || (facts['abilities']['$v']?['g'] ?? 10) > gen || k == '3' && gen < 5);
  return {'s': stats, 'a': slots, 't': types};
}

Data moveInfo(int id, Game g) {
  final m = Data.of(facts['moves']['$id']);
  final index = groupIndex(g);
  for (final old in (m['past'] as List? ?? []).reversed) {
    if (index >= 0 && index < old['u']) m.addAll(old);
  }
  if (g.generation < 4 && m['c'] != 'status') {
    m['c'] = ['normal', 'fighting', 'flying', 'poison', 'ground', 'rock', 'bug', 'ghost', 'steel'].contains(m['t'])
        ? 'physical'
        : 'special';
  }
  return m;
}

double damage(String type, List<String> targets, int gen) {
  double result = 1;
  for (final t in targets) {
    final old = (facts['chartPast'] as List).where((v) => v[0] == type && v[1] == t && gen <= v[3]).firstOrNull;
    result *= (old?[2] ?? facts['chart'][type]?[t] ?? 100) / 100;
  }
  return result;
}

List<Widget> matchups(List<String> targets, int gen) {
  final groups = <double, List<String>>{};
  for (final String t in facts['types'].keys) {
    if (facts['types'][t] <= gen) (groups[damage(t, targets, gen)] ??= []).add(t);
  }
  return [
    for (final n in (groups.keys.toList()..sort((a, b) => b.compareTo(a))))
      if (n != 1) ListTile(title: Text('$n×'), subtitle: Text(groups[n]!.join(' · '))),
  ];
}

Widget typeCheck() {
  int gen = 9;
  int? opponent;
  String a = 'water', b = '';
  return StatefulBuilder(
    builder: (c, set) {
      final types = <String, String>{
        for (final String t in facts['types'].keys)
          if (facts['types'][t] <= gen) t: t,
      };
      final targets = opponent == null
          ? [a, if (b != '') b]
          : List<String>.from(battleFacts(opponent!, gen)['t'] ?? []);
      return Scaffold(
        appBar: AppBar(title: const Text('Type Check')),
        body: ListView(
          children: [
            choice(
              'Generation',
              '$gen',
              {for (int i = 1; i <= 9; i++) '$i': '$i'},
              (v) => set(() {
                gen = int.parse(v);
                if (!types.containsKey(a) || facts['types'][a] > gen) a = 'water';
                if (b != '' && facts['types'][b] > gen) b = '';
              }),
            ),
            ListTile(
              title: Text(opponent == null ? 'Choose Opponent' : Pokedex.shared.name(opponent!)),
              onTap: () async {
                final id = await pickPokemon(c);
                if (c.mounted) set(() => opponent = id);
              },
            ),
            choice(
              'First type',
              a,
              types,
              (v) => set(() {
                a = v;
                opponent = null;
                if (b == a) b = '';
              }),
            ),
            choice(
              'Second type',
              b,
              {'': 'None', ...types}..remove(a),
              (v) => set(() {
                b = v;
                opponent = null;
              }),
            ),
            SectionHeader(targets.join(' / ')),
            ...matchups(targets, gen),
          ],
        ),
      );
    },
  );
}

List<Game> groupGames(List? indexes) => [
  for (final int i in indexes ?? [])
    for (final g in facts['groups'][i]['games']) ?Game.fromRaw(g),
];
String learnPath(Game g) => 'learnsets/${facts['groups'][groupIndex(g)]['id']}.json';

class DownloadPanel extends StatefulWidget {
  const DownloadPanel(this.path, this.content, {super.key});
  final String path;
  final Widget Function(Data) content;
  @override
  State<DownloadPanel> createState() => _PanelState();
}

class _PanelState extends State<DownloadPanel> {
  late Future<Data> future;
  void load() => future = gameFile(AppScope.of(context).folder, widget.path);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    load();
  }

  @override
  void didUpdateWidget(DownloadPanel old) {
    super.didUpdateWidget(old);
    if (widget.path != old.path) load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (c, s) {
      if (s.hasError) return TextButton(onPressed: () => setState(load), child: const Text('Download failed · Retry'));
      if (s.connectionState != ConnectionState.done) return const LinearProgressIndicator();
      return widget.content(s.requireData);
    },
  );
}

String placesText(dynamic v) => [...?v?['l'] as List?, ...?v?['s'] as List?].join(' · ');
Widget gameReference(String title, List<Game> games, Game? initial, List<Widget> Function(Game) rows) {
  Game? current = games.contains(initial) ? initial : games.lastOrNull;
  return StatefulBuilder(
    builder: (c, set) => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        children: [
          if (current == null)
            const ListTile(title: Text('No game data available'))
          else ...[
            choice('Game', current!.raw, gameNames(games), (v) => set(() => current = Game.fromRaw(v))),
            ...rows(current!),
          ],
        ],
      ),
    ),
  );
}

Widget movePage(int id, Game? initial, {int? child}) {
  final info = facts['moves']['$id'];
  final games = groupGames(info['l']);
  return gameReference(
    info['n'],
    games.isEmpty ? Game.values.where((g) => g.generation >= info['g'] && groupIndex(g) >= 0).toList() : games,
    initial,
    (g) {
      final m = moveInfo(id, g);
      return [
        if (m['c'] != 'status')
          for (final factor in [2.0, .5, 0.0])
            if ((facts['types'] as Map).keys.any(
              (t) => facts['types'][t] <= g.generation && damage(m['t'], [t], g.generation) == factor,
            ))
              ListTile(
                title: Text('$factor×'),
                subtitle: Text(
                  [
                    for (final t in facts['types'].keys)
                      if (facts['types'][t] <= g.generation && damage(m['t'], [t], g.generation) == factor) t,
                  ].join(' · '),
                ),
              ),
        ListTile(title: Text("${m['t']} · ${m['c']}"), subtitle: Text(m['d'] ?? '')),
        for (final (label, key) in [
          ('Power', 'p'),
          ('Accuracy', 'a'),
          ('PP', 'pp'),
          ('Priority', 'o'),
          ('Effect chance', 'e'),
        ])
          if (m[key] != null) ValueRow(title: label, value: '${m[key]}'),
        DownloadPanel(
          learnPath(g),
          (file) => Column(
            children: [
              if (child != null)
                ExpansionTile(
                  title: const Text('Possible Parents'),
                  children: [for (final (p, label) in parents(child, id, file, g)) pokemonLink(p, g, label)],
                ),
              for (final e in (file['machines'] as Map? ?? {}).entries)
                if (e.value == id)
                  DownloadPanel(
                    'items/${g.raw}.json',
                    (items) => ListTile(
                      title: Text(e.key),
                      subtitle: Text(
                        [
                          placesText(items['machines']?[e.key]),
                          costText(g, e.key),
                        ].where((s) => s.isNotEmpty).join(' · '),
                      ),
                    ),
                  ),
              const SectionHeader('Who Learns It'),
              for (final e in (file['pokemon'] as Map).entries)
                if ((e.value as Map).values.any(
                  (list) => (list as List).any((m) => m is List ? m.last == id : m == id),
                ))
                  pokemonLink(int.parse(e.key), g),
            ],
          ),
        ),
      ];
    },
  );
}

Widget pokemonLink(int id, Game g, [String? subtitle]) => Builder(
  builder: (c) => ListTile(
    title: Text(Pokedex.shared.name(id)),
    subtitle: subtitle == null ? null : Text(subtitle),
    onTap: () => openPage(c, PokemonPage(id, game: g)),
    onLongPress: () => quickActions(c, id, game: g),
  ),
);
Widget itemPage(Data item, Game? initial) {
  final games = [for (final i in item['g'] ?? []) ?Game.fromRaw(itemBook['games'][i])];
  if (games.isEmpty) {
    return Scaffold(
      appBar: AppBar(title: Text(item['n'])),
      body: ListTile(title: Text(item['d'] ?? '')),
    );
  }
  return gameReference(
    item['n'],
    games,
    initial,
    (g) => [
      ListTile(title: Text(item['d'] ?? ''), subtitle: Text(costText(g, item['id']))),
      DownloadPanel(
        'items/${g.raw}.json',
        (file) => ListTile(title: Text(placesText(file['items']?['${item['id']}']))),
      ),
      ExpansionTile(
        title: const Text('Held in the Wild'),
        children: [
          for (final entry in (facts['pokemon'] as Map).entries)
            for (final row in entry.value['i'] ?? [])
              if (row[0] == item['id'] && row[2].contains(facts['games'].indexOf(g.raw)))
                pokemonLink(int.parse(entry.key), g, '${row[1]}%'),
        ],
      ),
    ],
  );
}

Widget itemPicture(Data e) {
  final slug = e['n'].toString().toLowerCase().replaceAll('é', 'e').replaceAll(RegExp('[^a-z0-9]+'), '-');
  return FutureBuilder(
    future: SpriteStore.shared.ball({'id': "item-${e['id']}", 'sprite': 'sprites/items/$slug.png'}),
    builder: (c, s) => s.data == null
        ? const Icon(Icons.inventory_2_outlined)
        : Image.memory(s.data!, width: 38, height: 38, filterQuality: FilterQuality.none),
  );
}

Widget referenceList(bool moves) {
  String query = '', kind = '', type = '';
  return StatefulBuilder(
    builder: (c, set) {
      final store = AppScope.of(c), tiles = !moves && store.local('itemTiles') == '1';
      final entries = moves
          ? [
              for (final e in (facts['moves'] as Map).entries) {...e.value as Data, 'id': int.parse(e.key)},
            ]
          : List<Data>.from(itemBook['items']);
      final key = moves ? 'c' : 'k';
      final rows =
          entries
              .where(
                (e) =>
                    e['n'].toString().matchesSearch(query) &&
                    (kind == '' || e[key] == kind) &&
                    (type == '' || e['t'] == type),
              )
              .toList()
            ..sort((a, b) => a['n'].compareTo(b['n']));
      return Column(
        children: [
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search'),
            onChanged: (v) => set(() => query = v.toLowerCase()),
          ),
          Row(
            children: [
              Expanded(
                child: choice('Kind', kind, {
                  '': 'All',
                  for (final e in entries) e[key]: e[key],
                }, (v) => set(() => kind = v)),
              ),
              if (!moves)
                IconButton(
                  icon: Icon(tiles ? Icons.list : Icons.grid_view),
                  onPressed: () => store.setLocal('itemTiles', tiles ? '' : '1'),
                ),
              if (moves)
                Expanded(
                  child: choice('Type', type, {
                    '': 'All',
                    for (final t in facts['types'].keys) t: t,
                  }, (v) => set(() => type = v)),
                ),
            ],
          ),
          Expanded(
            child: tiles
                ? GridView.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 160,
                      mainAxisExtent: 130,
                    ),
                    itemCount: rows.length,
                    itemBuilder: (ctx, i) {
                      final e = rows[i];
                      return Card(
                        child: InkWell(
                          onTap: () => openPage(ctx, itemPage(e, null)),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              itemPicture(e),
                              Text(e['n'], maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      );
                    },
                  )
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (ctx, i) {
                      final e = rows[i];
                      return ListTile(
                        leading: moves
                            ? CircleAvatar(
                                backgroundColor: typeColor(e['t']),
                                child: Text(e['t'].toString().substring(0, 1).toUpperCase()),
                              )
                            : itemPicture(e),
                        title: Text(e['n']),
                        trailing: moves ? Text("${e['p'] ?? '–'}  /  ${e['a'] ?? '–'}  /  ${e['pp'] ?? '–'}") : null,
                        subtitle: Text([?e['t'], e[key]].join(' · ')),
                        onTap: () => openPage(ctx, moves ? movePage(e['id'], null) : itemPage(e, null)),
                      );
                    },
                  ),
          ),
        ],
      );
    },
  );
}

Widget factsPanel(int id, Game? initial) {
  final games = groupGames(facts['pokemon']['$id']?['l']);
  Game g = games.contains(initial) ? initial! : games.lastOrNull ?? initial ?? Game.scarlet;
  return StatefulBuilder(
    builder: (c, set) {
      final f = battleFacts(id, g.generation);
      if (f.isEmpty) return const SizedBox.shrink();
      return ExpansionTile(
        initiallyExpanded: true,
        title: const Text('Battle & Moves'),
        children: [
          choice('Game', g.raw, gameNames(games), (v) => set(() => g = Game.fromRaw(v)!)),
          statDisplay(c, List<int>.from(f['s'])),
          if (hasAbilities(g))
            for (final e in (f['a'] as Map).entries)
              ListTile(
                title: Text("${facts['abilities']['${e.value}']['n']}${e.key == '3' ? ' · Hidden' : ''}"),
                subtitle: Text(facts['abilities']['${e.value}']['d'] ?? ''),
                onTap: () => openPage(
                  c,
                  Scaffold(
                    appBar: AppBar(title: const Text('Also Has This Ability')),
                    body: ListView(
                      children: [
                        for (final p in Pokedex.shared.entries)
                          if ((battleFacts(p.id, g.generation)['a'] as Map?)?.containsValue(e.value) == true)
                            pokemonLink(p.id, g),
                      ],
                    ),
                  ),
                ),
              ),
          ...matchups(f['t'], g.generation),
          if (games.isNotEmpty)
            ExpansionTile(
              title: const Text('Moves'),
              children: [
                DownloadPanel(learnPath(g), (data) {
                  final row = data['pokemon']['$id'] ?? {};
                  int root = dex(id);
                  while (Pokedex.shared.entry(root)?.from != null) {
                    root = Pokedex.shared.entry(root)!.from!;
                  }
                  return Column(
                    children: [
                      for (final (key, label) in [
                        ('l', 'Level'),
                        ('m', 'Machine'),
                        ('e', 'Egg'),
                        ('t', 'Tutor'),
                        ('r', 'Reminder'),
                        ('f', 'Form Change'),
                        ('s', 'Shadow'),
                      ])
                        for (final m in row[key] ?? (key == 'e' ? (data['pokemon']['$root']?['e']) : null) ?? [])
                          Builder(
                            builder: (ctx) {
                              final int move = m is List ? m.last : m;
                              final machine = key == 'm'
                                  ? (data['machines'] as Map? ?? {}).entries
                                        .where((e) => e.value == move)
                                        .firstOrNull
                                        ?.key
                                  : null;
                              return ListTile(
                                leading: moveBadge(move, g),
                                title: Text(facts['moves']['$move']?['n'] ?? '#$move'),
                                trailing: Text(m is List ? 'Lv. ${m.first}' : machine ?? label),
                                onTap: () => openPage(ctx, movePage(move, g, child: key == "e" ? id : null)),
                              );
                            },
                          ),
                    ],
                  );
                }),
              ],
            ),
        ],
      );
    },
  );
}

class MachinePage extends StatefulWidget {
  const MachinePage(this.profile, {super.key});
  final Data profile;
  @override
  State<MachinePage> createState() => _Machines();
}

class _Machines extends State<MachinePage> {
  String query = '', filter = 'All';
  bool byPlace = false;
  Data get profile => widget.profile;
  @override
  Widget build(BuildContext c) {
    final s = AppScope.of(c), p = s.data.profiles.where((v) => v['id'] == profile['id']).firstOrNull ?? profile;
    final g = Game.fromRaw(p['game'])!, checked = Set<String>.from(p['machines'] ?? []);
    return Scaffold(
      appBar: AppBar(
        title: const Text('TM Checklist'),
        actions: [
          IconButton(
            tooltip: 'By Place',
            icon: Icon(byPlace ? Icons.list : Icons.map),
            onPressed: () => setState(() => byPlace = !byPlace),
          ),
        ],
      ),
      body: ListView(
        children: [
          DownloadPanel(
            'items/${g.raw}.json',
            (data) => DownloadPanel(learnPath(g), (learn) {
              final machines = <String, int>{
                ...Map<String, int>.from(learn['machines'] ?? {}),
                for (final e in (data['machines'] as Map? ?? {}).entries)
                  if (e.value['m'] != null) e.key: e.value['m'],
              };
              return Column(
                children: [
                  SectionHeader('${checked.length} / ${machines.length}'),
                  TextField(
                    decoration: const InputDecoration(hintText: 'TM, move or place'),
                    onChanged: (v) => setState(() => query = v),
                  ),
                  Wrap(
                    children: [
                      for (final k in ['All', 'Missing', 'Got'])
                        ChoiceChip(
                          selected: filter == k,
                          label: Text(k),
                          onSelected: (_) => setState(() => filter = k),
                        ),
                    ],
                  ),
                  for (final k
                      in (machines.keys.toList()..sort(
                        (a, b) => byPlace
                            ? placesText(data['machines']?[a]).compareTo(placesText(data['machines']?[b]))
                            : a.compareTo(b),
                      )))
                    if ((filter == 'All' || checked.contains(k) == (filter == 'Got')) &&
                        "$k ${facts['moves']['${machines[k]}']?['n']} ${placesText(data['machines']?[k])}"
                            .matchesSearch(query))
                      ListTile(
                        leading: Checkbox(
                          value: checked.contains(k),
                          onChanged: (v) {
                            if (v == true) {
                              checked.add(k);
                            } else {
                              checked.remove(k);
                            }
                            p['machines'] = checked.toList()..sort();
                            s.save();
                          },
                        ),
                        title: Text("$k · ${facts['moves']['${machines[k]}']?['n'] ?? ''}"),
                        subtitle: Text(
                          [placesText(data['machines']?[k]), costText(g, k)].where((s) => s.isNotEmpty).join(' · '),
                        ),
                        onTap: () => openPage(c, movePage(machines[k]!, g)),
                      ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}
