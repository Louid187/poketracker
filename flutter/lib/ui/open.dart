part of 'features.dart';

bool colorful(BuildContext c) => AppScope.of(c).local('colorLook') != 'off';

class Facets extends CustomPainter {
  const Facets(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [
        Color.alphaBlend(color.withValues(alpha: .62), Colors.black),
        Color.alphaBlend(color.withValues(alpha: .2), Colors.black),
      ]);
    canvas.drawRect(Offset.zero & size, fill);
    for (final (x, y, z) in [(.0, .32, .13), (.44, .8, .58), (.71, 1.2, .88)]) {
      canvas.drawPath(
        Path()
          ..moveTo(w * x, 0)
          ..lineTo(w * y, 0)
          ..lineTo(w * z, h)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: .07),
      );
    }
  }

  @override
  bool shouldRepaint(Facets old) => old.color != color;
}

Widget facets(BuildContext c, Color color) =>
    colorful(c) ? CustomPaint(painter: Facets(color)) : const SizedBox.shrink();
Widget coloredPanel(BuildContext c, Color color, Widget child) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  child: ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: Stack(
      children: [
        Positioned.fill(child: facets(c, color)),
        child,
      ],
    ),
  ),
);
Widget liveHunt(BuildContext c, Hunt h, bool first, VoidCallback open) {
  final s = AppScope.of(c);
  void count([int? id]) {
    s.expire();
    if (id != null) {
      s.areaTap(h, id);
    } else {
      h.addEncounters(h.increment);
    }
    h.startTimer();
    s.save();
  }

  return coloredPanel(
    c,
    huntColor(c, h) ?? Colors.blue,
    InkWell(
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                SpriteView(id: h.slots.firstOrNull?.pokemonID ?? h.pokemonID, size: first ? 92 : 58),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        h.title,
                        style: TextStyle(fontSize: first ? 22 : 17, fontWeight: FontWeight.w800),
                      ),
                      gameText(h.game),
                      Text(
                        '${h.encounters}',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: first ? 40 : 26),
                      ),
                    ],
                  ),
                ),
                if (!h.isArea) FilledButton(onPressed: () => count(), child: Text('+${h.increment}')),
              ],
            ),
            if (h.isArea)
              Wrap(
                children: [
                  for (final slot in h.slots)
                    TextButton.icon(
                      onPressed: () => count(slot.pokemonID),
                      icon: SpriteView(id: slot.pokemonID, size: 32),
                      label: Text('+ ${Pokedex.shared.name(slot.pokemonID)}'),
                    ),
                ],
              ),
            if (first || h.isTimerRunning)
              TextButton.icon(
                onPressed: () {
                  h.isTimerRunning ? h.pauseTimer() : h.startTimer();
                  s.save();
                },
                icon: Icon(h.isTimerRunning ? Icons.pause : Icons.play_arrow),
                label: h.isTimerRunning
                    ? StreamBuilder<int>(
                        stream: Stream.periodic(const Duration(seconds: 1), (v) => v),
                        builder: (_, _) => Text(Format.duration(h.elapsed())),
                      )
                    : Text('Start Timer · ${Format.duration(h.elapsed())}'),
              ),
          ],
        ),
      ),
    ),
  );
}

Widget donutPage() {
  int size = 8;
  String power = 'sparkling';
  final berries = (donuts['berries'] as List).cast<Map>();
  final mix = <Map>[];
  void recipe() {
    final counts = donuts['recipes'][power]?['$size'] ?? {};
    mix.clear();
    for (final berry in berries) {
      mix.addAll(List.filled(counts[berry['n']] ?? 0, berry));
    }
  }

  recipe();
  return StatefulBuilder(
    builder: (c, set) {
      final f = [for (int i = 0; i < 5; i++) mix.fold<int>(0, (n, b) => n + (b['f'][i] as int))];
      final score = f.reduce((a, b) => a + b), stars = (donuts['stars'] as List).where((v) => score >= v).length;
      int boosted(String k) => (mix.fold<int>(0, (n, b) => n + (b[k] as int)) * (10 + stars) + 5) ~/ 10;
      final odds = mix.length < 3 ? <String, List<double>>{} : donutChances(f);
      return Scaffold(
        appBar: AppBar(title: const Text('Donuts'), flexibleSpace: facets(c, Colors.pink)),
        body: ListView(
          children: [
            choice(
              'Best recipe',
              power,
              {
                for (final k in powerNames.keys)
                  if (donuts['recipes'][k] != null) k: powerNames[k]!,
              },
              (v) => set(() {
                power = v;
                recipe();
              }),
            ),
            choice(
              'Berries',
              '$size',
              {for (int i = 3; i <= 8; i++) '$i': '$i'},
              (v) => set(() {
                size = int.parse(v);
                recipe();
              }),
            ),
            coloredPanel(
              c,
              Colors.pink,
              ListTile(
                title: Text('$stars ★   ·   $score points'),
                subtitle: Text("+${boosted('l')} levels   ·   ${boosted('c')} calories"),
              ),
            ),
            Wrap(
              children: [
                for (final (i, b) in mix.indexed)
                  InputChip(label: Text(b['n']), onDeleted: () => set(() => mix.removeAt(i))),
              ],
            ),
            TextButton(onPressed: () => set(mix.clear), child: const Text('Clear')),
            for (final e in odds.entries)
              ListTile(
                title: Text(powerNames[e.key]!),
                trailing: Text('${(100 * e.value.reduce((a, b) => a + b)).toStringAsFixed(2)}%'),
                subtitle: Text(
                  [for (final (i, p) in e.value.indexed) 'Lv. ${i + 1}  ${(p * 100).toStringAsFixed(1)}%'].join('   '),
                ),
              ),
            SectionHeader((donuts['flavors'] as List).join(' · ')),
            for (final b in berries)
              ListTile(
                title: Text(b['n']),
                subtitle: Text(b['f'].join('    ')),
                trailing: const Icon(Icons.add),
                enabled: mix.length < size,
                onTap: () => set(() => mix.add(b)),
              ),
          ],
        ),
      );
    },
  );
}

Widget effectiveness() {
  int gen = 9;
  String attack = '', target = '';
  return StatefulBuilder(
    builder: (c, set) {
      final types = [
        for (final String t in facts['types'].keys)
          if (gen >= 6 || t != 'fairy')
            if (gen >= 2 || !['dark', 'steel'].contains(t)) t,
      ];
      Widget cell(String a, String b) {
        final v = damage(a, [b], gen);
        final chosen = a == attack || b == target;
        return InkWell(
          onTap: () => set(() {
            attack = a;
            target = b;
          }),
          child: Container(
            width: 52,
            height: 42,
            alignment: Alignment.center,
            color:
                (v > 1
                        ? Colors.red
                        : v == 0
                        ? Colors.grey
                        : v < 1
                        ? Colors.green
                        : Colors.blueGrey)
                    .withValues(alpha: chosen ? 0.75 : 0.26),
            child: Text(v == .5 ? '½' : '${v.toInt()}'),
          ),
        );
      }

      return Scaffold(
        appBar: AppBar(title: const Text('Effectiveness')),
        body: ListView(
          children: [
            choice(
              'Generation',
              '$gen',
              {for (int i = 1; i <= 9; i++) '$i': '$i'},
              (v) => set(() {
                gen = int.parse(v);
                attack = target = '';
              }),
            ),
            if (attack != '' && target != '')
              ListTile(title: Text('$attack → $target   ${damage(attack, [target], gen)}×')),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 90),
                      for (final b in types)
                        SizedBox(
                          width: 52,
                          child: TextButton(onPressed: () => set(() => target = b), child: Text(b.substring(0, 3))),
                        ),
                    ],
                  ),
                  for (final a in types)
                    Row(
                      children: [
                        SizedBox(
                          width: 90,
                          child: TextButton(onPressed: () => set(() => attack = a), child: Text(a)),
                        ),
                        for (final b in types) cell(a, b),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

const gameRegions = {
  'Paldea': [Game.scarlet, Game.violet],
  'Hisui': [Game.legendsArceus],
  'Galar': [Game.sword, Game.shield],
  'Alola': [Game.ultraSun, Game.ultraMoon, Game.sun, Game.moon],
  'Kalos': [Game.legendsZA, Game.x, Game.y],
  'Unova': [Game.black2, Game.white2, Game.black, Game.white],
  'Sinnoh': [Game.brilliantDiamond, Game.shiningPearl, Game.diamond, Game.pearl, Game.platinum],
  'Orre': [Game.colosseum, Game.xd],
  'Hoenn': [Game.omegaRuby, Game.alphaSapphire, Game.ruby, Game.sapphire, Game.emerald],
  'Johto': [Game.heartGold, Game.soulSilver, Game.gold, Game.silver, Game.crystal],
  'Kanto': [Game.letsGoPikachu, Game.letsGoEevee, Game.fireRed, Game.leafGreen],
};
String regionOf(Game g) => gameRegions.keys.firstWhere((r) => gameRegions[r]!.contains(g));
String profileTitle(Data p) => p['asRegion'] == true ? regionOf(Game.fromRaw(p['game'])!) : p['name'];
Widget profileCover(Data p, Game g) {
  final cover = p['cover'] ?? 0;
  final id = cover != 0
      ? cover
      : p['asRegion'] == true
      ? const {
          'Paldea': 1025,
          'Hisui': 493,
          'Galar': 893,
          'Alola': 802,
          'Kalos': 719,
          'Unova': 494,
          'Sinnoh': 493,
          'Hoenn': 385,
          'Johto': 251,
          'Kanto': 151,
        }[regionOf(g)]
      : null;
  return id == null ? gameImage(g) : SpriteView(id: id, shiny: false, size: 54);
}

String costText(Game g, Object key) {
  final index = groupIndex(g);
  if (index < 0) return '';
  final values = prices[facts['groups'][index]['id']]?['$key'] as List? ?? [];
  return values.map((v) => v is num ? '₽$v' : v.toString()).join(' · ');
}

const statColors = [Colors.green, Colors.amber, Colors.orange, Colors.tealAccent, Colors.blue, Colors.purpleAccent];
List<String> suggestions(List<int> stats) {
  final strong = stats[1] >= stats[3] ? 1 : 3, wall = stats[2] >= stats[4] ? 2 : 4, speed = stats[5];
  final weak = 4 - strong;
  final pairs = stats[wall] > stats[strong]
      ? [(wall, weak), (6 - wall, weak)]
      : stats[weak] * 10 >= stats[strong] * 9
      ? speed >= 80
            ? [(5, weak), (5, strong)]
            : [(strong, weak), (weak, strong)]
      : speed >= 80
      ? [(5, weak), (strong, weak)]
      : [(strong, weak), (speed >= 60 ? 5 : wall, weak)];
  return [
    for (final (u, d) in pairs)
      for (final n in natures)
        if (n['up'] == u && n['down'] == d) n['name'],
  ];
}

class StatPlot extends CustomPainter {
  final List<int> stats;
  final Color color;
  final int? cap;
  StatPlot(this.stats, this.color, {this.cap});
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), radius = size.shortestSide * .34;
    final maxStat = cap ?? math.max(180, stats.reduce(math.max));
    for (final scale in [.25, .5, .75, 1.0, 0.0]) {
      final path = Path();
      for (final (i, k) in [0, 1, 2, 5, 4, 3].indexed) {
        final a = math.pi * (i / 3 - .5);
        final dir = Offset(math.cos(a), math.sin(a));
        final point = center + dir * radius * (scale == 0 ? stats[k] / maxStat : scale);
        if (i == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
        if (scale == 1) {
          final text = TextPainter(
            text: TextSpan(
              text: '${statNames[k]}\n${stats[k]}',
              style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
            ),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
          )..layout();
          text.paint(canvas, center + dir * (radius + 23) - Offset(text.width / 2, text.height / 2));
        }
      }
      canvas.drawPath(
        path..close(),
        Paint()
          ..style = scale == 0 ? PaintingStyle.fill : PaintingStyle.stroke
          ..color = scale == 0 ? Colors.teal.withValues(alpha: .75) : color.withValues(alpha: .35),
      );
    }
  }

  @override
  bool shouldRepaint(StatPlot old) => old.stats != stats || old.color != color;
}

Widget statDisplay(BuildContext c, List<int> stats, {bool suggest = true}) {
  final s = AppScope.of(c), hex = s.local('hex') == '1';
  return Column(
    children: [
      ListTile(
        title: Text('Total   ${stats.reduce((a, b) => a + b)}'),
        trailing: IconButton(
          icon: Icon(hex ? Icons.bar_chart : Icons.hexagon_outlined),
          onPressed: () => s.setLocal('hex', hex ? '' : '1'),
        ),
      ),
      if (hex)
        CustomPaint(size: const Size(320, 270), painter: StatPlot(stats, Theme.of(c).colorScheme.onSurface))
      else
        for (final (i, label) in statNames.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            child: Row(
              children: [
                SizedBox(width: 78, child: Text(label)),
                Expanded(
                  child: LinearProgressIndicator(
                    value: math.min(1, stats[i] / 255),
                    color: statColors[i],
                    minHeight: 10,
                  ),
                ),
                SizedBox(width: 44, child: Text('${stats[i]}', textAlign: TextAlign.end)),
              ],
            ),
          ),
      if (suggest) ListTile(title: const Text('Suggested Natures'), subtitle: Text(suggestions(stats).join(' · '))),
    ],
  );
}

List<String> wishNames(AppStore s) {
  final local = s.local('wishLists');
  final names = <String>{
    if (local != '') ...List<String>.from(jsonDecode(local)),
    for (final w in s.data.wishes) ...List<String>.from(w['lists'] ?? []),
  };
  return names.toList()..sort();
}

Future<void> editList(BuildContext c, String old) async {
  final s = AppScope.of(c), names = wishNames(AppScope.of(c))..remove(old);
  String text = old;
  final name = await showDialog<String>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(old.isEmpty ? 'New List' : 'Rename List'),
      content: TextFormField(initialValue: old, onChanged: (v) => text = v.trim()),
      actions: [
        if (old.isNotEmpty) TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Delete List')),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (text.isNotEmpty && !names.any((n) => n.toLowerCase() == text.toLowerCase())) Navigator.pop(ctx, text);
          },
          child: const Text('Done'),
        ),
      ],
    ),
  );
  if (name == null) return;
  for (final w in s.data.wishes) {
    final list = List<String>.from(w['lists'] ?? []);
    if (!list.remove(old)) continue;
    if (name != '') list.add(name);
    w['lists'] = list..sort();
  }
  if (name != '') names.add(name);
  s.setLocal('wishLists', jsonEncode(names));
  s.setLocal('wishFilter', name);
  await s.save();
}

Widget catchStats(BuildContext c, CaughtRecord r) {
  final extra = r.extra;
  final base = battleFacts(r.currentPokemonID, r.game.generation)['s'];
  final level = extra['level'], iv = extra['ivs'], ev = extra['evs'];
  if (base == null || level == null || iv == null || iv.length != 6 || iv.contains(-1)) return const SizedBox.shrink();
  final nature = natures.where((n) => n['id'] == extra['nature']).firstOrNull;
  return statDisplay(c, [
    for (int i = 0; i < 6; i++)
      trainedStat(i, base[i], level, iv[i], math.max(0, (ev?[i] ?? 0) as int), r.game.generation, nature),
  ], suggest: false);
}

Map<int, List<int>> riskLevels(List learned, bool ghost) {
  final found = <int, List<int>>{};
  for (int level = 1; level <= 100; level++) {
    final known = <int>[];
    for (final m in learned) {
      if (m[0] > 0 && m[0] <= level && !known.contains(m[1])) {
        known.add(m[1]);
        if (known.length > 4) known.removeAt(0);
      }
    }
    for (final m in known) {
      if (riskType(m, ghost) != null) (found[m] ??= []).add(level);
    }
  }
  return found;
}

String? riskType(int id, bool ghost) {
  if ([18, 46, 100, 509, 525].contains(id)) return 'Ends the Battle';
  if ([120, 153, 195, 262, 515, 802].contains(id)) return 'It Faints';
  if ([26, 36, 38, 66, 136, 344, 394, 413, 452, 457, 528, 543, 617, 720, 796, 834, 835, 853, 916].contains(id) ||
      id == 174 && ghost) {
    return 'Hurts Itself';
  }
  return null;
}

Widget risks(int id, Game g, int level) => DownloadPanel(learnPath(g), (data) {
  final ghost = battleFacts(id, g.generation)['t']?.contains('ghost') == true;
  final found = riskLevels(data['pokemon']['$id']?['l'] ?? [], ghost);
  return Column(
    children: [
      for (final e in found.entries)
        ListTile(
          leading: Icon(Icons.warning_amber, color: e.value.contains(level) ? Colors.orange : null),
          title: Text("${facts['moves']['${e.key}']?['n']} · ${riskType(e.key, ghost)}"),
          subtitle: Text('Lv. ${e.value.first}–${e.value.last}'),
        ),
    ],
  );
});

List<HuntMethod> rankedMethods(Game game, HuntSettings settings) {
  double chance(HuntMethod m) => Hunt(pokemonID: 1, game: game, method: m, settings: settings.copy()).odds.probability;
  return game.methods.toList()..sort((a, b) => chance(b).compareTo(chance(a)));
}

String rankedLabel(Game game, HuntMethod m, HuntSettings settings) =>
    "${m.nameIn(game)}   ·   ${Hunt(pokemonID: 1, game: game, method: m, settings: settings.copy()).odds.label}";

Widget trashPage() {
  final picked = <Data>{};
  return StatefulBuilder(
    builder: (c, set) {
      final s = AppScope.of(c);
      return Scaffold(
        appBar: AppBar(
          title: const Text('Trash'),
          actions: [
            TextButton(
              onPressed: picked.isEmpty
                  ? null
                  : () async {
                      for (final v in picked.toList()) {
                        await s.undo(v);
                      }
                      if (c.mounted) set(picked.clear);
                    },
              child: const Text('Restore'),
            ),
            IconButton(
              icon: const Icon(Icons.delete_forever),
              onPressed: picked.isEmpty
                  ? null
                  : () async {
                      if (await confirm(c, 'Delete permanently?', ['Delete']) == null) return;
                      s.trash.removeWhere(picked.contains);
                      picked.clear();
                      await s.save();
                    },
            ),
          ],
        ),
        body: s.trash.isEmpty
            ? const Center(child: Text('Trash is empty'))
            : GridView.extent(
                maxCrossAxisExtent: 190,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (final v in s.trash)
                    Card(
                      child: InkWell(
                        onTap: () => set(() {
                          if (!picked.add(v)) picked.remove(v);
                        }),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(picked.contains(v) ? Icons.check_circle : Icons.circle_outlined),
                            if (v['item']['pokemonID'] != null) SpriteView(id: v['item']['pokemonID'], size: 52),
                            Text(v['item']['name'] ?? v['kind'], overflow: TextOverflow.ellipsis),
                            Text(Format.date(DateTime.parse(v['deleted']).toLocal())),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      );
    },
  );
}

Widget eggBox(Hunt h) {
  int index = math.max(0, h.encounters - 1) ~/ 30;
  return StatefulBuilder(
    builder: (c, set) {
      final count = (h.encounters - index * 30).clamp(0, 30);
      return Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(onPressed: index == 0 ? null : () => set(() => index--), icon: const Icon(Icons.chevron_left)),
              Text('Box ${index + 1} · $count / 30'),
              IconButton(
                onPressed: (index + 1) * 30 >= h.encounters ? null : () => set(() => index++),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          for (int y = 0; y < 5; y++)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int x = 0; x < 6; x++)
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(y * 6 + x < count ? Icons.egg : Icons.egg_outlined),
                  ),
              ],
            ),
        ],
      );
    },
  );
}
