part of 'features.dart';

Future<void> createProfile(BuildContext context) async {
  final store = AppScope.of(context);
  final games = Game.values.where((g) => regions.containsKey(g.raw));
  Game game = games.contains(store.lastGame) ? store.lastGame : games.first;
  String name = '';
  bool region = false;
  int cover = 0;
  final trainer = <String, dynamic>{};
  String goal = 'regional';
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('New Profile'),
        scrollable: true,
        content: Column(
          children: [
            choice(
              'Game',
              game.raw,
              gameNames(games),
              (v) => set(() {
                game = Game.fromRaw(v)!;
                goal = 'regional';
              }),
            ),
            SwitchListTile(
              title: Text('Show As · ${regionOf(game)}'),
              value: region,
              onChanged: (v) => set(() => region = v),
            ),
            ListTile(
              title: Text(cover == 0 ? 'Choose Cover' : Pokedex.shared.name(cover)),
              onTap: () async {
                final id = await pickPokemon(c);
                if (c.mounted && id != null) set(() => cover = id);
              },
            ),
            const SectionHeader('Trainer'),
            ...trainerFields(trainer, () => set(() {})),
            choice('Goal', goal, goalNames(game), (v) => set(() => goal = v)),
            TextField(
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: (v) => name = v.trim(),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => discard(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Done')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final p = <String, dynamic>{
    ...fresh(),
    'game': game.raw,
    if (trainer.isNotEmpty) 'trainer': trainer,
    if (region) 'asRegion': true,
    if (cover != 0) 'cover': cover,
    'name': name.isEmpty ? game.displayName : name,
    'goal': goal,
    'newOnly': goal == 'new',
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
            leading: profileCover(p, Game.fromRaw(p['game'])!),
            title: Text(profileTitle(p)),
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
    final boxes = s.local('profileBoxes') == '1';
    final progress = Progress(p, s.records, only: boxMode(s)), game = Game.fromRaw(p['game'])!;
    return Scaffold(
      appBar: AppBar(
        leading: widget.embedded ? profilesMenu(context) : null,
        title: Text(profileTitle(p)),
        actions: [
          IconButton(
            icon: Icon(saveFilter(s).isEmpty ? Icons.filter_alt_outlined : Icons.filter_alt),
            onPressed: () => openPage(context, const FilterSheet(mode: CollectionMode.shiny, profile: true)),
          ),
          PopupMenuButton<String>(
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'slots', child: Text('Own Slots')),
              CheckedPopupMenuItem(value: 'boxes', checked: boxes, child: const Text('Boxes')),
              CheckedPopupMenuItem(
                value: 'list',
                checked: s.local('profileBoxes') == 'list',
                child: const Text('List'),
              ),
              CheckedPopupMenuItem(
                value: 'grid',
                checked: !boxes && s.local('profileBoxes') != 'list',
                child: const Text('Grid'),
              ),
              CheckedPopupMenuItem(
                value: 'region',
                checked: p['asRegion'] == true,
                child: Text('Show As · ${regionOf(game)}'),
              ),
              const PopupMenuItem(value: 'cover', child: Text('Choose Cover')),
              const PopupMenuItem(value: 'resetCover', child: Text('Reset Cover')),
              const PopupMenuItem(value: 'gen', child: Text('Edit Profile')),
              const PopupMenuItem(value: 'places', child: Text("What's Missing")),
              const PopupMenuItem(value: 'tm', child: Text('TM Checklist')),
              CheckedPopupMenuItem(value: 'missing', checked: missing, child: const Text('Missing Only')),
              const PopupMenuItem(value: 'trainer', child: Text('Trainer')),
              const PopupMenuItem(value: 'rename', child: Text('Rename')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
            onSelected: (v) async {
              if (v == 'region') {
                p['asRegion'] = p['asRegion'] != true;
                await s.save();
                return;
              }
              if (v == 'cover' || v == 'resetCover') {
                final id = v == 'cover' ? await pickPokemon(context) : 0;
                if (id != null) {
                  p['cover'] = id;
                  await s.save();
                }
                return;
              }
              if (v == 'slots') slotOptions(context);
              if (v == 'list') s.setLocal('profileBoxes', 'list');
              if (v == 'boxes' || v == 'grid') s.setLocal('profileBoxes', v == 'boxes' ? '1' : '');
              if (v == 'places') openPage(context, MissingPage(p));
              if (v == 'tm') openPage(context, MachinePage(p));
              if (v == 'gen') {
                final key = await showDialog<String>(
                  context: context,
                  builder: (c) => SimpleDialog(
                    title: const Text('Goal'),
                    children: [
                      for (final e in goalNames(game).entries)
                        ListTile(
                          title: Text(e.value),
                          selected: goalOf(p) == e.key,
                          onTap: () => Navigator.pop(c, e.key),
                        ),
                    ],
                  ),
                );
                if (key != null) {
                  p['goal'] = key;
                  p['newOnly'] = key == 'new';
                  await s.save();
                }
              }
              if (v == 'missing') {
                s.setLocal('profileMissingOnly', missing ? '' : '1');
              }
              if (v == 'trainer' && context.mounted) {
                final d = Data.from(p['trainer'] ?? {});
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => StatefulBuilder(
                    builder: (c, set) => AlertDialog(
                      title: const Text('Trainer'),
                      scrollable: true,
                      content: Column(children: trainerFields(d, () => set(() {}))),
                      actions: [TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Done'))],
                    ),
                  ),
                );
                if (ok == true) {
                  p['trainer'] = d;
                  await s.save();
                }
              }
              if (v == 'rename' && context.mounted) {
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
            leading: profileCover(p, game),
            title: gameText(game, text: '${game.displayName} · ${progress.label}'),
            subtitle: Text(
              'Owned ${progress.owned.intersection(progress.total).length} · Registered ${progress.registered.intersection(progress.total).length}',
            ),
          ),
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search'),
            onChanged: (v) => setState(() => query = v.toLowerCase()),
          ),
          Expanded(
            child: Boxes(key: ValueKey(widget.id), profile: p, query: query, grid: !boxes),
          ),
        ],
      ),
    );
  }
}
