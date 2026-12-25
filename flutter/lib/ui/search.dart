part of 'features.dart';

// The global search (SearchView.swift): a bar at the bottom over the page on Android, a page of its own on Windows.

/// Windows: the page stands in place of the list.
final searchOpen = ValueNotifier(false);

void openSearch(BuildContext c) {
  if (onWindows) {
    Navigator.of(c, rootNavigator: true).popUntil((r) => r.isFirst);
    searchOpen.value = true;
    return;
  }
  Navigator.of(c, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: .4),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => const SearchView(),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ),
  );
}

List<(String, List<String>)> _placeNames(Map<String, String> files) {
  final out = <String, List<String>>{};
  for (final e in files.entries) {
    try {
      for (final l in jsonDecode(File(e.value).readAsStringSync())['locations']) {
        (out[l['name']] ??= []).add(e.key);
      }
    } catch (_) {
      // A broken download is read again later.
    }
  }
  return [for (final e in out.entries) (e.key, e.value)];
}

class SearchView extends StatefulWidget {
  const SearchView({super.key});
  @override
  State<SearchView> createState() => _SearchState();
}

class _SearchState extends State<SearchView> {
  final field = TextEditingController(), focus = FocusNode();
  List<FindEntry>? known;
  Found results = (best: null, groups: []);
  final open = <FindKind>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  @override
  void dispose() {
    field.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (!mounted) return;
    focus.requestFocus();
    final files = encounters(context);
    final paths = {
      for (final g in encounterGames)
        if (files.has(g)) g.raw: files.file(g).path,
    };
    final names = paths.isEmpty ? const <(String, List<String>)>[] : await Isolate.run(() => _placeNames(paths));
    if (!mounted) return;
    known = findFacts([
      for (final (name, games) in names) (name, [for (final g in games) Game.fromRaw(g)!]),
    ]);
    find();
  }

  void find() {
    final s = AppScope.of(context);
    final own = findOwn(s.hunts, s.records, s.data.profiles, s.data.wishes, s.plans, s.data.teams, profileTitle);
    setState(() {
      results = findAll(field.text, [...own, ...?known]);
      open.clear();
    });
  }

  String get text => field.text;
  bool get nothing => results.best == null && isEnough(text) && known != null;

  // What a result is

  int? pokemon(Hit h) => switch (h.target) {
    final int id when h.kind == FindKind.pokemon => id,
    final Hunt v => v.pokemonID,
    final CaughtRecord r => r.currentPokemonID,
    final Data v when h.kind == FindKind.wishes => v['pokemonID'],
    final Data v when h.kind == FindKind.teams => teamMembers(v).firstOrNull?['pokemon'],
    final Data v when h.kind == FindKind.saveFiles => coverOf(v),
    _ => null,
  };
  Data? item(Hit h) => h.kind != FindKind.items
      ? null
      : List<Data>.from(itemBook['items']).where((i) => i['id'] == h.target).firstOrNull;
  List<String> types(Hit? h) {
    if (h == null) return const ['water'];
    if (pokemon(h) case final int id)
      return battleForms[id] == null ? typesOf(id) : List.from(battleForms[id]!['types']);
    return switch (h.kind) {
      FindKind.places => const ['grass'],
      FindKind.moves => [facts['moves']['${h.target}']['t']],
      FindKind.items => [
        itemType({for (final i in itemBook['items']) i['k']}.toList().indexOf(item(h)?['k']).clamp(0, 99)),
      ],
      _ => const ['psychic'],
    };
  }

  String title(Hit h) => switch (h.target) {
    final (String, List<Game>) p => placeName(p.$1),
    final int id => switch (h.kind) {
      FindKind.pokemon => battleForms[id]?['title'] ?? Pokedex.shared.name(id),
      FindKind.moves => facts['moves']['$id']['n'],
      FindKind.items => item(h)?['n'] ?? '',
      _ => facts['abilities']['$id']['n'],
    },
    final Hunt v => v.title,
    final CaughtRecord r => r.nickname.isEmpty ? Pokedex.shared.name(r.currentPokemonID) : r.nickname,
    final RoutePlan p => p.file.title,
    final Data v => switch (h.kind) {
      FindKind.saveFiles => profileTitle(v),
      FindKind.teams => teamName(v),
      _ => Pokedex.shared.name(v['pokemonID']),
    },
    _ => '',
  };

  /// Why it was found, where its name doesn't say.
  Widget? found(Hit h, TextStyle style) => h.found == null || h.found == title(h)
      ? null
      : Text(
          h.lang == null ? h.found!.replaceAll('\n', ' ') : '${h.found} · ${h.lang}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style,
        );

  Widget? detail(Hit h) => switch (h.target) {
    final Hunt v => Wrap(children: [gameText(v.game), Text(' · ${v.method.nameIn(v.game)}')]),
    final CaughtRecord r => Wrap(
      children: [if (r.nickname.isNotEmpty) Text('${Pokedex.shared.name(r.currentPokemonID)} · '), gameText(r.game)],
    ),
    final (String, List<Game>) p => gameNames2(p.$2),
    final RoutePlan p => p.file.gameValue == null ? null : gameText(p.file.gameValue!),
    final Data v when h.kind == FindKind.saveFiles => switch (Game.fromRaw(v['game'])) {
      final Game g when g.displayName != profileTitle(v) => gameText(g),
      _ => null,
    },
    final Data v when h.kind == FindKind.teams => gameText(teamGame(v)),
    final int id when h.kind == FindKind.moves => Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        TypeBadge(facts['moves']['$id']['t']),
        if (facts['moves']['$id']['p'] != null) Text('${facts['moves']['$id']['p']}'),
      ],
    ),
    int() when h.kind == FindKind.items => Opacity(opacity: .7, child: Text(_capital('${item(h)?['k'] ?? ''}'))),
    _ => null,
  };

  Widget picture(Hit h, double size) {
    Widget symbol(IconData icon) => Container(
      width: size * .9,
      height: size * .9,
      decoration: BoxDecoration(
        color: Look.of(context).tile(types(h)[0]),
        borderRadius: BorderRadius.circular(size * .24),
      ),
      child: Icon(icon, size: size * .45, color: Colors.white),
    );
    return SizedBox.square(
      dimension: size,
      child: ExcludeSemantics(
        child: switch (h.kind) {
          FindKind.items => FittedBox(
            child: item(h) == null ? const SizedBox(width: 38, height: 38) : itemPicture(item(h)!),
          ),
          FindKind.moves => symbol(Sym.bolt),
          FindKind.abilities => symbol(Sym.sparkles),
          FindKind.places || FindKind.plans => symbol(Icons.map),
          _ => switch (pokemon(h)) {
            final int id => SpriteView(
              id: id,
              shiny: switch (h.target) {
                Hunt() => true,
                final CaughtRecord r => r.isShiny,
                _ => h.kind == FindKind.wishes,
              },
            ),
            _ => symbol(Icons.groups),
          },
        },
      ),
    );
  }

  /// Your own things may be deleted on a page opened from here.
  bool exists(Hit h) {
    final s = AppScope.of(context);
    return switch (h.target) {
      final Hunt v => s.hunts.contains(v),
      final CaughtRecord r => s.records.contains(r),
      final RoutePlan p => s.plans.contains(p),
      final Data v => [s.data.profiles, s.data.wishes, s.data.teams].any((l) => l.contains(v)),
      _ => true,
    };
  }

  void go(Hit h) {
    focus.unfocus();
    final Widget page = switch (h.target) {
      final (String, List<Game>) p => LocationPage(p.$2, p.$1),
      final int id => switch (h.kind) {
        FindKind.pokemon => PokemonPage(id),
        FindKind.moves => movePage(id, null),
        FindKind.items => itemPage(item(h)!, null),
        _ => AbilityDetail(id),
      },
      final Hunt v => HuntCounterScreen(huntID: v.id),
      final CaughtRecord r => RecordDetailScreen(recordID: r.id),
      final RoutePlan p => PlanScreen(planID: p.id),
      final Data v when h.kind == FindKind.saveFiles => ProfilePage(v['id']),
      final Data v when h.kind == FindKind.teams => TeamPage(v['id']),
      _ => Wishlist(),
    };
    openPage<void>(context, page);
  }

  Widget bestMatch(Hit h) {
    final s = AppScope.of(context), look = Look.of(context), id = h.kind == FindKind.pokemon ? h.target as int : null;
    final caught = s.records.where((r) => r.currentPokemonID == id).length;
    final count = s.hunts.where((v) => !v.isArea && v.pokemonID == id).fold(0, (n, v) => n + v.encounters);
    final small = Txt.subheadline.semibold;
    Widget fact(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Icon(icon, size: 15),
        Flexible(
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
        ),
      ],
    );
    Widget pill(String title, IconData icon, VoidCallback run) => Expanded(
      child: Tap(
        radius: 21,
        onTap: run,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: look.colored ? Colors.black.withValues(alpha: .28) : look.box(.14),
            borderRadius: BorderRadius.circular(21),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              spacing: 6,
              children: [
                Icon(icon, size: 16, color: look.ink),
                Text(title, style: Txt.subheadline.bold.on(look.ink)),
              ],
            ),
          ),
        ),
      ),
    );
    final more = [FindKind.items, FindKind.wishes, FindKind.abilities].contains(h.kind) ? null : detail(h);
    final flat = [FindKind.places, FindKind.moves, FindKind.items, FindKind.abilities, FindKind.plans].contains(h.kind);
    return Column(
      spacing: 14,
      children: [
        Tap(
          radius: 16,
          onTap: () => go(h),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Text(title(h), maxLines: 3, overflow: TextOverflow.ellipsis, style: Txt.largeTitle.heavy),
                    ?found(h, small),
                    if (id != null) ...[
                      Text(Pokedex.shared.entry(id)?.dexLabel ?? '', style: small),
                      if (caught > 0) fact(Sym.checkCircle, caught == 1 ? '1 Catch' : '$caught Catches'),
                      if (count > 0) fact(Sym.scope, '${Format.number(count)} Encounters'),
                    ] else ...[
                      Text(h.kind.single, style: small),
                      if (more != null) OpenChip(child: more),
                    ],
                  ],
                ),
              ),
              picture(h, flat ? 110 : 150),
            ],
          ),
        ),
        Row(
          spacing: 8,
          children: [
            pill('Open', Sym.window, () => go(h)),
            if (id != null && battleForms[id] == null) ...[
              pill('Add Catch', Sym.add, () {
                openPage<void>(context, AddPokemonScreen(pokemonID: id, isShiny: false, initialGame: catchGame(s, id)));
              }),
              pill('Hunt', Sym.scope, () => startHunt(context, NewHuntScreen(target: id))),
            ],
          ],
        ),
      ],
    );
  }

  List<Widget> group((FindKind, List<Hit>) g) {
    final (kind, hits) = g;
    final few = kind == FindKind.pokemon ? 8 : 4, all = open.contains(kind);
    final shown = all ? hits : hits.take(few).toList();
    return [
      DexHeading(
        kind.title,
        count: hits.length <= few ? hits.length : null,
        trailing: hits.length <= few
            ? null
            : TextButton(
                onPressed: () => setState(() => all ? open.remove(kind) : open.add(kind)),
                child: Text(all ? 'Less' : 'All ${hits.length}'),
              ),
      ),
      if (kind == FindKind.pokemon)
        MonTiles(
          [for (final h in shown) h.target as int],
          open: (id) {
            focus.unfocus();
            openPage<void>(context, PokemonPage(id));
          },
        )
      else
        for (final h in shown)
          if (exists(h)) row(h),
    ];
  }

  Widget row(Hit h) {
    final hunt = h.target is Hunt ? h.target as Hunt : null;
    final move = h.kind == FindKind.moves ? facts['moves']['${h.target}'] : null;
    final content = Row(
      spacing: 14,
      children: [
        picture(h, 42),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              Text(title(h), maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.headline),
              ?found(h, Txt.subheadline),
              if (move == null) ?detail(h),
            ],
          ),
        ),
        if (hunt != null)
          Text(Format.number(hunt.encounters), style: Txt.title2.bold)
        else if (move != null) ...[
          TypeBadge(move['t']),
          SizedBox(
            width: 36,
            child: Text('${move['p'] ?? '–'}', textAlign: TextAlign.end, style: Txt.headline),
          ),
        ] else
          const OpenArrow(),
      ],
    );
    return Tap(
      radius: 16,
      onTap: () => go(h),
      child: hunt == null
          ? ConstrainedBox(constraints: const BoxConstraints(minHeight: 54), child: content)
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TypeTile(
                types: types(h),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: content),
              ),
            ),
    );
  }

  Widget noResults() => OpenEmpty('No Results for “$text”', Sym.search);

  @override
  Widget build(BuildContext context) {
    final best = results.best, shown = types(best);
    if (onWindows) {
      return OpenPage(
        title: 'Global Search',
        types: shown,
        barTitle: text.isEmpty ? 'Global Search' : text,
        pullsSearch: false,
        topRoom: best == null ? 10 : 34,
        actions: [BarButton('Close', Sym.close, () => searchOpen.value = false)],
        top: Column(
          spacing: 18,
          children: [
            TextField(
              controller: field,
              focusNode: focus,
              onChanged: (_) => find(),
              decoration: InputDecoration(
                hintText: 'Global Search',
                prefixIcon: Icon(Sym.search, size: 16),
                suffixIcon: text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Sym.close, size: 14),
                        tooltip: 'Clear',
                        onPressed: () {
                          field.clear();
                          find();
                        },
                      ),
              ),
            ),
            if (best != null) Builder(builder: (_) => bestMatch(best)),
          ],
        ),
        children: [const SizedBox(height: 14), if (nothing) noResults(), for (final g in results.groups) ...group(g)],
      );
    }
    final look = Look.of(context), dark = appTheme(Brightness.dark, colored: look.colored);
    final theme = look.colored ? dark : Theme.of(context);
    Widget round(Widget child) => Material(color: look.page, borderRadius: BorderRadius.circular(24), child: child);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 10,
            children: [
              if (text.isNotEmpty && (best != null || nothing))
                Flexible(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: PageTint(
                      color: look.label(shown.first),
                      child: Theme(
                        data: theme,
                        child: Material(
                          color: pageColor(context, shown),
                          child: SingleChildScrollView(
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (best != null)
                                  CustomPaint(
                                    painter: look.colored ? Facets.of(shown) : null,
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(18, 18, 18, look.colored ? 58 : 8),
                                      child: Theme(
                                        data: look.colored && isBright(shown.first)
                                            ? appTheme(Brightness.light, colored: true)
                                            : theme,
                                        child: Builder(
                                          builder: (c) => DefaultTextStyle.merge(
                                            style: TextStyle(color: Theme.of(c).colorScheme.onSurface),
                                            child: IconTheme.merge(
                                              data: IconThemeData(color: Theme.of(c).colorScheme.onSurface),
                                              child: bestMatch(best),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  noResults(),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [for (final g in results.groups) ...group(g)],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: round(
                      SizedBox(
                        height: 48,
                        child: TextField(
                          controller: field,
                          focusNode: focus,
                          autocorrect: false,
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => find(),
                          decoration: InputDecoration(
                            hintText: 'Global Search',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            prefixIcon: Icon(Sym.search),
                            suffixIcon: text.isEmpty
                                ? null
                                : IconButton(
                                    icon: Icon(Sym.close, size: 18),
                                    tooltip: 'Clear',
                                    onPressed: () {
                                      field.clear();
                                      find();
                                      focus.requestFocus();
                                    },
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  round(
                    SizedBox.square(
                      dimension: 48,
                      child: IconButton(
                        icon: Icon(Sym.close),
                        tooltip: 'Close',
                        onPressed: () => Navigator.maybePop(context),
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
}
