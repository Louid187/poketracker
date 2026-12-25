part of 'features.dart';

bool atStop(String title, String loc, String area) {
  String plain(String s) => s.toLowerCase().replaceAll('–', '-').replaceAll('—', '-').trim();
  final text = plain(title), place = plain(loc).replaceFirst('sea route', 'route');
  final number = RegExp(r'^route (\d+)$').firstMatch(place);
  if (number != null) {
    final goal = int.parse(number[1]!);
    for (final list in RegExp(r'routes? (\d+(?: ?(?:-|/|,|&|and) ?(?:routes? )?\d+)*)').allMatches(text)) {
      for (final part in list[1]!.split(RegExp(r'/|,|&|and'))) {
        final nums = RegExp(r'\d+').allMatches(part).map((m) => int.parse(m[0]!)).toList();
        if (nums.isNotEmpty && goal >= nums.first && goal <= nums.last) return true;
      }
    }
    return false;
  }
  return text.contains(place) ||
      area.isNotEmpty && (plain(area) == text || plain(area).replaceFirst('safari zone ', '') == text);
}

List<Data> placeDetails(Data file, Data loc, Data area, Data table, int id) {
  final model = TableData(file, table), out = <Data>[], seen = <String>{};
  for (final e in table['entries']) {
    if (e['p'] != id) continue;
    final choices = <String, String>{for (final c in e['c'] ?? []) file['conditions'][c]['group']: c};
    final conditions = [
      for (final c in choices.values)
        if (file['conditions'][c]['default'] != true ||
            [
              'Time',
              'Weather',
              'Stars',
              'Honey Tree',
              'Coins',
              'Trade',
              'Item',
              'Trash Can',
              'Friend Safari',
            ].contains(file['conditions'][c]['group']))
          file['conditions'][c]['name'],
    ].join(', ');
    if (!seen.add(conditions)) continue;
    final r = model.rows(choices).where((v) => v['id'] == id).firstOrNull;
    if (r == null) continue;
    final method = file['methods'][table['method']]['name'];
    final detail = [
      method,
      if (r['min'] > 0) levels(r),
      if (r['rate'] > 0) Format.percent(r['rate'] / 100),
      if (conditions != '') conditions,
    ].join(' · ');
    out.add({
      'name': [placeName(loc['name']), area['name']].where((v) => v != '').join(' · '),
      'area': area['name'],
      'loc': loc,
      'info': detail,
      'score': r['rate'] > 0
          ? r['rate']
          : model.random
          ? -1
          : 101,
    });
  }
  return out..sort((a, b) => (b['score'] as num).compareTo(a['score']));
}

List<Data> planPlaces(Data file, int id, String title) {
  final list = [for (final (loc, area, t) in matches(file, id)) ...placeDetails(file, loc, area, t, id)]
    ..sort((a, b) => (b['score'] as num).compareTo(a['score']));
  final here = list.where((v) => atStop(title, v['loc']['name'], v['area'])).take(4).toList();
  return here.isEmpty ? list.take(1).toList() : here;
}

class PlanHints extends StatefulWidget {
  PlanHints(this.game, this.id, this.stop, {super.key});
  final Game game;
  final int id;
  final String stop;
  @override
  State<PlanHints> createState() => _HintsState();
}

class _HintsState extends State<PlanHints> {
  late Future<void> future;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future = encounters(context).download(widget.game);
  }

  @override
  Widget build(BuildContext context) {
    final files = encounters(context);
    return FutureBuilder(
      future: future,
      builder: (c, s) {
        final data = files.read(widget.game);
        if (data == null) {
          return s.hasError
              ? TextButton(
                  onPressed: () => setState(() => future = files.download(widget.game)),
                  child: Text('Retry places'),
                )
              : LinearProgressIndicator();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final v in planPlaces(data, widget.id, widget.stop))
              InkWell(
                onTap: () => openPage(c, LocationPage([widget.game], v['loc']['name'], area: v['area'])),
                child: Text("${v['name']} · ${v['info']}", style: Theme.of(c).textTheme.bodySmall),
              ),
          ],
        );
      },
    );
  }
}

class MissingPage extends StatefulWidget {
  MissingPage(this.profile, {super.key});
  final Data profile;
  @override
  State<MissingPage> createState() => _Missing();
}

class _Missing extends State<MissingPage> {
  String tab = 'Places';
  bool byPokemon = false;
  late final game = Game.fromRaw(widget.profile['game'])!;
  late Future<void> request;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    request = encounters(context).download(game);
  }

  @override
  Widget build(BuildContext c) {
    final s = AppScope.of(c),
        p = s.data.profiles.where((v) => v['id'] == widget.profile['id']).firstOrNull ?? widget.profile;
    final progress = Progress(p, s.records, only: boxMode(s));
    final waiting = s.records
        .where(
          (r) =>
              r.extra['profileID'] == p['id'] &&
              r.targetID != null &&
              progress.total.contains(dex(r.targetID!)) &&
              (boxMode(s) == 'All' || r.isShiny == (boxMode(s) == 'Shiny')),
        )
        .toList();
    final missing = progress.total.difference(progress.owned).difference(progress.registered)
      ..removeAll(waiting.map((r) => dex(r.targetID!)));
    final owned = s.records
        .where(
          (r) =>
              r.extra['profileID'] == p['id'] &&
              r.currentlyInRaw == null &&
              (boxMode(s) == 'All' || r.isShiny == (boxMode(s) == 'Shiny')),
        )
        .toList();
    final ways = <(int, int, String, int)>[];
    for (final rule in evolutions) {
      if (!missing.contains(rule['to']) || rule['games']?.contains(game.raw) == false) continue;
      for (final int id in rule['from']) {
        final n = owned
            .where(
              (r) =>
                  r.currentPokemonID == id &&
                  (rule['gender'] == null ||
                      effectiveGender(r) == null ||
                      effectiveGender(r)!.startsWith(rule['gender'])),
            )
            .length;
        if (n > 0) ways.add((rule['to'], id, rule['how'], n));
      }
    }
    ways.sort((a, b) => b.$4.compareTo(a.$4));
    final files = encounters(c);
    return AppPage(
      appBar: PageBar(
        title: Text("What's Missing"),
        types: typesOf(game.table['mascot']),
        actions: [
          IconButton(
            tooltip: 'By Pokémon',
            icon: Icon(byPokemon ? Sym.place : Sym.list),
            onPressed: () => setState(() {
              byPokemon = !byPokemon;
              tab = 'Places';
            }),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Segments<String>(
              segments: [
                for (final t in ['Places', 'Evolve', 'Other', if (boxMode(s) == 'Shiny') 'Hunts'])
                  ButtonSegment(value: t, label: Text(t)),
              ],
              showSelectedIcon: false,
              selected: {tab},
              onSelectionChanged: (v) => setState(() => tab = v.first),
            ),
          ),
          Expanded(
            child: tab == 'Hunts'
                ? FutureBuilder(
                    future: request,
                    builder: (ctx, snap) => snap.connectionState == ConnectionState.done
                        ? shinyMissing(c, p, missing)
                        : Center(child: CircularProgressIndicator()),
                  )
                : tab == 'Evolve'
                ? ListView(
                    children: [
                      for (final r in waiting)
                        ListTile(
                          leading: Icon(Icons.arrow_circle_up, color: Colors.orange),
                          title: Text(Pokedex.shared.name(r.targetID!)),
                          subtitle: Text(r.displayName),
                          onTap: () => openPage(c, PokemonPage(r.targetID!, profile: p)),
                        ),
                      if (waiting.isEmpty && ways.isEmpty) ListTile(title: Text('Nothing to evolve')),
                      for (final (id, from, how, count) in ways)
                        missingLink(c, p, id, "${Pokedex.shared.name(from)} × $count · $how"),
                    ],
                  )
                : FutureBuilder(
                    future: request,
                    builder: (ctx, snap) {
                      final data = files.read(game);
                      if (data == null) {
                        return snap.hasError
                            ? TextButton(
                                onPressed: () => setState(() => request = files.download(game)),
                                child: Text('Retry'),
                              )
                            : Center(child: CircularProgressIndicator());
                      }
                      final best = <int, String>{};
                      final once = <int, String>{}, regular = <int>{}, rows = <Widget>[];
                      for (final Data loc in data['locations']) {
                        final entries = <(int, Data, Data)>[];
                        for (final Data area in loc['areas']) {
                          for (final Data table in area['tables']) {
                            for (final int id in {for (final e in table['entries']) e['p'] as int}) {
                              final n = dex(id);
                              if ([
                                'static',
                                'gift',
                                'gift-egg',
                                'npc-trade',
                                'devon-scope',
                                'roaming-grass',
                                'roaming-water',
                                'snag',
                                'snag-rematch',
                                'pokeflute',
                                'squirt-bottle',
                                'wailmer-pail',
                              ].contains(table['method'])) {
                                once[n] ??= "${placeName(loc['name'])} · ${data['methods'][table['method']]['name']}";
                              } else {
                                regular.add(n);
                                best[n] ??= loc['name'];
                              }
                              if (missing.contains(n)) entries.add((id, area, table));
                            }
                          }
                        }
                        if (tab == 'Places' && entries.isNotEmpty) {
                          rows.add(
                            ExpansionTile(
                              title: Text(placeName(loc['name'])),
                              subtitle: Text('${entries.map((e) => e.$1).toSet().length} missing'),
                              children: [
                                Builder(
                                  builder: (_) => Column(
                                    children: [
                                      for (final (id, a, t) in entries)
                                        for (final v in placeDetails(data, loc, a, t, id))
                                          missingLink(c, p, id, "${v['area']} ${v['info']}"),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                      }
                      if (byPokemon && tab == 'Places') {
                        return ListView(
                          children: [
                            for (final n in missing)
                              missingLink(
                                c,
                                p,
                                n,
                                best[n] ??
                                    once[n] ??
                                    stepText(ways.where((w) => w.$1 == n).firstOrNull?.$3 ?? '').nullIfEmpty ??
                                    exclusive(game, n) ??
                                    'Other',
                              ),
                          ],
                        );
                      }
                      if (tab == 'Other') {
                        final groups = <String, List<Widget>>{};
                        for (final n in missing) {
                          if (regular.contains(n)) continue;
                          String label, detail = '';
                          if (once.containsKey(n)) {
                            label = 'One per Save';
                            detail = once[n]!;
                          } else if (ways.any((w) => w.$1 == n)) {
                            continue;
                          } else if (!inGame(n, game)) {
                            final other = exclusive(game, n);
                            label = other == null ? 'Not Available' : 'Trade';
                            detail = other ?? '';
                          } else if (Pokedex.shared.entry(n)?.from case final int parent) {
                            label = 'Evolve';
                            final how = evolutions
                                .where((v) => v['to'] == n && v['games']?.contains(game.raw) != false)
                                .firstOrNull?['how'];
                            detail = "${Pokedex.shared.name(parent)} · ${how == null ? '' : stepText(how)}";
                          } else {
                            label = 'Eggs';
                            final from = Pokedex.shared
                                .evolutions(n)
                                .where((e) => regular.contains(e.dex) || once.containsKey(e.dex))
                                .firstOrNull;
                            detail = from?.displayName ?? '';
                          }
                          (groups[label] ??= []).add(missingLink(c, p, n, detail));
                        }
                        for (final e in groups.entries) {
                          rows.add(ExpansionTile(title: Text('${e.key} · ${e.value.length}'), children: e.value));
                        }
                      }
                      return ListView(children: rows.isEmpty ? [ListTile(title: Text('Nothing missing here'))] : rows);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
