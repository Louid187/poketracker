// Port of apple/PokeTracker/Features/Collection/CollectionView.swift: every Pokémon, caught ones in their colors.
import 'package:material_ui/material_ui.dart';

import '../models/collection_filter.dart';
import '../models/game.dart';
import 'features.dart';
import 'filter_sheet.dart';
import 'look.dart';
import 'record_detail_screen.dart';
import 'scope.dart';

class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key});
  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  String search = '';

  /// The Pokémon chosen for Edit, null = not choosing.
  Set<int>? selected;

  @override
  void initState() {
    super.initState();
    shownPlace.addListener(changed);
  }

  @override
  void dispose() {
    shownPlace.removeListener(changed);
    super.dispose();
  }

  void changed() => setState(() {});

  void choosing(bool on) {
    setState(() => selected = on ? {} : null);
    tabBarHidden.value = on;
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context), scope = store.local('collectionScope');
    final place = shownPlace.value;
    if (place != null) {
      final p = store.data.profiles.where((p) => p['id'] == place.profile).firstOrNull;
      return Boxes(
        key: ValueKey(place),
        profile: p,
        focus: place.id,
        page: (_, v) => OpenPage(
          title: p == null ? 'Collection' : profileTitle(p),
          types: typesOf(place.id),
          leading: BarButton('Close', Sym.close, () => shownPlace.value = null),
          children: [const SizedBox(height: 12), ...v.items],
        ),
      );
    }
    if (store.data.profiles.any((p) => p['id'] == scope)) {
      return ProfilePage(scope, key: ValueKey(scope), embedded: true);
    }
    final mode = boxMode(store), combined = mode == 'All';
    final kind = mode == 'Shiny' ? CollectionMode.shiny : CollectionMode.normal;
    final filter = store.filter(kind), layout = store.collectionLayout;
    final evolving = filter.status == FilterStatus.needsEvolution;
    final wide = MediaQuery.sizeOf(context).width >= 850;

    return Boxes(
      key: ValueKey('$layout$mode'),
      query: search,
      layout: layout,
      selected: selected,
      select: (id) => setState(() => selected!.add(id) || selected!.remove(id)),
      page: (_, v) => OpenPage(
        title: 'Collection',
        types: ownTypes(
          store,
          'collection',
          combined
              ? const ['grass', 'electric']
              : kind.isShiny
              ? const ['electric']
              : const ['grass'],
        ),
        actions: v.marked != null || v.picking
            ? const []
            : selected != null
            ? [BarButton('Done', Sym.check, () => choosing(false), text: true)]
            : [
                BarButton(
                  'Add',
                  Sym.add,
                  null,
                  items: () => [
                    if (combined || !kind.isShiny)
                      Item('Add Catch', Sym.add, () => showAddPokemon(context, isShiny: false)),
                    if (combined || kind.isShiny)
                      Item('Add Shiny', Icons.auto_awesome, () => showAddPokemon(context, isShiny: true)),
                    Item('New Team', Icons.groups, () => pickingTeam.value = ''),
                  ],
                ),
              ],
        bottom:
            v.bottom ??
            (selected == null
                ? null
                : SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                      child: OpenButton(
                        'Edit ${selected!.length} Pokémon',
                        Sym.edit,
                        selected!.isEmpty ? null : () => edit(kind),
                      ),
                    ),
                  )),
        top: v.marked != null
            ? fillTop(v.marked!)
            : Padding(
                padding: const EdgeInsets.only(bottom: 34),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    if (!wide || v.toEvolve > 0 || evolving)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (!wide && !onWindows) profilesMenu(context),
                          if (v.toEvolve > 0 || evolving)
                            evolveChip(v.toEvolve, evolving, () {
                              filter.status = evolving ? FilterStatus.all : FilterStatus.needsEvolution;
                              store.setFilter(kind, filter);
                            }),
                        ],
                      ),
                    const OpenTitle('Collection'),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: 12,
                      children: [
                        for (final (n, text, size) in [
                          (v.owned, 'of ${Format.number(v.total)}', 76.0),
                          if (combined) (v.shinies, 'Shiny', 44.0),
                        ])
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                spacing: 8,
                                children: [
                                  Text(Format.number(n), style: Txt.huge(size)),
                                  Opacity(opacity: .75, child: Text(text, style: Txt.title3)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    modePicker(store),
                  ],
                ),
              ),
        children: [
          if (v.marked == null)
            PlacesControls(
              query: search,
              search: (q) => setState(() => search = q),
              active: filter.activeCount,
              filter: () => showFilterSheet(context, kind),
              layout: layout,
              choose: (l) => store.collectionLayout = l,
              select: combined
                  ? null
                  : () {
                      store.collectionLayout = 'list';
                      choosing(true);
                    },
              boxOptions: true,
            )
          else
            const SizedBox(height: 12),
          ...v.items,
        ],
      ),
    );
  }

  Future<void> edit(CollectionMode mode) async {
    final applied = await Navigator.of(
      context,
      rootNavigator: true,
    ).push(sheet<bool>((_) => MassEditScreen(pokemonIDs: {...selected!}, isShiny: mode.isShiny)));
    if (applied == true && mounted) choosing(false);
  }
}

/// Which save file the Collection shows, where no sidebar has them.
Widget profilesMenu(BuildContext c) {
  final store = AppScope.of(c), scope = store.local('collectionScope');
  final shown = store.data.profiles.where((p) => p['id'] == scope).firstOrNull;
  return OpenChip(
    items: () => [
      Item('Collection', Sym.sparkles, () => store.setLocal('collectionScope', ''), on: shown == null),
      for (final p in store.data.profiles)
        Item(
          profileTitle(p),
          null,
          () => store.setLocal('collectionScope', p['id']),
          on: p == shown,
          child: gameText(Game.fromRaw(p['game'])!, text: profileTitle(p)),
        ),
      const Item.line(),
      Item('New Profile', Sym.add, () => createProfile(c)),
    ],
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Icon(shown == null ? Sym.sparkles : Sym.game, size: 15),
        Flexible(child: Text(shown == null ? 'Collection' : profileTitle(shown), overflow: TextOverflow.ellipsis)),
        Icon(Sym.down, size: 12),
      ],
    ),
  );
}
