part of 'features.dart';

// The places of versions that belong together (Region.swift, PlacePages.swift).

/// Lists in one, each entry once; what only a later list has goes behind the entry it follows there.
List<T> together<T>(Iterable<Iterable<T>> lists) {
  final out = <T>[], seen = <T>{};
  for (final list in lists) {
    T? last;
    for (final x in list) {
      if (seen.add(x)) out.insert(last == null ? 0 : out.indexOf(last) + 1, x);
      last = x;
    }
  }
  return out;
}

String rateText(double rate) => Format.percent(rate / 100);

/// A Pokémon of a table: per version its rate and levels, and what it needs there.
class PlaceRow {
  PlaceRow(this.id, this.versions);
  final int id;
  final List<(Game, Data)> versions;
  final needs = <(List<(String, String)>, List<Game>)>[];
  final best = <(double, List<String>, List<Game>)>[];
  List<Game> get games => [for (final v in versions) v.$1];
  double get top => versions.fold(0.0, (n, v) => math.max(n, (v.$2['rate'] as num?)?.toDouble() ?? 0));
  String get levelText {
    final known = versions.map((v) => v.$2).where((r) => r['max'] > 0);
    if (known.isEmpty) return '';
    return levels({
      'min': known.map((r) => r['min'] as int).reduce(math.min),
      'max': known.map((r) => r['max'] as int).reduce(math.max),
    });
  }

  /// Rates as they are shown, with the versions that share them.
  List<(String, double, List<Game>)> get rates {
    final out = <(String, double, List<Game>)>[];
    for (final (g, r) in versions) {
      final rate = (r['rate'] as num?)?.toDouble();
      if (rate == null || rate <= 0) continue;
      final same = out.where((o) => o.$1 == rateText(rate)).firstOrNull;
      same == null ? out.add((rateText(rate), rate, [g])) : same.$3.add(g);
    }
    return out;
  }
}

/// One way to find Pokémon at a place, in all versions that have it.
class PlaceTable {
  PlaceTable(this.id, this.parts);
  final String id;
  final List<(Game, Data, Data)> parts;
  late final models = [for (final (g, f, t) in parts) (g, TableData(f, t))];
  String get name => methodName(parts[0].$2, parts[0].$3['method']);
  String get shortName => shortMethodName(parts[0].$2, parts[0].$3['method']);
  bool get random => models.any((m) => m.$2.random);
  int get count => {
    for (final (_, _, t) in parts)
      for (final e in t['entries']) e['p'],
  }.length;

  late final choices = {
    for (final g in {for (final (_, m) in models) ...m.options.keys}.toList()..sort())
      g: together([for (final (_, m) in models) m.options[g] ?? const <String>[]]),
  };
  late final usual = {for (final g in choices.keys) g: models.map((m) => m.$2.initial[g]).nonNulls.first};
  String? conditionName(String id) => parts.map((p) => p.$2['conditions'][id]?['name'] as String?).nonNulls.firstOrNull;

  /// Those there now, and those under other conditions with their rate then.
  (List<PlaceRow> now, List<PlaceRow> other) all(Map<String, String> chosen) {
    final needs = <int, List<(Game, Need, Data)>>{};
    for (final (g, f, t) in parts) {
      final hits = <int, List>{};
      for (final e in t['entries']) {
        (hits[e['p']] ??= []).add(e);
      }
      for (final MapEntry(key: id, value: list) in hits.entries) {
        final need = needOf(f, t, id);
        (needs[id] ??= []).add((
          g,
          need,
          {
            'id': id,
            'rate': need.rate,
            'min': list.map((e) => e['min'] as int).reduce(math.min),
            'max': list.map((e) => e['max'] as int).reduce(math.max),
          },
        ));
      }
    }
    PlaceRow complete(PlaceRow row, {required bool now}) {
      for (final (g, need, _) in needs[row.id] ?? const <(Game, Need, Data)>[]) {
        final here = row.versions.where((v) => v.$1 == g).firstOrNull;
        if (here == null) continue;
        // The chosen habitat stands above the list already.
        final list = [
          for (final c in need.conditions)
            if (!now || c.$1 != habitat) c,
        ];
        final same = row.needs.where((n) => listEquals(n.$1, list)).firstOrNull;
        same == null ? row.needs.add((list, [g])) : same.$2.add(g);
        // Not when the chosen conditions are already that good.
        final b = need.best;
        if (b == null || b.rate <= ((here.$2['rate'] as num?) ?? 0) + .5) continue;
        final known = row.best.where((x) => x.$1 == b.rate && listEquals(x.$2, b.conditions)).firstOrNull;
        known == null ? row.best.add((b.rate, b.conditions, [g])) : known.$3.add(g);
      }
      return row;
    }

    List<PlaceRow> sorted(List<PlaceRow> rows) => [
      for (final (_, r)
          in rows.indexed.toList()..sort((a, b) => a.$2.top == b.$2.top ? a.$1 - b.$1 : b.$2.top.compareTo(a.$2.top)))
        r,
    ];
    final each = [for (final (g, m) in models) (g, m.rows(chosen))];
    final now = sorted([
      for (final id in together([for (final (_, rows) in each) rows.map((r) => r['id'] as int)]))
        PlaceRow(id, [
          for (final (g, rows) in each)
            if (rows.where((r) => r['id'] == id).firstOrNull case final Data r) (g, r),
        ]),
    ]);
    final there = {for (final r in now) r.id: r.games.toSet()};
    // By version: what is there now in one can need something in another.
    final other = sorted([
      for (final id in needs.keys.toList()..sort())
        if ([
              for (final n in needs[id]!)
                if (!(there[id]?.contains(n.$1) ?? false)) (n.$1, n.$3),
            ]
            case final rest when rest.isNotEmpty)
          PlaceRow(id, rest),
    ]);
    return ([for (final r in now) complete(r, now: true)], [for (final r in other) complete(r, now: false)]);
  }

  /// The versions in which this Pokémon can't be shiny when met this way.
  List<Game> locked(PlaceRow row) => [
    for (final (g, _, t) in parts)
      if (row.games.contains(g) && encounterWarning(row.id, g, t['method']) != null) g,
  ];
}

class VersionPlaces {
  VersionPlaces(this.versions);
  final Map<Game, Data> versions;

  List<(String, List<Game>)> get places => [
    for (final name in together([for (final f in versions.values) (f['locations'] as List).map((l) => '${l['name']}')]))
      (
        name,
        [
          for (final e in versions.entries)
            if ((e.value['locations'] as List).any((l) => l['name'] == name)) e.key,
        ],
      ),
  ];
  Iterable<(Game, Data, Data)> here(String place) sync* {
    for (final MapEntry(key: g, value: f) in versions.entries) {
      final loc = (f['locations'] as List).where((l) => l['name'] == place).firstOrNull;
      if (loc != null) yield (g, f, loc);
    }
  }

  List<String> areas(String place) =>
      together([for (final (_, _, l) in here(place)) (l['areas'] as List).map((a) => '${a['name']}')]);
  List<String> weather(String place) =>
      together([for (final (_, _, l) in here(place)) List<String>.from(l['weather'] ?? const [])]);
  List<PlaceTable> tables(String place, String area) {
    final parts = <String, List<(Game, Data, Data)>>{}, ids = <List<String>>[];
    for (final (g, f, loc) in here(place)) {
      final count = <String, int>{}, list = <String>[];
      final a = (loc['areas'] as List).where((a) => a['name'] == area).firstOrNull;
      for (final Data t in List<Data>.from(
        a?['tables'] ?? const [],
      )..sort((a, b) => outbreak(a).compareTo(outbreak(b)))) {
        final String m = t['method'];
        final id = '$m-${count[m] = (count[m] ?? 0) + 1}';
        (parts[id] ??= []).add((g, f, t));
        list.add(id);
      }
      ids.add(list);
    }
    return [for (final id in together(ids)) PlaceTable(id, parts[id]!)];
  }
}

IconData needIcon(String group, String text) {
  if (group == 'Time') {
    final t = text.toLowerCase();
    final parts = [
      for (final p in ['morning', 'day', 'evening', 'dawn', 'dusk', 'night'])
        if (t.contains(p)) p,
    ];
    return parts.length != 1
        ? Icons.schedule
        : switch (parts[0]) {
            'night' => Icons.nightlight,
            'day' => Icons.wb_sunny,
            _ => Icons.wb_twilight,
          };
  }
  return switch (group) {
    habitat => Icons.map,
    'Weather' => Icons.cloud,
    'Season' => Icons.eco,
    'Weekday' => Icons.calendar_today,
    'Swarm' => Icons.hexagon,
    'Poké Radar' || 'Radio' => Icons.sensors,
    'Slot 2' || 'Save Data' => Icons.sports_esports,
    'Item' || 'Coins' => Icons.shopping_bag,
    'Trade' => Icons.swap_horiz,
    'Stars' || 'Max Raid Rating' => Icons.star,
    'Headbutt Tree' || 'Honey Tree' => Icons.park,
    _ => Icons.flag,
  };
}

/// "In the morning or during the day" → "Morning or day"
String shortNeed(String text) => [
  for (final (i, part) in text.split(' or ').indexed)
    () {
      var t = part;
      for (final start in const [
        'during the ', 'during a ', 'during ', 'in the ', 'at the ', 'at ', 'in ', 'using ', 'enter the ', //
      ]) {
        final low = t.toLowerCase();
        if (low.startsWith(start) && !low.startsWith('at least')) {
          t = t.substring(start.length);
          if (i == 0 && t.isNotEmpty) t = t[0].toUpperCase() + t.substring(1);
          break;
        }
      }
      return t.endsWith(' weather') ? t.substring(0, t.length - 8) : t;
    }(),
].join(' or ');

/// One location: a way to find Pokémon at a time, as a list or as tiles, with every Pokémon's rate and what it needs.
class LocationPage extends StatefulWidget {
  const LocationPage(this.games, this.location, {super.key, this.area, this.method, this.profile, this.data});
  final List<Game> games;
  final String location;
  final String? area, method;
  final Data? profile;

  /// In place of the downloaded files.
  final Map<Game, Data>? data;
  @override
  State<LocationPage> createState() => _LocationState();
}

class _LocationState extends State<LocationPage> {
  String? area, method;
  final chosen = <String, Map<String, String>>{};

  void hunt(Game game, PlaceTable table, List<PlaceRow> rows, String area) {
    final raw = table.parts.firstWhere((p) => p.$1 == game).$3['method'];
    final name = area.isEmpty ? widget.location : '${widget.location} $area';
    startHunt(
      context,
      NewHuntScreen(
        initialGame: game,
        initialMethod: encounterMethod(game, raw),
        area: '$name · ${table.name}',
        initialProfile: widget.profile,
        initialSlots: [
          for (final r in rows)
            for (final (g, v) in r.versions)
              if (g == game)
                AreaSlot(
                  pokemonID: r.id,
                  rate: (v['rate'] as num? ?? 0) > 0 ? ((v['rate'] as num) * 10).round() / 10 : null,
                ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context), files = encounters(context);
    final places = VersionPlaces(
      widget.data ??
          {
            for (final g in widget.games)
              if (files.read(g) case final Data d) g: d,
          },
    );
    final title = placeName(widget.location), tiles = s.local('placeTiles') == '1';
    final areas = places.areas(widget.location);
    final shown = [area, widget.area].nonNulls.where(areas.contains).firstOrNull ?? areas.firstOrNull ?? '';
    final tables = places.tables(widget.location, shown);
    final table =
        tables.where((t) => t.id == method).firstOrNull ??
        tables.where((t) => t.name == widget.method).firstOrNull ??
        tables.firstOrNull;
    final key = '$shown-${table?.id}';
    final current = {...?table?.usual, ...?chosen[key]};
    final (now, other) = table?.all(current) ?? (<PlaceRow>[], <PlaceRow>[]);
    final huntGames = [
      if (table != null && table.random)
        for (final (g, _, _) in table.parts)
          if (now.where((r) => r.games.contains(g)).length > 1) g,
    ];
    String areaName(String a) => a.isEmpty ? title : a;
    Widget list(List<PlaceRow> rows) {
      Widget link(PlaceRow r) => Tap(
        radius: tiles ? 14 : 10,
        onTap: () => openPage<void>(
          context,
          PokemonPage(r.id, game: widget.profile == null ? null : widget.games.first, profile: widget.profile),
        ),
        onMenu: (at) => quickMenu(context, at, r.id, game: r.games.first, profile: widget.profile),
        child: tiles ? PlaceTile(r, table!, profile: widget.profile) : PlaceLine(r, table!, profile: widget.profile),
      );
      final children = [for (final r in rows) link(r)];
      return tiles ? TileGrid(min: 100, children: children) : Column(children: children);
    }

    return OpenPage(
      title: title,
      types: const ['grass'],
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          OpenTitle(title),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Opacity(
                  opacity: .7,
                  child: Text(regionName(regionOf(widget.games.first)), style: Txt.headline, maxLines: 1),
                ),
              ),
              if (areas.length > 1)
                Flexible(
                  flex: 2,
                  child: OpenChip(
                    items: () => [
                      for (final a in areas) Item(areaName(a), null, () => setState(() => area = a), on: a == shown),
                    ],
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        Flexible(child: Text(areaName(shown), overflow: TextOverflow.ellipsis)),
                        Icon(Sym.down, size: 12),
                      ],
                    ),
                  ),
                ),
              TilesButton(tiles, (v) => s.setLocal('placeTiles', v ? '1' : '')),
            ],
          ),
        ],
      ),
      actions: [
        if (huntGames.isNotEmpty)
          BarButton(
            'Start Area Hunt',
            Sym.scope,
            huntGames.length == 1 ? () => hunt(huntGames[0], table!, now, shown) : null,
            items: huntGames.length == 1
                ? null
                : () => [
                    const Item.heading('Start Area Hunt'),
                    for (final g in huntGames)
                      Item(g.displayName, null, () => hunt(g, table!, now, shown), child: gameText(g)),
                  ],
          ),
      ],
      children: [
        const SizedBox(height: 14),
        if (widget.games.length == 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Align(alignment: Alignment.centerLeft, child: gameText(widget.games[0])),
          ),
        if (table != null) ...[
          OpenChoice<String>(
            options: [for (final t in tables) (t.id, t.shortName, t.count)],
            shown: table.id,
            wraps: true,
            choose: (v) => setState(() => method = v),
          ),
          const SizedBox(height: 10),
          if (table.parts.length < places.versions.length)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: gameNames2([for (final p in table.parts) p.$1])),
          if (table.choices.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final MapEntry(key: group, value: options) in table.choices.entries)
                    () {
                      final value = current[group]!, usual = value == table.usual[group];
                      final name = table.conditionName(value);
                      final ink = usual ? look.primary : look.onChosen;
                      return MenuTap(
                        radius: 16,
                        items: () => [
                          for (final v in options)
                            Item(
                              table.conditionName(v) ?? 'None',
                              null,
                              () => setState(() => chosen[key] = {...current, group: v}),
                              on: v == value,
                            ),
                        ],
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 32, maxWidth: 260),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: usual ? null : look.chosen,
                            border: Border.all(color: look.box(.35)),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              Icon(needIcon(group, name ?? ''), size: 14, color: ink),
                              Flexible(
                                child: Text(
                                  usual && !['Time', 'Season', 'Weekday', habitat].contains(group)
                                      ? group
                                      : shortNeed(name ?? group),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Txt.caption.semibold.on(ink),
                                ),
                              ),
                              Icon(Sym.down, size: 10, color: ink.withValues(alpha: .6)),
                            ],
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            ),
          list(now),
          if (other.isNotEmpty) ...[DexHeading('Other Conditions', count: other.length), list(other)],
        ],
        if (places.weather(widget.location) case final w when w.isNotEmpty) ...[
          const DexHeading('Weather'),
          Text(w.join(' · ')),
        ],
      ],
    );
  }
}

/// A Pokémon at a place: rate on the right, what it needs below the name.
class PlaceLine extends StatelessWidget {
  const PlaceLine(this.row, this.table, {super.key, this.profile});
  final PlaceRow row;
  final PlaceTable table;
  final Data? profile;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), tint = PageTint.of(context), rates = row.rates, locked = table.locked(row);
    final small = Txt.caption.on(look.secondary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          SpriteView(id: row.id, shiny: false, size: 48),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            spacing: 6,
                            children: [
                              Flexible(child: Text(Pokedex.shared.name(row.id), style: Txt.body.semibold)),
                              placeMark(context, row.id, profile),
                            ],
                          ),
                          if (row.levelText.isNotEmpty) Text(row.levelText, style: small),
                          if (row.games.length < table.parts.length) gameNames2(row.games),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: 4,
                      children: [
                        for (final (text, value, games) in rates) ...[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              if (rates.length > 1) gameNames2(games),
                              Text(text, style: (rates.length > 1 ? Txt.subheadline : Txt.title3).bold),
                            ],
                          ),
                          SizedBox(
                            width: 64,
                            height: 5,
                            child: LinearProgressIndicator(
                              value: value.clamp(3, 100) / 100,
                              color: tint,
                              backgroundColor: look.box(.14),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                for (final (needs, games) in row.needs)
                  if (needs.isNotEmpty) ...[
                    if (games.length < row.games.length) gameNames2(games),
                    for (final (group, text) in needs)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 5,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(needIcon(group, text), size: 13, color: tint),
                          ),
                          Expanded(child: Text(text, style: Txt.caption)),
                        ],
                      ),
                  ],
                if (locked.isNotEmpty)
                  Row(
                    spacing: 5,
                    children: [
                      Icon(Sym.lock, size: 13, color: systemOrange),
                      Text('Shiny Locked', style: Txt.caption.on(systemOrange)),
                      if (locked.length < row.games.length) Flexible(child: gameNames2(locked)),
                    ],
                  ),
                for (final (rate, what, games) in row.best)
                  Wrap(
                    spacing: 4,
                    children: [
                      Text('Up to ${rateText(rate)}:', style: small.semibold),
                      Text(what.join(' · '), style: small),
                      if (games.length < row.games.length) gameNames2(games),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A Pokémon at a place on its types' colors.
class PlaceTile extends StatelessWidget {
  const PlaceTile(this.row, this.table, {super.key, this.profile});
  final PlaceRow row;
  final PlaceTable table;
  final Data? profile;
  @override
  Widget build(BuildContext context) {
    final rates = row.rates, locked = table.locked(row);
    Widget names(List<Game> games) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: Look.of(context).dim(.75), borderRadius: BorderRadius.circular(9)),
      child: FittedBox(fit: BoxFit.scaleDown, child: gameNames2(games)),
    );
    final low = rates.isEmpty ? 0 : rates.map((r) => r.$2).reduce(math.min).round();
    return TypeTile(
      radius: 14,
      types: typesOf(row.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 1,
          children: [
            Row(
              children: [
                SpriteView(id: row.id, shiny: false, size: 42),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (rates.isNotEmpty)
                          Text(rates.length > 1 ? '$low–${rates.first.$1}' : rates.first.$1, style: Txt.headline),
                        if (row.levelText.isNotEmpty) Text(row.levelText, style: Txt.caption2),
                        placeMark(context, row.id, profile),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Row(
              spacing: 4,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(Pokedex.shared.name(row.id), style: Txt.subheadline.bold),
                  ),
                ),
                if (locked.isNotEmpty) Icon(Sym.lock, size: 11),
              ],
            ),
            // Which version has which rate, or the only ones it's in.
            if (rates.length > 1)
              for (final (text, _, games) in rates) ...[Text(text, style: Txt.caption2.bold), names(games)]
            else if (row.games.length < table.parts.length)
              names(row.games),
            for (final (group, text) in {for (final n in row.needs) ...n.$1})
              Row(
                spacing: 3,
                children: [
                  Icon(needIcon(group, text), size: 11),
                  Expanded(
                    child: Text(
                      shortNeed(text),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Txt.caption2.semibold,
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
