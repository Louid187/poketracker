part of 'features.dart';

int trainedStat(int index, int base, int level, int iv, int ev, int generation, Map? nature) {
  if (index == 0 && base == 1) return 1;
  final total = generation < 3 ? 2 * (base + iv) + math.min(math.sqrt(ev).ceil(), 255) ~/ 4 : 2 * base + iv + ev ~/ 4;
  final result = total * level ~/ 100;
  if (index == 0) return result + level + 10;
  final plain = result + 5;
  if (generation < 3 || nature?['up'] == nature?['down']) return plain;
  return plain *
      (nature?['up'] == index
          ? 110
          : nature?['down'] == index
          ? 90
          : 100) ~/
      100;
}

const hiddenTypes = [
  'Fighting',
  'Flying',
  'Poison',
  'Ground',
  'Rock',
  'Bug',
  'Ghost',
  'Steel',
  'Fire',
  'Water',
  'Grass',
  'Electric',
  'Psychic',
  'Ice',
  'Dragon',
  'Dark',
];
String? hiddenPower(List<List<int>> values, int gen) {
  if (gen < 2 || gen > 7) return null;
  int sum = 0;
  for (final (bit, i) in (gen == 2 ? [2, 1] : [0, 1, 2, 5, 3, 4]).indexed) {
    final set = values[i].map((v) => v % (gen == 2 ? 4 : 2)).toSet();
    if (set.length != 1) return null;
    sum += set.single << (gen == 2 ? 2 * bit : bit);
  }
  return hiddenTypes[gen == 2 ? sum : sum * 15 ~/ 63];
}

const ratings = {
  'Best': (31, 31),
  'Fantastic': (30, 30),
  'Very Good': (26, 29),
  'Pretty Good': (16, 25),
  'Decent': (1, 15),
  'No Good': (0, 0),
};
List<List<int>> ivOptions(
  List<int> base,
  int gen,
  Map? nature,
  List<List<int>> readings,
  List<String> judge,
  int? characteristic,
) {
  final result = [
    for (int i = 0; i < 6; i++)
      [
        for (int v = 0; v < (gen < 3 ? 16 : 32); v++)
          if (readings.every(
                (r) => r[i + 1] == 0 || trainedStat(i, base[i], r[0], v, r[i + 7], gen, nature) == r[i + 1],
              ) &&
              (gen < 7 || judge[i] == '' || v >= ratings[judge[i]]!.$1 && v <= ratings[judge[i]]!.$2))
            v,
      ],
  ];
  if (gen >= 4 && characteristic != null && result.every((v) => v.isNotEmpty)) {
    final index = characteristic ~/ 5, low = result.map((x) => x.first).reduce(math.max);
    result[index].removeWhere((n) => n % 5 != characteristic % 5 || n < low);
    if (result[index].isNotEmpty) {
      final top = result[index].last;
      for (final v in result) {
        v.removeWhere((n) => n > top);
      }
    }
  }
  return result;
}

Widget natureLabel(Map n) => Wrap(
  spacing: 8,
  children: [
    Text(n['name']),
    if (n['up'] != null && n['up'] != n['down']) ...[
      Text('+${statNames[n["up"]]}', style: TextStyle(color: Colors.red)),
      Text('−${statNames[n["down"]]}', style: TextStyle(color: Colors.blue)),
    ],
  ],
);
Widget natureSelect(String? nature, ValueChanged<String> change) => Builder(
  builder: (c) => ListTile(
    title: Text('Nature'),
    subtitle: nature == null || nature == ''
        ? Text('Not Set')
        : natureLabel(natures.where((v) => v['id'] == nature).firstOrNull ?? {'name': nature}),
    onTap: () async {
      final v = await openPage<String>(
        c,
        AppPage(
          appBar: PageBar(title: Text('Nature'), types: const ['psychic', 'fairy']),
          body: Builder(
            builder: (ctx) => ListView(
              children: [
                ListTile(title: Text('Not Set'), onTap: () => Navigator.pop(ctx, '')),
                for (final n in natures) ListTile(title: natureLabel(n), onTap: () => Navigator.pop(ctx, n['id'])),
              ],
            ),
          ),
        ),
      );
      if (v != null && c.mounted) change(v);
    },
  ),
);
Widget ivPage(int id, Game initial, {Data? extra}) {
  final games = Game.values
      .where((g) => ![Game.letsGoPikachu, Game.letsGoEevee, Game.legendsArceus, Game.legendsZA].contains(g))
      .toList();
  Game game = games.contains(initial) ? initial : Game.scarlet;
  String nature = extra?['nature'] ?? '', char = '';
  final judge = List.filled(6, '');
  final rows = <List<int>>[
    [extra?['level'] ?? 50, ...List.filled(12, 0)],
  ];
  return StatefulBuilder(
    builder: (c, set) {
      final gen = game.generation, base = List<int>.from(battleFacts(id, gen)['s'] ?? []);
      if (base.isEmpty) return const AppPage(body: Center(child: Text('No stats available')));
      final n = natures.where((e) => e['id'] == nature).firstOrNull;
      final options = ivOptions(base, gen, n, rows, judge, int.tryParse(char));
      final power = hiddenPower(options, gen);
      final max = gen < 3 ? 15 : 31;
      Widget number(List<int> row, int i, String title, int cap) => NumberRow(
        title: title,
        value: row[i],
        onChanged: (v) => set(() => row[i] = (v ?? 0).clamp(i == 0 ? 1 : 0, cap)),
      );
      return AppPage(
        appBar: PageBar(title: Text('IV Calculator'), types: const ['psychic', 'steel']),
        body: ListView(
          children: [
            ListTile(
              title: Text(Pokedex.shared.name(id)),
              leading: SpriteView(id: id, shiny: false, size: 48),
            ),
            Center(
              child: CustomPaint(
                size: Size(320, 270),
                painter: StatPlot(
                  [for (final values in options) values.isEmpty ? 0 : values.last],
                  Theme.of(c).colorScheme.onSurface,
                  cap: max,
                ),
              ),
            ),
            choice('Game', game.raw, gameNames(games), (v) => set(() => game = Game.fromRaw(v)!)),
            if (gen >= 3) natureSelect(nature, (v) => set(() => nature = v)),
            if (gen >= 4 && characteristics.isNotEmpty)
              choice('Characteristic', char, {
                '': 'Unknown',
                for (final (i, items) in characteristics.indexed)
                  for (int j = 0; j < 5; j++) '${i * 5 + j}': items[j],
              }, (v) => set(() => char = v)),
            for (final (i, v) in options.indexed)
              ListTile(
                title: Text(statNames[i]),
                subtitle: Text(
                  v.isEmpty
                      ? 'No match'
                      : v.length == v.last - v.first + 1
                      ? v.length == 1
                            ? 'IV ${v.first}'
                            : 'IV ${v.first}–${v.last}'
                      : 'IV ${v.join(", ")}',
                ),
                trailing: Text(
                  '${trainedStat(i, base[i], rows.last[0], 0, rows.last[i + 7], gen, n)}–${trainedStat(i, base[i], rows.last[0], max, rows.last[i + 7], gen, n)}',
                ),
              ),
            if (power != null) ValueRow(title: 'Hidden Power', value: power),
            if (extra != null)
              FilledButton(
                onPressed: options.any((v) => v.isEmpty) || !options.any((v) => v.length == 1)
                    ? null
                    : () => Navigator.pop(
                        c,
                        [for (final (i, v) in options.indexed) v.singleOrNull ?? extra['ivs']?[i] ?? -1].cast<int>(),
                      ),
                child: Text('Use These IVs'),
              ),
            for (final (index, row) in rows.indexed)
              ExpansionTile(
                key: ObjectKey(row),
                initiallyExpanded: true,
                title: Text('Reading ${index + 1}'),
                children: [
                  number(row, 0, 'Level', 100),
                  for (final (i, name) in statNames.indexed) ...[
                    number(row, i + 1, name, 9999),
                    number(
                      row,
                      i + 7,
                      gen < 3 ? 'Stat Experience' : 'EVs',
                      gen < 3
                          ? 65535
                          : gen < 6
                          ? 255
                          : 252,
                    ),
                  ],
                  if (rows.length > 1)
                    TextButton(onPressed: () => set(() => rows.remove(row)), child: Text('Delete Reading')),
                ],
              ),
            TextButton(
              onPressed: () => set(() => rows.add([rows.last.first, ...List.filled(6, 0), ...rows.last.skip(7)])),
              child: Text('Add Reading'),
            ),
            if (gen >= 7)
              ExpansionTile(
                title: Text('Ratings'),
                children: [
                  for (final (i, t) in statNames.indexed)
                    choice(t, judge[i], {
                      '': 'Unknown',
                      for (final k in ratings.keys) k: k,
                    }, (v) => set(() => judge[i] = v)),
                ],
              ),
          ],
        ),
      );
    },
  );
}

Widget abilityPage() {
  var query = '', kind = '';
  return StatefulBuilder(
    builder: (c, set) => AppPage(
      appBar: PageBar(title: Text('Abilities'), types: const ['dragon', 'electric']),
      body: ListView(
        children: [
          TextField(
            onChanged: (v) => set(() => query = v),
            decoration: InputDecoration(hintText: 'Search abilities'),
          ),
          choice('Kind', kind, {'': 'All', for (final String k in abilityKinds.keys) k: k}, (v) => set(() => kind = v)),
          for (final e in (facts['abilities'] as Map).entries)
            if (kind == '' || abilityKinds[kind].contains(int.parse(e.key)))
              if (e.value['n'].toString().matchesSearch(query))
                ExpansionTile(
                  title: Text(e.value['n']),
                  subtitle: Text(e.value['d'] ?? ''),
                  children: [
                    for (final p in Pokedex.shared.entries)
                      if (facts['pokemon']['${p.id}']?['a']?.containsValue(int.parse(e.key)) == true)
                        pokemonLink(p.id, Game.scarlet),
                    for (final f in battleForms.values)
                      if (facts['pokemon']['${f['id']}']?['a']?.containsValue(int.parse(e.key)) == true)
                        ListTile(title: Text(f['title']), onTap: () => openPage(c, PokemonPage(f['id']))),
                  ],
                ),
        ],
      ),
    ),
  );
}

List<(int, String)> parents(int child, int move, Data data, Game g) {
  final d = Pokedex.shared;
  int root(int id) {
    int n = dex(id);
    while (d.entry(n)?.from != null) {
      n = d.entry(n)!.from!;
    }
    return n;
  }

  final own = root(child), mother = const {32: 29, 313: 314}[own] ?? own;
  final line = [mother, ...d.evolutions(mother).map((e) => e.id)].map((id) => facts['pokemon']['$id']);
  final groups = {for (final f in line) ...?f?['e'] as List?}..removeAll([13, 15]);
  final female = line.any((v) => (v?['f'] ?? 0) > 0);
  final known = <(int, String)>[], bred = <(int, String)>[];
  for (final e in d.entries) {
    final f = facts['pokemon']['${e.id}'], m = data['pokemon']['${e.id}'];
    if (m == null || f?['f'] == null || !(f['e'] as List? ?? []).any(groups.contains)) continue;
    final r = root(e.id), same = r == own || r == mother;
    if (!same && !female || f['f'] == 8 && !(same && g.generation >= 6)) continue;
    final level = (m['l'] as List? ?? []).where((v) => v.last == move).firstOrNull;
    final label = level != null
        ? level[0] == 0
              ? 'Evo.'
              : 'Lv. ${level[0]}'
        : m['m']?.contains(move) == true
        ? 'Machine'
        : m['t']?.contains(move) == true
        ? 'Tutor'
        : m['r']?.contains(move) == true
        ? 'Reminder'
        : e.dex == 235 && m['l']?.any((dynamic v) => v.last == 166) == true
        ? 'Sketch'
        : null;
    if (label != null) {
      known.add((e.id, label));
    } else if (!same && (m['e'] ?? data['pokemon']['$r']?['e'])?.contains(move) == true) {
      bred.add((e.id, 'Egg Move'));
    }
  }
  return [...known, ...bred];
}

List<(double, String, List<int>)> training(Data file, int stat) {
  final out = <(double, String, List<int>)>[];
  int points(int id) => facts['pokemon']['$id']?['y']?['$stat'] ?? 0;
  for (final location in file['locations']) {
    for (final area in location['areas']) {
      for (final t in area['tables']) {
        final String method = t['method'];
        if (![
              'walk',
              'surf',
              'old-rod',
              'good-rod',
              'super-rod',
              'horde',
              'dark-grass',
              'seaweed',
              'rock-smash',
              'rough-terrain',
            ].contains(method) &&
            !method.startsWith('overworld') &&
            !method.endsWith('-flowers')) {
          continue;
        }
        final table = TableData(file, t);
        var ways = [Map<String, String>.of(table.initial)];
        for (final k in ['Time', 'Season']) {
          if (table.options[k] != null) {
            ways = [
              for (final prev in ways)
                for (final v in table.options[k]!) {...prev, k: v},
            ];
          }
        }
        double high = 0;
        String when = '';
        List<int> ids = [];
        for (final way in ways) {
          final rows = table.rows(way).where((v) => points(v['id']) > 0).toList();
          final score =
              rows.fold<double>(0, (sum, v) => sum + (v['rate'] ?? 0) * points(v['id']) / 100) *
              (method == 'horde' ? 5 : 1);
          if (score > high) {
            high = score;
            ids = [for (final r in rows) r['id']];
            when = ways.length > 1 ? way.values.map((v) => file['conditions'][v]?['name'] ?? '').join(' ') : '';
          }
        }
        if (high > 0) {
          out.add((
            high,
            [location['name'], area['name'], file['methods'][method]['name'], when].where((s) => s != '').join(' · '),
            ids,
          ));
        }
      }
    }
  }
  return out..sort((a, b) => b.$1.compareTo(a.$1));
}

Widget trainingPage() {
  var g = Game.scarlet, i = 0, goal = 252;
  return StatefulBuilder(
    builder: (c, set) => AppPage(
      appBar: PageBar(title: Text('EV Training'), types: const ['fighting', 'fire']),
      body: ListView(
        children: [
          choice(
            'Game',
            g.raw,
            gameNames(
              encounterGames.where(
                (v) => v.generation >= 3 && !v.raw.startsWith('legends') && !v.raw.startsWith('letsGo'),
              ),
            ),
            (v) => set(() => g = Game.fromRaw(v)!),
          ),
          NumberRow(title: 'EVs needed', value: goal, onChanged: (v) => set(() => goal = (v ?? 0).clamp(0, 255))),
          choice('Stat', '$i', {for (final (j, t) in statNames.indexed) '$j': t}, (v) => set(() => i = int.parse(v))),
          DownloadPanel('encounters/${g.raw}.json', (file) {
            final ids = <int>{
              for (final loc in file['locations'])
                for (final a in loc['areas'])
                  for (final t in a['tables'])
                    if (![
                      'gift',
                      'gift-egg',
                      'npc-trade',
                      'static',
                      'snag',
                      'snag-rematch',
                      'max-raid',
                      'tera-raid',
                      'dynamax-adventure',
                      'devon-scope',
                      'pokeflute',
                      'squirt-bottle',
                      'wailmer-pail',
                    ].contains(t['method']))
                      for (final e in t['entries']) e['p'],
            };
            return Column(
              children: [
                for (final (points, label, list) in training(file, i))
                  ExpansionTile(
                    title: Text(label),
                    subtitle: Text(
                      '${points.toStringAsFixed(2)} EVs per battle · ${points > 0 ? (goal / points).ceil() : 0} battles',
                    ),
                    children: [for (final id in list) pokemonLink(id, g)],
                  ),
                SectionHeader('Wild Pokémon'),
                for (final id in ids)
                  if (facts['pokemon']['$id']?['y']?['$i'] != null)
                    pokemonLink(id, g, '+${facts["pokemon"]["$id"]["y"]["$i"]} ${statNames[i]}'),
              ],
            );
          }),
        ],
      ),
    ),
  );
}

Widget moveBadge(int id, Game game) {
  final kind = moveInfo(id, game)['c'];
  final (icon, color) = switch (kind) {
    'physical' => (Icons.burst_mode, Colors.deepOrange),
    'special' => (Icons.blur_circular, Colors.indigo),
    _ => (Icons.change_circle, Colors.grey),
  };
  return Tooltip(
    message: kind ?? '',
    child: CircleAvatar(
      radius: 15,
      backgroundColor: color,
      child: Icon(icon, color: Colors.white, size: 18),
    ),
  );
}

Widget shinyMissing(BuildContext c, Data p, Set<int> missing) {
  final s = AppScope.of(c), files = encounters(c), game = Game.fromRaw(p['game'])!;
  final hide = s.local('hideDynamax') == '1';
  bool show = false;
  final rows = <(int, HuntMethod, Odds)>[];
  for (final n in missing) {
    final e = Pokedex.shared.entry(n);
    if (e == null || neverShiny(n)) continue;
    final list = ranking(files, e, only: game).where((v) => huntWarning(n, game, v.$2) == null);
    if (list.firstOrNull?.$2 == HuntMethod.dynamaxAdventure) show = true;
    final top = list.where((v) => !hide || v.$2 != HuntMethod.dynamaxAdventure).firstOrNull;
    if (top != null) rows.add((n, top.$2, top.$3));
  }
  rows.sort((a, b) => b.$3.probability.compareTo(a.$3.probability));
  return ListView(
    children: [
      if (show)
        SwitchRow(
          title: 'Hide Dynamax Adventures',
          value: hide,
          onChanged: (v) => s.setLocal('hideDynamax', v ? '1' : ''),
        ),
      if (rows.isEmpty) ListTile(title: Text('No hunts available')),
      for (final (id, m, o) in rows)
        ListTile(
          leading: SpriteView(id: id, size: 44),
          title: Text(Pokedex.shared.name(id)),
          subtitle: Text('${m.nameIn(game)} · ${o.label}'),
          onTap: () => openPage(c, PokemonPage(id, game: game, profile: p, initialShiny: true)),
          trailing: startMissing(c, p, id, m),
        ),
    ],
  );
}

Widget startMissing(BuildContext c, Data p, int id, [HuntMethod? method]) {
  final g = Game.fromRaw(p['game'])!, hide = AppScope.of(c).local('hideDynamax') == '1';
  final e = Pokedex.shared.entry(id);
  if (e == null || neverShiny(id)) return const SizedBox.shrink();
  final m =
      method ??
      ranking(encounters(c), e, only: g)
          .where((v) => (!hide || v.$2 != HuntMethod.dynamaxAdventure) && huntWarning(id, g, v.$2) == null)
          .firstOrNull
          ?.$2;
  if (m == null) return const SizedBox.shrink();
  return IconButton(
    tooltip: 'Start Hunt',
    icon: Icon(Sym.scope),
    onPressed: () => startHunt(c, NewHuntScreen(target: id, initialGame: g, initialMethod: m, initialProfile: p)),
  );
}

Widget missingLink(BuildContext c, Data p, int id, String detail) {
  final g = Game.fromRaw(p['game'])!;
  if (boxMode(AppScope.of(c)) != 'Shiny') return pokemonLink(id, g, detail);
  return ListTile(
    title: Text(Pokedex.shared.name(id)),
    subtitle: Text(detail),
    trailing: startMissing(c, p, id),
    onTap: () => openPage(c, PokemonPage(id, game: g, profile: p, initialShiny: true)),
  );
}

const starters = [
  1,
  4,
  7,
  152,
  155,
  158,
  252,
  255,
  258,
  387,
  390,
  393,
  495,
  498,
  501,
  650,
  653,
  656,
  722,
  725,
  728,
  810,
  813,
  816,
  906,
  909,
  912,
];
const familyIDs = [133, 134, 135, 136, 196, 197, 470, 471, 700];
Map<String, String> goalTitles = {
  'starters': 'Starters',
  'eevee': "Eevee’s Family",
  'types': 'One of Every Type',
  'unown': 'Unown Letters',
  'vivillon': 'Vivillon Patterns',
  'dex': 'Living Dex',
  for (int i = 1; i <= 9; i++) 'gen$i': 'Living Dex, Generation $i',
};
Map<String, int?> goalTargets(String key, bool shiny, List<CaughtRecord> records) {
  final mine = records.where((r) => r.isShiny == shiny);
  final owned = mine.map((r) => dex(r.currentPokemonID)).toSet();
  if (key == 'types') {
    return {
      for (final t in facts['types'].keys)
        t: mine
            .where((r) => Pokedex.shared.entry(r.currentPokemonID)?.types.contains(t) == true)
            .firstOrNull
            ?.currentPokemonID,
    };
  }
  if (key == 'unown' || key == 'vivillon') {
    final id = key == 'unown' ? 201 : 666, slots = mine.map((r) => recordSlot(r)).toSet();
    return {
      for (final (i, f) in cosmetics(id).indexed)
        f['name']: slots.contains(i * slotStep + id) ? i * slotStep + id : null,
    };
  }
  final ids = {
    for (final e in Pokedex.shared.entries)
      if (!shiny || !neverShiny(e.id)) e.dex,
  };
  return {
    for (final n in ids)
      if (key == 'dex' ||
          key == 'starters' && starters.contains(n) ||
          key == 'eevee' && familyIDs.contains(n) ||
          key == 'gen${Pokedex.shared.entry(n)?.generation}')
        Pokedex.shared.name(n): owned.contains(n) ? n : null,
  };
}

List<Widget> goalRows(BuildContext c, {bool pins = false}) {
  final s = AppScope.of(c), pinned = s.local('pinnedGoals').split(',').where((v) => v != '').toSet();
  final result = <Widget>[];
  for (final shiny in [true, false]) {
    if (!pins) result.add(SectionHeader(shiny ? 'Shiny' : 'Normal'));
    for (final e in goalTitles.entries) {
      final key = '${shiny ? "shiny" : "normal"}.${e.key}';
      if (pins && !pinned.contains(key)) continue;
      final items = goalTargets(e.key, shiny, s.records);
      final count = items.values.whereType<int>().length;
      result.add(
        ListTile(
          title: Text('${pins && shiny ? "✦ " : ""}${e.value}'),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              spacing: 10,
              children: [
                Expanded(child: OpenBar(count / math.max(1, items.length), color: shiny ? systemYellow : systemGreen)),
                Text('$count / ${items.length}'),
              ],
            ),
          ),
          onTap: () => openPage(
            c,
            AppPage(
              appBar: PageBar(title: Text(e.value), types: const ['psychic']),
              body: ListView.builder(
                itemCount: items.length,
                itemBuilder: (ctx, i) {
                  final row = items.entries.elementAt(i), id = row.value;
                  return ListTile(
                    title: Text(row.key),
                    leading: id == null ? Icon(Sym.circle) : SpriteView(id: id, shiny: shiny, size: 44),
                    trailing: id == null ? null : Icon(Sym.check),
                    onTap: id == null ? null : () => openPage(ctx, PokemonPage(id, initialShiny: shiny)),
                  );
                },
              ),
            ),
          ),
          trailing: IconButton(
            icon: Icon(pinned.contains(key) ? Sym.unpin : Sym.pin),
            onPressed: () {
              if (!pinned.add(key)) pinned.remove(key);
              s.setLocal('pinnedGoals', pinned.join(','));
            },
          ),
        ),
      );
    }
  }
  return result;
}

Widget goalScreen() => Builder(
  builder: (c) => AppPage(
    appBar: PageBar(title: Text('Goals'), types: const ['psychic']),
    body: ListView(children: goalRows(c)),
  ),
);
