part of 'features.dart';

Future<void> createProfile(BuildContext context) async {
  final store = AppScope.of(context);
  final p = await Navigator.of(context, rootNavigator: true).push<Data>(sheet<Data>((_) => const NewProfile()));
  if (p == null || !context.mounted) return;
  final game = Game.fromRaw(p['game'])!;
  final records = store.records.where((r) => r.game == game && r.extra['profileID'] == null).toList();
  if (records.isNotEmpty) {
    final add = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Add your ${records.length} catches from ${game.displayName} to this profile?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text('Not Now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('Add')),
        ],
      ),
    );
    if (add == true) {
      for (final r in records) {
        r.extra['profileID'] = p['id'];
      }
    }
  }
  store.data.profiles.add(p);
  await store.save();
  store.setLocal('collectionScope', p['id']);
}

/// New Profile (ProfileForm.swift): the top shows the save file as it will be.
class NewProfile extends StatefulWidget {
  const NewProfile({super.key});
  @override
  State<NewProfile> createState() => _NewProfileState();
}

class _NewProfileState extends State<NewProfile> {
  final games = Game.values.where((g) => regions.containsKey(g.raw)).toList();
  final trainer = <String, dynamic>{};
  Game? chosen;
  String name = '', goal = 'regional';
  bool region = false, changed = false;
  int cover = 0;

  void change(VoidCallback f) => setState(() {
    f();
    changed = true;
  });

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context);
    final game = chosen ?? (games.contains(s.lastGame) ? s.lastGame : games.first);
    final names = goalNames(game);
    Data profile(String goal) => {
      'game': game.raw,
      if (trainer.isNotEmpty) 'trainer': trainer,
      if (region) 'asRegion': true,
      if (cover != 0) 'cover': cover,
      'name': name.isEmpty ? game.displayName : name,
      'goal': goal,
      'newOnly': goal == 'new',
      'registered': <int>[],
    };
    final now = profile(goal);
    final records = s.records.where((r) => r.game == game && r.extra['profileID'] == null).toList();
    final progress = {for (final g in names.keys) g: Progress(profile(g), records)};

    Widget showAs(String title, bool asRegion) {
      final on = region == asRegion;
      return Expanded(
        child: Semantics(
          selected: on,
          child: Tap(
            radius: 16,
            onTap: () => change(() => region = asRegion),
            child: Container(
              height: 68,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: look.box(on ? .16 : .06),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: on ? look.primary : Colors.transparent, width: 2),
              ),
              child: Row(
                spacing: 8,
                children: [
                  SizedBox.square(
                    dimension: 48,
                    child: FittedBox(child: profileCover({'game': game.raw, 'asRegion': asRegion}, game)),
                  ),
                  Expanded(
                    child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Txt.headline),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !changed,
      onPopInvokedWithResult: (done, _) {
        if (!done) discard(context);
      },
      child: AppPage(
        appBar: PageBar(
          leading: TextButton(onPressed: () => Navigator.maybePop(context), child: const Text('Cancel')),
          title: const Text('New Profile'),
          types: typesOf(coverOf(now)),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(context, {...fresh(), ...now}), child: const Text('Create')),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 24),
          children: [
            choice(
              'Game',
              game.raw,
              gameNames(games),
              (v) => change(() {
                chosen = Game.fromRaw(v);
                if (!goalNames(chosen!).containsKey(goal)) goal = 'regional';
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                spacing: 14,
                children: [
                  Tap(
                    radius: 18,
                    tip: 'Choose Cover',
                    onTap: () async {
                      final id = await pickPokemon(context);
                      if (id != null && mounted) change(() => cover = id);
                    },
                    child: OpenCard(child: SpriteView(id: coverOf(now), shiny: false, size: 76)),
                  ),
                  Expanded(
                    child: TextField(
                      decoration: InputDecoration(labelText: 'Name', hintText: profileTitle({...now, 'name': ''})),
                      onChanged: (v) => change(() => name = v.trim()),
                    ),
                  ),
                ],
              ),
            ),
            if (cover != 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: () => change(() => cover = 0), child: const Text('Reset Cover')),
                ),
              ),
            SectionHeader('Show As'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(spacing: 8, children: [showAs(game.displayName, false), showAs(regionOf(game), true)]),
            ),
            if (names.length > 1) SectionHeader('Goal'),
            if (names.length > 1)
              for (final g in names.entries)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Semantics(
                    selected: goal == g.key,
                    child: OpenCard(
                      radius: 16,
                      strength: goal == g.key ? .15 : .06,
                      onTap: () => change(() => goal = g.key),
                      child: Column(
                        spacing: 6,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              Icon(
                                goal == g.key ? Sym.checkCircle : Sym.circle,
                                color: goal == g.key ? systemGreen : look.secondary,
                              ),
                              Expanded(
                                child: Text(g.value, overflow: TextOverflow.ellipsis, style: Txt.headline),
                              ),
                              Text(progress[g.key]!.label, style: Txt.headline),
                            ],
                          ),
                          OpenBar(
                            progress[g.key]!.done / math.max(1, progress[g.key]!.total.length),
                            color: goal == g.key ? systemGreen : look.primary.withValues(alpha: .5),
                            height: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            SectionHeader('Trainer'),
            ...trainerFields(trainer, () => change(() {})),
          ],
        ),
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  ProfilePage(this.id, {super.key, this.embedded = false});
  final bool embedded;
  final String id;
  @override
  State<ProfilePage> createState() => _ProfileState();
}

class _ProfileState extends State<ProfilePage> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), p = s.data.profiles.where((v) => v['id'] == widget.id).firstOrNull;
    if (p == null) return AppPage(appBar: PageBar(title: Text('Global')));
    final missingOnly = s.local('profileMissingOnly') == '1';
    final layout = switch (s.local('profileBoxes')) {
      '1' => 'boxes',
      'list' => 'list',
      _ => 'grid',
    };
    final mode = boxMode(s);
    final progress = Progress(p, s.records, only: mode), game = Game.fromRaw(p['game'])!;
    final inside = progress.owned.intersection(progress.total).length;
    final filter = saveFilter(s), evolving = filter.status == FilterStatus.needsEvolution;
    final cover = coverOf(p), look = Look.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 850;
    return Boxes(
      key: ValueKey('${widget.id}$layout$mode'),
      profile: p,
      query: query,
      layout: layout,
      page: (_, v) => OpenPage(
        title: profileTitle(p),
        types: typesOf(cover),
        bottom: v.bottom,
        actions: v.marked != null || v.picking
            ? const []
            : [BarButton('Profile', Sym.more, null, items: () => menu(context, p, game, missingOnly))],
        top: v.marked != null
            ? fillTop(v.marked!)
            : Padding(
                padding: const EdgeInsets.only(bottom: 34),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    if (widget.embedded && !wide && !onWindows)
                      profilesMenu(context)
                    else
                      OpenChip(child: gameText(game, text: profileTitle(p))),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (profileTitle(p) != game.displayName)
                                Opacity(opacity: .75, child: Text(game.displayName, style: Txt.headline)),
                              OpenTitle(goalNames(game)[goalOf(p)] ?? 'Regional Dex'),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  spacing: 6,
                                  children: [
                                    Text('${progress.done}', style: Txt.huge(56)),
                                    Opacity(
                                      opacity: .75,
                                      child: Text('of ${progress.total.length}', style: Txt.title3),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 140, height: 124, child: SpriteView(id: cover, shiny: false)),
                      ],
                    ),
                    Builder(
                      builder: (c) => OpenBar(
                        progress.done / math.max(progress.total.length, 1),
                        color: Look.of(c).primary,
                        height: 10,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _count(inside, 'Owned', Icons.check_circle, text: true),
                        if (progress.done > inside) _count(progress.done - inside, 'Registered', Sym.book),
                        if (mode == 'All' && v.shinies > 0) _count(v.shinies, 'Shiny', Icons.auto_awesome),
                        if (v.toEvolve > 0 || evolving)
                          evolveChip(v.toEvolve, evolving, () {
                            filter.status = evolving ? FilterStatus.all : FilterStatus.needsEvolution;
                            s.setLocal('saveFilter', filter.isEmpty ? '' : encodeFilter(filter));
                          }),
                      ],
                    ),
                    modePicker(s),
                  ],
                ),
              ),
        children: [
          const SizedBox(height: 14),
          if (v.marked == null && !v.picking) ...[
            if (Run.of(p) case final run?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Marked(
                  'run',
                  radius: 16,
                  child: _tool(
                    look,
                    run.name,
                    '${run.alive.length} alive · ${run.graveyard.length} lost',
                    run.isSoulLink ? Icons.link : Icons.favorite,
                    Colors.red,
                    () => openPage<void>(context, RunPage(p['id']), mark: 'run'),
                  ),
                ),
              ),
            if (currentTeam(p['id'], s.data.teams) case final team?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Marked(
                  'team',
                  radius: 16,
                  child: _tool(
                    look,
                    teamName(team),
                    '${teamOwners(team, s.records).length} of ${teamMembers(team).length} in your team',
                    Icons.groups,
                    Colors.cyan,
                    () => openPage<void>(context, TeamInSave(p['id']), mark: 'team'),
                  ),
                ),
              ),
            blocks([
              if (progress.done < progress.total.length)
                _tool(
                  look,
                  "What's Missing",
                  '${progress.total.length - progress.done} Pokémon',
                  Sym.place,
                  systemGreen,
                  () => openPage<void>(context, MissingPage(p), mark: 'missing'),
                ),
              if (game != Game.legendsArceus)
                _tool(
                  look,
                  'TMs',
                  machineCount(p, game),
                  Icons.album,
                  systemOrange,
                  () => openPage<void>(context, MachinePage(p), mark: 'tms'),
                ),
            ]),
          ],
          if (v.marked == null)
            PlacesControls(
              query: query,
              search: (q) => setState(() => query = q),
              active: filter.activeCount,
              filter: () => Navigator.of(
                context,
                rootNavigator: true,
              ).push(sheet<void>((_) => FilterSheet(mode: CollectionMode.shiny, profile: true))),
              layout: layout,
              choose: (l) => s.setLocal('profileBoxes', const {'boxes': '1', 'list': 'list'}[l] ?? ''),
            ),
          ...v.items,
        ],
      ),
    );
  }

  Widget _count(int n, String name, IconData icon, {bool text = false}) => Tooltip(
    message: name,
    child: OpenChip(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [Icon(icon, size: 15), Text(text ? '$n $name' : '$n')],
      ),
    ),
  );

  Widget _tool(Look look, String name, String detail, IconData icon, Color color, VoidCallback tap) => OpenCard(
    radius: 16,
    strength: .08,
    onTap: tap,
    child: Row(
      spacing: 10,
      children: [
        Icon(icon, size: 24, color: color),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(name, style: Txt.headline),
              ),
              if (detail.isNotEmpty) Text(detail, style: Txt.subheadline.on(look.secondary)),
            ],
          ),
        ),
      ],
    ),
  );

  List<Item> menu(BuildContext context, Data p, Game game, bool missingOnly) {
    final s = AppScope.of(context), goals = goalNames(game);
    Item set(String title, String key, Object value, bool on) => Item(title, null, () {
      p[key] = value;
      if (key == 'goal') p['newOnly'] = value == 'new';
      s.save();
    }, on: on);
    return [
      if (goals.length > 1) ...[
        const Item.heading('Goal'),
        for (final e in goals.entries) set(e.value, 'goal', e.key, goalOf(p) == e.key),
        const Item.line(),
      ],
      const Item.heading('Show As'),
      set(game.displayName, 'asRegion', false, p['asRegion'] != true),
      set(regionOf(game), 'asRegion', true, p['asRegion'] == true),
      const Item.line(),
      Item('Missing Only', null, () => s.setLocal('profileMissingOnly', missingOnly ? '' : '1'), on: missingOnly),
      if (Run.of(p) == null)
        Item('New Run', Icons.favorite_border, () => openForm<void>(context, RunSettings(p['id']))),
      Item('New Team', Icons.groups, () => pickingTeam.value = p['id']),
      Item('Edit Profile', Sym.edit, () async {
        final gone = await Navigator.of(context, rootNavigator: true).push(sheet<bool>((_) => ProfileForm(profile: p)));
        if (gone == true && context.mounted && !widget.embedded) Navigator.pop(context);
      }),
    ];
  }
}

/// The Pokémon that stands for a save file.
int coverOf(Data p) {
  final int cover = p['cover'] ?? 0, game = Game.fromRaw(p['game'])!.table['mascot'];
  return cover != 0
      ? cover
      : p['asRegion'] == true
      ? regionCover[regionOf(Game.fromRaw(p['game'])!)] ?? game
      : game;
}

/// Name, cover, trainer and the way to delete a save file.
class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key, required this.profile});
  final Data profile;
  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  late final Data trainer = Data.from(widget.profile['trainer'] ?? {});
  late String name = widget.profile['name'];
  late int cover = widget.profile['cover'] ?? 0;

  Future<void> done() async {
    final p = widget.profile, s = AppScope.of(context);
    p['name'] = name.trim().isEmpty ? Game.fromRaw(p['game'])!.displayName : name.trim();
    if (cover == 0) {
      p.remove('cover');
    } else {
      p['cover'] = cover;
    }
    if (trainer.isEmpty) {
      p.remove('trainer');
    } else {
      p['trainer'] = trainer;
    }
    await s.save();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final shown = coverOf({...widget.profile, 'cover': cover});
    return AppPage(
      appBar: PageBar(
        title: const Text('Edit Profile'),
        types: typesOf(shown),
        actions: [FilledButton(onPressed: done, child: const Text('Done'))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Row(
            spacing: 14,
            children: [
              Tap(
                radius: 18,
                tip: 'Choose Cover',
                onTap: () async {
                  final id = await pickPokemon(context);
                  if (id != null && mounted) setState(() => cover = id);
                },
                child: OpenCard(child: SpriteView(id: shown, shiny: false, size: 76)),
              ),
              Expanded(
                child: TextFormField(
                  initialValue: name,
                  decoration: const InputDecoration(labelText: 'Name'),
                  onChanged: (v) => name = v,
                ),
              ),
            ],
          ),
          if (cover != 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => setState(() => cover = 0), child: const Text('Reset Cover')),
            ),
          SectionHeader('Trainer'),
          ...trainerFields(trainer, () => setState(() {})),
          const SizedBox(height: 24),
          OpenButton('Delete Profile', Sym.delete, color: systemRed, () async {
            if (await confirm(context, 'Delete profile? Catches will be kept.', ['Delete']) == null) return;
            if (!context.mounted) return;
            await AppScope.of(context).deleteProfile(widget.profile['id']);
            if (context.mounted) Navigator.pop(context, true);
          }),
        ],
      ),
    );
  }
}
