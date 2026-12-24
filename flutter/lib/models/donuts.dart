import 'dart:math';

const powerNames = {
  "sparkling": "Sparkling Power",
  "alpha": "Alpha Power",
  "humungo": "Humungo Power",
  "teensy": "Teensy Power",
  "move": "Move Power",
  "attack": "Attack Power",
  "spAtk": "Sp. Atk Power",
  "speed": "Speed Power",
  "berries": "Item Power: Berries",
  "candies": "Item Power: Candies",
  "treasure": "Item Power: Treasure",
  "balls": "Item Power: Poké Balls",
  "special": "Item Power: Special",
  "coins": "Item Power: Coins",
  "bigHaul": "Big Haul Power",
  "charging": "Mega Power Charging",
  "conservation": "Mega Power Conservation",
  "resistance": "Resistance Power",
  "defense": "Defense Power",
  "spDef": "Sp. Def Power",
  "encounter": "Encounter Power",
  "catching": "Catching Power",
};
const costs = <List<int>>[
  [],
  [1, 0, 0],
  [1, 0, 0],
  [2, 2, 0],
  [1, 3, 0],
  [4, 9, 8],
  [1, 2, 4],
  [2, 7, 12],
  [0, 1, 2],
  [0, 0, 1],
];
// Each flavor stores three two-bit counts, one per power cost.
final spendings = buildSpending();
List<Map<int, double>> buildSpending() {
  final choices = <Map<int, double>>[
    {0: 1},
  ];
  for (int i = 1; i <= 9; i++) {
    final row = <int, double>{};
    for (int c = 1; c <= 3; c++) {
      final w = costs[i][c - 1];
      if (w == 0) continue;
      final shift = (c - 1) * 2;
      choices[i - c].forEach((bits, p) {
        final key = (bits >> shift) & 3 == 3 ? bits : bits + (1 << shift);
        row[key] = (row[key] ?? 0) + p * w / costs[i].reduce((a, b) => a + b);
      });
    }
    choices.add(row);
  }
  return choices;
}

Map<String, List<double>> donutChances(List<int> f) {
  final sum = f.reduce((a, b) => a + b), top = f.reduce(max);
  final rainbow = top > 0 && f.where((v) => v == top).length > 1;
  final total = [120, 240, 350, 420, 500, 600, 700, 800, 960].where((v) => sum >= v).length;
  final memo = <(int, int, int, int), List<double>>{};
  List<double> roll(int bits, int left, int used, int slots) {
    final state = (bits, left, used, slots);
    if (memo.containsKey(state)) return memo[state]!;
    final out = List.filled(66, 0.0);
    if (left == 0 || bits == 0 || slots == 0) return out;
    int cost = 3;
    List<int> open = [];
    while (open.isEmpty) {
      open = [
        for (int i = 0; i < 5; i++)
          if ((bits >> (6 * i + 2 * (cost - 1))) & 3 != 0) i,
      ];
      if (open.isEmpty) cost--;
    }
    final strongest = open.map((i) => f[i]).reduce(max);
    final tied = open.where((i) => f[i] == strongest);
    void add(List<double> row, double p) {
      for (int i = 0; i < 66; i++) {
        out[i] += p * row[i];
      }
    }

    for (final i in tied) {
      final next = bits - (1 << (6 * i + 2 * (cost - 1))), level = min(cost, left);
      final pool = <(int, int, int, int)>[];
      int weight = 0;
      for (int k = [0, 4, 8, 17, 20][i]; k < [4, 8, 17, 20, 22][i]; k++) {
        final group = 1 << (2 * i + ([0, 4, 8, 9, 10, 11, 12, 13, 17, 20].contains(k) ? 0 : 1));
        if (used & group != 0 || k == 0 && level != 3) continue;
        final w = k == 0 || k == 21
            ? 19
            : k == 4 || k == 17
            ? 18
            : 1;
        for (int l = k == 0 ? 1 : level; l <= level; l++) {
          pool.add((k, group, l, w));
          weight += w;
        }
      }
      if (pool.isEmpty) {
        add(roll(next, left, used, slots), 1 / tied.length);
        continue;
      }
      for (final (k, g, l, w) in pool) {
        final p = w / weight / tied.length;
        out[k * 3 + l - 1] += p;
        add(roll(next, left - level, used | g, slots - 1), p);
      }
    }
    return memo[state] = out;
  }

  var combinations = <int, double>{0: 1};
  for (final (i, value) in f.indexed) {
    final points = min(
      9,
      [120, 160, 200, 300, 360, 420, 525, 700, 760].where((v) => value >= v).length + (rainbow ? 1 : 0),
    );
    combinations = {
      for (final a in combinations.entries)
        for (final b in spendings[points].entries) a.key | (b.key << (i * 6)): a.value * b.value,
    };
  }
  final sums = List.filled(66, 0.0);
  combinations.forEach((bits, p) {
    final row = roll(bits, total, 0, 3);
    for (int i = 0; i < 66; i++) {
      sums[i] += row[i] * p;
    }
  });
  return {
    for (final (i, name) in powerNames.keys.indexed)
      if (sums.sublist(i * 3, i * 3 + 3).any((x) => x > 0)) name: sums.sublist(i * 3, i * 3 + 3),
  };
}
