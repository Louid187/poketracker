part of 'features.dart';

// The Safari Zone tool (SafariView.swift): the zone's Pokémon first, then one page per Pokémon with the best throw every turn.

IconData throwIcon(String t) => switch (t) {
  'ball' => Icons.catching_pokemon,
  'bait' => Icons.restaurant,
  'mud' => Icons.water_drop,
  'rock' => Icons.landscape,
  'near' => Icons.directions_walk,
  _ => Icons.widgets,
};
const moodNames = {
  'watching': 'Watching',
  'eating': 'Eating',
  'angry': 'Angry',
  'curious': 'Curious',
  'enthralled': 'Enthralled',
  'ignored': 'Ignored It',
};
const _blockIcons = {'plains': Icons.eco, 'forest': Icons.park, 'peak': Icons.landscape, 'water': Icons.water_drop};

/// "37 %", with one digit where it matters.
String safariPercent(double p) => p > 0 && p < .01 ? '${(p * 100).toStringAsFixed(1)} %' : '${(p * 100).round()} %';

/// The best throw and the chance of every Pokémon of a zone, worked out once per game.
final _zoneAdvice = <Game, Map<int, Advice>>{};
Map<String, Advice> _solveAll(Map<String, SafariOdds> list) => {
  for (final e in list.entries) e.key: SafariSolver(e.value).advice(e.value.rules['balls'], e.value.start, 1),
};
Future<Map<int, Advice>> zoneAdvice(Game game) async {
  if (_zoneAdvice[game] case final found?) return found;
  // Many have the same rates.
  final list = <String, SafariOdds>{}, of = <int, String>{};
  for (final id in safariPokemon(game)) {
    final odds = safariOdds(id, game);
    if (odds == null) continue;
    final key = '${odds.rate},${odds.flee}';
    of[id] = key;
    list[key] ??= odds;
  }
  final found = await _apart(_solveAll, list);
  return _zoneAdvice[game] = {for (final e in of.entries) e.key: found[e.value]!};
}

/// Away from the page, so it never stutters. The closure must not hold anything of the page.
Future<R> _apart<Q, R>(R Function(Q) work, Q input) => Isolate.run(() => work(input));
Advice _solve((SafariOdds, int, SafariState) q) => SafariSolver(q.$1).advice(q.$2, q.$3);

class SafariPage extends StatefulWidget {
  const SafariPage({super.key});
  @override
  State<SafariPage> createState() => _SafariState();
}

class _SafariState extends State<SafariPage> {
  bool all = false;
  String search = '';
  Game? loading;

  void load(Game g) {
    if (loading == g || _zoneAdvice[g] != null) return;
    loading = g;
    zoneAdvice(g).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), games = safariGames;
    final game =
        [Game.fromRaw(s.local('safariGame')), s.lastGame].nonNulls.where(games.contains).firstOrNull ?? Game.heartGold;
    load(game);
    final owned = {for (final r in s.records) r.currentPokemonID};
    final ids = safariPokemon(game), missing = ids.where((id) => !owned.contains(id)).toList();
    final advice = _zoneAdvice[game] ?? const <int, Advice>{};
    final saved = s.local(SafariVisit.setting), visit = SafariVisit.of(game, saved);
    final order = s.local('safariOrder').isEmpty ? 'Hardest First' : s.local('safariOrder');
    final d = Pokedex.shared, found = {for (final e in d.search(search)) e.id};
    final rows = [
      for (final id in all ? ids : missing)
        if (search.isEmpty || found.contains(id)) ?d.entry(id),
    ];
    double chance(PokemonEntry e) => advice[e.id]?.chance ?? 0;
    rows.sort((a, b) {
      final dexOrder = a.dex == b.dex ? a.id - b.id : a.dex - b.dex;
      if (order == 'Dex Order' || advice.isEmpty) return dexOrder;
      final c = chance(a).compareTo(chance(b));
      return c == 0
          ? dexOrder
          : order == 'Hardest First'
          ? c
          : -c;
    });
    final zone = safariZone(game) == 'Great Marsh' ? 'Great Marsh' : 'Safari Zone';
    return OpenPage(
      title: 'Safari Zone',
      types: const ['grass', 'ground'],
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          OpenTitle(zone),
          gameMenu(game, games, (g) {
            search = '';
            s.setLocal('safariGame', g.raw);
          }),
          bigCount('${missing.length}', 'of ${ids.length} missing'),
        ],
      ),
      actions: [
        BarButton(
          'Sort',
          Sym.sort,
          null,
          items: () => [
            for (final o in ['Hardest First', 'Easiest First', 'Dex Order'])
              Item(o, null, () => s.setLocal('safariOrder', o), on: o == order),
          ],
        ),
      ],
      slivers: [
        SliverList.list(
          children: [
            const SizedBox(height: 14),
            _VisitRow(game, visit),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: OpenSegments<bool>(
                options: const [(false, 'Missing'), (true, 'All')],
                shown: all,
                choose: (v) => setState(() => all = v),
              ),
            ),
            if (ids.length > 40)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OpenSearch(hint: 'Name or number', text: search, change: (v) => setState(() => search = v)),
              ),
            if (rows.isEmpty && search.isEmpty)
              SizedBox(
                height: 60,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 8,
                  children: [
                    const Icon(Icons.check_circle, color: systemGreen),
                    Text('All Caught', style: Txt.headline.on(systemGreen)),
                  ],
                ),
              ),
          ],
        ),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (c, i) => _SafariRow(
            rows[i],
            game,
            advice: advice[rows[i].id],
            caught: owned.contains(rows[i].id),
            here: visit.pokemon == rows[i].id,
          ),
        ),
      ],
    );
  }
}

/// The balls left, what was caught and what got away.
class _VisitRow extends StatelessWidget {
  const _VisitRow(this.game, this.visit);
  final Game game;
  final SafariVisit visit;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context), most = safariBalls(game);
    void save(SafariVisit v) => s.setLocal(SafariVisit.setting, v.saving(game, s.local(SafariVisit.setting)));
    Widget step(IconData icon, String tip, int by) => Tap(
      tip: tip,
      radius: 12,
      onTap: () {
        visit.balls = (visit.balls + by).clamp(0, most);
        save(visit);
      },
      child: SizedBox.square(dimension: 40, child: Icon(icon, size: 18)),
    );
    return Column(
      spacing: 8,
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(color: look.box(.09), borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    step(Sym.minus, 'One Ball Less', -1),
                    Expanded(
                      child: Column(
                        spacing: 2,
                        children: [
                          fitText('${visit.balls}', Txt.title3),
                          fitText('Balls Left', Txt.caption.on(look.secondary)),
                        ],
                      ),
                    ),
                    step(Sym.add, 'One Ball More', 1),
                  ],
                ),
              ),
            ),
            Expanded(child: blocks([OpenBlock('${visit.caught}', 'Caught'), OpenBlock('${visit.fled}', 'Fled')])),
          ],
        ),
        if (visit.balls != most || visit.caught + visit.fled > 0 || visit.pokemon != null)
          wideButton('New Visit', Sym.history, () {
            final before = s.local(SafariVisit.setting);
            save(visit..restart(most));
            toast(context, 'New visit', action: 'Undo', run: () => s.setLocal(SafariVisit.setting, before));
          }, height: 40),
      ],
    );
  }
}

class _SafariRow extends StatelessWidget {
  const _SafariRow(this.entry, this.game, {this.advice, required this.caught, required this.here});
  final PokemonEntry entry;
  final Game game;
  final Advice? advice;

  /// `here`: in front of you right now.
  final bool caught, here;
  @override
  Widget build(BuildContext context) {
    final best = advice?.best;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Marked(
        'safari${entry.id}',
        radius: 18,
        child: Tap(
          radius: 18,
          onTap: () => openPage<void>(context, SafariPokemonPage(entry.id, game), mark: 'safari${entry.id}'),
          child: TypeTile(
            types: entry.types,
            radius: 18,
            child: Container(
              height: 76,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                spacing: 10,
                children: [
                  SpriteView(id: entry.id, shiny: false, size: 60),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Row(
                          spacing: 6,
                          children: [
                            Flexible(child: fitText(entry.displayName, Txt.title3, to: Alignment.centerLeft)),
                            if (caught) const Icon(Icons.check_circle, size: 18, semanticLabel: 'Caught'),
                          ],
                        ),
                        if (best != null)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              spacing: 5,
                              children: [
                                Icon(here ? Sym.bolt : throwIcon(best), size: 16),
                                Text(
                                  here
                                      ? 'In Battle'
                                      : best == 'ball'
                                      ? 'Only Balls'
                                      : '${throwNames[best]} First',
                                  style: Txt.subheadline.bold,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (advice != null) Text(safariPercent(advice!.chance), style: Txt.title2.heavy),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One Pokémon in front of you: every turn, the best throw and the pattern.
class SafariPokemonPage extends StatefulWidget {
  const SafariPokemonPage(this.id, this.game, {super.key});
  final int id;
  final Game game;
  @override
  State<SafariPokemonPage> createState() => _SafariMonState();
}

class _SafariMonState extends State<SafariPokemonPage> {
  late final odds = safariOdds(widget.id, widget.game)!;
  Advice? advice;

  /// From the first turn with all balls, for the comparison.
  Advice? first;
  String asked = '';
  String? failed;

  AppStore get s => AppScope.of(context);
  SafariVisit get visit => SafariVisit.of(widget.game, s.local(SafariVisit.setting));
  void change(void Function(SafariVisit) edit) {
    final v = visit;
    edit(v);
    s.setLocal(SafariVisit.setting, v.saving(widget.game, s.local(SafariVisit.setting)));
  }

  /// Works out the next throw whenever something changed.
  Future<void> ask(SafariVisit v, SafariState state) async {
    final key = '${v.balls}|${state.key}';
    if (asked == key) return;
    asked = key;
    first ??= await _apart(_solve, (odds, odds.rules['balls'] as int, odds.start));
    final found = await _apart(_solve, (odds, v.balls, state));
    if (mounted && asked == key) setState(() => advice = found);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() => failed = null);
    try {
      await encounters(context).download(widget.game);
    } catch (_) {
      failed = 'Try Again';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final v = visit, id = widget.id, look = Look.of(context), name = Pokedex.shared.name(id);
    final turns = v.against(id), state = v.state(id, odds);
    ask(v, state);
    final plan = advice?.plan ?? const <(String, int)>[];
    return OpenPage(
      title: name,
      types: typesOf(id),
      topRoom: 34,
      actions: [BarButton('Undo', Sym.undo, turns.isEmpty ? null : () => change((v) => v.undo()))],
      top: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OpenChip(child: gameText(widget.game)),
                    if (state.mood != 'watching') OpenChip.text(moodNames[state.mood] ?? state.mood),
                  ],
                ),
                OpenTitle(name),
                bigCount(advice == null ? ' ' : safariPercent(advice!.chance), 'to catch it', size: 52),
              ],
            ),
          ),
          SpriteView(id: id, shiny: false, size: 120),
        ],
      ),
      children: [
        const SizedBox(height: 14),
        blocks([
          OpenBlock(safariPercent(odds.catchChance(state)), 'Per Ball'),
          OpenBlock(safariPercent(odds.fleeChance(state)), 'Flees'),
          OpenBlock('${v.balls}', 'Balls Left'),
          OpenBlock('${turns.length + 1}', 'Turn'),
        ]),
        const SizedBox(height: 24),
        blocks([for (final t in odds.throws) throwButton(t, v)]),
        ?moods(turns),
        if (turns.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: wideButton(
                    'Caught',
                    null,
                    () {
                      change((v) => v.end(id, true));
                      openPage<void>(
                        context,
                        AddPokemonScreen(
                          pokemonID: id,
                          isShiny: false,
                          initialGame: widget.game,
                          initialDetails: {'ball': 'safari'},
                        ),
                      );
                    },
                    filled: true,
                    height: 48,
                  ),
                ),
                Expanded(
                  child: wideButton('Fled', null, () {
                    final before = s.local(SafariVisit.setting), store = s;
                    change((v) => v.end(id, false));
                    toast(
                      context,
                      '$name fled',
                      action: 'Undo',
                      run: () => store.setLocal(SafariVisit.setting, before),
                    );
                  }, height: 48),
                ),
              ],
            ),
          ),
        if (plan.isNotEmpty) ...[
          DexHeading(turns.isEmpty ? 'Best Pattern' : 'Next'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (i, (t, n)) in plan.indexed) ...[
                if (i > 0) const OpenArrow(),
                Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: look.box(.12), borderRadius: BorderRadius.circular(18)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(throwIcon(t), size: 16),
                      Text(
                        plan.length == 1
                            ? 'Only ${throwNames[t]}s'
                            : n > 1
                            ? '$n × ${throwNames[t]}'
                            : throwNames[t]!,
                        style: Txt.subheadline.bold,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
        if (turns.isNotEmpty) ...[
          DexHeading('Turns', count: turns.length),
          for (final (i, t) in turns.indexed.toList().reversed)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38),
              child: Row(
                spacing: 12,
                children: [
                  SizedBox(width: 24, child: Text('${i + 1}', style: Txt.headline.on(look.secondary))),
                  Icon(throwIcon(t.thrown), size: 20),
                  Expanded(child: Text(throwNames[t.thrown]!, style: Txt.headline)),
                  if (t.mood != null) Text(moodNames[t.mood] ?? '', style: Txt.headline.on(look.secondary)),
                ],
              ),
            ),
        ],
        if (first != null) ...compared(first!),
        ...places(v),
      ],
    );
  }

  /// Each with the chance to catch it in the end if you throw this now.
  Widget throwButton(String t, SafariVisit v) {
    final look = Look.of(context), best = advice?.best == t && v.balls > 0, chance = advice?.chances[t];
    final ink = best ? Colors.black : look.ink;
    return Opacity(
      opacity: v.balls == 0 ? .5 : 1,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Semantics(
            label: best ? 'Best' : null,
            child: Tap(
              radius: 20,
              onTap: v.balls == 0
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      change((v) => v.add(t, widget.id, odds));
                    },
              child: Container(
                constraints: const BoxConstraints(minHeight: 116),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: best ? systemYellow : look.box(.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 5,
                  children: [
                    Icon(throwIcon(t), size: 30, color: ink),
                    fitText(throwNames[t]!, Txt.headline.on(ink)),
                    fitText(chance == null ? ' ' : safariPercent(chance), Txt.subheadline.bold.on(ink)),
                  ],
                ),
              ),
            ),
          ),
          if (best)
            Positioned(
              top: -11,
              child: ExcludeSemantics(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: look.colored ? null : const [BoxShadow(blurRadius: 3, color: Color(0x33000000))],
                  ),
                  child: Text('BEST', style: Txt.caption.heavy.on(Colors.black)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// What the game said after the last throw, where it can say several things.
  Widget? moods(List<({String thrown, String? mood})> turns) {
    if (turns.isEmpty) return null;
    final before = turns.take(turns.length - 1).fold(odds.start, (s, t) => odds.after(t.thrown, t.mood, s));
    final said = [for (final o in odds.outcomes(before, turns.last.thrown)) ?o.mood];
    if (said.length < 2) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: OpenSegments<String>(
        options: [for (final m in said) (m, moodNames[m] ?? m)],
        shown: turns.last.mood ?? said.first,
        choose: (m) => change((v) => v.turns.last = (thrown: v.turns.last.thrown, mood: m)),
      ),
    );
  }

  /// A first throw and the best after it, against nothing but balls.
  List<Widget> compared(Advice first) {
    final look = Look.of(context);
    final ways = [
      ('Only Balls', odds.onlyBalls(odds.start, odds.rules['balls'])),
      for (final t in odds.throws)
        if (t != 'ball') ('${throwNames[t]} First', first.chances[t] ?? 0.0),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [
      const DexHeading('Compared'),
      for (final (i, w) in ways.indexed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            spacing: 7,
            children: [
              Row(
                children: [
                  Expanded(child: Text(w.$1, style: Txt.headline)),
                  Text(safariPercent(w.$2), style: Txt.headline),
                ],
              ),
              OpenBar(w.$2, color: i == 0 ? systemYellow : look.mark),
            ],
          ),
        ),
    ];
  }

  /// Where it lives in the zone, and in Johto the blocks it needs.
  List<Widget> places(SafariVisit v) {
    final look = Look.of(context), file = encounters(context).read(widget.game);
    if (file == null) {
      return [
        const SizedBox(height: 14),
        failed != null
            ? wideButton(failed!, Sym.sync, load)
            : const SizedBox(height: 60, child: Center(child: CircularProgressIndicator())),
      ];
    }
    final needs = blockNeeds(widget.id, file), zone = safariZone(widget.game);
    return [
      if (needs.isNotEmpty) ...blockCards(v, needs),
      const DexHeading('Where'),
      for (final p in placesOf(file, widget.id))
        if (p.location == zone)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.area.replaceAll('Safari Zone ', ''), style: Txt.headline),
                      Text(
                        [
                          p.method,
                          if (p.max > 0) p.min == p.max ? 'Lv. ${p.min}' : 'Lv. ${p.min}–${p.max}',
                          ...p.conditions.where((c) => !c.contains('block')),
                        ].where((t) => t.isNotEmpty).join(' · '),
                        style: Txt.subheadline.on(look.secondary),
                      ),
                    ],
                  ),
                ),
                if (p.best ?? p.rate case final r?) Text(rateText(r), style: Txt.headline),
              ],
            ),
          ),
    ];
  }

  List<Widget> blockCards(SafariVisit v, Map<String, int> needs) {
    final int most = safariBook['johto']['maxBlocks'] ?? 30;
    final placed = safariBlocks.keys.fold(0, (n, k) => n + (v.blocks?[k] ?? 0));
    Widget step(IconData icon, String tip, String kind, int n, bool on) => Opacity(
      opacity: on ? 1 : .35,
      child: Tap(
        tip: tip,
        radius: 19,
        onTap: on ? () => change((v) => v.blocks = {...?v.blocks, kind: n}) : null,
        child: SizedBox(width: 48, height: 38, child: Icon(icon, size: 18)),
      ),
    );
    return [
      const DexHeading('Blocks'),
      for (final kind in safariBlocks.keys.where(needs.containsKey))
        Builder(
          builder: (c) {
            final look = Look.of(c), name = _actionName(kind), have = v.blocks?[kind] ?? 0;
            final times = blockTimes(kind, v.days ?? 0), need = needs[kind]!;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TypeTile(
                types: [safariBlocks[kind]!],
                radius: 18,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    spacing: 9,
                    children: [
                      Row(
                        spacing: 8,
                        children: [
                          Icon(_blockIcons[kind], size: 22),
                          Expanded(child: fitText(name, Txt.title3, to: Alignment.centerLeft)),
                          if (have * times >= need) const Icon(Icons.check_circle, size: 20, semanticLabel: 'Enough'),
                          Text('${have * times}', style: Txt.title2.heavy),
                          Text('of $need', style: Txt.headline),
                        ],
                      ),
                      OpenBar(have * times / math.max(1, need), color: look.mark, height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text('$have ${have == 1 ? 'block' : 'blocks'} × $times', style: Txt.headline),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(color: look.dim(.25), borderRadius: BorderRadius.circular(19)),
                            child: Row(
                              children: [
                                step(Sym.minus, 'One less $name block', kind, have - 1, have > 0),
                                step(Sym.add, 'One more $name block', kind, have + 1, placed < most),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      OpenFact('Placed', '$placed of $most'),
      numberRow('Days Since Placed', v.days, (n) => change((v) => v.days = n), hint: '0', most: 9999),
    ];
  }
}
