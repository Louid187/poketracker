part of 'features.dart';

String boxMode(AppStore s) => s.local('boxMode').isEmpty ? 'All' : s.local('boxMode');
Widget modePicker(AppStore s) => FittedBox(
  child: SegmentedButton<String>(
    segments: [
      for (final m in ['All', 'Shiny', 'Normal']) ButtonSegment(value: m, label: Text(m)),
    ],
    selected: {boxMode(s)},
    showSelectedIcon: false,
    onSelectionChanged: (v) => s.setLocal('boxMode', v.first),
  ),
);

class Boxes extends StatefulWidget {
  const Boxes({super.key, this.profile, this.query = '', this.grid = false, this.focus});
  final int? focus;
  final Data? profile;
  final String query;
  final bool grid;
  @override
  State<Boxes> createState() => _Boxes();
}

class _Boxes extends State<Boxes> {
  int page = 0;
  bool jumped = false;
  final selected = <int>{};
  bool filling = false, unknown = false, shiny = false;
  Game? game;
  DateTime date = DateTime.now();
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), p = widget.profile, d = Pokedex.shared;
    final mode = widget.focus != null ? 'All' : boxMode(s),
        filter = widget.focus != null
            ? CollectionFilter()
            : p != null
            ? saveFilter(s)
            : s.filter(mode == 'Normal' ? CollectionMode.normal : CollectionMode.shiny);
    final gen = Game.fromRaw(p?['game'])?.generation ?? 99;
    final progress = p == null ? null : Progress(p, s.records, only: mode);
    final owned = <int, List<CaughtRecord>>{};
    for (final r in s.records) {
      if (mode != 'All' && r.isShiny != (mode == 'Shiny')) continue;
      if (p != null ? (r.extra['profileID'] != p['id'] || r.currentlyInRaw != null) : !filter.matchesRecord(r)) {
        continue;
      }
      (owned[recordSlot(r, s, gen) ~/ slotStep * slotStep +
                  (p == null ? r.currentPokemonID : dex(r.currentPokemonID))] ??=
              [])
          .add(r);
    }
    final waiting = {
      for (final r in s.records)
        if ((p == null || p['id'] == r.extra['profileID']) &&
            (mode == 'All' || r.isShiny == (mode == 'Shiny')) &&
            r.targetID != null)
          r.targetID!,
    };
    final groups = <String, List<(int, int)>>{};
    final search = d.search(widget.query).map((e) => e.id).toSet();
    if (p == null) {
      final forms = s.local('ownForms') == '1', gens = s.local('splitGen') == '1';
      for (final form in [false, if (forms) true]) {
        for (final e in d.entries) {
          if (filter.status != FilterStatus.all && filter.entries([e], owned).isEmpty) continue;
          if (!search.contains(e.id) || !filter.matchesEntry(e) || forms && form != (e.id != e.dex)) continue;
          final key = '${form ? "Forms" : "Dex"}${gens ? " · Gen ${e.generation}" : ""}';
          (groups[key] ??= []).add((e.id, e.dex));
        }
      }
    } else {
      for (final section in sectionsFor(p)) {
        final ids = List<int>.from(section['species']);
        for (final (i, n) in ids.indexed) {
          final int id = section['forms']?['$n'] ?? n;

          if (!filter.isEmpty) {
            final entry = d.entry(id);
            if (entry == null ||
                !filter.matchesProfile(entry, owned[n] ?? [], registered: progress!.registered.contains(n))) {
              continue;
            }
          }
          if (!search.contains(id) && !search.contains(n) ||
              (!inProfile(p, n) || goalOf(p) == 'charm' && mythical.contains(n))) {
            continue;
          }
          if (widget.focus == null &&
              s.local('profileMissingOnly') == '1' &&
              (owned.containsKey(n) || progress!.registered.contains(n))) {
            continue;
          }
          (groups[section['name']] ??= []).add((id, i + 1));
        }
      }
    }
    if (own(s, 'Forms') || own(s, 'Genders')) {
      final tail = <(int, int)>[];
      for (final list in groups.values) {
        final items = List.of(list);
        list.clear();
        for (final item in items) {
          list.add(item);
          final entry = d.entry(item.$1);
          if (entry == null) continue;
          for (final added in extras(entry, forms: own(s, 'Forms'), genders: own(s, 'Genders'), gen: gen)) {
            (own(s, 'After the Main Dex') ? tail : list).add((added.id, item.$2));
          }
        }
      }
      if (tail.isNotEmpty) (groups['Own Slots'] ??= []).addAll(tail);
    }
    final pages = [
      for (final entry in groups.entries)
        for (int i = 0; i < entry.value.length; i += 30) (entry.key, entry.value.skip(i).take(30).toList()),
    ];
    if (!jumped && widget.focus != null) {
      jumped = true;
      page = pages.indexWhere(
        (v) => v.$2.any((e) => p == null ? e.$1 == widget.focus : dex(e.$1) == dex(widget.focus!)),
      );
    }
    page = page.clamp(0, math.max(0, pages.length - 1));
    int key(int id) => p == null ? id : id ~/ slotStep * slotStep + dex(sourceID(id));
    final cells = pages.isEmpty ? <(int, int)>[] : pages[page].$2;
    void mark(int id) => setState(() {
      if (!selected.add(id)) selected.remove(id);
    });
    Future<void> actions(int id, bool quick) async {
      if (filling) {
        mark(id);
        return;
      }
      final g = Game.fromRaw(p?['game']);
      if (quick) {
        await quickActions(context, id, game: g, profile: p);
      } else {
        await openPage(
          context,
          PokemonPage(
            id,
            game: g,
            profile: p,
            initialShiny: mode == 'Shiny' || mode == 'All' && owned[key(id)]?.any((r) => r.isShiny) == true,
          ),
        );
      }
    }

    Widget tile((int, int) item) {
      final (id, no) = item;
      final n = key(id);
      final caught = owned.containsKey(n), gold = owned[n]?.any((r) => r.isShiny) == true;
      return Tooltip(
        message: slotLabel(id),
        child: InkWell(
          onTap: () => actions(id, false),
          onLongPress: () => actions(id, true),
          child: Container(
            decoration: BoxDecoration(
              color: selected.contains(id)
                  ? Theme.of(context).colorScheme.primaryContainer
                  : colorful(context)
                  ? typeColor(d.entry(sourceID(id))?.types.firstOrNull).withValues(alpha: caught ? .52 : .12)
                  : Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border: widget.focus != null && key(widget.focus!) == key(id)
                  ? Border.all(color: Colors.yellow, width: 3)
                  : waiting.contains(id)
                  ? Border.all(color: Colors.orange, width: 2)
                  : gold && s.local('gold') != 'off'
                  ? Border.all(color: Colors.amber, width: 2)
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: FittedBox(
                      child: SpriteView(
                        id: id,
                        shiny: gold || mode == 'Shiny',
                        dimmed: !caught && !waiting.contains(id),
                        size: 72,
                      ),
                    ),
                  ),
                ),
                Positioned(bottom: 1, left: 2, child: Text('#$no', style: const TextStyle(fontSize: 10))),
                if (p != null &&
                    !inGame(id, Game.fromRaw(p['game'])!) &&
                    exclusive(Game.fromRaw(p['game'])!, dex(id)) == null)
                  const Positioned(top: 2, left: 2, child: Icon(Icons.block, size: 12)),
                if (neverShiny(sourceID(id)))
                  const Positioned(top: 2, right: 3, child: Icon(Icons.lock_outline, size: 13)),
                if (selected.contains(id))
                  const Icon(Icons.check_circle)
                else if (progress?.registered.contains(n) == true)
                  const Positioned(top: 2, right: 2, child: Icon(Icons.book, size: 14)),
              ],
            ),
          ),
        ),
      );
    }

    Widget grid(List<(int, int)> entries) => GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        mainAxisSpacing: 3,
        crossAxisSpacing: 3,
      ),
      itemCount: entries.length,
      itemBuilder: (_, i) => tile(entries[i]),
    );
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      children: [
        if (waiting.isNotEmpty) Text('${waiting.length} To Evolve'),
        if (!filling && widget.focus == null) Center(child: modePicker(s)),
        if (!widget.grid && !filling && widget.focus == null)
          SwitchListTile(
            title: const Text('One Box at a Time'),
            value: s.local('oneBox') != 'off',
            onChanged: (v) => s.setLocal('oneBox', v ? '1' : 'off'),
          ),
        if (p == null && !filling)
          ExpansionTile(
            title: const Text('Box Options'),
            children: [
              for (final (k, t) in [
                ('splitGen', 'New Box per Generation'),
                ('ownForms', 'Forms in Own Boxes'),
                ('gold', 'Golden Border'),
              ])
                SwitchListTile(
                  title: Text(t),
                  value: k == 'gold' ? s.local(k) != 'off' : s.local(k) == '1',
                  onChanged: (v) => s.setLocal(k, v ? '1' : 'off'),
                ),
            ],
          ),
        if (pages.isEmpty)
          const Center(child: Text('No matches'))
        else if (!widget.grid && !filling && widget.focus == null && s.local('oneBox') == 'off') ...[
          for (final (i, chunk) in pages.indexed) ...[SectionHeader('Box ${i + 1} · ${chunk.$1}'), grid(chunk.$2)],
        ] else if (widget.grid) ...[
          for (final group in groups.entries)
            ExpansionTile(
              key: PageStorageKey(group.key),
              initiallyExpanded: s.local('fold-${group.key}') != '1',
              onExpansionChanged: (v) => s.setLocal('fold-${group.key}', v ? '' : '1'),
              title: Text(group.key),
              children: [
                if (s.local('profileBoxes') == 'list')
                  for (final (id, no) in group.value)
                    ListTile(
                      leading: SpriteView(id: id, shiny: owned[key(id)]?.any((r) => r.isShiny) == true, size: 44),
                      title: Text(slotLabel(id)),
                      subtitle: Text('#$no'),
                      trailing: owned.containsKey(key(id)) ? const Icon(Icons.check) : null,
                      onTap: () => actions(id, false),
                      onLongPress: () => actions(id, true),
                    )
                else
                  grid(group.value),
              ],
            ),
        ] else ...[
          Row(
            children: [
              IconButton(
                onPressed: page == 0 ? null : () => setState(() => page--),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: DropdownButton<int>(
                  isExpanded: true,
                  value: page,
                  hint: const Text('Go to Box'),
                  items: [
                    for (int i = 0; i < pages.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text('Box ${i + 1} · ${pages[i].$1}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => page = v!),
                ),
              ),
              Text('${cells.where((v) => owned.containsKey(key(v.$1))).length} / ${cells.length}'),
              IconButton(
                onPressed: page == pages.length - 1 ? null : () => setState(() => page++),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: GestureDetector(
                onHorizontalDragEnd: (d) =>
                    setState(() => page = (page + ((d.primaryVelocity ?? 0) < 0 ? 1 : -1)).clamp(0, pages.length - 1)),
                child: grid(cells),
              ),
            ),
          ),
          if (!filling)
            TextButton(
              onPressed: () => setState(() {
                filling = true;
                shiny = mode == 'Shiny';
                game = p == null ? s.lastGame : Game.fromRaw(p['game']);
              }),
              child: const Text('Fill Boxes'),
            )
          else ...[
            SwitchListTile(title: const Text('Shiny'), value: shiny, onChanged: (v) => setState(() => shiny = v)),
            if (p == null) GamePicker(game: game!, onChanged: (v) => setState(() => game = v)),
            SwitchListTile(title: const Text('No Date'), value: unknown, onChanged: (v) => setState(() => unknown = v)),
            if (!unknown)
              ListTile(
                title: Text(Format.date(date)),
                onTap: () async {
                  final v = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(1996),
                    lastDate: DateTime.now(),
                  );
                  if (v != null && mounted) setState(() => date = v);
                },
              ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    selected.clear();
                    filling = false;
                  }),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => setState(
                    () => selected.addAll(cells.map((e) => e.$1).where((id) => !mythical.contains(dex(sourceID(id))))),
                  ),
                  child: const Text('Mark Box'),
                ),
                FilledButton(
                  onPressed: selected.isEmpty
                      ? null
                      : () {
                          final previous = s.records.length;
                          for (final id in selected) {
                            s.records.add(
                              CaughtRecord(
                                pokemonID: sourceID(id),
                                isShiny: shiny,
                                foundByChance: shiny,
                                gameRaw: game!.raw,
                                date: date,
                                dateUnknown: unknown,
                                extra: {...pickSlot(id), if (p != null) 'profileID': p['id']},
                              ),
                            );
                          }
                          final batch = s.records.skip(previous).toList();
                          s.save();
                          added(context, () {
                            s.records.removeWhere(batch.contains);
                            s.save();
                          });
                          setState(() {
                            selected.clear();
                            filling = false;
                          });
                        },
                  child: Text('Done (${selected.length})'),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}
