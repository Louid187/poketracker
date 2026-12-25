part of 'features.dart';

// The Team Builder (TeamViews.swift, TeamForms.swift, TeamPick.swift).

/// The colors at the top: its first Pokémon's, or the game's.
List<String> teamTypes(Data t) {
  final own = {for (final m in teamMembers(t)) ?typesOf(m['pokemon']).firstOrNull};
  return own.isEmpty ? typesOf(teamGame(t).table['mascot']) : own.take(2).toList();
}

/// Changes the Pokémon of a team and offers Undo.
void changeTeam(BuildContext c, Data team, void Function(List<Data>) edit, [String? title]) {
  final s = AppScope.of(c), before = jsonDecode(jsonEncode(team['members'] ?? [])), id = team['id'];
  final members = teamMembers(team);
  edit(members);
  if (jsonEncode(members) == jsonEncode(before)) return;
  team['members'] = members;
  s.save();
  if (title == null) return;
  toast(
    c,
    title,
    action: 'Undo',
    run: () {
      if (s.closed) return;
      s.data.teams.where((t) => t['id'] == id).firstOrNull?['members'] = before;
      s.save();
    },
  );
}

void _addTeam(BuildContext c, Data team) {
  final s = AppScope.of(c);
  s.data.teams.add(team);
  s.save();
  toast(
    c,
    '${teamName(team)} added',
    action: 'Undo',
    run: () async {
      if (s.closed) return;
      s.data.teams.removeWhere((t) => t['id'] == team['id']);
      await s.save();
      if (s.deleted != null) s.trash.remove(s.deleted);
      s.deleted = null;
    },
  );
}

void deleteTeam(BuildContext c, Data team) {
  final s = AppScope.of(c);
  s.data.teams.removeWhere((t) => t['id'] == team['id']);
  s.save();
}

Data? _teamOf(BuildContext c, String id) => AppScope.of(c).data.teams.where((t) => t['id'] == id).firstOrNull;
Data? _fileOf(BuildContext c, Data team) => team['profile'] == null ? null : _profile(c, team['profile']);

/// The game in its color, or the save file's name.
Widget _teamPlace(BuildContext c, Data team) {
  final p = _fileOf(c, team);
  return gameText(teamGame(team), text: p == null ? null : profileTitle(p));
}

/// Every team, newest first.
class TeamsPage extends StatelessWidget {
  const TeamsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final teams = [...s.data.teams]..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));
    return OpenPage(
      title: 'Team Builder',
      types: [DexTool.teams.type],
      children: [
        const SizedBox(height: 14),
        Row(
          spacing: 8,
          children: [
            Expanded(child: wideButton('New Team', Sym.add, () => openForm<void>(context, const TeamForm()))),
            Expanded(child: wideButton('Import', Sym.download, () => openForm<void>(context, const ShowdownImport()))),
          ],
        ),
        const SizedBox(height: 14),
        for (final t in teams)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Marked(
              'team${t['id']}',
              radius: 18,
              child: Tap(
                radius: 18,
                onTap: () => openPage<void>(context, TeamPage(t['id']), mark: 'team${t['id']}'),
                onMenu: (at) => openMenu(context, at, [
                  Item('Edit Team', Sym.filter, () => openForm<void>(context, TeamForm(team: t))),
                  if (teamMembers(t).isNotEmpty)
                    Item(
                      'Export',
                      Sym.share,
                      () => openForm<void>(context, ShowdownExport(teamMembers(t), teamGame(t))),
                    ),
                  Item('Delete Team', Sym.delete, () => deleteTeam(context, t)),
                ]),
                child: _TeamCard(t, teamOwners(t, s.records).keys.toSet()),
              ),
            ),
          ),
      ],
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard(this.team, this.owned);
  final Data team;
  final Set<String> owned;
  @override
  Widget build(BuildContext context) {
    final members = teamMembers(team), look = Look.of(context);
    return monFill(
      members.firstOrNull?['pokemon'],
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          spacing: 4,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(child: fitText(teamName(team), Txt.title3, to: Alignment.centerLeft)),
                Flexible(child: _teamPlace(context, team)),
              ],
            ),
            Row(
              spacing: 4,
              children: [
                for (int i = 0; i < teamSize; i++)
                  Expanded(
                    child: SizedBox(
                      height: 50,
                      child: i < members.length
                          ? greyed(
                              !owned.contains(members[i]['id']),
                              SpriteView(id: members[i]['pokemon'], shiny: members[i]['shiny'] == true),
                            )
                          : Center(
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(color: look.dim(.18), shape: BoxShape.circle),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A team: its moves in rows, the type table below.
class TeamPage extends StatefulWidget {
  const TeamPage(this.id, {super.key});
  final String id;
  @override
  State<TeamPage> createState() => _TeamPageState();
}

class _TeamPageState extends State<TeamPage> {
  bool attack = false;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), team = _teamOf(context, widget.id);
    if (team == null) return const _NoTeam();
    final members = teamMembers(team), game = teamGame(team), types = TeamTypes(members, game);
    final owned = teamOwners(team, s.records), p = _fileOf(context, team);
    return OpenPage(
      title: teamName(team),
      types: teamTypes(team),
      topRoom: 34,
      top: _top(context, team, '${types.hitHard}', 'of ${types.types.length} types hit hard'),
      actions: [
        BarButton(
          'Team',
          Sym.more,
          null,
          items: () => [
            if (p != null && !isCurrentTeam(team, s.data.teams))
              Item('Current Team of ${profileTitle(p)}', Sym.checkCircle, () => _makeCurrent(s, team)),
            Item('Edit Team', Sym.filter, () => openForm<void>(context, TeamForm(team: team))),
            if (members.isNotEmpty)
              Item('Export', Sym.share, () => openForm<void>(context, ShowdownExport(members, game))),
            Item('Delete Team', Sym.delete, () {
              final c = context;
              Navigator.maybePop(c);
              deleteTeam(c, team);
            }),
          ],
        ),
      ],
      children: [
        const SizedBox(height: 14),
        for (final (i, m) in members.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Tap(
              radius: 18,
              onTap: () => openForm<void>(context, TeamMemberForm(team, id: m['id'])),
              onMenu: (at) => openMenu(context, at, [
                if (i > 0) Item('Move Up', Sym.up, () => move(team, i, i - 1)),
                if (i < members.length - 1) Item('Move Down', Sym.down, () => move(team, i, i + 1)),
                Item('Export', Sym.share, () => openForm<void>(context, ShowdownExport([m], game))),
                Item(
                  'Remove',
                  Sym.minus,
                  () => changeTeam(
                    context,
                    team,
                    (l) => l.removeWhere((x) => x['id'] == m['id']),
                    '${memberName(m)} removed',
                  ),
                ),
              ]),
              child: _MemberRow(m, game, owned.containsKey(m['id'])),
            ),
          ),
        if (members.length < teamSize)
          wideButton('Add Pokémon', Sym.add, () => openForm<void>(context, TeamMemberForm(team)), height: 60),
        if (members.isNotEmpty) ...[
          const DexHeading('Types'),
          OpenSegments<bool>(
            options: const [(false, 'Defense'), (true, 'Attack')],
            shown: attack,
            choose: (v) => setState(() => attack = v),
          ),
          const SizedBox(height: 10),
          _TypeTable(types, attack),
        ],
      ],
    );
  }

  void move(Data team, int i, int j) => changeTeam(context, team, (l) => l.insert(j, l.removeAt(i)));
}

class _NoTeam extends StatelessWidget {
  const _NoTeam();
  @override
  Widget build(BuildContext context) =>
      const OpenPage(title: 'Team', types: ['flying'], children: [OpenEmpty('No Team', Icons.groups)]);
}

void _makeCurrent(AppStore s, Data team) {
  team['currentSince'] = formatDate(DateTime.now());
  s.save();
}

Widget _top(BuildContext c, Data team, String number, String text) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  spacing: 8,
  children: [
    OpenChip(child: _teamPlace(c, team)),
    OpenTitle(teamName(team)),
    bigCount(number, text),
  ],
);

/// A Pokémon at the left, its four moves in their colors at the right. Grey until it is caught.
class _MemberRow extends StatelessWidget {
  const _MemberRow(this.member, this.game, this.owned);
  final Data member;
  final Game game;
  final bool owned;
  @override
  Widget build(BuildContext context) {
    final moves = memberMoves(member), look = Look.of(context);
    Widget chip(int i) {
      final move = i < moves.length && facts['moves']['${moves[i]}'] != null ? moveInfo(moves[i], game) : null;
      return Expanded(
        child: Container(
          height: 36,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: move == null ? look.dim(.15) : look.tile(move['t']),
            borderRadius: BorderRadius.circular(10),
            // Its color can be the row's.
            border: move == null ? null : Border.all(color: look.ink.withValues(alpha: .35)),
          ),
          child: fitText(move?['n'] ?? ' ', Txt.subheadline.bold),
        ),
      );
    }

    return Semantics(
      value: owned ? null : 'Not caught',
      child: monFill(
        member['pokemon'],
        lit: owned,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            spacing: 10,
            children: [
              SizedBox(
                width: 92,
                child: Column(
                  children: [
                    greyed(!owned, SpriteView(id: member['pokemon'], shiny: member['shiny'] == true, size: 62)),
                    fitText(memberName(member), Txt.subheadline.bold),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  spacing: 6,
                  children: [
                    Row(spacing: 6, children: [chip(0), chip(1)]),
                    Row(spacing: 6, children: [chip(2), chip(3)]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What every type does to each of them, or what they do to it.
class _TypeTable extends StatelessWidget {
  const _TypeTable(this.types, this.attack);
  final TeamTypes types;
  final bool attack;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), members = types.members;
    // Always six columns, so a team that is just starting looks the same.
    final rest = [for (int i = members.length; i < teamSize; i++) const Expanded(child: SizedBox())];
    Widget cell(Data m, String t) {
      final f = attack ? types.attack(m, t) : types.defense(m, t);
      final good = f != null && (attack ? f > 1 : f < 1), plain = f == null || f == 1;
      final label = switch (f) {
        null => '–',
        .5 => '½',
        .25 => '¼',
        .125 => '⅛',
        _ => f == f.roundToDouble() ? '${f.round()}' : '$f',
      };
      return Expanded(
        child: Semantics(
          label: '${memberName(m)} $label',
          child: Container(
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: plain
                  ? look.box(f == null ? .03 : .1)
                  : good
                  ? const Color(0xff45c766)
                  : const Color(0xfff76b66),
              borderRadius: BorderRadius.circular(10),
            ),
            child: plain ? null : ExcludeSemantics(child: fitText(label, Txt.headline.heavy.on(Colors.black))),
          ),
        ),
      );
    }

    return Column(
      spacing: 5,
      children: [
        Row(
          spacing: 5,
          children: [
            const SizedBox(width: 86),
            for (final m in members)
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: SpriteView(id: m['pokemon'], shiny: m['shiny'] == true),
                ),
              ),
            ...rest,
          ],
        ),
        for (final t in types.types)
          Row(
            spacing: 5,
            children: [
              Container(
                width: 86,
                height: 38,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: look.tile(t), borderRadius: BorderRadius.circular(10)),
                child: fitText(typeName(t), Txt.subheadline.bold.on(look.ink)),
              ),
              for (final m in members) cell(m, t),
              ...rest,
            ],
          ),
      ],
    );
  }
}

/// A save file's team: who is there, who is missing, and which moves.
class TeamInSave extends StatefulWidget {
  const TeamInSave(this.profile, {super.key});
  final String profile;
  @override
  State<TeamInSave> createState() => _TeamInSaveState();
}

class _TeamInSaveState extends State<TeamInSave> {
  Map? learnset, items;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    if (!mounted) return;
    final game = Game.fromRaw(_profile(context, widget.profile)?['game']), folder = AppScope.of(context).folder;
    if (game == null) return;
    final files = encounters(context);
    Future<void> get(Future<void> Function() work) async {
      try {
        await work();
      } catch (_) {
        // What couldn't be downloaded is left out.
      }
      if (mounted) setState(() {});
    }

    await Future.wait([
      if (encounterGames.contains(game)) get(() => files.download(game)),
      if (groupIndex(game) >= 0) get(() async => learnset = await gameFile(folder, learnPath(game))),
      get(() async => items = await gameFile(folder, 'items/${game.raw}.json')),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), p = _profile(context, widget.profile);
    final team = p == null ? null : currentTeam(p['id'], s.data.teams);
    if (p == null || team == null) return const _NoTeam();
    final records = _ownCatches(context, p['id']), game = Game.fromRaw(p['game'])!;
    final owners = teamOwners(team, records), members = teamMembers(team);
    final missing = [
      for (final m in members)
        if (!owners.containsKey(m['id'])) m,
    ];
    final file = encounterGames.contains(game) ? encounters(context).read(game) : null;
    final learn = stillToLearn(team, owners, learnset, items), look = Look.of(context);
    return OpenPage(
      title: teamName(team),
      types: teamTypes(team),
      topRoom: 34,
      top: _top(context, team, '${owners.length}', 'of ${members.length} in your team'),
      actions: [
        BarButton(
          'Team',
          Sym.more,
          null,
          items: () {
            final own = [
              for (final t in s.data.teams)
                if (t['profile'] == p['id']) t,
            ]..sort((a, b) => '${a['createdAt']}'.compareTo('${b['createdAt']}'));
            return [
              if (own.length > 1) ...[
                const Item.heading('Current Team'),
                for (final t in own) Item(teamName(t), null, () => _makeCurrent(s, t), on: t['id'] == team['id']),
                const Item.line(),
              ],
              Item('New Team', Sym.add, () => openForm<void>(context, TeamForm(start: p['id']))),
              Item('Import', Sym.download, () => openForm<void>(context, ShowdownImport(start: p['id']))),
              if (members.isNotEmpty)
                Item('Export', Sym.share, () => openForm<void>(context, ShowdownExport(members, game))),
              Item('Edit Team', Sym.filter, () => openForm<void>(context, TeamForm(team: team))),
            ];
          },
        ),
      ],
      children: [
        const SizedBox(height: 14),
        _tiles(context, [
          for (final m in members)
            Tap(
              radius: 18,
              onTap: () => openForm<void>(context, TeamMemberForm(team, id: m['id'])),
              child: TeamTile(m, owners.containsKey(m['id'])),
            ),
        ]),
        const SizedBox(height: 6),
        OpenFact('Moves and Types', '', onTap: () => openPage<void>(context, TeamPage(team['id']))),
        if (missing.isNotEmpty) DexHeading('Still to Get', count: missing.length),
        for (final m in missing) _getRow(p, game, wayTo(m, game, records, file)),
        if (learn.isNotEmpty) DexHeading('Still to Learn', count: learn.length),
        for (final l in learn)
          Tap(
            tip: 'Mark as Learned',
            onTap: () {
              final before = l.record.extra['moves'], r = l.record;
              learnMove(l);
              s.save();
              toast(
                context,
                "${facts['moves']['${l.move}']?['n'] ?? 'Move'} learned",
                action: 'Undo',
                run: () {
                  if (s.closed) return;
                  before == null ? r.extra.remove('moves') : r.extra['moves'] = before;
                  s.save();
                },
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                spacing: 10,
                children: [
                  SpriteView(id: l.member['pokemon'], shiny: l.member['shiny'] == true, size: 44),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(facts['moves']['${l.move}']?['n'] ?? '', style: Txt.headline),
                        if (l.how.isNotEmpty) Text(l.how, style: Txt.subheadline.on(look.secondary)),
                      ],
                    ),
                  ),
                  if (facts['moves']['${l.move}'] != null) TypeBadge(moveInfo(l.move, game)['t']),
                  Icon(Sym.circle, color: look.tertiary),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _getRow(Data p, Game game, Get way) {
    final int id = way.member['pokemon'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Marked(
        'get$id',
        radius: 18,
        child: Tap(
          radius: 18,
          onTap: () => openPage<void>(
            context,
            way.place != null ? LocationPage([game], way.place!, profile: p) : PokemonPage(id, game: game, profile: p),
            mark: 'get$id',
          ),
          child: monFill(
            id,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                spacing: 12,
                children: [
                  SpriteView(id: id, shiny: way.member['shiny'] == true, size: 58),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        fitText(memberName(way.member), Txt.title3),
                        Row(
                          spacing: 6,
                          children: [
                            Icon(
                              way.evolves
                                  ? Icons.arrow_circle_up
                                  : way.place != null
                                  ? Sym.place
                                  : Icons.help,
                              size: 17,
                            ),
                            Expanded(
                              child: Text(
                                way.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Txt.subheadline.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const OpenArrow(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _tiles(BuildContext c, List<Widget> children) => children.isEmpty
    ? const SizedBox()
    : TileGrid(min: 110, columns: MediaQuery.sizeOf(c).width < 600 ? 3 : null, spacing: 8, children: children);

class TeamTile extends StatelessWidget {
  const TeamTile(this.member, this.owned, {super.key});
  final Data member;
  final bool owned;
  @override
  Widget build(BuildContext context) => Semantics(
    value: owned ? null : 'Not caught',
    child: monFill(
      member['pokemon'],
      lit: owned,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            greyed(!owned, SpriteView(id: member['pokemon'], shiny: member['shiny'] == true, size: 74)),
            fitText(memberName(member), Txt.subheadline.bold),
            Opacity(
              opacity: .8,
              child: Text(member['level'] == null ? ' ' : 'Lv. ${member['level']}', style: Txt.caption.semibold),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Name, save file and game: the same for a new team, an imported one and an edited one.
List<Widget> _teamFields(
  BuildContext c, {
  required String name,
  required String? profile,
  required Game game,
  required ValueChanged<String> setName,
  required ValueChanged<String?> setProfile,
  required ValueChanged<Game> setGame,
}) {
  final files = AppScope.of(c).data.profiles;
  return [
    entryRow('Name', name, setName, hint: 'Team', width: 210),
    if (files.isNotEmpty)
      OpenFact(
        'Save File',
        '',
        child: pickMenu<String>(profile ?? '', [
          ('', 'None'),
          for (final p in files) (p['id'], profileTitle(p)),
        ], (v) => setProfile(v.isEmpty ? null : v)),
      ),
    if (profile == null) OpenFact('Game', '', child: gameMenu(game, Game.values, setGame)),
  ];
}

/// A new team, or its name, save file and game.
class TeamForm extends StatefulWidget {
  const TeamForm({super.key, this.team, this.start, this.members = const [], this.from});
  final Data? team;

  /// The save file a new one starts with.
  final String? start;

  /// What a new one starts with, picked in the Collection.
  final List<Data> members;
  final Game? from;
  @override
  State<TeamForm> createState() => _TeamFormState();
}

class _TeamFormState extends State<TeamForm> {
  late String name = widget.team?['name'] ?? '';
  late String? profile = widget.team == null ? widget.start : widget.team!['profile'];
  Game? chosen;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), t = widget.team, title = t == null ? 'New Team' : 'Edit Team';
    final game = chosen ?? (t == null ? widget.from ?? s.lastGame : teamGame(t));
    void save() {
      final made = t ?? newTeam('', game, widget.members);
      made['name'] = name.trim();
      linkTeam(made, s.data.profiles.where((p) => p['id'] == profile).firstOrNull, s.data.teams);
      if (profile == null) made['game'] = game.raw;
      t == null ? _addTeam(context, made) : s.save();
      Navigator.pop(context, true);
    }

    return OpenForm(
      title: title,
      types: t == null ? [DexTool.teams.type] : teamTypes(t),
      changed:
          name != (t?['name'] ?? '') ||
          profile != (t == null ? widget.start : t['profile']) ||
          t != null && profile == null && game != teamGame(t),
      button: t == null ? 'Add Team' : null,
      icon: Sym.add,
      onButton: save,
      onDone: t == null ? null : save,
      children: [
        if (widget.members.isNotEmpty) ...[
          _tiles(context, [for (final m in widget.members) TeamTile(m, m['record'] != null)]),
          const SizedBox(height: 14),
        ],
        ..._teamFields(
          context,
          name: name,
          profile: profile,
          game: game,
          setName: (v) => setState(() => name = v),
          setProfile: (v) => setState(() => profile = v),
          setGame: (v) => setState(() => chosen = v),
        ),
        if (t != null) ...[
          const SizedBox(height: 14),
          OpenFact(
            'Delete',
            '',
            leading: const Icon(Icons.delete, color: Colors.red),
            onTap: () {
              final c = context;
              Navigator.pop(c);
              deleteTeam(c, t);
            },
          ),
        ],
      ],
    );
  }
}

/// One Pokémon of a team. Adding and editing show the same fields.
class TeamMemberForm extends StatefulWidget {
  const TeamMemberForm(this.team, {super.key, this.id});
  final Data team;

  /// null = a new one.
  final String? id;
  @override
  State<TeamMemberForm> createState() => _MemberState();
}

class _MemberState extends State<TeamMemberForm> {
  late Data? values = switch (teamMembers(widget.team).where((m) => m['id'] == widget.id).firstOrNull) {
    final m? => Data.from(jsonDecode(jsonEncode(m))),
    _ => null,
  };
  late final start = jsonEncode(values);
  Game get game => teamGame(widget.team);

  @override
  void initState() {
    super.initState();
    start;
    if (values == null) WidgetsBinding.instance.addPostFrameCallback((_) => choose());
  }

  /// Those with moves in the game.
  List<PokemonEntry>? get choices {
    final i = groupIndex(game);
    if (i < 0) return null;
    final found = [
      for (final e in Pokedex.shared.entries)
        if (e.generation <= game.generation && learnGroups(e.id).contains(i)) e,
    ];
    return found.isEmpty ? null : found;
  }

  Future<void> choose() async {
    if (!mounted) return;
    final id = await pickPokemon(context, selection: values?['pokemon'], choices: choices);
    if (id == null || !mounted || values?['pokemon'] == id) return;
    setState(() {
      if (values == null) {
        values = newMember(id);
        return;
      }
      values!['pokemon'] = id;
      // What belongs to the Pokémon before.
      for (final k in ['ability', 'moves', 'gender', 'record']) {
        values!.remove(k);
      }
    });
  }

  void put(String key, Object? v) => setState(() => v == null ? values!.remove(key) : values![key] = v);

  void setStat(String key, int stat, int? v, int most) {
    final all = [for (int i = 0; i < 6; i++) stats(key)[i] ?? -1];
    all[stat] = v == null ? -1 : math.min(v, most);
    put(key, all.every((n) => n < 0) ? null : all);
  }

  List<int?> stats(String key) {
    final List list = values?[key] ?? const [];
    return [for (int i = 0; i < 6; i++) i < list.length && list[i] >= 0 ? list[i] as int : null];
  }

  void save() {
    final m = values!;
    if (m['level'] != null) m['level'] = (m['level'] as int).clamp(1, 100);
    widget.id == null
        ? changeTeam(context, widget.team, (l) {
            if (l.length < teamSize) l.add(m);
          }, '${memberName(m)} added')
        : changeTeam(context, widget.team, (l) {
            final i = l.indexWhere((x) => x['id'] == m['id']);
            if (i >= 0) l[i] = m;
          });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final m = values, isNew = widget.id == null;
    return OpenForm(
      title: m == null ? 'New Pokémon' : memberName(m),
      types: m == null ? [DexTool.teams.type] : typesOf(m['pokemon']),
      changed: jsonEncode(m) != start,
      button: isNew ? 'Add to Team' : null,
      icon: Sym.add,
      onButton: m == null ? null : save,
      onDone: isNew ? null : save,
      top: Tap(
        onTap: choose,
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Opacity(
                    opacity: .75,
                    child: Text(
                      [teamName(widget.team), if (m?['level'] != null) 'Lv. ${m!['level']}'].join(' · '),
                      style: Txt.headline,
                    ),
                  ),
                  Row(
                    spacing: 8,
                    children: [
                      Flexible(child: OpenTitle(m == null ? 'Choose a Pokémon' : Pokedex.shared.name(m['pokemon']))),
                      Icon(Sym.down, size: 20),
                    ],
                  ),
                  if (m != null)
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final t in battleFacts(m['pokemon'], game.generation)['t'] ?? typesOf(m['pokemon']))
                          TypeBadge(t),
                      ],
                    ),
                ],
              ),
            ),
            if (m != null) SpriteView(id: m['pokemon'], shiny: m['shiny'] == true, size: 114),
          ],
        ),
      ),
      children: m == null ? const [] : fields(m),
    );
  }

  List<Widget> fields(Data m) {
    final look = Look.of(context), g = game;
    final int id = m['pokemon'];
    final team = widget.team['profile'];
    final own = [
      for (final r in AppScope.of(context).records)
        if (r.currentPokemonID == id && r.currentlyIn == null && (team == null || r.extra['profileID'] == team)) r,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final moves = memberMoves(m), ev = stats('evs'), iv = stats('ivs');
    final used = ev.fold(0, (n, v) => n + (v ?? 0)), most = g.generation < 3 ? 15 : 31;
    final slots = battleFacts(id, g.generation)['a'] as Map? ?? {};
    final abilities = <int, String>{
      if (hasAbilities(g))
        for (final e in slots.entries)
          e.value: "${facts['abilities']['${e.value}']?['n'] ?? ''}${e.key == '3' ? ' (Hidden)' : ''}",
    };
    final int? ability = m['ability'], item = m['item'];
    if (ability != null) abilities.putIfAbsent(ability, () => facts['abilities']['$ability']?['n'] ?? '#$ability');
    final nature = natures.where((n) => n['id'] == m['nature']).firstOrNull;
    const noItems = [Game.letsGoPikachu, Game.letsGoEevee, Game.legendsArceus];
    return [
      if (own.length == 1)
        wideButton('Use My Catch', Sym.checkCircle, () => setState(() => fillMember(m, own.first)), filled: true)
      else if (own.isNotEmpty)
        MenuTap(
          radius: 25,
          items: () => [
            for (final r in own)
              Item(
                [
                  if (r.nickname.isNotEmpty) r.nickname,
                  if (r.isShiny) 'Shiny',
                  if (r.extra['level'] != null) 'Lv. ${r.extra['level']}',
                  r.dateUnknown ? r.game.displayName : Format.date(r.date),
                ].join(' · '),
                null,
                () => setState(() => fillMember(m, r)),
              ),
          ],
          child: IgnorePointer(child: wideButton('Use My Catch', Sym.checkCircle, () {}, filled: true)),
        ),
      const DexHeading('Moves'),
      for (int i = 0; i < math.min(moves.length + 1, 4); i++)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: moveRow(m, moves, i)),
      const DexHeading('Set'),
      numberRow('Level', m['level'], (v) => put('level', v)),
      if (abilities.isNotEmpty)
        OpenFact(
          'Ability',
          '',
          child: pickMenu<int>(ability ?? 0, [
            (0, 'None'),
            for (final a in abilities.entries) (a.key, a.value),
          ], (v) => put('ability', v == 0 ? null : v)),
        ),
      if (!noItems.contains(g) && g.generation > 1 || item != null)
        OpenFact(
          'Item',
          itemName(item),
          onTap: () async {
            final here = (itemBook['games'] as List).indexOf(g.raw);
            final v = await searchFact(context, 'Item', {
              for (final i in itemBook['items'])
                if (i['k'] != 'balls' && (here < 0 || (i['g'] as List).contains(here))) i['id']: i['n'],
            });
            if (v != null && mounted) put('item', v == 0 ? null : v);
          },
        ),
      if (g.generation > 2 || nature != null)
        OpenFact(
          'Nature',
          '',
          onTap: () async {
            final v = await pickNature(context);
            if (v != null && mounted) put('nature', v.isEmpty ? null : v);
          },
          leading: null,
          child: nature == null ? const Text('None') : natureLabel(nature),
        ),
      if (g == Game.scarlet || g == Game.violet || m['tera'] != null)
        OpenFact(
          'Tera Type',
          '',
          child: pickMenu<String>(m['tera'] ?? '', [
            ('', 'None'),
            for (final t in [...typesIn(9), 'stellar']) (t, typeName(t)),
          ], (v) => put('tera', v.isEmpty ? null : v)),
        ),
      if (hasEVs(g) && g.generation > 2) ...[
        DexHeading(
          'EVs',
          trailing: Text('$used of 510', style: Txt.headline.on(used > 510 ? Colors.red : look.secondary)),
        ),
        for (int i = 0; i < 6; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              spacing: 10,
              children: [
                SizedBox(width: 78, child: fitText(statNames[i], Txt.headline, to: Alignment.centerLeft)),
                Expanded(child: OpenBar((ev[i] ?? 0) / maxEV(g), color: statColors[i], height: 10)),
                numberEntry(
                  '${statNames[i]} EV',
                  ev[i],
                  (v) => setStat('evs', i, v, maxEV(g)),
                  most: maxEV(g),
                  width: 68,
                ),
              ],
            ),
          ),
      ],
      DexHeading(
        'IVs',
        trailing: smallButton(
          iv.every((v) => v == null) ? 'All $most' : 'Clear',
          null,
          () => put('ivs', iv.every((v) => v == null) ? List.filled(6, most) : null),
        ),
      ),
      for (final row in [0, 3])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            spacing: 10,
            children: [
              for (int i = row; i < row + 3; i++)
                Expanded(
                  child: Column(
                    spacing: 3,
                    children: [
                      fitText(statNames[i], Txt.subheadline.bold.on(look.colored ? statColors[i] : look.primary)),
                      numberEntry(
                        '${statNames[i]} IV',
                        iv[i],
                        (v) => setStat('ivs', i, v, most),
                        most: most,
                        width: 72,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      const DexHeading('Details'),
      entryRow('Nickname', m['nickname'] ?? '', (v) => put('nickname', v.isEmpty ? null : v)),
      if (genders(id).length > 1 && g.generation > 1) genderRow(m['gender'], (v) => put('gender', v)),
      switchRow('Shiny', m['shiny'] == true, (v) => put('shiny', v ? true : null)),
      if (widget.id != null) ...[
        const SizedBox(height: 14),
        OpenFact(
          'Remove from Team',
          '',
          leading: const Icon(Icons.remove_circle_outline, color: Colors.red),
          onTap: () {
            changeTeam(
              context,
              widget.team,
              (l) => l.removeWhere((x) => x['id'] == widget.id),
              '${memberName(m)} removed',
            );
            Navigator.pop(context);
          },
        ),
      ],
    ];
  }

  static String itemName(int? id) =>
      id == null ? 'None' : (itemBook['items'] as List).where((i) => i['id'] == id).firstOrNull?['n'] ?? '#$id';

  Widget moveRow(Data m, List<int> moves, int slot) {
    final look = Look.of(context), id = slot < moves.length ? moves[slot] : null;
    final move = id == null || facts['moves']['$id'] == null ? null : moveInfo(id, game);
    return Tap(
      radius: 14,
      onTap: () async {
        final v = await openPage<int>(context, MovePicker(m['pokemon'], game, moves.toSet(), id));
        if (v == null || !mounted) return;
        final next = [...moves];
        if (v == 0) {
          if (slot < next.length) next.removeAt(slot);
        } else if (!next.contains(v)) {
          slot < next.length ? next[slot] = v : next.add(v);
        }
        put('moves', next.isEmpty ? null : next);
      },
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: move == null ? look.box(.1) : look.tile(move['t']),
          borderRadius: BorderRadius.circular(14),
        ),
        child: id == null
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  Icon(Sym.add, size: 18),
                  Text('Add Move', style: Txt.headline),
                ],
              )
            : Row(
                spacing: 8,
                children: [
                  Expanded(child: fitText(move?['n'] ?? '#$id', Txt.headline.on(look.ink), to: Alignment.centerLeft)),
                  Text('${move?['p'] ?? _actionName(move?['c'] ?? '')}', style: Txt.headline.on(look.ink)),
                ],
              ),
      ),
    );
  }
}

/// The groups of games a Pokémon has moves in.
Set<int> learnGroups(int id) => {
  ...List<int>.from(facts['pokemon']['$id']?['l'] ?? facts['pokemon']['${dex(id)}']?['l'] ?? const []),
};

/// The moves a Pokémon learns in a game; 0 clears.
class MovePicker extends StatefulWidget {
  const MovePicker(this.id, this.game, this.taken, this.chosen, {super.key});
  final int id;
  final Game game;
  final Set<int> taken;
  final int? chosen;
  @override
  State<MovePicker> createState() => _MovePickerState();
}

class _MovePickerState extends State<MovePicker> {
  String search = '';
  Map? learnset;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || groupIndex(widget.game) < 0) return;
      try {
        learnset = await gameFile(AppScope.of(context).folder, learnPath(widget.game));
      } catch (_) {
        // Then every move is offered.
      }
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final own = learnset == null ? <int>{} : ownMoves(learnset!, widget.id), look = Look.of(context);
    final gen = widget.game.generation;
    final ids = [
      for (final e in (facts['moves'] as Map).entries)
        if (own.isEmpty || widget.id == 235 ? (e.value['g'] ?? 1) <= gen : own.contains(int.parse(e.key)))
          if (search.isEmpty ||
              '${e.value['n']}'.matchesSearch(search) ||
              '${e.value['en'] ?? ''}'.matchesSearch(search))
            int.parse(e.key),
    ]..sort((a, b) => '${facts['moves']['$a']?['n']}'.compareTo('${facts['moves']['$b']['n']}'));
    return OpenPage(
      title: 'Moves',
      types: typesOf(widget.id),
      pullsSearch: false,
      topRoom: 34,
      actions: [
        BarButton('Clear', Sym.delete, widget.chosen == null ? null : () => Navigator.pop(context, 0), text: true),
      ],
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          const OpenTitle('Moves'),
          OpenSearch(hint: 'Move', text: search, change: (v) => setState(() => search = v)),
        ],
      ),
      slivers: [
        SliverList.builder(
          itemCount: ids.length,
          itemBuilder: (c, i) {
            final move = moveInfo(ids[i], widget.game), taken = widget.taken.contains(ids[i]);
            return Opacity(
              opacity: taken && ids[i] != widget.chosen ? .4 : 1,
              child: Tap(
                onTap: taken ? null : () => Navigator.pop(context, ids[i]),
                child: SizedBox(
                  height: 46,
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(child: fitText(move['n'] ?? '', Txt.headline, to: Alignment.centerLeft)),
                      Text('${move['p'] ?? _actionName(move['c'] ?? '')}', style: Txt.subheadline.on(look.secondary)),
                      TypeBadge(move['t']),
                      if (taken) Icon(Sym.check, size: 18),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Everything a Pokémon learns, its earlier stages' moves included.
Set<int> ownMoves(Map learnset, int id) {
  final out = <int>{}, d = Pokedex.shared;
  int? now = id;
  while (now != null) {
    final Map row = learnset['pokemon']['$now'] ?? learnset['pokemon']['${dex(now)}'] ?? {};
    for (final e in row.entries) {
      if (e.value is! List) continue;
      for (final v in e.value) {
        if (v is int) out.add(v);
        if (v is List && v.length > 1 && v[1] is int) out.add(v[1]);
      }
    }
    now = d.parent(dex(now));
  }
  return out;
}

Future<String?> pickNature(BuildContext c) => openPage<String>(
  c,
  OpenPage(
    title: 'Nature',
    types: const ['psychic', 'fairy'],
    pullsSearch: false,
    children: [
      Builder(
        builder: (ctx) => Column(
          children: [
            OpenFact('None', '', onTap: () => Navigator.pop(ctx, '')),
            for (final n in natures)
              OpenFact('', '', leading: natureLabel(n), onTap: () => Navigator.pop(ctx, n['id'])),
          ],
        ),
      ),
    ],
  ),
);

/// A team from Pokémon Showdown text.
class ShowdownImport extends StatefulWidget {
  const ShowdownImport({super.key, this.start});

  /// The save file it starts with.
  final String? start;
  @override
  State<ShowdownImport> createState() => _ImportState();
}

class _ImportState extends State<ShowdownImport> {
  String text = '', name = '';
  late String? profile = widget.start;
  Game? chosen;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), p = s.data.profiles.where((p) => p['id'] == profile).firstOrNull;
    final game = chosen ?? s.lastGame, into = Game.fromRaw(p?['game']) ?? game;
    final read = Showdown.read(text, into);
    void change(String v) => setState(() {
      // The name in the text, unless you typed your own.
      if (name.isEmpty || name == Showdown.read(text, into).name) name = Showdown.read(v, into).name ?? '';
      text = v;
    });
    return OpenForm(
      title: 'Import',
      types: const ['psychic', 'dark'],
      changed: text.isNotEmpty,
      button: 'Add Team',
      icon: Sym.add,
      onButton: read.members.isEmpty
          ? null
          : () {
              final team = newTeam(name.trim(), game, read.members);
              linkTeam(team, p, s.data.teams);
              _addTeam(context, team);
              Navigator.pop(context);
            },
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Opacity(opacity: .75, child: Text('Import', style: Txt.headline)),
          const OpenTitle('Showdown'),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: read.found > 0
                    ? bigCount('${read.members.length}', 'of ${read.found} recognized', size: 50)
                    : const SizedBox(),
              ),
              MenuPill('Paste', Sym.paste, () async {
                final v = await Clipboard.getData(Clipboard.kTextPlain);
                if (v?.text != null && mounted) change(v!.text!);
              }),
            ],
          ),
        ],
      ),
      children: [
        Entry(
          text,
          change,
          label: 'Showdown Text',
          lines: 10,
          fills: true,
          style: Txt.subheadline.copyWith(fontFamily: onWindows ? 'Consolas' : 'monospace'),
        ),
        if (read.unknown.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                const Icon(Icons.warning, size: 18, color: systemOrange),
                Expanded(
                  child: Text(
                    'Not recognized: ${read.unknown.join(', ')}',
                    style: Txt.subheadline.bold.on(systemOrange),
                  ),
                ),
              ],
            ),
          ),
        if (read.members.isNotEmpty) ...[
          const DexHeading('Team'),
          _tiles(context, [for (final m in read.members) TeamTile(m, true)]),
        ],
        const DexHeading('Goes To'),
        ..._teamFields(
          context,
          name: name,
          profile: profile,
          game: game,
          setName: (v) => setState(() => name = v),
          setProfile: (v) => setState(() => profile = v),
          setGame: (v) => setState(() => chosen = v),
        ),
      ],
    );
  }
}

/// A small filled button on the page's colors.
class MenuPill extends StatelessWidget {
  const MenuPill(this.title, this.icon, this.run, {super.key});
  final String title;
  final IconData icon;
  final VoidCallback run;
  @override
  Widget build(BuildContext context) => Tap(
    radius: 20,
    onTap: run,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          Icon(icon, size: 17, color: Colors.white),
          Text(title, style: Txt.headline.on(Colors.white)),
        ],
      ),
    ),
  );
}

/// A team or one Pokémon as Showdown text, to copy or share.
class ShowdownExport extends StatefulWidget {
  const ShowdownExport(this.members, this.game, {super.key});
  final List<Data> members;
  final Game game;
  @override
  State<ShowdownExport> createState() => _ExportState();
}

class _ExportState extends State<ShowdownExport> {
  bool copied = false;
  @override
  Widget build(BuildContext context) {
    final text = Showdown.write(widget.members, widget.game);
    return OpenForm(
      title: 'Export',
      types: const ['psychic', 'dark'],
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Opacity(opacity: .75, child: Text('Export', style: Txt.headline)),
          const OpenTitle('Showdown'),
        ],
      ),
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: wideButton(copied ? 'Copied' : 'Copy', copied ? Sym.check : Sym.copy, () {
                Clipboard.setData(ClipboardData(text: text));
                setState(() => copied = true);
              }, filled: true),
            ),
            if (sharesFiles)
              Expanded(child: wideButton('Share', Sym.share, () => SharePlus.instance.share(ShareParams(text: text)))),
          ],
        ),
        const SizedBox(height: 14),
        OpenCard(
          radius: 14,
          child: SizedBox(
            width: double.infinity,
            child: SelectableText(
              text.trim(),
              style: Txt.subheadline
                  .copyWith(fontFamily: onWindows ? 'Consolas' : 'monospace')
                  .on(Look.of(context).primary),
            ),
          ),
        ),
      ],
    );
  }
}

/// Where Pokémon are being picked for a team: '' = the Collection, else the save file's id; null = nowhere.
final pickingTeam = ValueNotifier<String?>(null);

/// The bar at the bottom while picking: the six places and the button that opens the form.
class TeamPickBar extends StatelessWidget {
  const TeamPickBar(this.members, {super.key, required this.remove, required this.stop, this.profile});
  final List<Data> members;
  final ValueChanged<int> remove;
  final VoidCallback stop;
  final String? profile;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Material(
      color: Color.alphaBlend(look.primary.withValues(alpha: .06), look.page),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Row(
                spacing: 6,
                children: [
                  for (int i = 0; i < teamSize; i++)
                    Expanded(
                      child: SizedBox(
                        height: 54,
                        child: i < members.length
                            ? Tap(
                                radius: 14,
                                label: 'Remove ${memberName(members[i])}',
                                onTap: () => remove(i),
                                child: monFill(
                                  members[i]['pokemon'],
                                  radius: 14,
                                  child: Center(
                                    child: SpriteView(
                                      id: members[i]['pokemon'],
                                      shiny: members[i]['shiny'] == true,
                                      size: 48,
                                    ),
                                  ),
                                ),
                              )
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  color: look.box(.08),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                      ),
                    ),
                ],
              ),
              Row(
                spacing: 8,
                children: [
                  RoundIcon(Sym.close, tip: 'Cancel', onTap: stop),
                  Expanded(
                    child: OpenButton('New Team', Icons.groups, () async {
                      final made = await openForm<bool>(
                        context,
                        TeamForm(
                          start: profile,
                          members: members,
                          from: TeamPick.game(members, AppScope.of(context).records),
                        ),
                      );
                      if (made == true) stop();
                    }),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
