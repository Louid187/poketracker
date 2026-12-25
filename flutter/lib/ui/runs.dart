part of 'features.dart';

// Nuzlockes and Soul Links of a save file (RunView.swift, RunForms.swift).

const runResults = {'caught': 'Caught', 'missed': 'Missed', 'none': 'None'};
const _lossNames = {'trainer': 'Trainer', 'wild': 'Wild', 'other': 'Other'};

/// How a Pokémon of a run looks now: from its catch, or as it was met.
class RunMon {
  RunMon(RunMap e, List<CaughtRecord> records) {
    final r = records.where((r) => r.id == e['record']).firstOrNull;
    id = r?.currentPokemonID ?? e['pokemon'];
    name = r != null && r.nickname.isNotEmpty
        ? r.nickname
        : id == null
        ? '?'
        : Pokedex.shared.name(id!);
    level = r?.extra['level'];
    shiny = r?.isShiny ?? false;
  }
  RunMon.side(RunMap? s) {
    id = s?['pokemon'];
    final String nick = s?['nickname'] ?? '';
    name = nick.isNotEmpty
        ? nick
        : id == null
        ? ' '
        : Pokedex.shared.name(id!);
    level = s?['level'];
  }
  int? id, level;
  late String name;
  bool shiny = false;
  List<String> get types => id == null ? const [] : typesOf(id!);
}

Data? _profile(BuildContext c, String id) => AppScope.of(c).data.profiles.where((p) => p['id'] == id).firstOrNull;
List<CaughtRecord> _ownCatches(BuildContext c, String profile) => [
  for (final r in AppScope.of(c).records)
    if (r.extra['profileID'] == profile) r,
];
void _setRun(Data p, Object? saved) => saved == null ? p.remove('run') : p['run'] = saved;

/// Changes the run and offers Undo; `also` undoes what came with it.
void changeRun(
  BuildContext c,
  String profile,
  void Function(Run) edit, {
  String? title,
  Future<void> Function()? also,
}) {
  final s = AppScope.of(c), p = _profile(c, profile), run = p == null ? null : Run.of(p);
  if (p == null || run == null) return;
  final before = p['run'] == null ? null : jsonDecode(jsonEncode(p['run']));
  edit(run);
  Run.put(p, run);
  s.save();
  if (title != null) _offerRun(c, s, profile, before, title, also);
}

void _offerRun(
  BuildContext c,
  AppStore s,
  String profile,
  Object? before,
  String title, [
  Future<void> Function()? also,
]) => toast(
  c,
  title,
  action: 'Undo',
  run: () async {
    if (s.closed) return;
    await also?.call();
    final p = s.data.profiles.where((p) => p['id'] == profile).firstOrNull;
    if (p != null) _setRun(p, before);
    await s.save();
  },
);

Future<void> openEncounter(BuildContext c, String profile, {String? id, String? place}) async {
  final lost = await openForm<String>(c, EncounterForm(profile, id: id, place: place));
  if (lost != null && c.mounted) await openForm<void>(c, LostForm(profile, lost));
}

/// The run's first page: the team, the next place, and the ways to the rest.
class RunPage extends StatelessWidget {
  const RunPage(this.profile, {super.key});
  final String profile;

  @override
  Widget build(BuildContext context) {
    final p = _profile(context, profile), run = p == null ? null : Run.of(p);
    if (p == null || run == null) return const _NoRun();
    final records = _ownCatches(context, profile), team = run.inTeam, box = run.inBox, look = Look.of(context);
    final usual = typesOf(coverOf(p)), own = team.isEmpty ? const <String>[] : RunMon(team.first, records).types;
    final otherGame = Game.fromRaw(run.partner?['game']);
    final other = RunMon.side(team.firstOrNull?['partner']).types.firstOrNull;
    final types = run.isSoulLink
        ? [
            own.firstOrNull ?? usual.first,
            ?(other ?? (otherGame == null ? null : typesOf(otherGame.table['mascot']).firstOrNull)),
          ]
        : own.isEmpty
        ? usual
        : [own.first];
    final title = run.titleOf(profileTitle(p));
    List<Item> menu(RunMap e) {
      final isIn = run.team.contains(e['id']);
      return [
        if (isIn || team.length < Run.size)
          Item(
            isIn ? 'Move to Box' : 'Add to Team',
            isIn ? Sym.boxes : Icons.groups,
            () => changeRun(context, profile, (r) => r.setTeam(e['id'], !isIn)),
          ),
        Item('Edit', Sym.edit, () => openEncounter(context, profile, id: e['id'])),
        Item('Lost', Icons.heart_broken, () => openForm<void>(context, LostForm(profile, e['id']))),
      ];
    }

    Widget group(List<RunMap> list) => _RunGroup(
      run: run,
      encounters: list,
      records: records,
      menu: menu,
      open: (id) => openEncounter(context, profile, id: id),
    );
    return OpenPage(
      title: title,
      types: types,
      topRoom: 34,
      actions: [
        BarButton(
          'Run',
          Sym.more,
          null,
          items: () => [
            Item('Edit Run', Sym.filter, () => openForm<void>(context, RunSettings(profile))),
            if (team.isNotEmpty)
              Item(
                'Export Team',
                Sym.share,
                () => openForm<void>(
                  context,
                  ShowdownExport([
                    for (final e in team)
                      ?switch (records.where((r) => r.id == e['record']).firstOrNull) {
                        final r? => memberOf(r),
                        _ => e['pokemon'] == null ? null : newMember(e['pokemon']),
                      },
                  ], Game.fromRaw(p['game'])!),
                ),
              ),
            Item('Delete Run', Sym.delete, () async {
              final yes = await confirm(context, 'Delete this run? Its Pokémon stay in your collection.', [
                'Delete Run',
              ]);
              if (yes == null || !context.mounted) return;
              final s = AppScope.of(context), before = jsonDecode(jsonEncode(p['run']));
              Run.put(p, null);
              _offerRun(context, s, profile, before, '${run.name} deleted');
              Navigator.maybePop(context);
              s.save();
            }),
          ],
        ),
      ],
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          OpenTitle(title),
          if (run.isSoulLink)
            OpenChip(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(Sym.link, size: 16),
                  Flexible(child: Text(run.partnerName, overflow: TextOverflow.ellipsis)),
                  if (otherGame != null) Flexible(child: gameText(otherGame)),
                ],
              ),
            ),
          Row(
            spacing: 26,
            children: [
              countOver(run.alive.length, run.isSoulLink ? 'Pairs Alive' : 'Alive'),
              countOver(run.graveyard.length, run.isSoulLink ? 'Pairs Lost' : 'Lost'),
              if (!run.isSoulLink) countOver(run.places.length, 'Places'),
            ],
          ),
        ],
      ),
      children: [
        const SizedBox(height: 14),
        DexHeading(
          'Team',
          count: run.isSoulLink ? team.length : null,
          trailing: run.levelCap == null
              ? null
              : Text('Level Cap ${run.levelCap}', style: Txt.headline.on(look.secondary)),
        ),
        group(team),
        if (team.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('Nobody yet', style: Txt.body.on(look.secondary)),
          ),
        const SizedBox(height: 8),
        NextPlace(profile),
        const SizedBox(height: 8),
        blocks([
          _RunTile(
            'Places',
            '${run.places.length} done',
            Icons.map,
            'grass',
            () => openPage<void>(context, RunPlacesPage(profile), mark: 'runPlaces'),
            mark: 'runPlaces',
          ),
          _RunTile(
            'Graveyard',
            '${run.graveyard.length} lost',
            Icons.church,
            'ghost',
            () => openPage<void>(context, GraveyardPage(profile), mark: 'runGraveyard'),
            mark: 'runGraveyard',
          ),
          _RunTile(
            'Rules',
            '${run.rulesOn} on',
            Sym.checklist,
            'fighting',
            () => openForm<void>(context, RunSettings(profile)),
          ),
        ]),
        if (box.isNotEmpty) ...[DexHeading('Box', count: box.length), group(box)],
      ],
    );
  }
}

class _NoRun extends StatelessWidget {
  const _NoRun();
  @override
  Widget build(BuildContext context) =>
      const OpenPage(title: 'Run', types: ['normal'], children: [OpenEmpty('No Run', Icons.heart_broken)]);
}

/// The next route, or a place to choose.
class NextPlace extends StatefulWidget {
  const NextPlace(this.profile, {super.key});
  final String profile;
  @override
  State<NextPlace> createState() => _NextPlaceState();
}

class _NextPlaceState extends State<NextPlace> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final g = Game.fromRaw(_profile(context, widget.profile)?['game']);
      if (g == null || !encounterGames.contains(g)) return;
      try {
        await encounters(context).download(g);
      } catch (_) {}
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile(context, widget.profile), run = p == null ? null : Run.of(p);
    if (run == null) return const SizedBox();
    final place = run.nextPlace(placeNames(context, Game.fromRaw(p!['game']))), look = Look.of(context);
    return Tap(
      radius: 18,
      onTap: () => openEncounter(context, widget.profile, place: place),
      child: monFill(
        null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 70),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (place != null)
                      Opacity(opacity: .75, child: Text('Next Place', style: Txt.subheadline.semibold)),
                    fitText(
                      place != null
                          ? placeName(place)
                          : run.isSoulLink
                          ? 'New Pair'
                          : 'New Encounter',
                      Txt.title2,
                      to: Alignment.centerLeft,
                    ),
                  ],
                ),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: look.chosen, shape: BoxShape.circle),
                child: Icon(Sym.add, color: look.onChosen),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The names of a game's places, as far as they are downloaded.
List<String> placeNames(BuildContext c, Game? g) => [
  if (g != null && encounterGames.contains(g))
    for (final l in encounters(c).read(g)?['locations'] ?? []) l['name'],
];

/// A way to another page of the run.
class _RunTile extends StatelessWidget {
  const _RunTile(this.title, this.detail, this.icon, this.type, this.tap, {this.mark});
  final String title, detail, type;
  final IconData icon;
  final VoidCallback tap;
  final String? mark;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final tile = Tap(
      radius: 18,
      onTap: tap,
      child: TypeTile(
        types: [type],
        radius: 18,
        child: Container(
          constraints: const BoxConstraints(minHeight: 100),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 24, color: look.colored ? Colors.white : look.accent),
              const Spacer(),
              const SizedBox(height: 8),
              fitText(title, Txt.headline, to: Alignment.centerLeft),
              Opacity(opacity: .8, child: fitText(detail, Txt.subheadline, to: Alignment.centerLeft)),
            ],
          ),
        ),
      ),
    );
    return mark == null ? tile : Marked(mark!, radius: 18, child: tile);
  }
}

/// The living of a run: three tiles in a row, or pairs over the full width.
class _RunGroup extends StatelessWidget {
  const _RunGroup({
    required this.run,
    required this.encounters,
    required this.records,
    required this.menu,
    required this.open,
  });
  final Run run;
  final List<RunMap> encounters;
  final List<CaughtRecord> records;
  final List<Item> Function(RunMap) menu;
  final ValueChanged<String> open;

  /// Pairs whose first type another Pokémon of the team has too.
  Set<String> get clashes {
    final types = [
      for (final e in run.inTeam)
        (e['id'] as String, [?RunMon(e, records).types.firstOrNull, ?RunMon.side(e['partner']).types.firstOrNull]),
    ];
    final count = <String, int>{};
    for (final t in types.expand((v) => v.$2)) {
      count[t] = (count[t] ?? 0) + 1;
    }
    return {
      for (final v in types)
        if (v.$2.any((t) => count[t]! > 1)) v.$1,
    };
  }

  @override
  Widget build(BuildContext context) {
    Widget button(RunMap e, Widget child) =>
        Tap(radius: 18, onTap: () => open(e['id']), onMenu: (at) => openMenu(context, at, menu(e)), child: child);
    if (encounters.isEmpty) return const SizedBox();
    if (run.isSoulLink) {
      final clash = run.has('types') ? clashes : const <String>{};
      return Column(
        spacing: 8,
        children: [
          for (final e in encounters)
            button(
              e,
              PairCard(
                e['place'],
                RunMon(e, records),
                RunMon.side(e['partner']),
                cap: run.levelCap,
                clash: clash.contains(e['id']),
              ),
            ),
        ],
      );
    }
    return TileGrid(
      min: 110,
      columns: MediaQuery.sizeOf(context).width < 600 ? 3 : null,
      spacing: 8,
      children: [
        for (final e in encounters)
          button(
            e,
            Builder(
              builder: (_) {
                final mon = RunMon(e, records);
                return CustomPaint(
                  foregroundPainter: mon.shiny ? _Gold(18) : null,
                  child: monFill(
                    mon.id ?? 0,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        spacing: 1,
                        children: [
                          SpriteView(id: mon.id ?? 0, shiny: mon.shiny, size: 68),
                          fitText(mon.name, Txt.headline),
                          _LevelText(mon.level, run.levelCap),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// "Lv. 16", red above the cap.
class _LevelText extends StatelessWidget {
  const _LevelText(this.level, this.cap);
  final int? level, cap;
  @override
  Widget build(BuildContext context) {
    final over = level != null && cap != null && level! > cap!;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: over ? 6 : 0),
      decoration: BoxDecoration(color: over ? Colors.red : null, borderRadius: BorderRadius.circular(9)),
      child: Text(
        level == null ? ' ' : 'Lv. $level',
        semanticsLabel: over ? 'Lv. $level, above the level cap' : null,
        style: over ? Txt.caption.semibold.on(Colors.white) : Txt.caption.semibold,
      ),
    );
  }
}

/// Both halves of a pair on one card, each on its own color.
class PairCard extends StatelessWidget {
  const PairCard(this.place, this.own, this.other, {super.key, this.cap, this.clash = false});
  final String place;
  final RunMon own, other;
  final int? cap;
  final bool clash;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    Widget name(RunMon mon, bool left) => Expanded(
      child: Column(
        crossAxisAlignment: left ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          fitText(mon.name, Txt.headline, to: left ? Alignment.centerLeft : Alignment.centerRight),
          if (mon.level != null) _LevelText(mon.level, cap),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: CustomPaint(
        painter: _PairFill(
          look.tile(own.types.firstOrNull ?? 'normal'),
          !look.colored
              ? null
              : other.types.isEmpty
              ? const Color(0xff333333)
              : look.tile(other.types.first),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: look.ink),
          child: IconTheme.merge(
            data: IconThemeData(color: look.ink),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Opacity(opacity: .85, child: fitText(placeName(place), Txt.subheadline.semibold)),
                  Row(
                    spacing: 6,
                    children: [
                      SpriteView(id: own.id ?? 0, shiny: own.shiny, size: 52),
                      name(own, true),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(color: Color(0xb3000000), shape: BoxShape.circle),
                        child: Icon(
                          clash ? Icons.warning : Sym.link,
                          size: 16,
                          color: clash ? systemYellow : Colors.white,
                          semanticLabel: clash ? 'Shared type' : 'Linked with',
                        ),
                      ),
                      name(other, false),
                      if (other.id != null)
                        SpriteView(id: other.id!, shiny: false, size: 52)
                      else
                        SizedBox.square(
                          dimension: 52,
                          child: Center(
                            child: Opacity(opacity: .6, child: Text('?', style: Txt.title)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two types' colors, parted by a slanted line.
class _PairFill extends CustomPainter {
  const _PairFill(this.first, this.second);
  final Color first;
  final Color? second;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = first);
    if (second == null) return;
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()..addPolygon([Offset(w * .54, 0), Offset(w, 0), Offset(w, h), Offset(w * .46, h)], true),
      Paint()..color = second!,
    );
  }

  @override
  bool shouldRepaint(_PairFill old) => old.first != first || old.second != second;
}

/// Every place of the run on a line, the last one first.
class RunPlacesPage extends StatelessWidget {
  const RunPlacesPage(this.profile, {super.key});
  final String profile;
  @override
  Widget build(BuildContext context) {
    final p = _profile(context, profile), run = p == null ? null : Run.of(p);
    if (run == null) return const _NoRun();
    final records = _ownCatches(context, profile), look = Look.of(context);
    String detail(RunMap e) {
      if (e['lost'] != null) return Run.lossText(e['lost']);
      if (e['result'] != 'caught') return e['result'] == 'missed' ? 'Missed' : 'Nobody met';
      if (!run.isAlive(e)) return '${run.partnerName} missed';
      final level = RunMon(e, records).level;
      return level == null ? '' : 'Lv. $level';
    }

    return OpenPage(
      title: 'Places',
      types: const ['grass'],
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OpenTitle('Places'),
          bigCount('${run.places.length}', '${run.encounters.where((e) => e['result'] == 'caught').length} caught'),
        ],
      ),
      children: [
        const SizedBox(height: 14),
        NextPlace(profile),
        const SizedBox(height: 6),
        for (final e in run.encounters.reversed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                SizedBox(
                  width: 14,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(width: 3, color: look.track(.25)),
                      Container(
                        width: 13,
                        height: 13,
                        decoration: BoxDecoration(
                          color: run.isAlive(e) ? look.ink : Colors.grey,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Tap(
                      radius: 18,
                      onTap: () => openEncounter(context, profile, id: e['id']),
                      child: run.isSoulLink && run.isAlive(e)
                          ? PairCard(e['place'], RunMon(e, records), RunMon.side(e['partner']), cap: run.levelCap)
                          : _RunRow(run, e, RunMon(e, records), run.isAlive(e), detail(e)),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One encounter over the full width; grey when it is lost or was never caught.
class _RunRow extends StatelessWidget {
  const _RunRow(this.run, this.encounter, this.mon, this.alive, this.detail);
  final Run run;
  final RunMap encounter;
  final RunMon mon;
  final bool alive;
  final String detail;
  @override
  Widget build(BuildContext context) {
    final int? partner = run.isSoulLink ? (encounter['partner']?['pokemon']) : null;
    return monFill(
      mon.id ?? 0,
      lit: alive,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Opacity(opacity: .8, child: fitText(placeName(encounter['place']), Txt.subheadline.semibold)),
                  if (encounter['result'] != 'none')
                    fitText(
                      mon.name,
                      encounter['lost'] == null
                          ? Txt.title3
                          : Txt.title3.copyWith(decoration: TextDecoration.lineThrough),
                    ),
                  if (detail.isNotEmpty)
                    Opacity(
                      opacity: .85,
                      child: Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: Txt.subheadline),
                    ),
                ],
              ),
            ),
            greyed(
              !alive,
              Row(
                children: [
                  if (mon.id != null) SpriteView(id: mon.id!, shiny: mon.shiny, size: 58),
                  if (partner != null) SpriteView(id: partner, shiny: false, size: 58),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Everyone who was lost, the last one first.
class GraveyardPage extends StatelessWidget {
  const GraveyardPage(this.profile, {super.key});
  final String profile;
  @override
  Widget build(BuildContext context) {
    final p = _profile(context, profile), run = p == null ? null : Run.of(p);
    if (run == null) return const _NoRun();
    final records = _ownCatches(context, profile), lost = run.graveyard;
    return OpenPage(
      title: 'Graveyard',
      types: const ['ghost'],
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OpenTitle('Graveyard'),
          bigCount('${lost.length}', 'of ${run.encounters.where((e) => e['result'] == 'caught').length}'),
        ],
      ),
      children: [
        const SizedBox(height: 14),
        if (lost.isEmpty) const OpenEmpty('Nobody Lost', Icons.favorite),
        for (final e in lost)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Tap(
              radius: 18,
              onTap: () => openForm<void>(context, LostForm(profile, e['id'])),
              child: _RunRow(
                run,
                e,
                RunMon(e, records),
                false,
                [
                  Run.lossText(e['lost']),
                  if (e['lost']['place'] case final String place) placeName(place),
                  ?e['lost']['note'] as String?,
                ].join(' · '),
              ),
            ),
          ),
      ],
    );
  }
}

/// The first encounter at a place, or both halves of a pair. Adding and editing show the same fields.
class EncounterForm extends StatefulWidget {
  const EncounterForm(this.profile, {super.key, this.id, this.place});
  final String profile;

  /// null = a new one.
  final String? id, place;
  @override
  State<EncounterForm> createState() => _EncounterState();
}

class _EncounterState extends State<EncounterForm> {
  bool loaded = false, partner = false;
  String place = '', start = '';
  RunMap own = {'result': 'caught'}, other = {'result': 'caught'};
  String? gender, way;
  bool shiny = false, inTeam = true, existing = false, wasIn = true;

  String get now => jsonEncode([place, own, other, gender, shiny, inTeam, existing]);
  bool get ready => place.isNotEmpty && (own['result'] != 'caught' || own['pokemon'] != null);
  RunMap get side => partner ? other : own;
  Data get p => _profile(context, widget.profile)!;

  CaughtRecord? record(Run run) {
    final id = widget.id == null ? null : run.encounter(widget.id!)?['record'];
    return id == null ? null : AppScope.of(context).records.where((r) => r.id == id).firstOrNull;
  }

  void load(Run run) {
    loaded = true;
    final e = widget.id == null ? null : run.encounter(widget.id!);
    if (e != null) {
      final r = record(run);
      place = e['place'];
      own = {
        'result': e['result'],
        'pokemon': ?e['pokemon'],
        if (r != null && r.nickname.isNotEmpty) 'nickname': r.nickname,
        'level': ?r?.extra['level'],
      };
      other = e['partner'] == null ? {'result': 'caught'} : RunMap.from(e['partner']);
      gender = r?.extra['gender'];
      shiny = r?.isShiny ?? false;
      inTeam = run.team.contains(widget.id);
    } else {
      place = widget.place ?? '';
      inTeam = run.inTeam.length < Run.size;
    }
    wasIn = inTeam;
    start = now;
    WidgetsBinding.instance.addPostFrameCallback((_) => places(run));
  }

  Future<void> places(Run run) async {
    for (final g in [Game.fromRaw(p['game']), Game.fromRaw(run.partner?['game'])].nonNulls.toSet()) {
      if (!mounted || !encounterGames.contains(g)) continue;
      try {
        await encounters(context).download(g);
      } catch (_) {}
      if (mounted) setState(() {});
    }
  }

  /// A catch of this Pokémon that is in the save file already and not part of the run.
  CaughtRecord? mine(Run run) {
    if (widget.id != null || own['pokemon'] == null) return null;
    final used = {for (final e in run.encounters) e['record']};
    final list = [
      for (final r in _ownCatches(context, widget.profile))
        if (r.pokemonID == own['pokemon'] && r.currentlyIn == null && !used.contains(r.id)) r,
    ]..sort((a, b) => b.date.compareTo(a.date));
    return list.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile(context, widget.profile), run = profile == null ? null : Run.of(profile);
    if (run == null) return const _NoRun();
    if (!loaded) load(run);
    final isNew = widget.id == null, met = side['result'] != 'none';
    final mine = own['pokemon'] == null ? const ['flying'] : typesOf(own['pokemon']);
    return OpenForm(
      title: !isNew
          ? 'Edit'
          : run.isSoulLink
          ? 'New Pair'
          : 'New Encounter',
      types: run.isSoulLink
          ? [mine.first, if (other['pokemon'] == null) 'water' else typesOf(other['pokemon']).first]
          : mine,
      changed: now != start,
      button: !isNew
          ? null
          : run.isSoulLink
          ? 'Add Pair'
          : 'Add Encounter',
      icon: Sym.add,
      onButton: ready ? () => save(run) : null,
      onDone: isNew || !ready ? null : () => save(run),
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: .75,
            child: Text(
              !isNew
                  ? run.name
                  : run.isSoulLink
                  ? 'New Pair'
                  : 'First Encounter',
              style: Txt.headline,
            ),
          ),
          Tap(
            onTap: () async {
              final found = await openPage<String>(
                context,
                RunPlacePicker(placeNames(context, Game.fromRaw(p['game'])), run.places, place),
              );
              if (found != null && mounted) {
                setState(() {
                  place = found;
                  way = null;
                });
              }
            },
            child: Row(
              spacing: 8,
              children: [
                Flexible(child: OpenTitle(place.isEmpty ? 'Choose a Place' : placeName(place))),
                Icon(Sym.down, size: 20),
              ],
            ),
          ),
        ],
      ),
      children: [
        if (run.isSoulLink) pair(run),
        OpenSegments<String>(
          options: [for (final r in runResults.entries) (r.key, r.value)],
          shown: side['result'],
          choose: (v) => setState(() => side['result'] = v),
        ),
        const SizedBox(height: 6),
        // Who lives here matters most for a new one, the details for one that is there.
        if (met && isNew) ...living(run),
        if (side['result'] == 'caught') ...details(run),
        if (!isNew) ...rest(run, widget.id!),
        if (met && !isNew) ...[const SizedBox(height: 14), ...living(run)],
      ],
    );
  }

  Widget pair(Run run) {
    Widget half(String name, Game? g, RunMap side) {
      final mon = RunMon.side(side), caught = side['result'] == 'caught';
      return monFill(
        mon.id,
        lit: caught,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Column(
            spacing: 2,
            children: [
              fitText(name, Txt.headline),
              if (g != null) FittedBox(fit: BoxFit.scaleDown, child: gameText(g)),
              SizedBox(
                height: 90,
                child: mon.id == null
                    ? Center(
                        child: Opacity(opacity: .5, child: Text('?', style: Txt.largeTitle)),
                      )
                    : greyed(!caught, SpriteView(id: mon.id!, shiny: false, size: 90)),
              ),
              fitText(caught ? mon.name : runResults[side['result']]!, Txt.headline),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        spacing: 8,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              blocks([
                half('You', Game.fromRaw(p['game']), own),
                half(run.partnerName, Game.fromRaw(run.partner?['game']), other),
              ]),
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: Color(0xcc000000), shape: BoxShape.circle),
                child: Icon(Sym.link, size: 20, color: Colors.white),
              ),
            ],
          ),
          OpenSegments<bool>(
            options: [(false, 'You'), (true, run.partnerName)],
            shown: partner,
            choose: (v) => setState(() {
              partner = v;
              way = null;
            }),
          ),
        ],
      ),
    );
  }

  List<Widget> living(Run run) {
    final look = Look.of(context), game = Game.fromRaw(partner ? (run.partner?['game']) : p['game']);
    final file = game == null || !encounterGames.contains(game) ? null : encounters(context).read(game);
    final ways = place.isEmpty || file == null ? const <PlaceWay>[] : waysAt(file, place);
    final shown = ways.where((w) => w.id == way).firstOrNull ?? ways.firstOrNull;
    // The one being edited isn't its own duplicate.
    final had = !run.has('duplicates')
        ? const <int>{}
        : partner
        ? familyOf([
            for (final e in run.encounters)
              if (e['id'] != widget.id && e['partner']?['result'] == 'caught') ?(e['partner']['pokemon'] as int?),
          ])
        : run.duplicates({for (final r in AppScope.of(context).records) r.id: r}, except: widget.id);
    final int? chosen = side['pokemon'];
    final mons = shown?.pokemon ?? const <PlaceMon>[];
    Widget tile(int id, String detail, {bool has = false}) => Semantics(
      selected: id == chosen,
      child: Tap(
        radius: 16,
        onTap: () => setState(() => id == chosen ? side.remove('pokemon') : side['pokemon'] = id),
        child: monFill(
          id,
          lit: !has,
          on: id == chosen,
          radius: 16,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                greyed(has, SpriteView(id: id, shiny: false, size: 62)),
                fitText(Pokedex.shared.name(id), Txt.subheadline.bold),
                Opacity(opacity: .85, child: fitText(detail, Txt.caption.semibold)),
              ],
            ),
          ),
        ),
      ),
    );
    return [
      DexHeading(
        ways.isEmpty ? 'Pokémon' : 'Lives Here',
        trailing: shown == null
            ? null
            : ways.length > 1
            ? pickMenu(shown.id, [for (final w in ways) (w.id, w.name)], (v) => setState(() => way = v))
            : Text(shown.name, style: Txt.headline.on(look.secondary)),
      ),
      TileGrid(
        min: 100,
        columns: MediaQuery.sizeOf(context).width < 600 ? 3 : null,
        spacing: 8,
        children: [
          if (chosen != null && !mons.any((m) => m.id == chosen)) tile(chosen, ' '),
          for (final m in mons)
            had.contains(dex(m.id))
                ? tile(m.id, 'Have It', has: true)
                : tile(m.id, m.rate == null ? ' ' : '${m.rate!.round()} %'),
          Tap(
            radius: 16,
            onTap: () async {
              final id = await pickPokemon(context);
              if (id != null && mounted) setState(() => side['pokemon'] = id);
            },
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: look.box(.09), borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  SizedBox(height: 62, child: Icon(Sym.search, size: 28)),
                  Text('Other', style: Txt.subheadline.bold),
                  Text(' ', style: Txt.caption.semibold),
                ],
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
    ];
  }

  List<Widget> details(Run run) {
    final old = partner ? null : mine(run), edited = side;
    void put(String key, Object? v) => setState(() => v == null ? edited.remove(key) : edited[key] = v);
    return [
      if (old != null)
        switchRow(
          'Use My Catch',
          existing,
          (v) => setState(() => existing = v),
          detail: [
            if (old.nickname.isNotEmpty) old.nickname,
            if (old.extra['level'] != null) 'Lv. ${old.extra['level']}',
            Format.date(old.date),
          ].join(' · '),
        ),
      if (old == null || !existing)
        Column(
          key: ValueKey(partner),
          children: [
            entryRow('Nickname', side['nickname'] ?? '', (v) => put('nickname', v.isEmpty ? null : v)),
            numberRow('Level', side['level'], (v) => put('level', v)),
            if (!partner) ...[
              if (own['pokemon'] == null || genders(own['pokemon']).length > 1)
                genderRow(gender, (v) => setState(() => gender = v)),
              switchRow('Shiny', shiny, (v) => setState(() => shiny = v)),
            ],
          ],
        ),
      if (!partner && (wasIn || run.inTeam.length < Run.size))
        switchRow('In the Team', inTeam, (v) => setState(() => inTeam = v)),
    ];
  }

  /// Lost, the catch itself, and Delete.
  List<Widget> rest(Run run, String id) {
    final e = run.encounter(id), r = record(run);
    return [
      const SizedBox(height: 14),
      if (r != null)
        OpenFact('Catch Details', '', onTap: () => openPage<void>(context, RecordDetailScreen(recordID: r.id))),
      if (e?['result'] == 'caught')
        OpenFact(
          e?['lost'] == null ? 'Lost' : 'How It Was Lost',
          '',
          onTap: () {
            if (now != start && ready) store(run);
            Navigator.pop(context, id);
          },
        ),
      OpenFact(
        'Delete',
        '',
        leading: const Icon(Icons.delete, color: Colors.red),
        onTap: () async {
          final both = 'Delete Encounter and Catch';
          final v = await confirm(context, 'Delete this encounter?', ['Delete Encounter', if (r != null) both]);
          if (v == null || !mounted) return;
          final s = AppScope.of(context);
          Data? kept;
          if (v == both) {
            s.records.remove(r);
            s.save();
            // One message for both.
            kept = s.deleted;
            s.deleted = null;
          }
          if (!mounted) return;
          changeRun(
            context,
            widget.profile,
            (run) => run.remove(id),
            title: 'Encounter deleted',
            also: kept == null ? null : () => s.undo(kept!),
          );
          Navigator.pop(context);
        },
      ),
    ];
  }

  void save(Run run) {
    store(run);
    Navigator.pop(context);
  }

  void store(Run run) {
    final s = AppScope.of(context), old = widget.id == null ? null : run.encounter(widget.id!);
    final e = old ?? Run.newEncounter(place);
    e['place'] = place;
    e['result'] = own['result'];
    own['result'] == 'none' || own['pokemon'] == null ? e.remove('pokemon') : e['pokemon'] = own['pokemon'];
    if (run.isSoulLink) {
      final side = {...other};
      if (side['result'] == 'none') side.remove('pokemon');
      if (side['result'] != 'caught') {
        side
          ..remove('nickname')
          ..remove('level');
      }
      if (side['level'] != null) side['level'] = (side['level'] as int).clamp(1, 100);
      // Nothing typed in yet.
      side.length == 1 && side['result'] == 'caught' ? e.remove('partner') : e['partner'] = side;
    }
    if (e['result'] != 'caught') e.remove('lost');
    CaughtRecord? made;
    if (e['result'] == 'caught') {
      final int mon = e['pokemon'];
      final linked = record(run), have = mine(run);
      if (linked != null) {
        if (linked.pokemonID != mon) {
          linked.pokemonID = mon;
          linked.evolvedToPokemonID = null;
        }
        write(linked);
      } else if (existing && have != null) {
        e['record'] = have.id;
      } else {
        made = CaughtRecord(
          pokemonID: mon,
          isShiny: shiny,
          foundByChance: shiny,
          gameRaw: p['game'],
          extra: {
            'profileID': widget.profile,
            'collector': {'place': place},
          },
        );
        write(made);
        e['record'] = made.id;
      }
    } else {
      e.remove('record');
    }
    final team = inTeam;
    if (made != null) s.records.add(made);
    changeRun(
      context,
      widget.profile,
      (r) => r.save(e, team),
      title: old != null ? null : '${placeName(place)} added',
      // Undo takes both back: the catch and the encounter.
      also: made == null
          ? null
          : () async {
              s.records.removeWhere((r) => r.id == made!.id);
              await s.save();
              if (s.deleted != null) s.trash.remove(s.deleted);
              s.deleted = null;
            },
    );
  }

  void write(CaughtRecord r) {
    r.nickname = (own['nickname'] ?? '').trim();
    final int? level = own['level'];
    level == null ? r.extra.remove('level') : r.extra['level'] = level.clamp(1, 100);
    gender == null ? r.extra.remove('gender') : r.extra['gender'] = gender;
    r.isShiny = shiny;
  }
}

/// The game's places, those without an encounter first; anything else can be typed.
class RunPlacePicker extends StatefulWidget {
  const RunPlacePicker(this.names, this.done, this.place, {super.key});
  final List<String> names;
  final Set<String> done;
  final String place;
  @override
  State<RunPlacePicker> createState() => _RunPlaceState();
}

class _RunPlaceState extends State<RunPlacePicker> {
  String search = '';
  @override
  Widget build(BuildContext context) {
    final typed = search.trim(), done = widget.done, look = Look.of(context);
    final shown =
        [
          for (final n in widget.names)
            if (typed.isEmpty || n.matchesSearch(typed) || placeName(n).matchesSearch(typed)) n,
        ]..sort((a, b) {
          if (done.contains(a) != done.contains(b)) return done.contains(b) ? -1 : 1;
          return naturalOrder(placeName(a), placeName(b));
        });
    Widget row(String shownAs, String name, IconData? icon, bool dim) => Tap(
      onTap: () => Navigator.pop(context, name),
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(child: Text(shownAs, style: dim ? Txt.headline.on(look.secondary) : Txt.headline)),
            if (icon != null) Icon(icon, size: 20, color: look.secondary),
          ],
        ),
      ),
    );
    return OpenPage(
      title: 'Places',
      types: const ['grass'],
      pullsSearch: false,
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          const OpenTitle('Places'),
          OpenSearch(hint: 'Place', text: search, change: (v) => setState(() => search = v)),
        ],
      ),
      children: [
        const SizedBox(height: 10),
        if (typed.isNotEmpty && !shown.any((n) => placeName(n).toLowerCase() == typed.toLowerCase()))
          row(typed, typed, Sym.add, false),
        for (final n in shown)
          row(
            placeName(n),
            n,
            n == widget.place
                ? Sym.check
                : done.contains(n)
                ? Sym.checkCircle
                : null,
            done.contains(n),
          ),
      ],
    );
  }
}

/// How one was lost; its partner goes with it.
class LostForm extends StatefulWidget {
  const LostForm(this.profile, this.id, {super.key});
  final String profile, id;
  @override
  State<LostForm> createState() => _LostState();
}

class _LostState extends State<LostForm> {
  RunMap? loss;
  String start = '';
  @override
  Widget build(BuildContext context) {
    final p = _profile(context, widget.profile), run = p == null ? null : Run.of(p), e = run?.encounter(widget.id);
    if (run == null || e == null) return const _NoRun();
    final mon = RunMon(e, AppScope.of(context).records), isLost = e['lost'] != null, look = Look.of(context);
    final other = run.isSoulLink && e['partner']?['pokemon'] != null ? RunMon.side(e['partner']) : null;
    if (loss == null) {
      loss = isLost ? RunMap.from(e['lost']) : {'to': 'trainer', 'level': ?mon.level};
      start = jsonEncode(loss);
    }
    final now = loss!;
    void put(String key, Object? v) => setState(() => v == null || v == '' ? now.remove(key) : now[key] = v);
    void save(RunMap? to, String? title) {
      if (to?['level'] != null) to!['level'] = (to['level'] as int).clamp(1, 100);
      changeRun(context, widget.profile, (r) => r.lose(widget.id, to), title: title);
      Navigator.pop(context);
    }

    final species = mon.id == null ? null : Pokedex.shared.name(mon.id!);
    return OpenForm(
      title: 'Lost',
      types: const ['ghost'],
      changed: jsonEncode(now) != start,
      button: isLost
          ? null
          : other == null
          ? 'Move to Graveyard'
          : 'Move Both to Graveyard',
      onButton: () => save(now, '${mon.name} lost'),
      onDone: isLost ? () => save(now, null) : null,
      top: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Opacity(opacity: .75, child: Text('Lost', style: Txt.headline)),
                OpenTitle(mon.name),
                Opacity(
                  opacity: .75,
                  child: Text(
                    [if (species != null && species != mon.name) species, placeName(e['place'])].join(' · '),
                    style: Txt.headline,
                  ),
                ),
              ],
            ),
          ),
          if (mon.id != null) greyed(true, SpriteView(id: mon.id!, shiny: mon.shiny, size: 112)),
        ],
      ),
      children: [
        if (other != null)
          OpenCard(
            child: Row(
              spacing: 12,
              children: [
                greyed(true, SpriteView(id: other.id!, shiny: false, size: 56)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 1,
                    children: [
                      Text('${other.name} is lost too', style: Txt.headline),
                      Text(
                        '${run.partnerName} · ${Pokedex.shared.name(other.id!)}',
                        style: Txt.subheadline.on(look.secondary),
                      ),
                    ],
                  ),
                ),
                Icon(Sym.link),
              ],
            ),
          ),
        const DexHeading('Lost To'),
        OpenSegments<String>(
          options: [for (final c in _lossNames.entries) (c.key, c.value)],
          shown: now['to'] ?? 'trainer',
          choose: (v) => put('to', v),
        ),
        const SizedBox(height: 6),
        entryRow('Name', now['name'] ?? '', (v) => put('name', v), width: 220),
        numberRow('Level', now['level'], (v) => put('level', v)),
        entryRow('Place', now['place'] ?? '', (v) => put('place', v), width: 220),
        entryRow('Note', now['note'] ?? '', (v) => put('note', v), width: 220),
        if (isLost) ...[
          const SizedBox(height: 14),
          OpenFact(
            'Bring Back',
            '',
            leading: const Icon(Icons.favorite),
            onTap: () => save(null, '${mon.name} is back'),
          ),
        ],
      ],
    );
  }
}

/// Starts a run, or changes its rules, level cap and partner.
class RunSettings extends StatefulWidget {
  const RunSettings(this.profile, {super.key});
  final String profile;
  @override
  State<RunSettings> createState() => _RunSettingsState();
}

class _RunSettingsState extends State<RunSettings> {
  Run? edited;
  String start = '';
  @override
  Widget build(BuildContext context) {
    final p = _profile(context, widget.profile);
    if (p == null) return const _NoRun();
    final isNew = Run.of(p) == null, game = Game.fromRaw(p['game'])!;
    void link(Run r) {
      if (r.isSoulLink && r.partner == null) {
        r.json['partner'] = {'name': '', 'game': (counterparts(game).firstOrNull ?? game).raw};
      }
    }

    if (edited == null) {
      edited = Run.of(p) ?? Run.start('nuzlocke');
      link(edited!);
      start = jsonEncode(edited!.json);
    }
    final run = edited!;
    void save() {
      if (run.partner != null) run.partner!['name'] = (run.partner!['name'] ?? '').trim();
      if (run.json['cap'] != null) run.json['cap'] = (run.json['cap'] as int).clamp(1, 100);
      Run.put(p, run);
      AppScope.of(context).save();
      Navigator.pop(context);
    }

    return OpenForm(
      title: isNew ? 'New Run' : 'Rules',
      types: run.isSoulLink ? const ['fighting', 'water'] : const ['fighting'],
      changed: jsonEncode(run.json) != start,
      button: isNew ? 'Start ${run.name}' : null,
      icon: Sym.add,
      onButton: save,
      onDone: isNew ? null : save,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Opacity(opacity: .75, child: Text(profileTitle(p), style: Txt.headline)),
          OpenTitle(isNew ? 'New Run' : 'Rules'),
          OpenSegments<String>(
            options: const [('nuzlocke', 'Nuzlocke'), ('soulLink', 'Soul Link')],
            shown: run.kind,
            onColors: true,
            choose: (k) => setState(() {
              run.json['kind'] = k;
              link(run);
            }),
          ),
        ],
      ),
      children: [
        if (run.isSoulLink) ...[
          const DexHeading('Partner'),
          entryRow(
            'Name',
            run.partner?['name'] ?? '',
            (v) => setState(() => run.partner!['name'] = v),
            hint: 'Partner',
          ),
          OpenFact(
            'Game',
            '',
            child: gameMenu(
              Game.fromRaw(run.partner?['game']) ?? game,
              Game.values.where((g) => g.generation == game.generation),
              (g) => setState(() => run.partner!['game'] = g.raw),
            ),
          ),
        ],
        const DexHeading('Rules'),
        for (final r in Run.rulesFor(run.kind)) ...[
          switchRow(runRules[r]!, run.has(r), (v) => setState(() => run.set(r, v))),
          if (r == 'levelCap' && run.has(r))
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: numberRow(
                'Highest Level',
                run.json['cap'],
                (v) => setState(() => v == null ? run.json.remove('cap') : run.json['cap'] = v),
              ),
            ),
        ],
      ],
    );
  }
}
