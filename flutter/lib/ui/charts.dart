part of 'features.dart';

class OddsCurve extends CustomPainter {
  OddsCurve(this.odds, this.now, this.color, this.h);
  final Hunt? h;
  final Odds odds;
  final int now;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final end = math.max(now * 1.15, (h?.threshold(.99) ?? odds.encountersForChance(.99)).toDouble());
    final plot = Path()..moveTo(0, size.height);
    for (int i = 1; i <= 180; i++) {
      final ratio = i / 180;
      plot.lineTo(
        size.width * ratio,
        size.height * (1 - (h?.chance((end * ratio).round()) ?? odds.chance((end * ratio).round()))),
      );
    }
    for (int i = 0; i < 5; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), Paint()..color = color.withAlpha(55));
    }
    canvas.drawPath(plot, pen);
    if (now > 0) {
      final offset = Offset(size.width * now / end, size.height * (1 - (h?.chance(now) ?? odds.chance(now))));
      canvas.drawLine(offset, Offset(offset.dx, size.height), pen);
      canvas.drawCircle(offset, 5, Paint()..color = color);
      final label = TextPainter(
        text: TextSpan(
          text: 'Now',
          style: Txt.caption.copyWith(color: color, fontSize: 13),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(offset.dx - 12, offset.dy < 24 ? offset.dy + 9 : offset.dy - 24));
    }
  }

  @override
  bool shouldRepaint(OddsCurve old) => old.odds != odds || old.now != now || old.color != color;
}

List<Widget> curve(BuildContext c, Odds odds, int now, [Hunt? h]) => [
  ValueRow(title: 'Odds', value: odds.label),
  Padding(
    padding: EdgeInsets.all(24),
    child: SizedBox(height: 175, child: CustomPaint(painter: OddsCurve(odds, now, Theme.of(c).colorScheme.primary, h))),
  ),
  if (now > 0) ...[
    ValueRow(title: 'Chance by Now', value: Format.percent((h?.chance(now) ?? odds.chance(now)))),
    for (final n in [500, 1000])
      ValueRow(title: 'Within Next ${Format.number(n)}', value: Format.percent(h?.forecast(n).$1 ?? odds.chance(n))),
    ListTile(title: Text('Luck'), subtitle: Text(luckLabel(1 - (h?.chance(now) ?? odds.chance(now))))),
  ],
  for (final n in [50, 75, 90, 99])
    ValueRow(
      title: '$n % · Left',
      value: Format.number(math.max(0, (h?.threshold(n / 100) ?? odds.encountersForChance(n / 100)) - now)),
    ),
];

class Calculator extends StatefulWidget {
  Calculator({super.key});
  @override
  State<Calculator> createState() => _CalculatorState();
}

class _CalculatorState extends State<Calculator> {
  Game game = Game.scarlet;
  HuntMethod method = Game.scarlet.methods.first;
  HuntSettings settings = HuntSettings();
  int chain = 0;
  @override
  Widget build(BuildContext context) {
    final preview = Hunt(pokemonID: 1, game: game, method: method, settings: settings)..chain = chain;
    final odds = preview.odds;
    return AppPage(
      appBar: PageBar(title: Text('Odds Calculator'), types: const ['electric', 'psychic']),
      body: ListView(
        children: [
          GamePicker(
            game: game,
            onChanged: (g) => setState(() {
              game = g;
              method = g.methods.first;
              chain = 0;
              settings = HuntSettings();
            }),
          ),
          MethodPicker(
            game: game,
            method: method,
            allowNone: false,
            onChanged: (m) => setState(() {
              method = m!;
              chain = 0;
            }),
          ),
          HuntSettingsEditor(game: game, method: method, settings: settings, onChanged: () => setState(() {})),
          if (method.chainLabelIn(game) != null)
            NumberRow(
              key: ValueKey(method),
              title: method.chainLabelIn(game)!,
              value: chain,
              onChanged: (v) => setState(() => chain = v ?? 0),
            ),
          ValueRow(title: 'Expected Encounters', value: Format.number(preview.forecast(0).$2.round())),
          ...curve(context, odds, 0, preview),
          SectionHeader('All Methods'),
          for (final m in rankedMethods(game, settings))
            ListTile(
              selected: method == m,
              title: Text(rankedLabel(game, m, settings)),
              onTap: () => setState(() {
                method = m;
                chain = 0;
              }),
            ),
        ],
      ),
    );
  }
}

Widget averageLuck(List<CaughtRecord> list) {
  final values = list.map(luck).whereType<double>().toList();
  return values.isEmpty
      ? SizedBox.shrink()
      : ListTile(
          title: Text('Average Luck'),
          subtitle: Text(luckLabel(values.reduce((a, b) => a + b) / values.length)),
        );
}

class Recap extends StatefulWidget {
  Recap({super.key});
  @override
  State<Recap> createState() => _RecapState();
}

class _RecapState extends State<Recap> {
  int? year;
  String top(Iterable<String> names) {
    final counts = <String, int>{};
    for (final n in names) {
      counts[n] = (counts[n] ?? 0) + 1;
    }
    if (counts.isEmpty) return '—';
    final e = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return '${e.key} (${e.value})';
  }

  @override
  Widget build(BuildContext context) {
    final dated = AppScope.of(context).records.where((r) => r.isShiny && !r.dateUnknown);
    final years = dated.map((r) => r.date.year).toSet().toList()..sort((a, b) => b.compareTo(a));
    final current = years.contains(year) ? year : years.firstOrNull;
    final list = dated.where((r) => r.date.year == current).toList()..sort((a, b) => a.date.compareTo(b.date));
    final counted = list.where((r) => !r.isChance && r.encounters > 0).toList()
      ..sort((a, b) => b.encounters.compareTo(a.encounters));
    final lucky = counted.where((r) => luck(r) != null).toList()..sort((a, b) => luck(b)!.compareTo(luck(a)!));
    Widget row(String title, CaughtRecord r) => ListTile(
      leading: SpriteView(id: r.pokemonID, size: 44),
      title: Text(title),
      subtitle: Text('${r.displayName} · ${Format.date(r.date)} · ${r.encounters}'),
      onTap: () => openPage(context, RecordDetailScreen(recordID: r.id)),
    );
    return AppPage(
      appBar: PageBar(
        title: Text('Year in Shinies'),
        actions: [
          if (current != null)
            IconButton(
              icon: Icon(Sym.share),
              tooltip: 'Share Poster',
              onPressed: () => sharePoster(context, current, list),
            ),
        ],
      ),
      body: ListView(
        children: [
          if (list.isEmpty)
            ListTile(title: Text('No dated shinies'))
          else ...[
            choice('Year', '$current', {for (final y in years) '$y': '$y'}, (v) => setState(() => year = int.parse(v))),
            RowPad(
              child: Wrap(
                children: [
                  for (final r in list)
                    InkWell(
                      onTap: () => openPage(context, RecordDetailScreen(recordID: r.id)),
                      child: SpriteView(id: r.currentPokemonID, size: 52),
                    ),
                ],
              ),
            ),
            ValueRow(title: 'Shinies', value: '${list.length}'),
            ValueRow(title: 'Unique', value: '${list.map((r) => r.currentPokemonID).toSet().length}'),
            ValueRow(title: 'Phases', value: '${list.where((r) => r.isPhase).length}'),
            ValueRow(
              title: 'Encounters for Shinies',
              value: Format.number(counted.fold<int>(0, (n, r) => n + r.encounters)),
            ),
            ValueRow(
              title: 'Time for Shinies',
              value: Format.duration(list.fold<double>(0, (n, r) => n + (r.knownDuration ?? 0))),
            ),
            averageLuck(list),
            ValueRow(
              title: 'Favourite Method',
              value: top(list.where((r) => !r.isChance).map((r) => r.methodName).whereType<String>()),
            ),
            ValueRow(title: 'Top Game', value: top(list.map((r) => r.game.displayName))),
            ValueRow(
              title: 'Best Month',
              value: top(
                list.map(
                  (r) => [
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
                  ][r.date.month - 1],
                ),
              ),
            ),
            if (lucky.isNotEmpty) row('Luckiest', lucky.first),
            if (counted.isNotEmpty) row('Longest', counted.first),
            row('First', list.first),
            row('Latest', list.last),
          ],
        ],
      ),
    );
  }
}
