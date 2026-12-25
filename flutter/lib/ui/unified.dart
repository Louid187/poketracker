part of 'features.dart';

bool checkingData = false;
Future<void> checkData(BuildContext c, bool manual) async {
  final s = AppScope.of(c), files = encounters(c);
  if (checkingData || !manual && (!s.checks || s.local('dataChecked') == dayKey(DateTime.now()))) return;
  checkingData = true;
  s.setLocal('dataChecked', dayKey(DateTime.now()));
  String msg;
  try {
    final info = await refreshData(s.folder);
    files.loaded.clear();
    s.setLocal('dataDate', info['date']);
    msg = info['revision'] > active['revision']
        ? 'Game data downloaded. Restart to use new tables.'
        : 'Game data is current.';
  } catch (_) {
    msg = 'Could not update game data. Try again later.';
  } finally {
    checkingData = false;
    if (!s.closed) s.setLocal('dataChecked', dayKey(DateTime.now()));
  }
  if (manual && c.mounted) toast(c, msg);
}

Widget dataUpdateRow(BuildContext c) {
  final s = AppScope.of(c);
  return ListTile(
    title: Text('Data From'),
    subtitle: Text(s.local('dataDate').isEmpty ? active['date'] ?? 'Bundled' : s.local('dataDate')),
    trailing: TextButton(onPressed: checkingData ? null : () => checkData(c, true), child: Text('Check Now')),
  );
}

Game catchGame(AppStore s, int id) {
  final last = s.lastGame;
  if (availability[last.raw] == null || availability[last.raw].contains(id)) return last;
  final options = [
    for (final p in s.data.profiles) ?Game.fromRaw(p['game']),
    for (final (_, games) in Game.byGeneration) ...games,
  ];
  final exact = options.where((g) => availability[g.raw]?.contains(id) == true).firstOrNull;
  return exact ??
      (inGame(id, last)
          ? last
          : options.where((g) => availability[g.raw] != null && inGame(id, g)).firstOrNull ?? last);
}

void defaultSave(AppStore s, Data extra, Game game) {
  extra.remove('profileID');
  final profiles = s.data.profiles.where((p) => p['game'] == game.raw);
  if (profiles.length == 1) extra['profileID'] = profiles.first['id'];
}

void added(BuildContext c, VoidCallback undo) {
  final owner = AppScope.of(c);
  toast(
    c,
    'Added',
    action: 'Undo',
    run: () {
      if (!owner.closed) undo();
    },
  );
}

void addRecord(BuildContext c, CaughtRecord r, {Hunt? before}) {
  final s = AppScope.of(c);
  s.add(r);
  added(c, () {
    if (before != null) {
      final i = s.hunts.indexWhere((h) => h.id == before.id);
      if (i >= 0 && s.hunts[i].encounters == before.encounters) s.hunts[i] = before;
    }
    if (before != null && s.hunts.any((h) => h.id == before.id && h.encounters != before.encounters)) return;
    s.delete(r);
  });
}

Future<void> discard(BuildContext c) async {
  if (await confirm(c, 'Discard changes?', ['Discard']) != null && c.mounted) Navigator.pop(c);
}

/// The four actions of every Pokémon, and the Registered mark in a save file.
List<Item> actionItems(BuildContext c, int slot, {Game? game, Data? profile}) {
  final id = sourceID(slot), s = AppScope.of(c), g = game ?? catchGame(s, id);
  final progress = profile == null ? null : Progress(profile, s.records);
  final marked = profile != null && profile['registered'].contains(dex(id));
  final canRegister =
      profile != null && !progress!.owned.contains(dex(id)) && (!progress.registered.contains(dex(id)) || marked);
  final wish = s.data.wishes.where((w) => w['pokemonID'] == id).firstOrNull;
  void add(bool shiny) => openPage<void>(
    c,
    AddPokemonScreen(initialDetails: pickSlot(slot), pokemonID: id, isShiny: shiny, profile: profile, initialGame: g),
  );
  return [
    Item('Add Catch', Sym.add, () => add(false)),
    Item('Add Shiny', Icons.auto_awesome, () => add(true)),
    Item(
      'Start Hunt',
      Sym.scope,
      () => startHunt(c, NewHuntScreen(target: id, initialGame: g, initialProfile: profile)),
    ),
    Item(wish == null ? 'Wishlist' : 'Edit Wish', Sym.star, () => wishEditor(c, target: id, existing: wish)),
    if (canRegister)
      Item(marked ? 'Unmark as Registered' : 'Mark as Registered', Sym.book, () {
        final list = Set<int>.from(profile['registered']);
        if (!list.add(dex(id))) list.remove(dex(id));
        profile['registered'] = list.toList()..sort();
        s.save();
      }),
  ];
}

/// The actions as buttons on a Pokémon's page, on its colors.
Widget actionsFor(BuildContext c, int id, {Game? game, Data? profile}) {
  final items = actionItems(c, id, game: game, profile: profile);
  Widget button(Item i) => Builder(
    builder: (c) {
      final look = Look.of(c);
      return Tap(
        radius: 16,
        onTap: i.run,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: look.colored ? Colors.black.withValues(alpha: .6) : look.dim(.6),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 5,
            children: [
              Icon(i.icon, size: 18, color: i.title == 'Add Shiny' ? systemYellow : look.ink),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(i.title, style: Txt.caption.semibold.on(look.ink)),
              ),
            ],
          ),
        ),
      );
    },
  );
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      blocks([for (final i in items.take(4)) button(i)]),
      for (final i in items.skip(4)) OpenChip.text(i.title, onTap: i.run),
    ],
  );
}

Future<void> quickMenu(
  BuildContext c,
  Offset at,
  int id, {
  Game? game,
  Data? profile,
  List<CaughtRecord> catches = const [],
}) {
  // Shinies first, the newest of each first.
  final own = [...catches]
    ..sort(
      (a, b) => a.isShiny != b.isShiny
          ? a.isShiny
                ? -1
                : 1
          : b.date.compareTo(a.date),
    );
  return openMenu(c, at, [
    Item.heading(slotLabel(id)),
    ...actionItems(c, id, game: game, profile: profile),
    if (own.isNotEmpty)
      Item('Share', Sym.share, () {
        if (own.length == 1) {
          shareCard(c, own.first);
          return;
        }
        openMenu(c, at, [
          const Item.heading('Share'),
          for (final r in own)
            Item(
              [
                if (r.nickname.isNotEmpty) r.nickname,
                if (r.isShiny) 'Shiny',
                r.game.displayName,
                if (!r.dateUnknown) Format.date(r.date),
              ].join(' · '),
              null,
              () => shareCard(c, r),
            ),
        ]);
      }),
  ]);
}

/// The same menu from a row that only knows it was held.
Future<void> quickActions(BuildContext c, int id, {Game? game, Data? profile}) {
  final box = c.findRenderObject() as RenderBox?;
  final at = box == null || !box.hasSize ? const Offset(200, 200) : box.localToGlobal(box.size.center(Offset.zero));
  return quickMenu(c, at, id, game: game, profile: profile);
}

String bestNeed(Game g, HuntMethod m) {
  final opts = OddsCalculator.options(g, m);
  return [
    if (opts.contains(SettingOption.shinyCharm)) 'Shiny Charm',
    if (opts.contains(SettingOption.sparklingPower)) 'Sparkling Power Lv. 3',
    if (opts.contains(SettingOption.lure)) 'Lure',
    if (opts.contains(SettingOption.researchLevel)) 'Perfect research',
    if (opts.contains(SettingOption.diglettBonus)) 'Diglett bonus',
    if (m.chainLabelIn(g) != null)
      '${m.chainLabelIn(g)} ${List.generate(1001, (i) => i).firstWhere((i) => OddsCalculator.odds(g, m, HuntSettings(shinyCharm: true, sparklingPower: 3, lure: true, researchLevel: ResearchLevel.perfect, diglettBonus: true), i) == best(g, m), orElse: () => 9999)}',
  ].join(' · ');
}

Future<int?> searchFact(BuildContext c, String label, Map<int, String> names) {
  String q = '';
  return showDialog<int>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) {
        final ids = names.keys.where((id) => names[id]!.matchesSearch(q)).toList()
          ..sort((a, b) => names[a]!.compareTo(names[b]!));
        return AlertDialog(
          title: Text(label),
          content: SizedBox(
            width: 400,
            height: 420,
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(hintText: 'Search'),
                  onChanged: (v) => set(() => q = v.toLowerCase()),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: ids.length,
                    itemBuilder: (_, i) => ListTile(title: Text(names[ids[i]]!), onTap: () => Navigator.pop(c, ids[i])),
                  ),
                ),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c, 0), child: Text('Clear'))],
        );
      },
    ),
  );
}

Widget battleEditor(Data extra, Game game, int? id, VoidCallback changed) {
  final before = battleKeys.where((k) => extra[k] != null).toSet();
  void change() {
    final cleared = {...?extra['cleared'] as List?, ...before}..removeWhere((k) => extra[k] != null);
    if (cleared.isEmpty) {
      extra.remove('cleared');
    } else {
      extra['cleared'] = cleared.toList()..sort();
    }
    changed();
  }

  final gen = game.generation, cap = gen <= 2 ? 15 : 31;
  final ev = List<int>.from(extra['evs'] ?? List.filled(6, -1));
  final evCap = game.generation <= 2
      ? 65535
      : game.generation <= 5
      ? 255
      : 252;
  final iv = List<int>.from(extra['ivs'] ?? List.filled(6, -1)), moves = List<int>.from(extra['moves'] ?? []);
  Widget picker(String key, String title, Map<int, String> names) => Builder(
    builder: (c) => ListTile(
      title: Text(title),
      subtitle: Text(names[extra[key]] ?? 'Not Set'),
      onTap: () async {
        final v = await searchFact(c, title, names);
        if (v == null || !c.mounted) return;
        if (v == 0) {
          extra.remove(key);
        } else {
          extra[key] = v;
        }
        change();
      },
    ),
  );
  return ExpansionTile(
    title: Text('Battle Details'),
    children: [
      NumberRow(
        title: 'Level',
        value: extra['level'] ?? 0,
        onChanged: (v) {
          if (v == null || v == 0) {
            extra.remove('level');
          } else {
            extra['level'] = v.clamp(1, 100);
          }
          change();
        },
      ),
      if (gen >= 3) ...[
        natureSelect(extra['nature'], (v) {
          put(extra, 'nature', v);
          change();
        }),
        if (hasAbilities(game))
          picker('ability', 'Ability', {
            for (final e in (facts['abilities'] as Map).entries)
              if (e.value['g'] <= gen) int.parse(e.key): e.value['n'],
          }),
      ],
      picker('heldItem', 'Held Item', {for (final v in itemBook['items']) v['id']: v['n']}),
      for (int i = 0; i < math.min(4, moves.length + 1); i++)
        Builder(
          builder: (c) => ListTile(
            title: Text('Move ${i + 1}'),
            subtitle: Text(i < moves.length ? (facts['moves']['${moves[i]}']?['n'] ?? 'Unknown') : 'Not Set'),
            onTap: () async {
              final v = await searchFact(c, 'Move', {
                for (final e in (facts['moves'] as Map).entries)
                  if (e.value['g'] <= gen) int.parse(e.key): e.value['n'],
              });
              if (v == null || !c.mounted) return;
              if (v == 0) {
                if (i < moves.length) moves.removeAt(i);
              } else if (!moves.contains(v)) {
                if (i < moves.length) {
                  moves[i] = v;
                } else {
                  moves.add(v);
                }
              }
              if (moves.isEmpty) {
                extra.remove('moves');
              } else {
                extra['moves'] = moves;
              }
              change();
            },
          ),
        ),
      if (![Game.letsGoPikachu, Game.letsGoEevee, Game.legendsArceus].contains(game)) ...[
        SectionHeader(game.generation <= 2 ? 'Stat Experience' : 'EVs'),
        for (final (i, label) in statNames.indexed)
          TextFormField(
            initialValue: ev[i] < 0 ? '' : '${ev[i]}',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: label, hintText: '0–$evCap'),
            onChanged: (v) {
              ev[i] = (int.tryParse(v) ?? -1).clamp(-1, evCap);
              if (ev.every((x) => x < 0)) {
                extra.remove('evs');
              } else {
                extra['evs'] = ev;
              }
              change();
            },
          ),
      ],
      SectionHeader('IVs'),
      if (id != null)
        Builder(
          builder: (c) => ListTile(
            title: Text('IV Calculator'),
            onTap: () async {
              final v = await openPage<List<int>>(c, ivPage(id, game, extra: extra));
              if (v != null && c.mounted) {
                extra['ivs'] = v;
                change();
              }
            },
          ),
        ),
      for (int i = 0; i < 6; i++)
        choice(statNames[i], '${iv[i]}', {'-1': 'Unknown', for (int j = 0; j <= cap; j++) '$j': '$j'}, (v) {
          iv[i] = int.parse(v);
          if (iv.every((n) => n < 0)) {
            extra.remove('ivs');
          } else {
            extra['ivs'] = iv;
          }
          change();
        }),
    ],
  );
}

List<Data> destinations(CaughtRecord r, String today) {
  final id = r.currentPokemonID;
  final games = groupGames(facts['pokemon']['$id']?['l']).map((g) => g.raw).toSet();
  final places = {for (final p in transfers['places']) p['id']: p};
  final start = r.location.isHome
      ? switch (r.game) {
          Game.letsGoPikachu || Game.letsGoEevee => 'homeLetsGo',
          Game.legendsZA => 'homeZA',
          _ => 'home',
        }
      : places.values.where((p) => p['games'].contains(r.location.raw) == true).firstOrNull?['id'];
  if (start == null) return [];
  List<String> valid(String k) => List<String>.from(places[k]['games']).where(games.contains).toList();
  Map<String, List<Data>> reach(String origin, bool first) {
    final paths = <String, List<Data>>{origin: []}, queue = [origin];
    while (queue.isNotEmpty) {
      final here = queue.removeAt(0);
      for (final Data edge in transfers['moves']) {
        final String k = edge['to'];
        if (edge['from'] != here ||
            paths.containsKey(k) ||
            places[k]['games'].isNotEmpty && valid(k).isEmpty ||
            edge['until'] != null && today.compareTo(edge['until']) > 0 ||
            edge['without']?.contains(dex(id)) == true ||
            edge['start'] != null && (!first || here != origin || !edge['start'].contains(r.gameRaw))) {
          continue;
        }
        paths[k] = [...paths[here]!, edge];
        queue.add(k);
      }
    }
    return paths;
  }

  final seen = {places[start]['name'] ?? ''};
  final out = <Data>[];
  for (final e in reach(start, true).entries) {
    final p = places[e.key], targets = valid(e.key)..remove(r.location.raw);
    if (e.key == start && targets.isEmpty || p['name'] != null && !seen.add(p['name'])) continue;
    out.add({
      'id': e.key,
      'games': targets,
      'name': p['name'],
      'return': reach(e.key, false).containsKey(start),
      'path': e.value,
    });
  }
  return out;
}

/// A form that asks before it closes, but only when something was entered (CancelButton.swift).
class GuardForm extends StatefulWidget {
  const GuardForm({super.key, required this.entered, required this.child});

  /// Everything the form holds; compared with how it opened.
  final List<Object?> Function() entered;
  final Widget child;
  @override
  State<GuardForm> createState() => _GuardFormState();
}

class _GuardFormState extends State<GuardForm> {
  String? start;
  @override
  void initState() {
    super.initState();
    // After the first frame, when the fields have set their defaults.
    WidgetsBinding.instance.addPostFrameCallback((_) => start = '${widget.entered()}');
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: false,
    onPopInvokedWithResult: (done, _) {
      if (done) return;
      if (start == null || start == '${widget.entered()}') {
        Navigator.pop(context);
      } else {
        discard(context);
      }
    },
    child: widget.child,
  );
}
