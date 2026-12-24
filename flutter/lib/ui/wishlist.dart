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
                  decoration: InputDecoration(labelText: 'Notes'),
                  onChanged: (v) => row['notes'] = v.trim(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text('Cancel')),
            FilledButton(onPressed: id == null ? null : () => Navigator.pop(c, true), child: Text('Done')),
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

class Wishlist extends StatefulWidget {
  Wishlist({super.key});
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

    final look = Look.of(context);
    void open(Data w) =>
        openPage(context, PokemonPage(w['pokemonID'], game: Game.fromRaw(w['game']), initialShiny: true));
    List<Item> menu(Data w) => [
      Item('Start Hunt', Sym.scope, () => start(w)),
      Item('Edit Wish', Sym.edit, () => wishEditor(context, existing: w)),
      if (current != '')
        Item('Remove from $current', Sym.close, () {
          w['lists'] = [...?(w['lists'] as List?)?.where((v) => v != current)];
          s.save();
        }),
      Item('Delete Wish', Sym.delete, () async {
        if (await confirm(context, 'Delete wish?', ['Delete']) != null) {
          s.data.wishes.remove(w);
          s.save();
        }
      }),
    ];
    Widget tap(Data w, Widget child, {double radius = 16}) =>
        Tap(radius: radius, onTap: () => open(w), onMenu: (at) => openMenu(context, at, menu(w)), child: child);
    String about(Data w) => [Game.fromRaw(w['game'])?.displayName ?? 'Any Game', ?best(w)?.$3.label].join(' · ');
    Widget card(Data w) => tap(
      w,
      TypeTile(
        types: typesOf(w['pokemonID']),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            spacing: 12,
            children: [
              SpriteView(id: w['pokemonID'], shiny: true, size: 66),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(
                            Pokedex.shared.name(w['pokemonID']),
                            style: Txt.title3,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if ((w['ball'] ?? '') != '') ballImage(w['ball']),
                      ],
                    ),
                    Text(about(w), style: Txt.subheadline, maxLines: 1, overflow: TextOverflow.ellipsis),
                    if ((w['notes'] ?? '') != '')
                      Text(w['notes'], style: Txt.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              RoundIcon(Sym.scope, tip: 'Start Hunt', onTap: () => start(w)),
            ],
          ),
        ),
      ),
    );
    final got = wishes.where((w) => fulfilled(w, s.records)).toList();
    final rest = wishes.where((w) => !got.contains(w) && w != top).toList();
    return OpenPage(
      title: bingo ? 'Bingo' : 'Wishlist',
      types: bingo || top == null ? const ['electric', 'fire'] : typesOf(top['pokemonID']),
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (bingo || top == null)
            OpenTitle(bingo ? active['name'] ?? 'Bingo' : (current == '' ? 'Wishlist' : current))
          else ...[
            tap(
              top,
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Opacity(opacity: .75, child: Text('Most Wanted', style: Txt.headline)),
                        OpenTitle(Pokedex.shared.name(top['pokemonID'])),
                        OpenChip(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              Game.fromRaw(top['game']) == null
                                  ? const Text('Any Game')
                                  : gameText(Game.fromRaw(top['game'])!),
                              if ((top['ball'] ?? '') != '') ballImage(top['ball']),
                            ],
                          ),
                        ),
                        if (offer != null) ...[
                          Text('${offer.$2.nameIn(offer.$1)} · ${offer.$3.label}', style: Txt.headline),
                          if (Game.fromRaw(top['game']) == null) OpenChip(child: gameText(offer.$1)),
                        ],
                        if ((top['notes'] ?? '') != '') Text(top['notes'], style: Txt.subheadline, maxLines: 2),
                      ],
                    ),
                  ),
                  SpriteView(id: top['pokemonID'], shiny: true, size: 140),
                ],
              ),
            ),
            OpenButton('Start Hunt', Sym.scope, () => start(top), color: look.gold),
          ],
          OpenSegments<bool>(
            options: const [(false, 'List'), (true, 'Bingo')],
            shown: bingo,
            choose: (v) => s.setLocal('wishlistMode', v ? 'bingo' : 'list'),
            onColors: true,
          ),
        ],
      ),
      actions: [
        BarButton(
          bingo ? 'New Card' : 'Add',
          Sym.add,
          () => bingo ? openPage(context, BingoEditor()) : wishEditor(context),
        ),
      ],
      children: [
        const SizedBox(height: 14),
        if (!bingo) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final n in ['', ...names])
                Tap(
                  radius: 17,
                  onTap: () => s.setLocal('wishFilter', n),
                  onMenu: n.isEmpty ? null : (_) => editList(context, n),
                  child: OpenChipBox(
                    '${n.isEmpty ? 'All' : n}  ${s.data.wishes.where((w) => (n == '' || w['lists']?.contains(n) == true) && !fulfilled(w, s.records)).length}',
                    on: n == current,
                  ),
                ),
              Tap(
                radius: 17,
                tip: 'New List',
                onTap: () => editList(context, ''),
                child: const OpenChipBox('+', on: false),
              ),
            ],
          ),
          if (wishes.isEmpty) ...[
            OpenEmpty('No Wishes', Sym.star),
            OpenButton('Add a Pokémon', Sym.add, () => wishEditor(context)),
          ],
          for (final priority in priorities.keys)
            if (rest.any((w) => w['priority'] == priority)) ...[
              DexHeading(priorities[priority]!),
              for (final w in rest.where((w) => w['priority'] == priority))
                Padding(padding: const EdgeInsets.only(bottom: 8), child: card(w)),
            ],
          if (got.isNotEmpty) ...[
            DexHeading('Caught', count: got.length),
            for (final w in got)
              tap(
                w,
                Row(
                  spacing: 12,
                  children: [
                    SpriteView(id: w['pokemonID'], shiny: true, size: 52),
                    Expanded(child: Text(Pokedex.shared.name(w['pokemonID']), style: Txt.headline)),
                    const Icon(Icons.check_circle, color: Colors.green),
                  ],
                ),
              ),
          ],
        ] else if (s.data.cards.isEmpty) ...[
          OpenEmpty('No Bingo Card', Sym.boxes),
          OpenButton('New Card', Sym.add, () => openPage(context, BingoEditor())),
        ] else ...[
          if (s.data.cards.length > 1)
            choice('Card', active['id'], {
              for (final card in s.data.cards) card['id']: card['name'],
            }, (v) => s.setLocal('card', v)),
          bingoCard(context, s, active),
        ],
      ],
    );
  }
}

/// A list's name to choose from, filled when it's on.
class OpenChipBox extends StatelessWidget {
  const OpenChipBox(this.text, {super.key, required this.on});
  final String text;
  final bool on;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 32, minWidth: 34),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(color: on ? look.primary : look.box(.12), borderRadius: BorderRadius.circular(17)),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Txt.subheadline.semibold.on(on ? look.onChosen : look.primary),
      ),
    );
  }
}

/// The full lines of a bingo card.
int cardLines(AppStore s, Data card) {
  final ids = shinyIDs(s.records, game: card['game'], since: card['countFrom'])..add(0);
  return lines(List<int>.from(card['cells']).map(ids.contains).toList(), card['size']);
}

Widget bingoCard(BuildContext c, AppStore s, Data card) {
  final ids = shinyIDs(s.records, game: card['game'], since: card['countFrom'])..add(0);
  final cells = List<int>.from(card['cells']);
  final hits = cells.map(ids.contains).toList();
  final n = lines(hits, card['size']);
  return Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 560),
      child: Card(
        child: Column(
          children: [
            ListTile(
              leading: IconButton(
                tooltip: 'Card Settings',
                icon: Icon(Sym.filter),
                onPressed: () => cardSettings(c, s, card),
              ),
              title: Text(card['name']),
              subtitle: Text(
                '${hits.where((x) => x).length} / ${cells.length} · ${n == 1 ? '1 line' : '$n lines'}${hits.every((x) => x) ? " · Full Card!" : ""}',
              ),
              trailing: IconButton(
                icon: Icon(Sym.delete),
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
              physics: NeverScrollableScrollPhysics(),
              crossAxisCount: card['size'],
              children: [
                for (final (i, id) in cells.indexed)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    margin: const EdgeInsets.all(3),
                    color: id == 0
                        ? Look.of(c).gold.withValues(alpha: .8)
                        : ids.contains(id)
                        ? Look.of(c).tile(typesOf(id).first)
                        : null,
                    child: id == 0
                        ? IconButton(
                            tooltip: 'Choose Pokémon',
                            icon: Icon(Sym.starFill),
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
                                  style: TextStyle(fontSize: 11),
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
  BingoEditor({super.key});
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
  Widget build(BuildContext context) => AppPage(
    appBar: PageBar(
      title: Text('New Bingo Card'),
      actions: [TextButton(onPressed: create, child: Text('Done'))],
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
  final action = await showChoices<String>(
    context,
    (c) => SafeArea(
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
        title: Text('Card Settings'),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: Column(
            children: [
              TextFormField(
                initialValue: draft['name'],
                decoration: InputDecoration(labelText: 'Name'),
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
          TextButton(onPressed: () => Navigator.pop(c), child: Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('Done')),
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
