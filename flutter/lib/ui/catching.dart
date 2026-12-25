part of 'features.dart';

const eras = [
  'gold silver crystal',
  'ruby sapphire emerald fireRed leafGreen',
  'diamond pearl platinum heartGold soulSilver',
  'black white black2 white2',
  'x y',
  'omegaRuby alphaSapphire',
  'sun moon',
  'ultraSun ultraMoon',
  'sword shield',
  'brilliantDiamond shiningPearl',
  'scarlet violet',
];
int era(Game g) => eras.indexWhere((s) => s.split(' ').contains(g.raw));
double catchChance(int id, Game g, String ball, Data s) {
  final e = era(g),
      n = dex(id),
      d = facts['pokemon']['$id'] ?? facts['pokemon']['$n'],
      a = battleFacts(id, g.generation);
  if (e < 0 || d == null || a.isEmpty) return 0;
  if (ball == 'master' || ball == 'dream' && e < 8 || ball == 'park' && e == 2) return 1;
  int c = d['c'] ?? 0;
  for (final row in catchingBook['rates']['$n'] ?? []) {
    if (catchingBook['eras'].indexOf(row[0]) >= e) {
      c = row[1];
      break;
    }
  }
  final int w = d['w'] ?? 0, l = s['level'] ?? 30, y = s['yourLevel'] ?? 50, t = s['turn'] ?? 1, hp = a['s'][0];
  final m = hp == 1 ? 1 : (2 * hp + 15) * l ~/ 100 + l + 10;
  final h = switch (s['hp']) {
    'full' => m,
    'half' => math.max(m ~/ 2, 1),
    'quarter' => math.max(m ~/ 4, 1),
    _ => 1,
  };
  final asleep = s['status'] == 'sleep',
      para = s['status'] == 'paralysis',
      fish = s['water'] == 'fishing',
      wet = fish || s['water'] == 'surfing',
      net = a['t'].contains('water') || a['t'].contains('bug'),
      fast = a['s'][5] >= 100;
  bool over(int v) => e >= 3 ? v >= l : v > l;
  final level = over(y ~/ 4)
      ? 8
      : over(y ~/ 2)
      ? 4
      : y > l
      ? 2
      : 1;
  if (e <= 2) {
    double b = 1;
    switch (ball) {
      case 'great':
      case 'park':
      case 'safari':
      case 'sport':
        if (e == 0) {
          c = c * 3 ~/ 2;
        } else {
          b = 1.5;
        }
      case 'ultra':
        if (e == 0) {
          c *= 2;
        } else {
          b = 2;
        }
      case 'net':
        if (net) b = 3;
      case 'nest':
        b = math.max((40 - l) / 10, 1);
      case 'dive':
        if (wet) b = 3.5;
      case 'repeat':
        if (s['caught'] == true) b = 3;
      case 'timer':
        b = math.min((t + 9) / 10, 4);
      case 'quick':
        if (t == 1) b = 4;
      case 'dusk':
        if (s['dark'] == true) b = 3.5;
      case 'fast':
        if (e == 0 ? [81, 88, 114].contains(n) : fast) c *= 4;
      case 'heavy':
        c += w >= 4096
            ? 40
            : w >= 3072
            ? 30
            : w >= 2048
            ? 20
            : e == 0 && w >= 1024
            ? 0
            : -20;
      case 'level':
        if (e == 0) return (math.min(c * level, 255) + 1) / 256;
        c *= level;
      case 'love':
        if (s['love'] == true) c *= 8;
      case 'lure':
        if (fish) c *= 3;
      case 'moon':
        if (e != 0 && (n >= 29 && n <= 36 || [39, 40, 173, 174, 300, 301].contains(n))) c *= 4;
    }
    c = c < 0 ? 1 : math.min(c, 255);
    if (e == 0) {
      int u = m * 3, v = h * 2;
      if (u > 255) {
        u = u ~/ 4 % 256;
        v = math.max(1, v ~/ 4 % 256);
      }
      if (u == 0) return 0;
      final x = math.max((u - v + (u < v ? 256 : 0)) * c ~/ u, 1) % 256;
      return (math.min(x + (asleep ? 10 : 0), 255) + 1) / 256;
    }
    final x = math.max(
      ((3 * m - 2 * h) *
              (c * b).floor() ~/
              (3 * m) *
              (asleep
                  ? 2
                  : para
                  ? 1.5
                  : 1))
          .floor(),
      1,
    );
    if (x >= 255) return 1;
    final shake = 1048560 ~/ math.sqrt(math.sqrt(16711680 ~/ x).floor()).floor();
    return math.pow(math.min(shake / 65536, 1), 4).toDouble();
  }
  final beast = n >= 793 && n <= 799 || n >= 803 && n <= 806, sv = e == 10;
  if (ball == 'heavy') {
    c =
        (c +
                (w >= 3000
                    ? 30
                    : w >= 2000
                    ? 20
                    : w < 1000
                    ? -20
                    : 0))
            .clamp(e == 6 ? 0 : 1, 255);
  }
  final num b = ball == 'beast'
      ? (beast ? 5 : 410 / 4096)
      : beast
      ? 410 / 4096
      : switch (ball) {
          'great' => 1.5,
          'ultra' => 2,
          'safari' => e == 8 || sv ? 1 : 1.5,
          'net' =>
            !net
                ? 1
                : e >= 6
                ? 3.5
                : 3,
          'nest' => e != 3 && l >= 30 ? 1 : math.max((41 - l) / 10, 1),
          'dive' => wet ? 3.5 : 1,
          'repeat' =>
            s['caught'] != true
                ? 1
                : e >= 6
                ? 3.5
                : 3,
          'timer' => math.min(1 + (t - 1) * 1229 / 4096, 4),
          'quick' => t == 1 ? 5 : 1,
          'dusk' =>
            s['dark'] != true
                ? 1
                : e >= 6
                ? 3
                : 3.5,
          'fast' => fast ? 4 : 1,
          'level' => level,
          'love' => s['love'] == true ? 8 : 1,
          'lure' =>
            sv
                ? (wet ? 4 : 1)
                : !fish
                ? 1
                : e >= 8
                ? 4
                : 5,
          'moon' => [30, 33, 35, 39, 300, 517].contains(n) ? 4 : 1,
          'dream' => asleep || n == 775 ? 4 : 1,
          _ => 1,
        };
  double round(num x) => (x * 4096 + 0.5).floor() / 4096;
  double down(num x) => (x * 4096).floor() / 4096;
  double fp(num x) => (Float32List(1)..[0] = x.toDouble()).first;
  var x = round((3 * m - 2 * h) * c * b);
  if (sv) {
    double penalty = 1;
    for (final limit in [25, 30, 35, 40, 45, 50, 55, 60, 100].skip(s['badges'] ?? 8)) {
      if (limit < l) penalty = fp(penalty * fp(0.8));
    }
    x = round(x * round(penalty));
  }
  x = down(x / (3 * m));
  final status = asleep
      ? 2.5
      : para
      ? 1.5
      : 1;
  if (e >= 8) {
    final low = sv ? (l < 13 ? 36 - 2 * l : 10) : (l < 21 ? 30 - l : 10);
    x = round(down(x * low / 10) * status);
    x = round(
      x *
          (sv
              ? [1, 1.1, 1.25, 2][s['power'] ?? 0] * (s['offGuard'] == true ? 2 : 1)
              : s['allBadges'] == false && y < l
              ? 410 / 4096
              : 1),
    );
  } else {
    x = round(x * status);
  }
  if (x <= 0) return 0;
  if (x >= 255) return 1;
  final ratio = round(255 / x), power = math.pow(ratio, 3 / 16);
  final root = e == 3 ? round(math.sqrt(round(math.sqrt(ratio)))) : round(e >= 8 ? fp(power) : power);
  final shake = math.min(round(65536 / root).floor() / 65536, 1.0);
  final caught = [30, 150, 300, 450, 600].where((i) => (s['species'] ?? 0) > i).length;
  final sixth = round(x * caught / 2 * (e >= 8 && s['charm'] == true ? 2 : 1)) / 6;
  final crit = math.min((e >= 8 ? sixth : round(sixth)).floor() / 256, 1);
  return crit * shake + (1 - crit) * math.pow(shake, e == 3 ? 3 : 4);
}

Widget catchPage(int id, Game initial) {
  final s = <String, dynamic>{'level': 30, 'turn': 1, 'yourLevel': 50, 'badges': 8, 'allBadges': true};
  var g = era(initial) >= 0 ? initial : Game.scarlet;
  return StatefulBuilder(
    builder: (c, set) {
      final names = {
        for (final item in itemBook['items'])
          if (item['g']?.contains(itemBook['games'].indexOf(g.raw)) == true) (item['en'] ?? item['n']),
      };
      final rows = [
        for (final b in balls)
          if (names.contains(b['en'] ?? b['name'])) (b, catchChance(id, g, b['id'], s)),
      ]..sort((a, b) => b.$2.compareTo(a.$2));
      Widget number(String k, String title, int cap, [int min = 0]) =>
          NumberRow(title: title, value: s[k] ?? 0, onChanged: (v) => set(() => s[k] = (v ?? min).clamp(min, cap)));
      Widget opts(String k, String label, Map<String, String> items) =>
          choice(label, s[k] ?? items.keys.first, items, (v) => set(() => s[k] = v));
      return AppPage(
        appBar: PageBar(title: Text('Catch Chance'), types: Pokedex.shared.entry(id)?.types ?? const ['normal']),
        body: ListView(
          children: [
            choice(
              'Game',
              g.raw,
              gameNames(Game.values.where((g) => era(g) >= 0)),
              (v) => set(() => g = Game.fromRaw(v)!),
            ),
            if (rows.isNotEmpty)
              TypeTile(
                types: Pokedex.shared.entry(id)?.types ?? const ['normal'],
                child: ListTile(
                  leading: ballImage(rows.first.$1['id']),
                  title: Text(rows.first.$1['name']),
                  trailing: Text(Format.percent(rows.first.$2), style: Theme.of(c).textTheme.titleLarge),
                ),
              ),
            number('level', 'Level', 100, 1),
            if (groupIndex(g) >= 0) risks(id, g, s['level']),
            opts('hp', 'HP', {'one': '1 HP', 'full': 'Full', 'half': 'Half', 'quarter': 'Quarter'}),
            opts('status', 'Status', {
              'none': 'None',
              'sleep': 'Asleep or Frozen',
              'paralysis': 'Paralyzed, Burned or Poisoned',
            }),
            ExpansionTile(
              title: Text('More'),
              children: [
                number('turn', 'Turn', 999, 1),
                number('yourLevel', 'Your Level', 100, 1),
                number('species', 'Species Caught', 1100),
                number('badges', 'Badges', 8),
                number('power', 'Catching Power', 3),
                opts('water', 'Water', {'none': 'None', 'surfing': 'Surfing', 'fishing': 'Fishing'}),
                for (final e in {
                  'dark': 'Night or Cave',
                  'caught': 'Already Caught',
                  'love': 'Love Ball bonus',
                  'charm': 'Catching Charm',
                  'allBadges': 'All Badges',
                  'offGuard': 'Caught Off Guard',
                }.entries)
                  SwitchRow(title: e.value, value: s[e.key] == true, onChanged: (v) => set(() => s[e.key] = v)),
              ],
            ),
            for (final (b, p) in rows)
              ListTile(
                leading: ballImage(b['id']),
                title: Text(b['name']),
                subtitle: LinearProgressIndicator(value: p.clamp(0, 1)),
                trailing: Text(Format.percent(p)),
              ),
          ],
        ),
      );
    },
  );
}
