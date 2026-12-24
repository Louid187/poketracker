part of 'features.dart';

const priorities = {'high': 'High', 'medium': 'Medium', 'low': 'Low'};
Future<void> wishEditor(BuildContext context, {int? target, Data? existing}) async {
  final s = AppScope.of(context);
  final row = <String, dynamic>{...fresh(), 'priority': 'medium', 'notes': '', 'pokemonID': ?target, ...?existing};
  final selected = wishNames(s);
  final memberships = <String>{...?((row['lists'] as List?)?.cast<String>())};
  if (existing == null && selected.contains(s.local('wishFilter'))) memberships.add(s.local('wishFilter'));
  final save = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) {
        final id = row['pokemonID'];
        return AlertDialog(
          title: Text(existing == null ? 'Add Wish' : 'Edit Wish'),
          scrollable: true,
          content: SizedBox(
            width: 370,
            child: Column(
              children: [
                ListTile(
                  title: Text(id == null ? 'Choose Pokémon' : Pokedex.shared.name(id)),
                  leading: id == null ? null : SpriteView(id: id, size: 42),
                  onTap: () async {
                    final picked = await pickPokemon(c);
                    if (picked != null && c.mounted) set(() => row['pokemonID'] = picked);
                  },
                ),
                choice('Game', row['game'] ?? '', {
                  '': 'Any',
                  ...gameNames(Game.values),
                }, (v) => set(() => put(row, 'game', v))),
                ballChoice(
                  row,
                  () => set(() {
                    if (row['ball'] == null && existing?['ball'] != null) row['ball'] = '';
                  }),
                ),
                for (final name in selected)
                  CheckboxListTile(
                    title: Text(name),
                    value: memberships.contains(name),
                    onChanged: (v) => set(() {
                      if (v == true) {
                        memberships.add(name);
                      } else {
                        memberships.remove(name);
                      }
                    }),
                  ),
                choice('Priority', row['priority'], priorities, (v) => set(() => row['priority'] = v)),
                TextFormField(
                  initialValue: row['notes'],
                  decoration: const InputDecoration(labelText: 'Notes'),
                  onChanged: (v) => row['notes'] = v.trim(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => discard(c), child: const Text('Cancel')),
            FilledButton(onPressed: id == null ? null : () => Navigator.pop(c, true), child: const Text('Done')),
          ],
        );
      },
    ),
  );
  if (save == true) {
    if (memberships.isNotEmpty || row.containsKey('lists')) row['lists'] = memberships.toList()..sort();
    if (locks['always']?.contains(row['pokemonID']) == true &&
        context.mounted &&
        await confirm(context, 'This Pokémon can never be shiny.', ['Add Anyway']) == null) {
      return;
    }
    if (existing == null) {
      s.data.wishes.add(row);
      if (context.mounted) {
        added(context, () {
          s.data.wishes.remove(row);
          s.save();
        });
      }
    } else {
      existing
        ..clear()
        ..addAll(row);
    }
    await s.save();
  }
}

Widget wishlistCard(BuildContext c) {
  final s = AppScope.of(c);
  if (s.data.wishes.isEmpty && s.data.cards.isEmpty) return const SizedBox.shrink();
  final open = s.data.wishes.where((w) => !fulfilled(w, s.records)).length;
  return Card(
    child: ListTile(
      leading: const Icon(Icons.star_outline),
      title: const Text('Wishlist'),
      subtitle: Text('$open wishes · ${s.data.cards.length} bingo cards'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openPage(c, const Wishlist()),
    ),
  );
}

class Wishlist extends StatefulWidget {
  const Wishlist({super.key});
  @override
  State<Wishlist> createState() => _WishState();
}

class _WishState extends State<Wishlist> {
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final bingo = s.local('wishlistMode') == 'bingo';
    final active =
        s.data.cards.where((v) => v['id'] == s.local('card')).firstOrNull ??
        s.data.cards.lastOrNull ??
        <String, dynamic>{};
    final names = wishNames(s);
    final current = names.contains(s.local('wishFilter')) ? s.local('wishFilter') : '';
    final wishes =
        [
          for (final w in s.data.wishes)
            if (current == '' || w['lists']?.contains(current) == true) w,
        ]..sort(
          (a, b) => priorities.keys
              .toList()
              .indexOf(a['priority'])
              .compareTo(priorities.keys.toList().indexOf(b['priority'])),
        );
    final top = wishes.where((w) => !fulfilled(w, s.records)).firstOrNull;
    (Game, HuntMethod, Odds)? best(Data w) {
      final e = Pokedex.shared.entry(w['pokemonID']);
      if (e == null) return null;
      return ranking(encounters(context), e, only: Game.fromRaw(w['game'])).firstOrNull;
    }

    final offer = bingo || top == null ? null : best(top);
    void start(Data w) {
      final row = best(w);
      startHunt(
        context,
        NewHuntScreen(target: w['pokemonID'], initialGame: row?.$1 ?? Game.fromRaw(w['game']), initialMethod: row?.$2),
      );
    }

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: facets(context, Colors.amber),
        title: const Text('Wishlist'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => bingo ? openPage(context, const BingoEditor()) : wishEditor(context),
          ),
        ],
      ),
      body: ListView(
        children: [
          if (!bingo)
            Wrap(
              spacing: 6,
              children: [
                for (final n in ['', ...names])
                  GestureDetector(
                    onLongPress: n.isEmpty ? null : () => editList(context, n),
                    child: ChoiceChip(
                      label: Text(n.isEmpty ? 'All' : n),
                      selected: n == current,
                      onSelected: (_) => s.setLocal('wishFilter', n),
                    ),
                  ),
                IconButton(
                  tooltip: 'New List',
                  icon: const Icon(Icons.playlist_add),
                  onPressed: () => editList(context, ''),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('List')),
                ButtonSegment(value: true, label: Text('Bingo')),
              ],
              selected: {bingo},
              onSelectionChanged: (v) => s.setLocal('wishlistMode', v.first ? 'bingo' : 'list'),
            ),
          ),
          if (!bingo && top != null)
            coloredPanel(
              context,
              typeColor(Pokedex.shared.entry(top['pokemonID'])?.types.firstOrNull),
              Center(
                child: Column(
                  children: [
                    SpriteView(id: top['pokemonID'], size: 108),
                    Text(Pokedex.shared.name(top['pokemonID']), style: Theme.of(context).textTheme.headlineSmall),
                    if (offer != null) ...[
                      gameText(offer.$1),
                      Text('${offer.$2.nameIn(offer.$1)} · ${offer.$3.label}'),
                    ],
                    FilledButton(onPressed: () => start(top), child: const Text('Start Hunt')),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            ),
          if (!bingo && wishes.isEmpty) ListTile(title: const Text('Add Wish'), onTap: () => wishEditor(context)),
          if (!bingo)
            for (final priority in priorities.keys)
              if (wishes.any((w) => w['priority'] == priority)) ...[
                SectionHeader(priorities[priority]!),
                for (final w in wishes.where((w) => w['priority'] == priority))
                  ListTile(
                    leading: SpriteView(id: w['pokemonID'], size: 48),
                    title: Text(Pokedex.shared.name(w['pokemonID'])),
                    subtitle: Text(
                      [
                        if (fulfilled(w, s.records)) 'Caught',
                        if ((w['ball'] ?? '') != '')
                          balls.where((b) => b['id'] == w['ball']).firstOrNull?['name'] ?? w['ball'],
                        ?Game.fromRaw(w['game'])?.displayName,
                        if (w['notes'] != '') w['notes'],
                      ].join(' · '),
                    ),
                    onTap: () => openPage(
                      context,
                      PokemonPage(w['pokemonID'], game: Game.fromRaw(w['game']), initialShiny: true),
                    ),
                    onLongPress: () => quickActions(context, w['pokemonID'], game: Game.fromRaw(w['game'])),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Start Hunt',
                          icon: const Icon(Icons.track_changes),
                          onPressed: () => start(w),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            if (await confirm(context, 'Delete wish?', ['Delete']) != null) {
                              s.data.wishes.remove(w);
                              s.save();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
              ],
          if (bingo && s.data.cards.isEmpty)
            ListTile(title: const Text('New Bingo Card'), onTap: () => openPage(context, const BingoEditor())),
          if (bingo && s.data.cards.isNotEmpty) ...[
            if (s.data.cards.length > 1)
              choice('Card', active['id'], {
                for (final card in s.data.cards) card['id']: card['name'],
              }, (v) => s.setLocal('card', v)),
            bingoCard(context, s, active),
          ],
        ],
      ),
    );
  }
}

Widget bingoCard(BuildContext c, AppStore s, Data card) {
  final ids = shinyIDs(s.records, game: card['game'], since: card['countFrom'])..add(0);
  final cells = List<int>.from(card['cells']);
  final hits = cells.map(ids.contains).toList();
  final n = lines(hits, card['size']);
  return Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Card(
        child: Column(
          children: [
            ListTile(
              leading: IconButton(
                tooltip: 'Card Settings',
                icon: const Icon(Icons.tune),
                onPressed: () => cardSettings(c, s, card),
              ),
              title: Text(card['name']),
              subtitle: Text(
                '${hits.where((x) => x).length} / ${cells.length} · $n lines${hits.every((x) => x) ? " · Full Card!" : ""}',
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirm(c, 'Delete card?', ['Delete']) != null) {
                    s.data.cards.remove(card);
                    s.save();
                  }
                },
              ),
            ),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: card['size'],
              children: [
                for (final (i, id) in cells.indexed)
                  Card(
                    color: ids.contains(id) ? Theme.of(c).colorScheme.primaryContainer : null,
                    child: id == 0
                        ? IconButton(
                            tooltip: 'Choose Pokémon',
                            icon: const Icon(Icons.star),
                            onPressed: () => changeCell(c, s, card, i),
                          )
                        : InkWell(
                            onTap: () =>
                                openPage(c, PokemonPage(id, game: Game.fromRaw(card['game']), initialShiny: true)),
                            onLongPress: () => changeCell(c, s, card, i),
                            child: Column(
                              children: [
                                Expanded(
                                  child: SpriteView(id: id, dimmed: !ids.contains(id)),
                                ),
                                Text(
                                  Pokedex.shared.name(id),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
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

class BingoEditor extends StatefulWidget {
  const BingoEditor({super.key});
  @override
  State<BingoEditor> createState() => _BingoState();
}

class _BingoState extends State<BingoEditor> {
  int size = 3, gen = 1;
  String pool = 'all', name = '', game = '', source = 'gold';
  bool free = true, missing = false, earlier = true;
  final manual = <int, int>{};
  bool center(int i) => free && size.isOdd && i == size * size ~/ 2;
  void create() {
    final s = AppScope.of(context);
    final owned = shinyIDs(s.records);
    final wish = {for (final w in s.data.wishes) w['pokemonID']};
    final candidates = [
      for (final e in Pokedex.shared.entries)
        if ((pool == 'wish' || (e.form == null && locks['always']?.contains(e.id) != true)) &&
            (!missing || !owned.contains(e.id)) &&
            (switch (pool) {
              'wish' => wish.contains(e.id),
              'gen' => e.generation == gen,
              'game' => availability[source]?.contains(e.id) == true,
              _ => true,
            }))
          e.id,
    ]..shuffle();
    final cells = [
      for (int i = 0; i < size * size; i++)
        center(i)
            ? 0
            : pool == 'manual'
            ? manual[i] ?? 0
            : candidates.isEmpty
            ? 0
            : candidates.removeLast(),
    ];
    final card = fresh();
    s.data.cards.add({
      ...card,
      'name': name.isEmpty ? 'Shiny Bingo' : name,
      'size': size,
      'cells': cells,
      if (game != '') 'game': game,
      if (!earlier) 'countFrom': formatDate(DateUtils.dateOnly(DateTime.now())),
    });
    s.setLocal('card', card['id']);
    s.save();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('New Bingo Card'),
      actions: [TextButton(onPressed: create, child: const Text('Done'))],
    ),
    body: ListView(
      children: [
        TextRow(hint: 'Name', value: name, onChanged: (v) => name = v.trim()),
        choice('Size', '$size', {
          for (final i in [3, 4, 5]) '$i': '$i × $i',
        }, (v) => setState(() => size = int.parse(v))),
        if (size.isOdd) SwitchRow(title: 'Free Centre', value: free, onChanged: (v) => setState(() => free = v)),
        choice('Pool', pool, {
          'all': 'All Pokémon',
          'wish': 'Wishlist',
          'gen': 'Generation',
          'game': 'Game',
          'manual': 'Choose Manually',
        }, (v) => setState(() => pool = v)),
        if (pool == 'gen')
          choice('Generation', '$gen', {
            for (final i in Pokedex.generations) '$i': 'Generation $i',
          }, (v) => setState(() => gen = int.parse(v))),
        if (pool == 'game') choice('From Game', source, gameNames(encounterGames), (v) => setState(() => source = v)),
        if (pool != 'manual')
          SwitchRow(title: 'Missing Only', value: missing, onChanged: (v) => setState(() => missing = v)),
        choice('Count Shinies From', game, {
          '': 'Any Game',
          ...gameNames(Game.values),
        }, (v) => setState(() => game = v)),
        SwitchRow(title: 'Count Earlier Shinies', value: earlier, onChanged: (v) => setState(() => earlier = v)),
        if (pool == 'manual')
          for (int i = 0; i < size * size; i++)
            if (!center(i))
              ListTile(
                title: Text('Cell ${i + 1}'),
                trailing: Text(manual[i] == null ? 'Choose' : Pokedex.shared.name(manual[i]!)),
                onTap: () async {
                  final id = await pickPokemon(context);
                  if (id != null) setState(() => manual[i] = id);
                },
              ),
      ],
    ),
  );
}

Future<void> changeCell(BuildContext context, AppStore store, Data card, int i) async {
  final int id = card['cells'][i];
  final game = Game.fromRaw(card['game']);
  final action = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final label in [
            if (id != 0) ...[
              'Start Hunt',
              if (!store.data.wishes.any((w) => w['pokemonID'] == id)) 'Add to Wishlist',
              'View Pokémon',
              'Make Free',
            ],
            'Choose Pokémon',
          ])
            ListTile(title: Text(label), onTap: () => Navigator.pop(c, label)),
        ],
      ),
    ),
  );
  if (!context.mounted || action == null) return;
  switch (action) {
    case 'Start Hunt':
      await startHunt(context, NewHuntScreen(target: id, initialGame: game));
    case 'View Pokémon':
      await openPage(context, PokemonPage(id, game: game, initialShiny: true));
    case 'Add to Wishlist':
      store.data.wishes.add({
        ...fresh(),
        'pokemonID': id,
        'priority': 'medium',
        'notes': '',
        if (game != null) 'game': game.raw,
      });
      await store.save();
    default:
      final next = action == 'Make Free' ? 0 : await pickPokemon(context);
      if (next != null) {
        card['cells'] = List<int>.from(card['cells'])..[i] = next;
        await store.save();
      }
  }
}

Future<void> cardSettings(BuildContext context, AppStore store, Data card) async {
  final draft = Data.of(card);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Card Settings'),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: Column(
            children: [
              TextFormField(
                initialValue: draft['name'],
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (v) {
                  if (v.trim().isNotEmpty) draft['name'] = v.trim();
                },
              ),
              choice('Game', draft['game'] ?? '', {
                '': 'Any',
                ...gameNames(Game.values),
              }, (v) => set(() => put(draft, 'game', v))),
              SwitchRow(
                title: 'All Shinies',
                value: draft['countFrom'] == null,
                onChanged: (v) =>
                    set(() => put(draft, 'countFrom', v ? '' : formatDate(DateUtils.dateOnly(DateTime.now())))),
              ),
              if (draft['countFrom'] != null)
                DateField(
                  title: 'Count From',
                  date: parseDate(draft['countFrom']),
                  onChanged: (v) => set(() => draft['countFrom'] = formatDate(v)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Done')),
        ],
      ),
    ),
  );
  if (ok == true) {
    card
      ..clear()
      ..addAll(draft);
    await store.save();
  }
}
