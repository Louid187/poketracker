part of '../features.dart';

// A route made by tapping places (NewPlanView.swift) and changing a plan on its page (PlanEditor.swift).

/// What a game's places have for you.
Future<List<PlanSpot>> planSpots(BuildContext c, Game game) async {
  if (!encounterGames.contains(game)) return [];
  final files = encounters(c), caught = normalCaught(AppScope.of(c).records);
  try {
    await files.download(game);
  } catch (_) {
    return [];
  }
  final file = files.read(game);
  return file == null ? [] : spotsOf(file, caught);
}

String _actionName(String? a) => a == null || a.isEmpty ? 'Catch' : a[0].toUpperCase() + a.substring(1);

class NewPlanPage extends StatefulWidget {
  const NewPlanPage({super.key, required this.make});
  final ValueChanged<PlanFile> make;
  @override
  State<NewPlanPage> createState() => _NewPlanState();
}

class _NewPlanState extends State<NewPlanPage> {
  Game? chosen;
  String name = '';
  PlanRoute route = PlanRoute();

  /// The places of a filled route stand first, in its order.
  List<String> first = [];
  List<PlanSpot>? spots;
  Game get game => chosen ?? AppScope.of(context).lastGame;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    if (!mounted) return;
    final g = game;
    setState(() {
      spots = null;
      route = PlanRoute();
      first = [];
    });
    final found = await planSpots(context, g);
    if (mounted && g == game) setState(() => spots = found);
  }

  void fill(bool fewest) => setState(() {
    route = PlanRoute.filled(fewest, spots ?? []);
    first = [for (final s in route.stops) s.place];
  });

  @override
  Widget build(BuildContext context) {
    final g = game, none = spots?.isEmpty ?? true;
    final title = '${g.displayName} Plan';
    return OpenForm(
      title: 'New Plan',
      types: typesOf(g.table['mascot']),
      changed: route.stops.isNotEmpty,
      button: 'Make Plan',
      icon: Icons.map,
      onButton: () {
        Navigator.pop(context);
        widget.make(route.file(name.trim().isEmpty ? title : name.trim(), g));
      },
      top: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Opacity(opacity: .75, child: Text('New Plan', style: Txt.headline)),
                Row(
                  spacing: 26,
                  children: [
                    countOver(route.stops.length, route.stops.length == 1 ? 'Stop' : 'Stops', size: 52),
                    countOver(route.pokemon.length, 'Pokémon', size: 52),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: 96, height: 90, child: FittedBox(child: gameImage(g))),
        ],
      ),
      children: [
        OpenFact(
          'Game',
          '',
          child: gameMenu(g, encounterGames, (v) {
            chosen = v;
            load();
          }),
        ),
        entryRow('Name', name, (v) => name = v, hint: title),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Fill for Me', style: Txt.headline),
              smallButton('Fewest Places', null, none ? null : () => fill(true)),
              smallButton('Best Rates', null, none ? null : () => fill(false)),
            ],
          ),
        ),
        PlanPlaceRows(
          spots: spots,
          route: route,
          first: first,
          tap: (place) => setState(() => route.toggle(place, spots ?? [])),
        ),
      ],
    );
  }
}

/// The places of a game with what you're missing there. A chosen one has its number and only what it adds to the route.
class PlanPlaceRows extends StatefulWidget {
  const PlanPlaceRows({super.key, required this.spots, this.route, this.first = const [], required this.tap});

  /// null = still loading.
  final List<PlanSpot>? spots;
  final PlanRoute? route;
  final List<String> first;
  final ValueChanged<String> tap;
  @override
  State<PlanPlaceRows> createState() => _PlaceRowsState();
}

class _PlaceRowsState extends State<PlanPlaceRows> {
  String search = '';
  @override
  Widget build(BuildContext context) {
    final spots = widget.spots, look = Look.of(context);
    if (spots == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final taken = widget.route?.pokemon ?? {}, places = <String, List<int>>{};
    for (final s in spots) {
      (places[s.place] ??= []).add(s.pokemon);
    }
    final names = [
      ...widget.first,
      ...(places.keys.where((n) => !widget.first.contains(n)).toList()
        ..sort((a, b) => naturalOrder(placeName(a), placeName(b)))),
    ];
    final shown = names.where((n) => search.isEmpty || n.matchesSearch(search) || placeName(n).matchesSearch(search));
    Widget row(String name) {
      final number = widget.route?.number(name);
      final ids = number != null
          ? [for (final s in widget.route!.stops[number - 1].spots) s.pokemon]
          : [
              for (final id in places[name] ?? <int>[])
                if (!taken.contains(id)) id,
            ];
      final nothing = number == null && ids.isEmpty;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
          selected: number != null,
          child: Opacity(
            opacity: nothing ? .4 : 1,
            child: Tap(
              radius: 18,
              onTap: nothing ? null : () => widget.tap(name),
              child: Container(
                constraints: const BoxConstraints(minHeight: 62),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: look.box(number == null ? .07 : .18),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: number == null ? Colors.transparent : systemYellow, width: 2),
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: number == null ? null : systemYellow,
                        border: number == null ? Border.all(color: look.tertiary, width: 2) : null,
                      ),
                      child: number == null ? null : fitText('$number', Txt.headline.on(Colors.black)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          WordText(placeName(name), Txt.headline),
                          Text(
                            number == null ? '${ids.length} missing' : '${ids.length} Pokémon',
                            style: Txt.caption.semibold.on(look.secondary),
                          ),
                        ],
                      ),
                    ),
                    if (ids.isNotEmpty)
                      SizedBox(
                        width: 46 + 36.0 * (math.min(4, ids.length) - 1),
                        height: 46,
                        child: Stack(
                          children: [
                            for (final (i, id) in ids.take(4).indexed)
                              Positioned(
                                left: i * 36.0,
                                child: SpriteView(id: id, shiny: false, size: 46),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DexHeading('Places', count: names.length),
        if (names.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OpenSearch(hint: 'Place', text: search, change: (v) => setState(() => search = v)),
          ),
        for (final n in shown) row(n),
      ],
    );
  }
}

/// Changes a plan right on its page: names, stops, Pokémon, tasks and their order.
class PlanEditor extends StatefulWidget {
  const PlanEditor(this.plan, {super.key, required this.done});
  final RoutePlan plan;
  final VoidCallback done;
  @override
  State<PlanEditor> createState() => _EditorState();
}

class _EditorState extends State<PlanEditor> {
  late final draft = PlanDraft(widget.plan.file, widget.plan.checked);
  late final start = now;
  late final Set<DraftStop> open;
  final noted = <DraftStop>{};
  Object? dragged, typing;
  List<PlanSpot>? spots;

  String get now => jsonEncode([draft.file.toJson(), draft.checked.toList()..sort()]);

  @override
  void initState() {
    super.initState();
    start;
    final stops = [for (final s in draft.steps) ...s.stops];
    // Longer plans start with their stops folded, so they are easy to move.
    open = stops.length > 6 ? {} : stops.toSet();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final g = draft.game, found = g == null ? <PlanSpot>[] : await planSpots(context, g);
      if (mounted) setState(() => spots = found);
    });
  }

  void save() {
    if (now != start) {
      final checked = draft.checked;
      widget.plan
        ..file = draft.file
        ..checked = checked;
      AppScope.of(context).save();
    }
    widget.done();
  }

  /// Moves what is dragged as soon as it is over something.
  Widget target(void Function(Object) enter, Widget child) => DragTarget<Object>(
    onWillAcceptWithDetails: (d) {
      setState(() => enter(d.data));
      return true;
    },
    builder: (_, _, _) => child,
  );

  Widget handle(Object what, String name, [DraftStop? stop]) => Semantics(
    label: 'Move',
    customSemanticsActions: stop == null
        ? null
        : {
            const CustomSemanticsAction(label: 'Move Up'): () => setState(() => draft.nudge(stop, -1)),
            const CustomSemanticsAction(label: 'Move Down'): () => setState(() => draft.nudge(stop, 1)),
          },
    child: drag(
      what,
      Text(name.isEmpty ? 'Stop' : name, style: Txt.headline),
      SizedBox.square(dimension: 44, child: Icon(Icons.drag_handle, color: Look.of(context).secondary)),
    ),
  );

  Widget drag(Object what, Widget shown, Widget child, {bool hold = false}) {
    void begin() => setState(() => dragged = what);
    void end() {
      if (mounted) setState(() => dragged = null);
    }

    final look = Look.of(context);
    final feedback = Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: look.page,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [BoxShadow(blurRadius: 14, color: Color(0x66000000))],
        ),
        child: DefaultTextStyle(style: Txt.headline.on(look.primary), child: shown),
      ),
    );
    return hold
        ? LongPressDraggable<Object>(
            data: what,
            feedback: feedback,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            onDragStarted: begin,
            onDragEnd: (_) => end(),
            child: child,
          )
        : Draggable<Object>(
            data: what,
            feedback: feedback,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            onDragStarted: begin,
            onDragEnd: (_) => end(),
            child: MouseRegion(cursor: SystemMouseCursors.grab, child: child),
          );
  }

  @override
  Widget build(BuildContext context) {
    final game = draft.game, look = Look.of(context);
    return OpenForm(
      title: 'Edit Plan',
      types: game == null ? const ['normal'] : typesOf(game.table['mascot']),
      changed: now != start,
      close: widget.done,
      onDone: save,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Opacity(opacity: .75, child: Text('Edit Plan', style: Txt.headline)),
          Entry(
            draft.title,
            (v) => setState(() => draft.title = v),
            hint: 'Name',
            label: 'Name',
            style: Txt.largeTitle,
            lines: 3,
            boxed: false,
          ),
          if (game != null) OpenChip(child: gameText(game)),
        ],
      ),
      children: [
        for (final step in draft.steps) ...[
          stepHeading(step),
          for (final stop in step.stops) Padding(padding: const EdgeInsets.only(bottom: 10), child: stopCard(stop)),
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Align(
              alignment: Alignment.centerLeft,
              child: smallButton('Add Stop', Sym.place, () => addStop(step)),
            ),
          ),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: smallButton('Add Step', Sym.layers, () => setState(() => draft.steps.add(DraftStep()))),
        ),
        const SizedBox(height: 8),
        const DexHeading('Note'),
        Entry(draft.note, (v) => setState(() => draft.note = v), hint: '–', label: 'Note', lines: 8),
        if (game != null) ...[
          const DexHeading('Also Allowed'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in Game.values)
                if (g != game)
                  Semantics(
                    selected: draft.allowed.contains(g),
                    child: Tap(
                      radius: 12,
                      onTap: () => setState(() => draft.allowed.remove(g) || draft.allowed.add(g)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: look.box(draft.allowed.contains(g) ? .2 : .06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: draft.allowed.contains(g) ? look.mark : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: gameText(g),
                      ),
                    ),
                  ),
            ],
          ),
        ],
      ],
    );
  }

  Widget stepHeading(DraftStep step) => target(
    (d) {
      if (d is DraftStep) draft.moveStep(d, step);
      if (d is DraftStop) draft.moveToStep(d, step);
    },
    Padding(
      key: ObjectKey(step),
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        spacing: 10,
        children: [
          minusButton('Remove Step', () async {
            if (step.stops.isEmpty ||
                await confirm(context, 'Remove this step and its stops?', ['Remove']) != null && mounted) {
              setState(() => draft.steps.remove(step));
            }
          }),
          Expanded(
            child: Entry(
              step.title,
              (v) => setState(() => step.title = v),
              hint: 'Step',
              label: 'Step',
              style: Txt.title2,
              boxed: false,
            ),
          ),
          handle(step, step.title),
        ],
      ),
    ),
  );

  Widget stopCard(DraftStop stop) {
    final look = Look.of(context), isOpen = open.contains(stop);
    return target(
      (d) {
        if (d is DraftStop) draft.moveStop(d, stop);
        if (d is DraftItem) draft.moveToStop(d, stop);
      },
      Container(
        key: ObjectKey(stop),
        padding: EdgeInsets.all(isOpen ? 14 : 6),
        decoration: BoxDecoration(color: look.box(dragged == stop ? .2 : .08), borderRadius: BorderRadius.circular(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Row(
              spacing: 6,
              children: [
                minusButton('Remove Stop', () {
                  setState(() {
                    for (final s in draft.steps) {
                      s.stops.remove(stop);
                    }
                  });
                }),
                Expanded(
                  child: Entry(
                    // Places are kept in English, so they are still found after a change of language.
                    placeName(stop.title),
                    (v) => setState(() => stop.title = v),
                    hint: 'Name',
                    label: 'Stop',
                    style: Txt.title3,
                    boxed: false,
                  ),
                ),
                Tap(
                  tip: isOpen ? 'Fold' : 'Open',
                  onTap: () => setState(() => open.remove(stop) || open.add(stop)),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        if (!isOpen)
                          Text('${stop.items.length + stop.tasks.length}', style: Txt.headline.on(look.secondary)),
                        Icon(isOpen ? Sym.up : Sym.down, size: 16, color: look.secondary),
                      ],
                    ),
                  ),
                ),
                handle(stop, placeName(stop.title), stop),
              ],
            ),
            if (isOpen) ...content(stop),
          ],
        ),
      ),
    );
  }

  List<Widget> content(DraftStop stop) {
    final look = Look.of(context), hasNote = stop.note.isNotEmpty || noted.contains(stop);
    return [
      TileGrid(
        min: 62,
        spacing: 10,
        children: [
          for (final item in stop.items) tile(item, stop),
          Tap(
            tip: 'Add Pokémon',
            radius: 14,
            onTap: () => addPokemon(stop),
            child: CustomPaint(
              painter: _Dashed(look.ink.withValues(alpha: .4)),
              child: SizedBox(height: 74, child: Icon(Sym.add)),
            ),
          ),
        ],
      ),
      for (final task in stop.tasks)
        Row(
          key: ObjectKey(task),
          spacing: 10,
          children: [
            minusButton('Remove Task', () => setState(() => stop.tasks.remove(task))),
            Expanded(
              child: Entry(
                task.text,
                (v) => setState(() => task.text = v),
                hint: 'Task',
                label: 'Task',
                style: Txt.headline,
                lines: 4,
                boxed: false,
                autofocus: typing == task,
              ),
            ),
          ],
        ),
      if (hasNote)
        Entry(
          stop.note,
          (v) => setState(() {
            stop.note = v;
            noted.add(stop);
          }),
          hint: 'Note',
          label: 'Note',
          style: Txt.subheadline,
          lines: 8,
          boxed: false,
          autofocus: typing == stop,
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          smallButton('Task', Sym.checklist, () {
            setState(() {
              final task = DraftTask();
              stop.tasks.add(task);
              typing = task;
            });
          }),
          if (!hasNote)
            smallButton('Note', Sym.text, () {
              setState(() {
                noted.add(stop);
                typing = stop;
              });
            }),
        ],
      ),
    ];
  }

  Widget tile(DraftItem item, DraftStop stop) {
    final look = Look.of(context), id = item.value.pokemon;
    final rate = spots?.where((s) => s.place == stop.title && s.pokemon == id).firstOrNull?.rate;
    final detail = item.value.isHelper
        ? 'Helper'
        : rate == null
        ? _actionName(item.value.action)
        : rateText(rate);
    final box = Tap(
      radius: 14,
      onTap: () async {
        await openForm<void>(context, PlanItemPage(item.value, draft.games));
        if (mounted) setState(() {});
      },
      child: Semantics(
        label: Pokedex.shared.name(id),
        child: Container(
          height: 78,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: look.box(.1), borderRadius: BorderRadius.circular(14)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SpriteView(id: id, shiny: false, size: 50),
              fitText(detail, Txt.caption2.bold.on(look.secondary)),
            ],
          ),
        ),
      ),
    );
    return target(
      (d) {
        if (d is DraftItem) draft.moveItem(d, item);
        if (d is DraftStop) draft.moveStop(d, stop);
      },
      Stack(
        key: ObjectKey(item),
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: drag(item, SpriteView(id: id, shiny: false, size: 50), box, hold: !onWindows),
          ),
          const SizedBox(height: 78),
          Positioned(
            left: -8,
            top: -8,
            child: minusButton('Remove ${Pokedex.shared.name(id)}', () => setState(() => stop.items.remove(item))),
          ),
        ],
      ),
    );
  }

  Future<void> addStop(DraftStep step) async {
    final taken = draft.pokemon;
    final left = spots == null
        ? null
        : [
            for (final s in spots!)
              if (!taken.contains(s.pokemon)) s,
          ];
    final place = await openForm<String>(context, _StopPicker(draft.game, left));
    if (place == null || !mounted) return;
    setState(() {
      final stop = DraftStop(place);
      for (final s in left ?? <PlanSpot>[]) {
        if (s.place == place && place.isNotEmpty) stop.items.add(_item(s));
      }
      step.stops.add(stop);
      open.add(stop);
    });
  }

  static DraftItem _item(PlanSpot s) => DraftItem(PlanItem(pokemon: s.pokemon, action: s.action));

  Future<void> addPokemon(DraftStop stop) async {
    final here = [
      for (final s in spots ?? <PlanSpot>[])
        if (s.place == stop.title) s,
    ];
    if (here.isEmpty) {
      final id = await pickPokemon(context);
      if (id != null && mounted) setState(() => stop.items.add(DraftItem(PlanItem(pokemon: id, action: 'catch'))));
      return;
    }
    await openForm<void>(context, _PokemonForStop(stop, here));
    if (mounted) setState(() {});
  }
}

class _Dashed extends CustomPainter {
  const _Dashed(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(1), const Radius.circular(14)));
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color;
}

/// A place for a new stop, or one with a name of its own.
class _StopPicker extends StatelessWidget {
  const _StopPicker(this.game, this.spots);
  final Game? game;
  final List<PlanSpot>? spots;
  @override
  Widget build(BuildContext context) => OpenForm(
    title: 'Add Stop',
    types: game == null ? const ['normal'] : typesOf(game!.table['mascot']),
    children: [
      wideButton('Own Stop', Sym.edit, () => Navigator.pop(context, '')),
      PlanPlaceRows(spots: spots ?? const [], tap: (p) => Navigator.pop(context, p)),
    ],
  );
}

/// What you're missing at the stop, and every other Pokémon.
class _PokemonForStop extends StatefulWidget {
  const _PokemonForStop(this.stop, this.spots);
  final DraftStop stop;
  final List<PlanSpot> spots;
  @override
  State<_PokemonForStop> createState() => _PokemonForStopState();
}

class _PokemonForStopState extends State<_PokemonForStop> {
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), stop = widget.stop;
    return OpenForm(
      title: 'Add Pokémon',
      types: typesOf(widget.spots.first.pokemon),
      button: 'Done',
      icon: Sym.check,
      onButton: () => Navigator.pop(context),
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Opacity(opacity: .75, child: Text(placeName(stop.title), style: Txt.headline)),
          const OpenTitle('Add Pokémon'),
        ],
      ),
      children: [
        TileGrid(
          min: 76,
          columns: MediaQuery.sizeOf(context).width < 600 ? 4 : null,
          children: [
            for (final s in widget.spots)
              Builder(
                builder: (_) {
                  final on = stop.items.any((i) => i.value.pokemon == s.pokemon);
                  return Semantics(
                    selected: on,
                    child: Tap(
                      radius: 14,
                      onTap: () => setState(() {
                        on
                            ? stop.items.removeWhere((i) => i.value.pokemon == s.pokemon)
                            : stop.items.add(_EditorState._item(s));
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: look.box(on ? .2 : .07),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: on ? look.mark : Colors.transparent, width: 2),
                        ),
                        child: Column(
                          children: [
                            SpriteView(id: s.pokemon, shiny: false, size: 56),
                            fitText(Pokedex.shared.name(s.pokemon), Txt.caption.semibold),
                            fitText(
                              s.rate == null ? _actionName(s.action) : rateText(s.rate!),
                              Txt.caption2.bold.on(look.secondary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 14),
        OpenFact(
          'All Pokémon',
          '',
          onTap: () async {
            final id = await pickPokemon(context);
            if (id != null && mounted) {
              setState(() => stop.items.add(DraftItem(PlanItem(pokemon: id, action: 'catch'))));
            }
          },
        ),
      ],
    );
  }
}

/// How and where one Pokémon of a plan is caught.
class PlanItemPage extends StatefulWidget {
  const PlanItemPage(this.item, this.games, {super.key});
  final PlanItem item;
  final List<Game> games;
  @override
  State<PlanItemPage> createState() => _PlanItemState();
}

class _PlanItemState extends State<PlanItemPage> {
  static const known = ['catch', 'breed', 'evolve', 'trade', 'gift', 'fossil', 'legendary', 'transfer'];
  @override
  Widget build(BuildContext context) {
    final item = widget.item, games = widget.games, look = Look.of(context);
    final name = Pokedex.shared.name(item.pokemon), action = item.action?.toLowerCase() ?? 'catch';
    final game = switch (item.target) {
      PlanGameTarget() => games.firstOrNull,
      GameTarget(:final game) => game,
      UnknownTarget() => null,
    };
    Widget row(Widget title, bool on, VoidCallback choose) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        selected: on,
        child: Tap(
          radius: 14,
          onTap: () => setState(choose),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: look.box(on ? .14 : .05), borderRadius: BorderRadius.circular(14)),
            child: Row(
              spacing: 12,
              children: [
                Icon(on ? Sym.checkCircle : Sym.circle, color: on ? look.gold : look.secondary),
                Expanded(
                  child: DefaultTextStyle.merge(style: Txt.headline, child: title),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return OpenForm(
      title: name,
      types: typesOf(item.pokemon),
      button: 'Done',
      icon: Sym.check,
      onButton: () => Navigator.pop(context),
      top: Row(
        children: [
          Expanded(child: OpenTitle(name)),
          SpriteView(id: item.pokemon, shiny: false, size: 110),
        ],
      ),
      children: [
        OpenChoice<String>(
          // One an AI made up stays to choose.
          options: [
            for (final a in {...known, action}) (a, _actionName(a), null),
          ],
          shown: action,
          wraps: true,
          choose: (a) => setState(() => item.action = a),
        ),
        const DexHeading('Game'),
        for (final g in games) row(gameText(g), g == game, () => item.game = g == games.first ? null : g.english),
        row(const Text('Other game'), game == null, () => item.game = 'other'),
        switchRow('Helper', item.isHelper, (v) => setState(() => item.role = v ? 'helper' : null)),
        const DexHeading('Note'),
        Entry(item.note ?? '', (v) => item.note = v.isEmpty ? null : v, hint: '–', label: 'Note', lines: 8),
      ],
    );
  }
}
