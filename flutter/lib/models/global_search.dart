// Port of apple/PokeTracker/Models/GlobalSearch.swift: one search over everything.
import 'catalog.dart';
import 'caught_record.dart';
import 'game.dart';
import 'hunt.dart';
import 'pokedex.dart';
import 'route_plan.dart';
import 'team.dart';
import 'terms.dart';

/// In the order of the page; also decides between equally good results.
enum FindKind {
  pokemon('Pokémon', 'Pokémon'),
  hunts('Hunts', 'Hunt'),
  catches('Catches', 'Catch'),
  saveFiles('Save Files', 'Save File'),
  teams('Teams', 'Team'),
  wishes('Wishlist', 'Wishlist'),
  plans('Plans', 'Plan'),
  places('Places', 'Place'),
  moves('Moves', 'Move'),
  items('Items', 'Item'),
  abilities('Abilities', 'Ability');

  const FindKind(this.title, this.single);
  final String title, single;
}

final _folds = [
  for (final g in ['aáàâäãå', 'eéèêë', 'iíìîï', 'oóòôöõ', 'uúùûü', 'nñ', 'cç', 'yýÿ']) (RegExp('[$g]'), g[0]),
];
final _accents = RegExp('[à-ÿ]'), _marks = RegExp(r'[^\p{L}\p{N}♀♂]+', unicode: true), _quotes = RegExp("['’ʼ‘]");

/// Lowercase without accents.
String foldText(String text) {
  // Full-width letters and digits, as Japanese keyboards type them.
  var v = text.toLowerCase();
  if (v.contains(RegExp('[！-～]'))) {
    v = String.fromCharCodes([for (final c in v.codeUnits) c >= 0xff01 && c <= 0xff5e ? c - 0xfee0 : c]).toLowerCase();
  }
  if (!v.contains(_accents)) return v;
  for (final (r, to) in _folds) {
    v = v.replaceAll(r, to);
  }
  return v;
}

class Words {
  Words(this.text);
  final String text;
  late final String plain = foldText(text).replaceAll(_marks, '');
  late final List<String> list = foldText(text)
      .replaceAll(_quotes, '')
      .split(_marks)
      .where((w) => w.isNotEmpty)
      .toList();

  /// Inside one word, or starts with a word and runs on into the next ones: "hooh" is in Ho-Oh.
  static bool contains(String word, List<String> words) {
    for (int i = 0; i < words.length; i++) {
      if (words[i].contains(word) || word.startsWith(words[i]) && words.skip(i).join().startsWith(word)) return true;
    }
    return false;
  }

  /// 0 = the whole text, 1 = starts with it, 2 = a word starts with it, 3 = somewhere inside; null = not there.
  int? rank(Words search) {
    if (plain == search.plain) return 0;
    if (!plain.contains(search.plain) && !search.list.every((w) => contains(w, list))) return null;
    if (plain.startsWith(search.plain)) return 1;
    return search.list.every((w) => list.any((x) => x.startsWith(w))) ? 2 : 3;
  }
}

/// Something that can be found. `target`: an id, the thing itself, or (place, games).
class FindEntry {
  FindEntry(this.kind, this.target, List<String> names, {List<String> notes = const [], this.foreignNames = const []})
    : names = [
        for (final n in names)
          if (n.isNotEmpty) Words(n),
      ],
      notes = [
        for (final n in notes)
          if (n.isNotEmpty) Words(n),
      ];
  final FindKind kind;
  final Object target;

  /// What it's called; found before what is only mentioned in `notes`.
  final List<Words> names, notes;
  final List<(String, String)> foreignNames;

  /// Names in other languages: only for whole names, or when nothing else fits.
  late final foreign = [for (final (l, n) in foreignNames) (l, Words(n))];
}

/// `found`: the text that fits, null where it is the name itself. `lang`: the language of a name in another one.
typedef Hit = ({FindKind kind, Object target, int rank, String? found, String? lang});
typedef Found = ({Hit? best, List<(FindKind, List<Hit>)> groups});

/// One letter fits nearly everything, but is a whole word in Chinese or Japanese.
bool isEnough(String text) {
  final p = Words(text).plain;
  return p.length > 1 || p.isNotEmpty && (p.codeUnitAt(0) > 127 || int.tryParse(p) != null);
}

Found findAll(String text, Iterable<FindEntry> entries) {
  if (!isEnough(text)) return (best: null, groups: []);
  final search = Words(text), number = int.tryParse(search.plain), hits = <Hit>[], other = <Hit>[];
  for (final e in entries) {
    // A number is a Pokémon's Dex number.
    if (number != null && e.kind == FindKind.pokemon) {
      if (Pokedex.shared.entry(e.target as int)?.dex == number) {
        hits.add((kind: e.kind, target: e.target, rank: 0, found: null, lang: null));
      }
      continue;
    }
    int? best, at;
    for (final (i, n) in e.names.indexed) {
      final r = n.rank(search);
      if (r != null && r < (best ?? 9)) (best, at) = (r, i);
    }
    if (best != null) {
      hits.add((kind: e.kind, target: e.target, rank: best, found: at! > 0 ? e.names[at].text : null, lang: null));
      continue;
    }
    final note = e.notes.where((n) => n.rank(search) != null).firstOrNull;
    if (note != null) {
      hits.add((kind: e.kind, target: e.target, rank: 4, found: note.text, lang: null));
      continue;
    }
    int? rank;
    (String, Words)? name;
    for (final f in e.foreign) {
      final r = f.$2.rank(search);
      if (r != null && r < (rank ?? 9)) (rank, name) = (r, f);
    }
    if (rank == null) continue;
    (rank == 0 ? hits : other).add((
      kind: e.kind,
      target: e.target,
      rank: rank == 0 ? 0 : 4 + rank,
      found: name!.$2.text,
      lang: name.$1,
    ));
  }
  if (!hits.any((h) => h.kind == FindKind.pokemon)) hits.addAll(other);
  if (hits.isEmpty) return (best: null, groups: []);
  // Stable: equally good ones stay in the order of the entries.
  final sorted = hits.indexed.toList()
    ..sort((a, b) {
      final (i, x) = a;
      final (j, y) = b;
      if (x.rank != y.rank) return x.rank - y.rank;
      return x.kind != y.kind ? x.kind.index - y.kind.index : i - j;
    });
  final list = [for (final (_, h) in sorted) h];
  return (
    best: list.first,
    groups: [
      for (final k in FindKind.values)
        if ([...list.skip(1).where((h) => h.kind == k)] case final l when l.isNotEmpty) (k, l),
    ],
  );
}

List<String> _names(int id) {
  final e = Pokedex.shared.entry(id);
  return e == null ? [] : {e.displayName, e.english}.toList();
}

/// Everything the app knows by itself. `places`: the locations of the downloaded games.
List<FindEntry> findFacts(List<(String, List<Game>)> places) {
  final out = <FindEntry>[], seen = <int>{};
  FindEntry entry(FindKind kind, Object target, String key, String name, String english, String table) {
    final own = {name, english}.toList();
    return FindEntry(kind, target, own, foreignNames: foreignNames(key, table, own));
  }

  for (final e in Pokedex.shared.entries) {
    final own = _names(e.id);
    // The names in other languages are the species', so only its first form has them.
    out.add(
      FindEntry(
        FindKind.pokemon,
        e.id,
        own,
        foreignNames: [
          if (seen.add(e.dex))
            for (final l in languages.values)
              if (l['species']['${e.dex}'] case final String n when !own.contains(n)) (l['name'] as String, n),
        ],
      ),
    );
  }
  for (final f in battleForms.values) {
    out.add(FindEntry(FindKind.pokemon, f['id'], [f['title'] ?? f['name'] ?? '']));
  }
  for (final p in places) {
    out.add(entry(FindKind.places, p, p.$1, placeName(p.$1), p.$1, 'places'));
  }
  for (final e in (facts['moves'] as Map).entries) {
    out.add(entry(FindKind.moves, int.parse(e.key), e.key, e.value['n'], e.value['en'], 'moves'));
  }
  for (final i in itemBook['items']) {
    out.add(entry(FindKind.items, i['id'], '${i['id']}', i['n'], i['en'], 'items'));
  }
  for (final e in (facts['abilities'] as Map).entries) {
    out.add(entry(FindKind.abilities, int.parse(e.key), e.key, e.value['n'], e.value['en'], 'abilities'));
  }
  return out;
}

/// Your own things, with every text you can write.
List<FindEntry> findOwn(
  List<Hunt> hunts,
  List<CaughtRecord> records,
  List<Map<String, dynamic>> profiles,
  List<Map<String, dynamic>> wishes,
  List<RoutePlan> plans,
  List<Map<String, dynamic>> teams,
  String Function(Map<String, dynamic>) profileName,
) {
  List<String> game(Game? g) => g == null ? [] : [g.displayName, g.english];
  String? named(List? rows, Object? id) => rows?.where((r) => r['id'] == id).firstOrNull?['name'];
  return [
    // Active hunts first.
    for (final h
        in hunts.toList()..sort((a, b) {
          if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
          return b.startedAt.compareTo(a.startedAt);
        }))
      FindEntry(
        FindKind.hunts,
        h,
        [
          h.title,
          if (h.isArea)
            for (final s in h.slots) ..._names(s.pokemonID)
          else
            ..._names(h.pokemonID),
        ],
        notes: [h.notes],
      ),
    for (final r in records.toList()..sort((a, b) => b.date.compareTo(a.date)))
      if (_texts(r, named) case final own when own.any((t) => t.isNotEmpty) || r.notes.isNotEmpty)
        FindEntry(FindKind.catches, r, own, notes: [r.notes]),
    for (final p in profiles)
      FindEntry(FindKind.saveFiles, p, [
        profileName(p),
        ...game(Game.fromRaw(p['game'])),
        p['trainer']?['name'] ?? '',
        '${p['trainer']?['id'] ?? ''}',
      ]),
    for (final t in teams)
      FindEntry(FindKind.teams, t, [
        teamName(t),
        for (final m in teamMembers(t)) ...[m['nickname'] ?? '', ..._names(m['pokemon'])],
        ...game(teamGame(t)),
      ]),
    for (final w in wishes)
      if ((w['lists'] as List? ?? []).isNotEmpty || (w['notes'] ?? '') != '')
        FindEntry(FindKind.wishes, w, [for (final l in w['lists'] ?? []) '$l'], notes: [w['notes'] ?? '']),
    for (final p in plans)
      FindEntry(
        FindKind.plans,
        p,
        [p.file.title, ...game(p.file.gameValue)],
        notes: [
          p.file.note ?? '',
          for (final s in p.file.steps) ...[
            s.title,
            s.note ?? '',
            for (final t in s.stops) ...[t.title, t.note ?? '', ...t.tasks, for (final i in t.items) i.note ?? ''],
          ],
        ],
      ),
  ];
}

/// The first one is the title of its row.
List<String> _texts(CaughtRecord r, String? Function(List?, Object?) named) {
  final x = r.extra, c = x['collector'] as Map? ?? {};
  return [
    r.nickname,
    for (final t in x['tags'] ?? []) '$t',
    for (final k in ['place', 'trainer', 'trainerID'])
      if (c[k] != null) '${c[k]}',
    ?named(eventsBook['events'], x['event']),
    for (final k in ['marks', 'ribbons'])
      for (final id in c[k] ?? []) ?named(ribbons[k], id),
  ];
}
