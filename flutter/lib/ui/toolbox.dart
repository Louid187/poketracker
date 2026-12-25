part of 'features.dart';

// The Dex's tools (ToolsView.swift) and the version exclusives (ExclusivesView.swift).

IconData toolIcon(DexTool t) => switch (t) {
  DexTool.effectiveness => Icons.grid_on,
  DexTool.natures => Icons.eco,
  DexTool.abilities => Icons.auto_awesome,
  DexTool.ivs => Icons.bar_chart,
  DexTool.training => Icons.fitness_center,
  DexTool.teams => Icons.groups,
  DexTool.exclusives => Icons.vertical_split,
  DexTool.catchChance => Icons.catching_pokemon,
  DexTool.safari => Icons.travel_explore,
  DexTool.eggs => Icons.egg,
  DexTool.odds => Icons.calculate,
  DexTool.sandwich => Icons.restaurant,
  DexTool.donuts => Icons.donut_large,
  DexTool.events => Icons.card_giftcard,
};

Future<void> openTool(BuildContext c, DexTool t) async {
  final ask = [DexTool.ivs, DexTool.catchChance, DexTool.eggs].contains(t);
  final id = ask ? await pickPokemon(c) : 25;
  if (id == null || !c.mounted) return;
  final g = AppScope.of(c).lastGame;
  await openPage<void>(c, switch (t) {
    DexTool.effectiveness => effectiveness(),
    DexTool.natures => naturePage(),
    DexTool.abilities => abilityPage(),
    DexTool.ivs => ivPage(id, g),
    DexTool.training => trainingPage(),
    DexTool.teams => const TeamsPage(),
    DexTool.exclusives => const ExclusivesPage(),
    DexTool.catchChance => catchPage(id, g),
    DexTool.safari => const SafariPage(),
    DexTool.eggs => _helper('Egg Helper', id),
    DexTool.odds => Calculator(),
    DexTool.sandwich => _helper('Sandwich Helper', id),
    DexTool.donuts => donutPage(),
    DexTool.events => eventsPage(),
  }, mark: 'tool${t.name}');
}

Widget _helper(String name, int id) => AppPage(
  appBar: PageBar(title: Text(name == 'Sandwich Helper' ? 'Sandwich' : name)),
  body: Builder(
    builder: (c) {
      final tiles = helpers(c, id).whereType<ExpansionTile>().where((w) => (w.title as Text).data == name);
      return ListView(
        children: [
          if (tiles.isEmpty) const ListTile(title: Text('Not available')) else for (final w in tiles) ...w.children,
        ],
      );
    },
  ),
);

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});

  String? detail(AppStore s, DexTool t, int running) {
    switch (t) {
      case DexTool.exclusives:
        // Of the versions the page opens with.
        final pair = VersionPair.start(s.lastGame);
        if (pair == null) return null;
        final owned = {for (final r in s.records) r.currentPokemonID};
        final n = {for (final g in pair.games) ...exclusivesOf(g)}.difference(owned).length;
        return n > 0 ? '$n missing' : null;
      case DexTool.teams:
        final n = s.data.teams.length;
        return n == 0
            ? null
            : n == 1
            ? '1 team'
            : '$n teams';
      case DexTool.events:
        return running > 0 ? '$running running now' : null;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context), tiles = s.local('toolTiles') == '1';
    final running = runningEvents(s), dismissed = s.local('dismissEvents').split(',');
    final event = running
        .where(
          (v) =>
              !dismissed.contains(v['id']) &&
              !s.records.any(
                (r) => v['event'] != null
                    ? r.extra['event'] == v['event']
                    : r.pokemonID == v['pokemon'] && v['games'].contains(r.gameRaw),
              ),
        )
        .firstOrNull;
    final ink = look.colored ? Colors.white : look.accent;
    Widget row(DexTool t) => Marked(
      'tool${t.name}',
      radius: 12,
      child: Tap(
        radius: 12,
        onTap: () => openTool(context, t),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          child: Row(
            spacing: 14,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: look.tile(t.type), borderRadius: BorderRadius.circular(11)),
                child: Icon(toolIcon(t), size: 20, color: ink),
              ),
              Expanded(
                child: Text(t.title, style: Txt.headline, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              if (detail(s, t, running.length) case final String d)
                Text(d, style: Txt.subheadline.semibold.on(look.secondary)),
              const OpenArrow(),
            ],
          ),
        ),
      ),
    );
    Widget tile(DexTool t) => Tap(
      radius: 16,
      onTap: () => openTool(context, t),
      child: TypeTile(
        types: [t.type],
        child: SizedBox(
          height: 104,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 8,
              children: [
                Icon(toolIcon(t), size: 30, color: ink),
                SizedBox(
                  height: 38,
                  child: Center(
                    child: Text(t.title, textAlign: TextAlign.center, maxLines: 2, style: Txt.subheadline.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return OpenPage(
      title: 'Tools',
      types: const ['psychic'],
      topRoom: 10,
      top: Row(
        children: [
          const Expanded(child: OpenTitle('Tools')),
          TilesButton(tiles, (v) => s.setLocal('toolTiles', v ? '1' : '')),
        ],
      ),
      children: [
        const SizedBox(height: 14),
        if (event != null) ToolEvent(event),
        for (final g in DexTool.groups.entries) ...[
          DexHeading(g.key),
          if (tiles)
            TileGrid(min: 100, children: [for (final t in g.value) tile(t)])
          else
            for (final t in g.value) row(t),
        ],
      ],
    );
  }
}

/// The running event on its Pokémon's colors.
class ToolEvent extends StatelessWidget {
  const ToolEvent(this.event, {super.key});
  final Data event;
  @override
  Widget build(BuildContext context) {
    final int? id = event['pokemon'];
    return Tap(
      radius: 18,
      onTap: () => openPage<void>(context, runningPage(event)),
      child: TypeTile(
        radius: 18,
        types: id == null ? const ['ice'] : typesOf(id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Opacity(opacity: .8, child: Text('Event', style: Txt.caption.bold)),
                    Text(event['title'], maxLines: 2, overflow: TextOverflow.ellipsis, style: Txt.title2),
                    Opacity(
                      opacity: .85,
                      child: Text('Until ${event['end'].substring(0, 10)}', style: Txt.subheadline.bold),
                    ),
                  ],
                ),
              ),
              SizedBox.square(
                dimension: 88,
                child: id == null
                    ? const Icon(Icons.card_giftcard, size: 44)
                    : SpriteView(id: id, shiny: event['shiny'] == true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What only one of two versions has, side by side.
class ExclusivesPage extends StatefulWidget {
  const ExclusivesPage({super.key});
  @override
  State<ExclusivesPage> createState() => _ExclusivesState();
}

class _ExclusivesState extends State<ExclusivesPage> {
  VersionPair? chosen;

  /// Only this version, after a tap on it.
  Game? only;
  bool all = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), pair = chosen ?? VersionPair.start(s.lastGame);
    if (pair == null) return const AppPage(appBar: PageBar(title: Text('Version Exclusives')));
    final owned = {for (final r in s.records) r.currentPokemonID};
    bool open(List<int> line) => all || !line.every(owned.contains);
    // The colors of both box-art Pokémon, two different ones.
    final both = [for (final g in pair.games) typesOf(g.table['mascot'])];
    final types = [both[0][0], both[1].firstWhere((t) => t != both[0][0], orElse: () => both[1][0])];
    final List<List<List<int>?>> rows;
    if (only != null) {
      final lines = VersionPair.linesOf(only!).where(open).toList();
      rows = [
        for (int i = 0; i < lines.length; i += 2) [lines[i], lines.elementAtOrNull(i + 1)],
      ];
    } else {
      // A row stays until both sides are complete, so counterparts keep facing each other.
      rows = [
        for (final r in VersionPair.rows(VersionPair.linesOf(pair.left), VersionPair.linesOf(pair.right)))
          if ([?r.left, ?r.right].any(open)) [r.left, r.right],
      ];
    }
    Widget side(Game g, bool mirrored) {
      final missing = exclusivesOf(g).where((id) => !owned.contains(id)).length;
      return Expanded(
        child: Semantics(
          selected: only == g,
          child: Tap(
            radius: 16,
            label: '${g.displayName}, $missing missing',
            onTap: () => setState(() => only = only == g ? null : g),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: only == null || only == g ? 1 : .4,
              child: Column(
                children: [
                  Transform.flip(
                    flipX: mirrored,
                    child: SpriteView(id: g.table['mascot'], shiny: false, size: 118),
                  ),
                  FittedBox(child: Text(g.displayName, style: Txt.title3.heavy)),
                  Text('$missing', style: Txt.huge(50)),
                  Opacity(opacity: .8, child: Text('Missing', style: Txt.subheadline.bold)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return OpenPage(
      title: 'Version Exclusives',
      types: types,
      topRoom: 20,
      top: Column(
        spacing: 8,
        children: [
          OpenChip(
            items: () => [
              for (final p in VersionPair.all.reversed)
                Item(
                  p.name,
                  null,
                  () => setState(() {
                    chosen = p;
                    only = null;
                  }),
                  on: p.left == pair.left,
                  child: gameNames2(p.games),
                ),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Flexible(child: gameNames2(pair.games)),
                Icon(Sym.down, size: 13),
              ],
            ),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [side(pair.left, false), side(pair.right, true)]),
        ],
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
            child: OpenSegments<bool>(
              options: const [(false, 'Missing'), (true, 'All')],
              shown: all,
              choose: (v) => setState(() => all = v),
            ),
          ),
        ),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 60,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  Icon(Sym.checkCircle, color: systemGreen),
                  Text('All Caught', style: Txt.headline.on(systemGreen)),
                ],
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (c, i) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    for (final line in rows[i])
                      Expanded(
                        child: line == null ? const SizedBox() : ExclusiveTile(line, owned: owned, third: pair.third),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// An evolution line; each of its Pokémon opens its page.
class ExclusiveTile extends StatelessWidget {
  const ExclusiveTile(this.line, {super.key, required this.owned, this.third});
  final List<int> line;
  final Set<int> owned;
  final Game? third;
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: line.every(owned.contains) ? .5 : 1,
    child: TypeTile(
      types: typesOf(line.last),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          spacing: 2,
          children: [
            Row(
              children: [
                for (final id in line)
                  Expanded(
                    child: Tap(
                      label: '${Pokedex.shared.name(id)}, ${owned.contains(id) ? 'caught' : 'missing'}',
                      onTap: () => openPage<void>(context, PokemonPage(id)),
                      child: SizedBox(
                        height: 62,
                        child: Stack(
                          alignment: Alignment.topRight,
                          children: [
                            Center(child: SpriteView(id: id, shiny: false, size: 62)),
                            if (owned.contains(id)) const CaughtCheck(),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(
              height: 22,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(Pokedex.shared.name(line.last), style: Txt.subheadline.bold),
              ),
            ),
            if (third != null)
              Opacity(
                opacity: line.any((id) => availability[third!.raw]?.contains(id) == true) ? .85 : 0,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Also in ${third!.displayName}', style: Txt.caption),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// White, with a black check.
class CaughtCheck extends StatelessWidget {
  const CaughtCheck({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    child: Icon(Sym.check, size: 11, color: Colors.black),
  );
}

/// One ability and who has it.
class AbilityDetail extends StatelessWidget {
  const AbilityDetail(this.id, {super.key});
  final int id;
  @override
  Widget build(BuildContext context) {
    final Map a = facts['abilities']['$id'];
    final who = [
      for (final e in Pokedex.shared.entries)
        if (facts['pokemon']['${e.id}']?['a']?.containsValue(id) == true) e.id,
    ];
    return OpenPage(
      title: a['n'],
      types: const ['psychic'],
      children: [
        const SizedBox(height: 14),
        GameText('ability', '$id', a['d'] ?? '', style: Txt.body),
        DexHeading('Pokémon', count: who.length),
        MonTiles(who),
      ],
    );
  }
}

/// A text of the games: English is in the app, other languages come from PokeAPI and stay on the device.
class GameText extends StatelessWidget {
  const GameText(this.kind, this.id, this.english, {super.key, this.style});
  final String kind, id, english;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final folder = AppScope.of(context).folder;
    if (language.isEmpty) return english.isEmpty ? const SizedBox.shrink() : Text(english, style: style);
    return FutureBuilder(
      key: ValueKey('$language$kind$id'),
      future: GameTexts.text(folder, kind, int.parse(id)),
      builder: (_, s) => Text(s.data ?? english, style: style),
    );
  }
}

/// Pokémon on their types' colors, four in a row on a phone.
class MonTiles extends StatelessWidget {
  const MonTiles(this.ids, {super.key, this.open});
  final List<int> ids;
  final void Function(int id)? open;
  @override
  Widget build(BuildContext context) {
    final owned = {for (final r in AppScope.of(context).records) r.currentPokemonID};
    return TileGrid(
      min: 78,
      children: [
        for (final id in ids)
          Tap(
            radius: 14,
            onTap: () => open == null ? openPage<void>(context, PokemonPage(id)) : open!(id),
            onMenu: (at) => quickMenu(context, at, battleForms[id]?['of'] ?? id),
            child: TypeTile(
              radius: 14,
              types: Pokedex.shared.entry(id)?.types ?? List<String>.from(battleForms[id]?['types'] ?? ['normal']),
              child: Stack(
                alignment: Alignment.topRight,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      children: [
                        AspectRatio(aspectRatio: 1, child: SpriteView(id: id, shiny: false)),
                        SizedBox(
                          height: 17,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(slotLabel(id), style: Txt.caption.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (owned.contains(id)) const Padding(padding: EdgeInsets.all(5), child: CaughtCheck()),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
