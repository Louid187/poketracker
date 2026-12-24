import 'features.dart';
import '../models/catalog.dart';

// Port of apple/PokeTracker/Features/Collection/CollectionView.swift.
import 'package:material_ui/material_ui.dart';

import '../models/caught_record.dart';
import '../models/collection_filter.dart';
import '../models/pokedex.dart';
import 'filter_sheet.dart';

import 'record_detail_screen.dart';
import 'scope.dart';
import 'sprite_view.dart';

/// The dex: every Pokémon, caught ones in colour. Shiny and normal collections are separate.
class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key});

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

/// Hidden while the collection list is in select mode (iOS hides the tab bar there).
final tabBarHidden = ValueNotifier<bool>(false);

class _CollectionScreenState extends State<CollectionScreen> {
  String _search = '';
  bool _selecting = false, waitingOnly = false;
  final Set<int> _selection = {};
  CollectionMode? _lastMode;

  void _setSelecting(bool on) {
    setState(() {
      _selecting = on;
      _selection.clear();
    });
    tabBarHidden.value = on;
  }

  static Color tint(CollectionMode mode) => mode.isShiny ? Colors.amber : Colors.green;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final scope = store.local('collectionScope');
    if (store.data.profiles.any((p) => p['id'] == scope)) {
      return ProfilePage(scope, key: ValueKey(scope), embedded: true);
    }
    final combined = boxMode(store) == 'All';
    final mode = boxMode(store) == 'Normal' ? CollectionMode.normal : CollectionMode.shiny;
    if (_lastMode != null && _lastMode != mode && _selecting) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _setSelecting(false));
    }
    _lastMode = mode;
    final filter = store.filter(mode);
    final records = store.records.where((r) => combined || r.isShiny == mode.isShiny).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final byPokemon = <int, List<CaughtRecord>>{};
    for (final r in records) {
      (byPokemon[recordSlot(r, store)] ??= []).add(r);
    }
    final entries = filter.entries(
      withSlots(
        Pokedex.shared.search(_search),
        store,
      ).where((e) => !waitingOnly || byPokemon[e.id]?.any((r) => r.waiting) == true).toList(),
      byPokemon,
    );
    final waitingIDs = {for (final r in records) ?r.targetID};
    final boxes = store.collectionLayout == 'boxes';
    final isList = store.collectionLayout == 'list';
    final active = filter.activeCount;

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: facets(context, Colors.teal),
        leadingWidth: 96,
        leading: Row(
          children: [
            if (!_selecting) profilesMenu(context),
            IconButton(
              tooltip: active > 0 ? 'Filter ($active)' : 'Filter',
              icon: Badge(
                isLabelVisible: active > 0,
                label: Text('$active'),
                child: Icon(active > 0 ? Icons.filter_alt : Icons.filter_alt_outlined),
              ),
              onPressed: () => showFilterSheet(context, mode),
            ),
          ],
        ),
        centerTitle: true,
        title: const Text('Collection'),
        actions: _selecting
            ? [TextButton(onPressed: () => _setSelecting(false), child: const Text('Done'))]
            : [
                PopupMenuButton<String>(
                  tooltip: 'View',
                  icon: Icon(isList ? Icons.view_list : Icons.grid_view),
                  onSelected: (v) {
                    if (v == 'slots') {
                      slotOptions(context);
                      return;
                    }
                    if (v == 'select') {
                      _setSelecting(true);
                    } else {
                      store.collectionLayout = v;
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'slots', child: Text('Own Slots')),
                    CheckedPopupMenuItem(value: 'grid', checked: !isList && !boxes, child: const Text('Grid')),
                    CheckedPopupMenuItem(value: 'boxes', checked: boxes, child: const Text('Boxes')),
                    CheckedPopupMenuItem(value: 'list', checked: isList, child: const Text('List')),
                    if (isList && !combined) ...[
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'select',
                        child: ListTile(leading: Icon(Icons.check_circle_outline), title: Text('Select')),
                      ),
                    ],
                  ],
                ),
                IconButton(
                  tooltip: 'Add',
                  icon: const Icon(Icons.add),
                  onPressed: () async {
                    final shiny = combined
                        ? await showDialog<bool>(
                            context: context,
                            builder: (ctx) => SimpleDialog(
                              children: [
                                for (final v in [false, true])
                                  ListTile(
                                    title: Text(v ? 'Add Shiny' : 'Add Catch'),
                                    onTap: () => Navigator.pop(ctx, v),
                                  ),
                              ],
                            ),
                          )
                        : mode.isShiny;
                    if (shiny != null && context.mounted) {
                      showAddPokemon(context, isShiny: shiny);
                    }
                  },
                ),
              ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SearchBar(
              hintText: 'Name or number',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
        ),
      ),
      body: boxes
          ? Boxes(query: _search)
          : CustomScrollView(
              key: ValueKey((_search, mode, active)),
              slivers: [
                SliverToBoxAdapter(
                  child: coloredPanel(
                    context,
                    Colors.teal,
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          for (final pair in [
                            ('Caught', store.records.length),
                            ('Shiny', store.records.where((r) => r.isShiny).length),
                          ])
                            Column(
                              children: [
                                Text('${pair.$2}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 32)),
                                Text(pair.$1),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(child: Center(child: modePicker(store))),
                SliverToBoxAdapter(child: _progress(filter, byPokemon, mode, combined)),
                if (isList)
                  SliverList.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, i) {
                      final e = entries[i];
                      final row = DexListRow(
                        entry: e,
                        waiting: waitingIDs.contains(e.id),
                        shiny: combined ? byPokemon[e.id]?.any((r) => r.isShiny) == true : mode.isShiny,
                        records: byPokemon[e.id] ?? const [],
                        onTap: _selecting ? () => _toggle(e.id) : () => _open(e, mode),
                        onQuickAdd: () => _quickAdd(e, mode),
                        selecting: _selecting,
                      );
                      if (!_selecting) return coloredPanel(context, typeColor(e.types.firstOrNull), row);
                      return Row(
                        children: [
                          Checkbox(
                            shape: const CircleBorder(),
                            value: _selection.contains(e.id),
                            onChanged: (_) => _toggle(e.id),
                          ),
                          Expanded(child: row),
                        ],
                      );
                    },
                  )
                else
                  for (final gen in entries.map((e) => e.generation).toSet()) ...[
                    SliverToBoxAdapter(
                      child: ListTile(
                        title: Text(
                          const [
                            '',
                            'Kanto',
                            'Johto',
                            'Hoenn',
                            'Sinnoh',
                            'Unova',
                            'Kalos',
                            'Alola',
                            'Galar',
                            'Paldea',
                          ][gen],
                        ),
                        trailing: Icon(store.local('fold$gen') == '1' ? Icons.expand_more : Icons.expand_less),
                        onTap: () => store.setLocal('fold$gen', store.local('fold$gen') == '1' ? '' : '1'),
                      ),
                    ),
                    if (store.local('fold$gen') != '1')
                      for (final group in [entries.where((e) => e.generation == gen).toList()])
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverGrid.builder(
                            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 92,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              mainAxisExtent: 100,
                            ),
                            itemCount: group.length,
                            itemBuilder: (context, i) {
                              final e = group[i];
                              final recs = byPokemon[e.id] ?? const <CaughtRecord>[];
                              return DexCell(
                                entry: e,
                                waiting: waitingIDs.contains(e.id),
                                shiny: combined ? recs.any((r) => r.isShiny) : mode.isShiny,
                                isCaught: recs.isNotEmpty,
                                needsEvolution: recs.any((r) => r.waiting),
                                onTap: () => _open(e, mode),
                              );
                            },
                          ),
                        ),
                  ],
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
      bottomNavigationBar: _selecting
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  onPressed: _selection.isEmpty ? null : () => _massEdit(mode),
                  child: Text('Edit ${_selection.length} Pokémon'),
                ),
              ),
            )
          : null,
    );
  }

  void _toggle(int id) => setState(() => _selection.contains(id) ? _selection.remove(id) : _selection.add(id));

  Future<void> _massEdit(CollectionMode mode) async {
    final applied = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MassEditScreen(pokemonIDs: {..._selection}, isShiny: mode.isShiny),
      ),
    );
    if (applied == true) _setSelecting(false);
  }

  void _open(PokemonEntry e, CollectionMode mode) => openPage(
    context,
    PokemonPage(
      e.id,
      initialShiny: boxMode(AppScope.of(context)) == 'All'
          ? AppScope.of(context).records.any((r) => r.isShiny && r.currentPokemonID == e.id)
          : mode.isShiny,
    ),
  );
  void _quickAdd(PokemonEntry e, CollectionMode mode) => openPage(
    context,
    AddPokemonScreen(pokemonID: sourceID(e.id), initialDetails: pickSlot(e.id), isShiny: mode.isShiny),
  );
  Widget _progress(
    CollectionFilter filter,
    Map<int, List<CaughtRecord>> byPokemon,
    CollectionMode mode,
    bool combined,
  ) {
    final waiting = byPokemon.values.expand((v) => v).where((r) => r.waiting).length;
    final (have, total) = filter.progress(
      withSlots(
        Pokedex.shared.entries,
        AppScope.of(context),
      ).where((e) => combined || !mode.isShiny || !neverShiny(sourceID(e.id)) || byPokemon.containsKey(e.id)).toList(),
      byPokemon,
    );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          if (waiting > 0 || waitingOnly)
            FilterChip(
              label: Text('$waiting To Evolve'),
              selected: waitingOnly,
              onSelected: (v) => setState(() => waitingOnly = v),
            ),
          Text(
            '$have / $total',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: total == 0 ? 0 : have / total,
            color: tint(mode),
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }
}

class DexCell extends StatelessWidget {
  const DexCell({
    super.key,
    required this.entry,
    this.waiting = false,
    required this.shiny,
    required this.isCaught,
    this.needsEvolution = false,
    this.onTap,
  });

  final PokemonEntry entry;
  final bool waiting;
  final bool shiny;
  final bool isCaught;
  final bool needsEvolution;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final bg = isCaught
        ? (shiny ? Colors.amber : Colors.green).withValues(alpha: 0.15)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.5);
    return Material(
      color: colorful(context) ? typeColor(entry.types.firstOrNull).withValues(alpha: isCaught ? .55 : .13) : bg,
      shape: RoundedRectangleBorder(
        side: waiting ? const BorderSide(color: Colors.orange, width: 2) : BorderSide.none,
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        onLongPress: () => quickActions(context, entry.id),
        child: Tooltip(
          message: entry.displayName,
          waitDuration: const Duration(milliseconds: 600),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SpriteView(id: entry.id, shiny: shiny && isCaught, dimmed: !isCaught && !waiting, size: 64),
                    const SizedBox(height: 2),
                    Text(
                      entry.dexLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: isCaught ? scheme.onSurface : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (neverShiny(sourceID(entry.id)))
                const Positioned(top: 2, right: 3, child: Icon(Icons.lock_outline, size: 13)),
              if (needsEvolution)
                const Positioned(top: 4, right: 4, child: Icon(Icons.arrow_circle_up, color: Colors.orange, size: 18)),
            ],
          ),
        ),
      ),
    );
  }
}

class DexListRow extends StatelessWidget {
  const DexListRow({
    super.key,
    required this.entry,
    this.waiting = false,
    this.shiny = false,
    required this.records,
    this.onTap,
    required this.onQuickAdd,
    this.selecting = false,
  });

  final PokemonEntry entry;
  final bool waiting;
  final bool shiny;
  final List<CaughtRecord> records;
  final VoidCallback? onTap;
  final VoidCallback onQuickAdd;
  final bool selecting;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).colorScheme.onSurfaceVariant;

    return ListTile(
      tileColor: waiting ? Colors.orange.withValues(alpha: .15) : null,
      onTap: onTap,
      onLongPress: () => quickActions(context, entry.id),
      leading: SpriteView(
        id: entry.id,
        shiny: shiny && records.isNotEmpty,
        dimmed: records.isEmpty && !waiting,
        size: 44,
      ),
      title: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(entry.displayName),
          if (records.isNotEmpty) ...[
            ballImage(records.first.extra['ball']),
            if (effectiveGender(records.first) == 'female') const Text('♀'),
            if (effectiveGender(records.first) == 'male') const Text('♂'),
          ],
        ],
      ),
      subtitle: Text(
        [
          entry.dexLabel,
          if (records.isNotEmpty) records.first.gameLabel,
          if (shiny && records.length > 1) '×${records.length}',
        ].join('   '),
        style: TextStyle(fontSize: 12, color: secondary),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (records.any((r) => r.waiting)) const Icon(Icons.arrow_circle_up, color: Colors.orange),
          if (records.isEmpty)
            IconButton(
              tooltip: 'Add ${entry.displayName}',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: selecting ? null : onQuickAdd,
            )
          else
            Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(Icons.check_circle, color: shiny ? Colors.amber : Colors.green),
            ),
        ],
      ),
    );
  }
}
