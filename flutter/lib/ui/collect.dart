part of 'features.dart';

const sizes = ['XXXS', 'XXS', 'XS', 'S', 'M', 'L', 'XL', 'XXL', 'XXXL'];
const languageNames = {
  'en': 'English',
  'ja': 'Japanese',
  'fr': 'French',
  'it': 'Italian',
  'de': 'German',
  'es': 'Spanish',
  'es-419': 'Latin American Spanish',
  'ko': 'Korean',
  'zh-Hans': 'Simplified Chinese',
  'zh-Hant': 'Traditional Chinese',
};
List<Widget> trainerFields(Data data, VoidCallback change, {Data? defaults, bool record = false}) {
  final name = record ? 'trainer' : 'name', number = record ? 'trainerID' : 'id';
  return [
    for (final (key, label) in [(name, 'Original Trainer'), (number, 'ID No.')])
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextFormField(
          initialValue: data[key],
          decoration: InputDecoration(labelText: label, hintText: defaults?[key == name ? 'name' : 'id']),
          maxLength: key == number ? 6 : null,
          inputFormatters: key == number ? [FilteringTextInputFormatter.digitsOnly] : null,
          onChanged: (v) {
            put(data, key, v.trim());
            change();
          },
        ),
      ),
    choice(
      'Language',
      data['language'] ?? '',
      {'': languageNames[defaults?['language']] ?? 'Not Set', ...languageNames},
      (v) {
        put(data, 'language', v);
        change();
      },
    ),
  ];
}

Widget collector(
  BuildContext context,
  Data extra,
  Game game,
  VoidCallback update, {
  String? location,
  String? profile,
}) {
  final Data d = extra['collector'] ?? <String, dynamic>{};
  final inherited = AppScope.of(context).data.profiles
      .where((p) => p['id'] == (profile ?? extra['profileID']))
      .firstOrNull?['trainer'];
  void save() {
    extra['collector'] = d;
    update();
  }

  final games = {game.raw, ?location};
  final gen = location == 'home'
      ? 9
      : games.where((g) => !g.startsWith('letsGo')).map((g) => Game.fromRaw(g)?.generation ?? 0).fold<int>(0, math.max);
  final sv = games.contains('scarlet') || games.contains('violet');
  final steps = sv
      ? sizes
      : games.any((g) => g.startsWith('letsGo') || g == 'legendsZA')
      ? sizes.sublist(2, 7)
      : <String>[];
  Widget many(String key, String label) {
    final selected = Set<String>.from(d[key] ?? []);
    final options = <String, String>{
      for (final e in ribbons[key] ?? [])
        if (selected.contains(e['id']) ||
            (key == 'marks' ? location == 'home' || games.any((g) => e['games'].contains(g)) : e['generation'] <= gen))
          e['id']: e['name'],
    };
    for (final value in selected) {
      options.putIfAbsent(value, () => value);
    }
    if (options.isEmpty) return const SizedBox.shrink();
    return MultiSelectLink(
      title: label,
      selection: selected,
      groups: [
        ('', [for (final e in options.entries) (e.key, e.value)]),
      ],
      onChanged: (v) {
        if (v.isEmpty) {
          d.remove(key);
        } else {
          d[key] = v.toList()..sort();
        }
        save();
      },
    );
  }

  Widget single(String key, String title, Iterable<String> values) => choice(
    title,
    d[key] ?? '',
    {
      '': 'Not Set',
      for (final v in {...values, ?d[key] as String?}) v: v,
    },
    (v) {
      put(d, key, v);
      save();
    },
  );
  final more = [many('ribbons', 'Ribbons'), ...trainerFields(d, save, defaults: inherited, record: true)];
  return ExpansionTile(
    title: const Text('Collector Details'),
    children: [
      many('marks', 'Marks'),
      if (sv || d['teraType'] != null)
        single('teraType', 'Tera Type', [...List<String>.from(facts['types'].keys), 'stellar']),
      if (steps.isNotEmpty || d['size'] != null) single('size', 'Size', steps),
      if (game.raw.startsWith('legends') || d['alpha'] == true)
        SwitchRow(
          title: 'Alpha',
          value: d['alpha'] == true,
          onChanged: (v) {
            if (v) {
              d['alpha'] = true;
            } else {
              d.remove('alpha');
            }
            save();
          },
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextFormField(
          initialValue: d['place'],
          decoration: const InputDecoration(labelText: 'Place'),
          onChanged: (v) {
            put(d, 'place', v.trim());
            save();
          },
        ),
      ),
      if (['ribbons', 'trainer', 'trainerID', 'language'].any(d.containsKey))
        ...more
      else
        ExpansionTile(title: const Text('More'), children: more),
    ],
  );
}

void fillWish(BuildContext c, Data extra, int? id, Game game) {
  if (id == null) return;
  final s = AppScope.of(c);
  final ball = s.data.wishes
      .where(
        (w) =>
            w['pokemonID'] == id &&
            (w['game'] == null || w['game'] == game.raw) &&
            (w['ball'] ?? '') != '' &&
            !fulfilled(w, s.records),
      )
      .firstOrNull?['ball'];
  extra.remove('ball');
  if (ball != null) extra['ball'] = ball;
}

List<Widget> evolutionPicker(
  int? id,
  Data extra,
  String location,
  bool enabled,
  ValueChanged<bool> toggle,
  VoidCallback change,
) {
  final ids = targets(id, extra['gender']);
  if (ids.isEmpty) return [];
  final here = targets(id, extra['gender'], location);
  final auto = here.singleOrNull;
  final selected = ids.contains(extra['evolvesTo']) ? extra['evolvesTo'] : auto;
  return [
    SwitchRow(title: 'Needs Evolution', value: enabled, onChanged: toggle),
    if (enabled && ids.length > 1)
      choice(
        'Evolve Into',
        selected?.toString() ?? '',
        {
          '': 'Choose',
          for (final n in {...here, ...ids})
            '$n': Pokedex.shared.name(n) + (here.isNotEmpty && !here.contains(n) ? ' (Elsewhere)' : ''),
        },
        (v) {
          if (v.isEmpty) {
            extra.remove('evolvesTo');
          } else {
            extra['evolvesTo'] = int.parse(v);
          }
          change();
        },
      ),
  ];
}

Future<VoidCallback?> evolveCatch(BuildContext c, int id, List<CaughtRecord> list) async {
  if (list.isEmpty) return null;
  final s = AppScope.of(c);
  final r = list.length == 1
      ? list.first
      : await showDialog<CaughtRecord>(
          context: c,
          builder: (ctx) => SimpleDialog(
            title: const Text('Which catch?'),
            children: [
              for (final r in list)
                ListTile(
                  leading: SpriteView(id: r.currentPokemonID, shiny: r.isShiny, size: 44),
                  title: Text(r.displayName),
                  subtitle: Text(
                    [r.gameLabel, if (!r.dateUnknown) Format.date(r.date), ?r.extra['ball'], r.notes].join(' · '),
                  ),
                  onTap: () => Navigator.pop(ctx, r),
                ),
            ],
          ),
        );
  if (r == null || !c.mounted) return null;
  final old = r.evolvedToPokemonID;
  r.evolvedToPokemonID = id;
  r.needsEvolution = false;
  s.save();
  void undo() {
    if (r.evolvedToPokemonID != id) return;
    r.evolvedToPokemonID = old;
    r.needsEvolution = true;
    s.save();
  }

  added(c, undo);
  return undo;
}

String encodeFilter(CollectionFilter f) => jsonEncode(f.toJson());
CollectionFilter saveFilter(AppStore s) =>
    s.local('saveFilter').isEmpty ? CollectionFilter() : CollectionFilter.fromJson(jsonDecode(s.local('saveFilter')));
List<Widget> advancedFilters(BuildContext c, CollectionFilter f, void Function(String, dynamic) change) {
  final a = f.advanced;
  final options = <String, Map<String, String>>{
    'eggGroups': {for (final e in (facts['eggGroups'] as Map? ?? {}).entries) e.key: e.value},
    'profiles': {for (final p in AppScope.of(c).data.profiles) p['id']: p['name']},
    'natures': {for (final n in natures) n['id']: n['name']},
    for (final k in ['abilities', 'moves']) k: {for (final e in (facts[k] as Map? ?? {}).entries) e.key: e.value['n']},
    'heldItems': {for (final n in itemBook['items'] ?? []) n['id'].toString(): n['n']},
    for (final k in ['marks', 'ribbons']) k: {for (final n in ribbons[k] ?? []) n['id']: n['name']},
    'teraTypes': {
      for (final t in [...?facts['types']?.keys, 'stellar']) t: t,
    },
    'sizes': {for (final t in sizes) t: t},
  };
  return [
    const SectionHeader('Details'),
    for (final (key, label) in [
      ('eggGroups', 'Egg Groups'),
      ('profiles', 'Save Files'),
      ('natures', 'Natures'),
      ('abilities', 'Abilities'),
      ('heldItems', 'Held Items'),
      ('moves', 'Moves'),
      ('marks', 'Marks'),
      ('ribbons', 'Ribbons'),
      ('teraTypes', 'Tera Types'),
      ('sizes', 'Sizes'),
    ])
      MultiSelectLink(
        title: label,
        selection: {for (final v in a[key] ?? []) v.toString()},
        groups: [
          ('', [if (key != 'eggGroups') ('none', 'Not Set'), for (final e in options[key]!.entries) (e.key, e.value)]),
        ],
        onChanged: (v) => change(
          key,
          v.isEmpty
              ? null
              : key == 'eggGroups'
              ? (v.map(int.parse).toList()..sort())
              : (v.toList()..sort()),
        ),
      ),
    for (final (key, label) in [
      ('minLevel', 'Minimum Level'),
      ('maxLevel', 'Maximum Level'),
      ('perfectIVs', 'Perfect IVs'),
      ('minMinutes', 'Minimum Minutes'),
      ('maxMinutes', 'Maximum Minutes'),
    ])
      OptionalNumberRow(title: label, value: a[key], onChanged: (n) => change(key, n)),
    for (final (key, label) in [('hasNotes', 'Has Notes'), ('isAlpha', 'Alpha'), ('isEvent', 'Event')])
      SwitchRow(title: label, value: a[key] == true, onChanged: (v) => change(key, v ? true : null)),
  ];
}
