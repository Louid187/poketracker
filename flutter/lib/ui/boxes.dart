part of 'features.dart';

// The Collection and the save files (CollectionView.swift, CollectionTiles.swift, SaveFileView.swift, BoxView.swift):
// a grid in foldable parts, a list, or boxes of 30.

String boxMode(AppStore s) => s.local('boxMode').isEmpty ? 'All' : s.local('boxMode');
Widget modePicker(AppStore s) => OpenSegments<String>(
  options: const [('All', 'All'), ('Shiny', 'Shiny'), ('Normal', 'Normal')],
  shown: boxMode(s),
  onColors: true,
  choose: (v) => s.setLocal('boxMode', v),
);

/// The Pokémon of a route plan whose place the Collection shows, from the plan beside it.
final shownPlace = ValueNotifier<({int id, String? profile})?>(null);

const regionNames = ['', 'Kanto', 'Johto', 'Hoenn', 'Sinnoh', 'Unova', 'Kalos', 'Alola', 'Galar · Hisui', 'Paldea'];
const regionFaces = [
  <int>[],
  [1, 4, 7],
  [152, 155, 158],
  [252, 255, 258],
  [387, 390, 393],
  [495, 498, 501],
  [650, 653, 656],
  [722, 725, 728],
  [810, 813, 816],
  [906, 909, 912],
];

/// How a Pokémon stands: `lit` in its colors, the others dark.
class DexState {
  const DexState({
    this.caught = false,
    this.shiny = false,
    this.waiting = false,
    this.evolves = false,
    this.marked = false,
    this.registered = false,
  });
  final bool caught, shiny, waiting, evolves, marked, registered;
  bool get lit => caught || waiting || marked;
}

List<String> typesOf(int id) => Pokedex.shared.entry(sourceID(id))?.types ?? const ['normal'];

/// The orange arrow of a catch that still has to evolve.
class EvolveMark extends StatelessWidget {
  const EvolveMark({super.key, this.size = 16});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(shape: BoxShape.circle, color: systemOrange),
    child: Icon(Icons.arrow_upward_rounded, size: size * .8, color: Colors.black),
  );
}

/// The golden border of a place that holds a shiny.
class _Gold extends CustomPainter {
  const _Gold(this.radius);
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r.deflate(1.25), Radius.circular(radius - 1.25)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffffe073), Color(0xffd9991a)],
        ).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_Gold old) => old.radius != radius;
}

/// One place of the grid or a box.
class CollectionTile extends StatelessWidget {
  const CollectionTile(
    this.id,
    this.state, {
    super.key,
    this.label,
    this.radius = 14,
    this.corner,
    this.badge,
    this.target = false,
  });
  final int id;
  final DexState state;

  /// The number at the bottom; none in boxes.
  final String? label;
  final double radius;
  final Widget? corner, badge;
  final bool target;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), gold = AppScope.of(context).local('gold') != 'off';
    final number = label != null;
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        foregroundPainter: state.shiny && state.caught && !state.marked && gold ? _Gold(radius) : null,
        child: TypeTile(
          types: typesOf(id),
          radius: radius,
          lit: state.lit,
          border: target
              ? const BorderSide(color: systemYellow, width: 4)
              : state.marked
              ? BorderSide(color: look.mark, width: 2)
              : state.waiting
              ? const BorderSide(color: systemOrange, width: 2)
              : null,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Padding(
                  padding: number ? const EdgeInsets.fromLTRB(5, 4, 5, 14) : const EdgeInsets.all(3),
                  child: Opacity(
                    opacity: state.lit
                        ? 1
                        : state.registered
                        ? .75
                        : .4,
                    child: SpriteView(id: id, shiny: state.shiny),
                  ),
                ),
              ),
              if (number)
                Positioned(
                  bottom: 2,
                  left: 2,
                  right: 2,
                  child: Text(
                    label!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: Txt.caption2.bold.on(look.ink.withValues(alpha: state.lit ? .95 : .5)),
                  ),
                ),
              if (badge != null) Positioned(top: 3, left: 3, right: 3, child: badge!),
              if (state.marked)
                Positioned(top: 2, right: 2, child: Icon(Icons.check_circle, size: 17, color: look.mark))
              else if (state.evolves)
                const Positioned(top: 4, right: 4, child: EvolveMark(size: 14))
              else if (corner != null)
                Positioned(top: 4, right: 4, child: corner!),
            ],
          ),
        ),
      ),
    );
  }
}

/// A Pokémon as a card of the list, with a round button at its right.
class CollectionCard extends StatelessWidget {
  const CollectionCard(
    this.id,
    this.state, {
    super.key,
    required this.detail,
    required this.records,
    required this.add,
    this.selected,
  });
  final int id;
  final DexState state;
  final String detail;
  final List<CaughtRecord> records;
  final VoidCallback? add;

  /// While choosing Pokémon to edit.
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), first = records.firstOrNull;
    final gender = first == null ? null : effectiveGender(first);
    final round = selected != null
        ? Icon(selected! ? Icons.check_circle : Sym.circle, size: 24, color: look.ink)
        : Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: look.dim(.45)),
            child: Icon(
              records.isEmpty
                  ? Sym.add
                  : state.shiny
                  ? Icons.auto_awesome
                  : Sym.check,
              size: 17,
              color: records.isNotEmpty && state.shiny ? systemYellow : look.ink,
            ),
          );
    return CustomPaint(
      foregroundPainter: state.shiny && state.caught ? const _Gold(16) : null,
      child: TypeTile(
        types: typesOf(id),
        lit: state.lit,
        border: state.waiting ? const BorderSide(color: systemOrange, width: 2) : null,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            spacing: 12,
            children: [
              Opacity(
                opacity: state.lit ? 1 : .5,
                child: SizedBox(
                  width: 56,
                  height: 52,
                  child: SpriteView(id: id, shiny: state.shiny),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(slotLabel(id), style: Txt.title3, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        if (first?.extra['ball'] != null)
                          SizedBox.square(dimension: 20, child: FittedBox(child: ballImage(first!.extra['ball']))),
                        if (gender == 'female') const Text('♀'),
                        if (gender == 'male') const Text('♂'),
                      ],
                    ),
                    Text(
                      detail,
                      style: Txt.subheadline.on(look.ink.withValues(alpha: .85)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (state.evolves || state.waiting) const EvolveMark(size: 20),
              if (selected == null && add != null)
                Tap(radius: 20, tip: 'Add ${slotLabel(id)}', label: 'Add ${slotLabel(id)}', onTap: add, child: round)
              else
                round,
            ],
          ),
        ),
      ),
    );
  }
}

/// A foldable part's name with its progress.
class RegionHeader extends StatelessWidget {
  const RegionHeader(this.name, this.faces, this.have, this.total, {super.key, required this.open, this.gold = false});
  final String name;
  final List<int> faces;
  final int have, total;
  final bool open, gold;
  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      SizedBox(
        width: faces.isEmpty ? 0 : 44.0 + 34 * (faces.length - 1),
        height: 40,
        child: Stack(
          children: [
            for (final (i, id) in faces.indexed)
              Positioned(
                left: 34.0 * i,
                width: 44,
                height: 40,
                child: SpriteView(id: id, shiny: false),
              ),
          ],
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 5,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(name, style: Txt.title3, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Text('$have / $total', style: Txt.headline),
              ],
            ),
            OpenBar(have / math.max(total, 1), color: gold ? Look.of(context).gold : systemGreen, height: 6),
          ],
        ),
      ),
      OpenArrow(open: open),
    ],
  );
}

/// What a page around the places gets to know.
class PlacesState {
  const PlacesState(
    this.items,
    this.owned,
    this.total,
    this.shinies,
    this.toEvolve,
    this.marked,
    this.bottom, {
    this.picking = false,
  });

  /// Pokémon are being picked for a team.
  final bool picking;
  final List<Widget> items;
  final int owned, total, shinies, toEvolve;

  /// How many are marked while filling boxes, null = not filling.
  final int? marked;
  final Widget? bottom;
}

class Boxes extends StatefulWidget {
  const Boxes({
    super.key,
    this.profile,
    this.query = '',
    this.layout = 'boxes',
    this.focus,
    this.selected,
    this.select,
    this.page,
  });

  /// Shows only the box of this Pokémon, outlined.
  final int? focus;
  final Data? profile;
  final String query;

  /// grid, list or boxes.
  final String layout;

  /// The Pokémon chosen for Edit in the list, null = not choosing.
  final Set<int>? selected;
  final ValueChanged<int>? select;

  /// The page around the places; null = just a list.
  final Widget Function(BuildContext, PlacesState)? page;
  @override
  State<Boxes> createState() => _Boxes();
}

class _Part {
  _Part(this.key, this.name, this.faces, this.items);
  final String key, name;
  final List<int> faces;

  /// Pokémon and number.
  final List<(int, int)> items;
}

class _Boxes extends State<Boxes> {
  int page = 0;
  bool jumped = false;
  final marked = <int>{};
  bool filling = false;
  Game? game;
  DateTime? date;

  /// Up to six for a new team.
  final pick = TeamPick();
  String get place => widget.profile?['id'] ?? '';

  @override
  void initState() {
    super.initState();
    pickingTeam.addListener(picked);
    askFill.addListener(asked);
    WidgetsBinding.instance.addPostFrameCallback((_) => asked());
  }

  @override
  void dispose() {
    pickingTeam.removeListener(picked);
    askFill.removeListener(asked);
    if (pick.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        pickingTeam.value = null;
        tabBarHidden.value = false;
      });
    }
    super.dispose();
  }

  void picked() {
    final on = pickingTeam.value == place && widget.focus == null && widget.page != null;
    if (on == pick.active) return;
    setState(() => on ? pick.active = true : pick.stop());
    if (!onWindows) tabBarHidden.value = on;
  }

  void asked() {
    if (!mounted || !askFill.value || place != '' || widget.focus != null || widget.page == null) return;
    if (widget.layout != 'boxes') return;
    askFill.value = false;
    startFill(AppScope.of(context).lastGame);
  }

  void startFill(Game start) {
    setState(() {
      filling = true;
      date = null;
      game = start;
    });
    if (!onWindows) tabBarHidden.value = true;
  }

  void stop() => setState(() {
    marked.clear();
    filling = false;
    tabBarHidden.value = false;
  });

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), p = widget.profile, d = Pokedex.shared, look = Look.of(context);
    final focused = widget.focus != null;
    final picking = pick.active, mode = focused ? 'All' : boxMode(s), shinyOnly = mode == 'Shiny';
    final saveGame = Game.fromRaw(p?['game']), gen = saveGame?.generation ?? 99;
    final filter = focused
        ? CollectionFilter()
        : p != null
        ? saveFilter(s)
        : s.filter(shinyOnly ? CollectionMode.shiny : CollectionMode.normal);
    final progress = p == null ? null : Progress(p, s.records, only: mode);
    int key(int id) => p == null ? id : id ~/ slotStep * slotStep + dex(sourceID(id));

    final owned = <int, List<CaughtRecord>>{}, coming = <int, List<CaughtRecord>>{};
    for (final r in s.records) {
      if (mode != 'All' && r.isShiny != shinyOnly) continue;
      if (p != null && (r.extra['profileID'] != p['id'] || r.currentlyInRaw != null)) continue;
      if (r.targetID != null) (coming[r.targetID!] ??= []).add(r);
      if (p == null && !filter.matchesRecord(r)) continue;
      final slot = recordSlot(r, s, gen);
      (owned[slot ~/ slotStep * slotStep + (p == null ? r.currentPokemonID : dex(r.currentPokemonID))] ??= []).add(r);
    }
    for (final list in owned.values) {
      list.sort((a, b) => b.date.compareTo(a.date));
    }

    // Every place, in parts.
    final forms = own(s, 'Forms'), genders = own(s, 'Genders'), after = own(s, 'After the Main Dex');
    final apart = p == null && s.local('ownForms') == '1', byGen = p == null && s.local('splitGen') == '1';
    final tail = <(int, int)>[];
    final parts = <_Part>[];
    void put(String key, String name, List<int> faces, Iterable<(int, int)> items) {
      final all = <(int, int)>[];
      for (final (id, no) in items) {
        all.add((id, no));
        if (!forms && !genders) continue;
        final e = d.entry(id);
        if (e == null) continue;
        for (final x in extras(e, forms: forms, genders: genders, gen: gen)) {
          (after ? tail : all).add((x.id, no));
        }
      }
      if (all.isNotEmpty) parts.add(_Part(key, name, faces, all));
    }

    bool possible(int id) => !shinyOnly || !neverShiny(sourceID(id)) || owned.containsKey(key(id));
    if (p == null) {
      final base = d.entries.where((e) => possible(e.id));
      final grid = widget.layout == 'grid';
      final own = grid || apart ? base.where((e) => e.id == e.dex) : base;
      if (grid || byGen) {
        for (int g = 1; g <= 9; g++) {
          put('$g', grid ? regionNames[g] : 'Gen $g', regionFaces[g], [
            for (final e in own)
              if ((d.entry(e.dex)?.generation ?? e.generation) == g) (e.id, e.dex),
          ]);
        }
      } else {
        put('dex', '', const [], [for (final e in own) (e.id, e.dex)]);
      }
      if (grid || apart) {
        put(
          'forms',
          'Forms',
          const [10100, 10104, 10161],
          [
            for (final e in base)
              if (e.id != e.dex) (e.id, e.dex),
          ],
        );
      }
    } else {
      final sections = sectionsFor(p), placed = <int>{};
      for (final section in sections) {
        final items = [
          for (final (i, n) in List<int>.from(section['species']).indexed)
            if (inProfile(p, n) &&
                !(goalOf(p) == 'charm' && mythical.contains(n)) &&
                (!shinyOnly || !neverShiny(n) || owned.containsKey(n)) &&
                placed.add(n))
              ((section['forms']?['$n'] ?? n) as int, i + 1),
        ];
        List<int> faces(List<(int, int)> v) => [for (final (id, _) in v.take(3)) id];
        if (goalOf(p) == 'national') {
          for (int g = 1; g <= 9; g++) {
            put('region$g', regionNames[g], regionFaces[g], items.where((v) => d.entry(v.$2)?.generation == g));
          }
        } else if (sections.length > 1 || widget.layout == 'boxes') {
          put(section['id'] ?? section['name'], section['name'], faces(items), items);
        } else {
          for (int i = 0; i < items.length; i += 50) {
            final part = items.skip(i).take(50).toList();
            String no(int n) => '$n'.padLeft(3, '0');
            put('$i', '${no(part.first.$2)} – ${no(part.last.$2)}', faces(part), part);
          }
        }
      }
    }
    if (tail.isNotEmpty) parts.add(_Part('slots', 'Forms', [for (final (id, _) in tail.take(3)) id], tail));

    // What the search and the filter show.
    final searching = widget.query.trim().isNotEmpty;
    final found = searching ? d.search(widget.query).map((e) => e.id).toSet() : null;
    final missingOnly = p != null && !focused && s.local('profileMissingOnly') == '1';
    bool has(int id) => owned.containsKey(key(id)) || progress?.registered.contains(key(id)) == true;
    bool visible(int id) {
      final n = key(id), e = d.entry(sourceID(id));
      if (e == null || missingOnly && has(id)) return false;
      if (found != null && !found.contains(sourceID(id)) && !(p != null && found.contains(e.dex))) return false;
      if (filter.isEmpty) return true;
      return p == null
          ? filter.matchesEntry(e) && filter.entries([e], {e.id: ?owned[n]}).isNotEmpty
          : filter.matchesProfile(e, owned[n] ?? const [], registered: progress!.registered.contains(n));
    }

    DexState state(int id) {
      final n = key(id), here = owned[n] ?? const <CaughtRecord>[], caught = here.isNotEmpty;
      final later = caught ? const <CaughtRecord>[] : coming[id] ?? const [];
      final on = picking ? pick.places.contains(id) : marked.contains(id);
      return DexState(
        caught: caught,
        shiny: on && !picking ? shinyOnly : (caught ? here : later).any((r) => r.isShiny),
        waiting: later.isNotEmpty,
        evolves: here.any((r) => r.waiting),
        marked: on,
        registered: !caught && progress?.registered.contains(n) == true,
      );
    }

    bool taken(int id) => owned[key(id)]?.any((r) => r.isShiny == shinyOnly) == true;
    void open(int id) => openPage<void>(
      context,
      PokemonPage(
        id,
        game: saveGame,
        profile: p,
        initialShiny: shinyOnly || mode == 'All' && state(id).shiny && state(id).caught,
      ),
      mark: 'p$id',
    );
    Widget tile((int, int) item, {bool number = false}) {
      final (id, no) = item;
      final now = state(id), missing = !now.lit && !now.registered;
      final outside = missing && saveGame != null && !inGame(sourceID(id), saveGame);
      final other = outside ? exclusive(saveGame, dex(sourceID(id))) : null;
      Widget? corner;
      if (now.registered) {
        corner = Icon(Sym.book, size: 13, color: Colors.cyanAccent);
      } else if (outside && other == null) {
        corner = Icon(Icons.block, size: 13, color: look.ink.withValues(alpha: .6));
      } else if (p != null && missing && mythical.contains(dex(sourceID(id)))) {
        corner = const Icon(Icons.auto_awesome, size: 12, color: Colors.purpleAccent);
      }
      final shut = filling && taken(id);
      return Marked(
        'p$id',
        radius: 16,
        child: Tap(
          radius: number ? 14 : 10,
          tip: onWindows ? slotLabel(id) : null,
          label: slotLabel(id),
          onTap: shut
              ? null
              : picking
              ? () => setState(() => pick.toggle(id))
              : filling
              ? () => setState(() => marked.add(id) || marked.remove(id))
              : () => open(id),
          onMenu: filling || picking
              ? null
              : (at) => quickMenu(context, at, id, game: saveGame, profile: p, catches: owned[key(id)] ?? const []),
          child: CollectionTile(
            id,
            now,
            label: number ? (p == null ? '#${'$no'.padLeft(4, '0')}' : '$no'.padLeft(3, '0')) : null,
            radius: number ? 14 : 10,
            corner: corner,
            badge: other == null
                ? null
                : Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8)),
                      child: FittedBox(
                        child: gameText(counterparts(saveGame!).firstWhere((g) => g.displayName == other)),
                      ),
                    ),
                  ),
            target: focused && key(widget.focus!) == key(id),
          ),
        ),
      );
    }

    final items = <Widget>[];
    Widget empty() => OpenEmpty('No Pokémon', Sym.filter);
    if (!focused && widget.layout == 'grid') {
      final shown = [for (final part in parts) (part, part.items.where((v) => visible(v.$1)).toList())]
        ..removeWhere((v) => v.$2.isEmpty);
      final few = shown.fold(0, (n, v) => n + v.$2.length) <= 150;
      final all = searching || shown.length == 1 || (!filter.isEmpty || missingOnly) && few;
      // Only the parts that aren't as they start: the first is open, the others are folded.
      final store = p == null ? 'collectionParts' : 'profileParts';
      final turned = s.local(store).split(',').toSet()..remove('');
      if (shown.isEmpty) items.add(empty());
      for (final (i, (part, list)) in shown.indexed) {
        final id = p == null ? part.key : '${p['id'].substring(0, 8)}.${goalOf(p)}.${part.key}';
        final isOpen = all || (i == 0) != turned.contains(id);
        items.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OpenCard(
              child: Column(
                spacing: 10,
                children: [
                  Tap(
                    onTap: all
                        ? null
                        : () {
                            if (!turned.remove(id)) turned.add(id);
                            s.setLocal(store, turned.join(','));
                          },
                    child: RegionHeader(
                      part.name,
                      part.faces,
                      part.items.where((v) => has(v.$1)).length,
                      part.items.length,
                      open: isOpen,
                      gold: shinyOnly,
                    ),
                  ),
                  if (isOpen) _grid([for (final v in list) tile(v, number: true)]),
                ],
              ),
            ),
          ),
        );
      }
    } else if (!focused && widget.layout == 'list') {
      for (final part in parts) {
        for (final (id, no) in part.items.where((v) => visible(v.$1))) {
          final now = state(id), here = owned[key(id)] ?? const <CaughtRecord>[];
          final from = coming[id]?.firstOrNull, first = here.firstOrNull;
          final choosing = widget.selected != null;
          final chosen = widget.selected?.contains(id);
          items.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Marked(
                'p$id',
                radius: 18,
                child: Tap(
                  radius: 16,
                  onTap: choosing
                      ? () => widget.select!(id)
                      : picking
                      ? () => setState(() => pick.toggle(id))
                      : () => open(id),
                  onMenu: choosing || picking
                      ? null
                      : (at) => quickMenu(context, at, id, game: saveGame, profile: p, catches: here),
                  child: CollectionCard(
                    id,
                    now,
                    selected: picking ? pick.places.contains(id) : chosen,
                    records: here,
                    detail: [
                      '#$no',
                      if (now.waiting && from != null)
                        'from ${d.name(from.currentPokemonID)}'
                      else if (first != null) ...[
                        first.currentlyInRaw == null
                            ? first.game.displayName
                            : '${first.game.displayName} → ${first.location.displayName}',
                        if (here.length > 1) '×${here.length}',
                      ],
                    ].join(' · '),
                    add: picking
                        ? () => setState(() => pick.toggle(id))
                        : here.isNotEmpty
                        ? () => open(id)
                        : () => openPage<void>(
                            context,
                            AddPokemonScreen(
                              pokemonID: sourceID(id),
                              initialDetails: pickSlot(id),
                              isShiny: shinyOnly,
                              initialGame: saveGame,
                              profile: p,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          );
        }
      }
      if (items.isEmpty) items.add(empty());
    } else {
      final boxes = <(int, String, List<(int, int)>)>[];
      for (final part in parts) {
        for (int i = 0; i < part.items.length; i += 30) {
          final places = part.items.skip(i).take(30).toList();
          final first = '#${places.first.$2}', last = '#${places.last.$2}';
          boxes.add((
            boxes.length + 1,
            [if (part.name.isNotEmpty) part.name, first == last ? first : '$first – $last'].join('  '),
            places,
          ));
        }
      }
      if (searching) boxes.removeWhere((b) => !b.$3.any((v) => visible(v.$1)));
      if (!jumped && focused) {
        jumped = true;
        page = boxes.indexWhere((b) => b.$3.any((e) => key(e.$1) == key(widget.focus!)));
      }
      page = page.clamp(0, math.max(0, boxes.length - 1));
      final single = s.local('oneBox') != 'off' || focused;
      Widget box((int, String, List<(int, int)>) b) {
        final (number, range, places) = b;
        final have = places.where((v) => has(v.$1)).length;
        final free = [
          for (final (id, _) in places)
            if (!has(id) && !mythical.contains(dex(sourceID(id))) && visible(id)) id,
        ];
        final full = free.isNotEmpty && free.every(marked.contains);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OpenCard(
            radius: 20,
            child: Column(
              spacing: 10,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: 8,
                  children: [
                    Text('Box $number', style: Txt.title2),
                    Expanded(
                      child: Text(
                        range,
                        style: Txt.subheadline.on(look.secondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (have == places.length)
                      Icon(Icons.verified, size: 17, color: shinyOnly ? look.gold : systemGreen),
                    Text('$have / ${places.length}', style: Txt.headline),
                  ],
                ),
                _grid([
                  for (final v in places) Opacity(opacity: focused || visible(v.$1) ? 1 : .2, child: tile(v)),
                ], columns: 6),
                if (filling)
                  _wide(
                    look,
                    full ? 'Clear Box' : 'Mark Box',
                    full ? Sym.close : Sym.checkCircle,
                    free.isEmpty ? null : () => setState(() => full ? marked.removeAll(free) : marked.addAll(free)),
                  ),
              ],
            ),
          ),
        );
      }

      if (boxes.isEmpty) {
        items.add(empty());
      } else {
        if (!focused && !filling && !picking) {
          items.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(child: _wide(look, 'Fill Boxes', Sym.edit, () => startFill(saveGame ?? s.lastGame))),
                  if (!single)
                    Expanded(
                      child: MenuTap(
                        radius: 14,
                        items: () => [
                          for (final (i, b) in boxes.indexed)
                            Item('Box ${b.$1}  ${b.$2}', null, () {
                              page = i;
                              s.setLocal('oneBox', '1');
                            }),
                        ],
                        child: _wide(look, 'Go to Box', Sym.boxes, null, plain: true),
                      ),
                    ),
                ],
              ),
            ),
          );
        }
        if (single) {
          items.add(
            GestureDetector(
              onHorizontalDragEnd: focused
                  ? null
                  : (v) => setState(
                      () => page = (page + ((v.primaryVelocity ?? 0) < 0 ? 1 : -1)).clamp(0, boxes.length - 1),
                    ),
              child: Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: box(boxes[page])),
              ),
            ),
          );
          if (!focused && boxes.length > 1) {
            items.add(
              TileGrid(
                min: 64,
                spacing: 6,
                children: [
                  for (final (i, b) in boxes.indexed)
                    Tap(
                      radius: 12,
                      tip: b.$2,
                      label: 'Box ${b.$1}',
                      onTap: () => setState(() => page = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                        decoration: BoxDecoration(
                          color: i == page ? look.chosen : look.box(.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          spacing: 5,
                          children: [
                            Text('${b.$1}', style: Txt.subheadline.bold.on(i == page ? look.onChosen : look.primary)),
                            OpenBar(
                              b.$3.where((v) => has(v.$1)).length / b.$3.length,
                              color: i == page
                                  ? look.onChosen
                                  : shinyOnly
                                  ? look.gold
                                  : systemGreen,
                              height: 4,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          }
        } else {
          items.addAll(boxes.map(box));
        }
      }
    }

    final every = parts.expand((v) => v.items).map((v) => v.$1).where((id) => id < slotStep).toList();
    final result = PlacesState(
      items,
      every.where((id) => owned.containsKey(key(id))).length,
      every.length,
      every.where((id) => owned[key(id)]?.any((r) => r.isShiny) == true).length,
      coming.entries.where((e) => !owned.containsKey(key(e.key))).length,
      filling ? marked.length : null,
      filling
          ? _bar(context, s, look, shinyOnly)
          : picking
          ? TeamPickBar(
              TeamPick.members(pick.places, sourceID, (id) {
                final here = owned[key(id)];
                if (here != null) return here;
                // Shiny or normal, whichever there is; the shown kind first.
                return [
                  for (final r in s.records)
                    if (p == null
                        ? key(recordSlot(r, s, gen)) == key(id)
                        : r.extra['profileID'] == p['id'] &&
                              r.currentlyInRaw == null &&
                              key(recordSlot(r, s, gen)) == key(id))
                      r,
                ];
              }),
              profile: p?['id'],
              remove: (i) => setState(() => pick.toggle(pick.places[i])),
              stop: () => pickingTeam.value = null,
            )
          : null,
      picking: picking,
    );
    return widget.page?.call(context, result) ??
        ListView(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), children: items);
  }

  Widget _grid(List<Widget> tiles, {int? columns}) => LayoutBuilder(
    builder: (_, size) {
      final n = columns ?? math.max(5, ((size.maxWidth + 6) / 78).floor());
      return GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        crossAxisCount: n,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        children: tiles,
      );
    },
  );

  Widget _wide(Look look, String title, IconData icon, VoidCallback? run, {bool plain = false}) {
    final box = Container(
      height: onWindows ? 38 : 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: look.box(.1), borderRadius: BorderRadius.circular(14)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Icon(icon, size: 16),
          Text(title, style: Txt.subheadline.semibold),
        ],
      ),
    );
    return plain
        ? box
        : Opacity(
            opacity: run == null ? .4 : 1,
            child: Tap(radius: 14, onTap: run, child: box),
          );
  }

  /// Game, date and the button that adds the marked Pokémon.
  Widget _bar(BuildContext context, AppStore s, Look look, bool shiny) {
    final p = widget.profile;
    return Material(
      color: Color.alphaBlend(look.primary.withValues(alpha: .06), look.page),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Row(
                spacing: 8,
                children: [
                  if (p == null)
                    Expanded(
                      child: DropBox<Game>(
                        value: game,
                        items: [
                          for (final (_, games) in Game.byGeneration)
                            for (final g in games) DropdownMenuItem(value: g, child: gameText(g)),
                        ],
                        onChanged: (v) => setState(() => game = v),
                      ),
                    ),
                  Expanded(
                    child: _wide(look, date == null ? 'No Date' : Format.date(date!), Sym.calendar, () async {
                      final v = await showDatePicker(
                        context: context,
                        initialDate: date ?? DateTime.now(),
                        firstDate: DateTime(1996),
                        lastDate: DateTime.now(),
                      );
                      if (v != null && mounted) setState(() => date = v);
                    }),
                  ),
                  if (date != null) RoundIcon(Sym.close, tip: 'No Date', onTap: () => setState(() => date = null)),
                ],
              ),
              Row(
                spacing: 8,
                children: [
                  RoundIcon(
                    Sym.close,
                    tip: 'Cancel',
                    onTap: () async {
                      if (marked.isEmpty ||
                          await confirm(context, 'Discard ${marked.length} marked Pokémon?', ['Discard']) != null) {
                        stop();
                      }
                    },
                  ),
                  Expanded(
                    child: OpenButton(
                      'Add ${marked.length} ${shiny ? 'Shiny ' : ''}Pokémon',
                      Sym.check,
                      marked.isEmpty ? null : () => fill(s, shiny),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void fill(AppStore s, bool shiny) {
    final p = widget.profile, before = s.records.length;
    for (final id in marked) {
      s.records.add(
        CaughtRecord(
          pokemonID: sourceID(id),
          isShiny: shiny,
          foundByChance: shiny,
          gameRaw: game!.raw,
          date: date ?? DateTime.now(),
          dateUnknown: date == null,
          extra: {...pickSlot(id), if (p != null) 'profileID': p['id']},
        ),
      );
    }
    if (p == null) s.lastGame = game!;
    final batch = s.records.skip(before).toList();
    s.save();
    added(context, () {
      s.records.removeWhere(batch.contains);
      s.save();
    });
    stop();
  }
}

/// Search, filter and view, between the colors and the places.
class PlacesControls extends StatelessWidget {
  const PlacesControls({
    super.key,
    required this.query,
    required this.search,
    required this.active,
    required this.filter,
    required this.layout,
    required this.choose,
    this.select,
    this.boxOptions = false,
  });
  final String query, layout;
  final ValueChanged<String> search, choose;
  final int active;
  final VoidCallback filter;
  final VoidCallback? select;

  /// The box options of the whole collection.
  final bool boxOptions;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    Item option(String title, String key, {bool normally = false}) {
      final on = normally ? s.local(key) != 'off' : s.local(key) == '1';
      return Item(title, null, () => s.setLocal(key, on ? 'off' : '1'), on: on);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 10),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: OpenSearch(hint: 'Name or number', text: query, change: search),
          ),
          RoundIcon(Sym.filter, tip: active > 0 ? 'Filter ($active)' : 'Filter', on: active > 0, onTap: filter),
          RoundIcon(
            layout == 'list'
                ? Sym.list
                : layout == 'boxes'
                ? Sym.boxes
                : Sym.grid,
            tip: 'View',
            items: () => [
              for (final (k, name, icon) in [
                ('grid', 'Grid', Sym.grid),
                ('list', 'List', Sym.list),
                ('boxes', 'Boxes', Sym.boxes),
              ])
                Item(name, icon, () => choose(k), on: layout == k),
              const Item.line(),
              if (select != null) Item('Select', Sym.checkCircle, select),
              Item('Own Slots', Sym.layers, () => slotOptions(context)),
              if (layout == 'boxes') ...[
                const Item.line(),
                option('One Box at a Time', 'oneBox', normally: true),
                if (boxOptions) ...[
                  option('New Box per Generation', 'splitGen'),
                  option('Forms in Own Boxes', 'ownForms'),
                ],
              ],
              option('Golden Border', 'gold', normally: true),
            ],
          ),
        ],
      ),
    );
  }
}

/// The chip that shows only the catches waiting to evolve.
Widget evolveChip(int n, bool on, VoidCallback tap) => OpenChip(
  onTap: tap,
  child: Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [const EvolveMark(), Text('$n to Evolve'), if (on) Icon(Sym.close, size: 12)],
  ),
);

/// The top while filling boxes.
Widget fillTop(int count) => Padding(
  padding: const EdgeInsets.only(bottom: 34),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Opacity(opacity: .75, child: Text('Fill Boxes', style: Txt.headline)),
      OpenTitle('$count Marked'),
    ],
  ),
);
