part of 'features.dart';

Future<void> createProfile(BuildContext context) async {
  final store = AppScope.of(context);
  final games = Game.values.where((g) => regions.containsKey(g.raw));
  Game game = games.contains(store.lastGame) ? store.lastGame : games.first;
  String name = '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('New Profile'),
        scrollable: true,
        content: Column(
          children: [
            choice('Game', game.raw, gameNames(games), (v) => set(() => game = Game.fromRaw(v)!)),
            TextField(
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: (v) => name = v.trim(),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Create')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final p = <String, dynamic>{
    ...fresh(),
    'game': game.raw,
    'name': name.isEmpty ? game.displayName : name,
    'registered': <int>[],
  };
  final records = store.records.where((r) => r.game == game && r.extra['profileID'] == null).toList();
  if (records.isNotEmpty) {
    final add = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Add your ${records.length} catches from ${game.displayName} to this profile?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Not Now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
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

Widget profilesMenu(BuildContext c) {
  final store = AppScope.of(c);
  return PopupMenuButton<String>(
    tooltip: 'Game Profiles',
    icon: const Icon(Icons.sports_esports_outlined),
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'global', child: Text('Global')),
      for (final p in store.data.profiles)
        PopupMenuItem(value: p['id'], child: Text("${p['name']} · ${Game.fromRaw(p['game'])!.displayName}")),
      const PopupMenuItem(value: 'new', child: Text('New Profile')),
    ],
    onSelected: (id) {
      if (id == 'new') {
        createProfile(c);
      } else {
        store.setLocal('collectionScope', id);
      }
    },
  );
}

Widget playing(BuildContext c) {
  final s = AppScope.of(c), profiles = s.data.profiles;
  if (profiles.isEmpty) return const SizedBox.shrink();
  final id = s.local('playing');
  final p = id == 'hide' ? null : profiles.where((p) => p['id'] == id).firstOrNull ?? profiles.first;
  return Column(
    children: [
      ListTile(
        title: const Text('Playing'),
        trailing: PopupMenuButton<String>(
          onSelected: (v) => s.setLocal('playing', v),
          itemBuilder: (_) => [
            for (final row in profiles) PopupMenuItem(value: row['id'], child: Text(row['name'])),
            const PopupMenuItem(value: 'hide', child: Text('Hide')),
          ],
        ),
      ),
      if (p != null)
        Card(
          child: ListTile(
            leading: gameImage(Game.fromRaw(p['game'])!),
            title: Text(p['name']),
            subtitle: Text(Progress(p, s.records).label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openPage(c, ProfilePage(p['id'])),
          ),
        ),
    ],
  );
}

class ProfilePage extends StatefulWidget {
  const ProfilePage(this.id, {super.key, this.embedded = false});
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
    if (p == null) return Scaffold(appBar: AppBar(title: const Text('Global')));
    final missing = s.local('profileMissingOnly') == '1';
    final progress = Progress(p, s.records), game = Game.fromRaw(p['game'])!;
    bool done(int id) => progress.owned.contains(id) || progress.registered.contains(id);
    final dexData = Pokedex.shared;
    final rows = <WidgetBuilder>[];
    for (final section in regions[game.raw]['sections']) {
      final ids = List<int>.from(section['species']);
      final visible = ids
          .where((id) => (!missing || !done(id)) && ('${dexData.name(id)} $id').toLowerCase().contains(query))
          .toList();
      if (visible.isEmpty) continue;
      final counted = ids.where(progress.total.contains);
      rows.add((_) => SectionHeader("${section['name']} · ${counted.where(done).length} / ${counted.length}"));
      for (final id in visible) {
        rows.add((ctx) {
          final owned = progress.owned.contains(id), manual = p['registered'].contains(id);
          final hint = done(id) ? null : exclusive(game, id);
          return ListTile(
            leading: SpriteView(id: id, shiny: false, dimmed: !done(id), size: 44),
            title: Text(dexData.name(id)),
            subtitle: Text(
              owned
                  ? 'Owned'
                  : done(id)
                  ? 'Registered'
                  : hint ?? 'Missing',
            ),
            trailing: owned ? const Icon(Icons.check_circle) : null,
            onTap: () => showModalBottomSheet<void>(
              context: ctx,
              builder: (c) => SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final shiny in [false, true])
                      ListTile(
                        title: Text(shiny ? 'Add Shiny' : 'Add Catch'),
                        onTap: () {
                          Navigator.pop(c);
                          openPage(ctx, AddPokemonScreen(pokemonID: id, isShiny: shiny, profile: p));
                        },
                      ),
                    if (!owned)
                      ListTile(
                        title: Text(manual ? 'Unmark as Registered' : 'Mark as Registered'),
                        onTap: () {
                          final list = List<int>.from(p['registered']);
                          if (manual) {
                            list.remove(id);
                          } else {
                            list.add(id);
                          }
                          p['registered'] = list..sort();
                          s.save();
                          Navigator.pop(c);
                        },
                      ),
                    ListTile(
                      title: const Text('Show Catches'),
                      onTap: () {
                        Navigator.pop(c);
                        openPage(
                          ctx,
                          Scaffold(
                            appBar: AppBar(title: Text(dexData.name(id))),
                            body: ListView(
                              children: [
                                for (final r in s.records)
                                  if (r.extra['profileID'] == widget.id &&
                                      (dex(r.currentPokemonID) == id || dex(r.pokemonID) == id))
                                    ListTile(
                                      title: RecordRow(record: r),
                                      onTap: () => openPage(context, RecordDetailScreen(recordID: r.id)),
                                    ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        });
      }
    }
    return Scaffold(
      appBar: AppBar(
        leading: widget.embedded ? profilesMenu(context) : null,
        title: Text(p['name']),
        actions: [
          PopupMenuButton<String>(
            itemBuilder: (_) => [
              CheckedPopupMenuItem(value: 'missing', checked: missing, child: const Text('Missing Only')),
              const PopupMenuItem(value: 'rename', child: Text('Rename')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
            onSelected: (v) async {
              if (v == 'missing') {
                s.setLocal('profileMissingOnly', missing ? '' : '1');
              }
              if (v == 'rename') {
                final name = await askText(context, 'Rename', p['name']);
                if (name != null) {
                  p['name'] = name;
                  await s.save();
                }
              }
              if (v == 'delete' &&
                  context.mounted &&
                  await confirm(context, 'Delete profile? Catches will be kept.', ['Delete']) != null) {
                await s.deleteProfile(widget.id);
                if (context.mounted && !widget.embedded) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          ListTile(
            leading: gameImage(game),
            title: Text('${game.displayName} · ${progress.label}'),
            subtitle: Text(
              'Owned ${progress.owned.intersection(progress.total).length} · Registered ${progress.registered.intersection(progress.total).length}',
            ),
          ),
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search'),
            onChanged: (v) => setState(() => query = v.toLowerCase()),
          ),
          Expanded(
            child: ListView.builder(itemCount: rows.length, itemBuilder: (c, i) => rows[i](c)),
          ),
        ],
      ),
    );
  }
}
