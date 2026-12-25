// Port of apple/PokeTracker/Models/Pokedex.swift. Data: shared/data/pokedex.json.
import 'dart:convert';

/// One huntable Pokémon or form. `id` is the PokeAPI Pokémon id, which also names its sprite files.
Map languages = {};
String language = '';

class PokemonEntry {
  const PokemonEntry({
    required this.id,
    required this.dex,
    required this.name,
    this.form,
    required this.generation,
    this.types = const [],
    this.from,
    this.evolves = true,
  });

  final int id;
  final int dex;
  final String name;
  final String? form;
  final int generation;
  final List<String> types;

  /// National dex number of the species it evolves from.
  final int? from;
  final bool evolves;

  factory PokemonEntry.fromJson(Map<String, dynamic> j) => PokemonEntry(
    id: j['id'] as int,
    dex: j['dex'] as int,
    name: j['name'] as String,
    form: j['form'] as String?,
    generation: j['generation'] as int,
    types: [for (final t in (j['types'] as List? ?? const [])) t as String],
    from: j['evolves'] == false ? null : j['from'] as int?,
    evolves: j['evolves'] != false,
  );

  String get displayName => label(true);
  String get english => label(false);
  String label(bool local) {
    final name = !local ? this.name : languages[language]?['species']?['$dex'] ?? this.name;
    final f = form;
    if (f == null) return name;
    return '$name (${f.replaceAll(' Form', '').replaceAll(' Forme', '')})';
  }

  String get dexLabel => '#${dex.toString().padLeft(4, '0')}';

  @override
  bool operator ==(Object other) => other is PokemonEntry && other.id == id;

  @override
  int get hashCode => id;
}

/// Every Pokémon and huntable form.
class Pokedex {
  Pokedex(this.entries)
    : _byID = {for (final e in entries.reversed) e.id: e},
      _parentOf = {
        for (final e in entries.reversed)
          if (e.from != null) e.dex: e.from!,
      };

  factory Pokedex.fromJsonString(String json) =>
      Pokedex([for (final e in jsonDecode(json) as List) PokemonEntry.fromJson(e as Map<String, dynamic>)]);

  /// Set once at startup from the bundled asset.
  static Pokedex shared = Pokedex(const []);

  final List<PokemonEntry> entries;
  final Map<int, PokemonEntry> _byID;
  final Map<int, int> _parentOf;

  PokemonEntry? entry(int id) => _byID[id];

  /// By species: what it evolves from, and what evolves directly from it.
  int? parent(int species) => _parentOf[species];
  late final _childrenOf = () {
    final out = <int, List<int>>{};
    _parentOf.forEach((child, from) => (out[from] ??= []).add(child));
    return out;
  }();
  List<int> children(int species) => _childrenOf[species] ?? const [];

  /// The default form of a species.
  late final _baseOf = {for (final e in entries.reversed.where((e) => e.id == e.dex || e.form == null)) e.dex: e};
  PokemonEntry? base(int species) => _baseOf[species] ?? entries.where((e) => e.dex == species).firstOrNull;

  /// Every Pokémon (all forms) that the given one can evolve into, directly or later.
  List<PokemonEntry> evolutions(int id) {
    final start = _byID[id]?.dex;
    if (start == null || !_byID[id]!.evolves) return const [];
    return entries.where((e) {
      if (!e.evolves) return false;
      var dex = _parentOf[e.dex];
      while (dex != null) {
        if (dex == start) return true;
        dex = _parentOf[dex];
      }
      return false;
    }).toList();
  }

  String name(int id) => _byID[id]?.displayName ?? '#$id';

  /// Entries whose name, form or dex number matches the search text.
  List<PokemonEntry> search(String text) {
    final q = text.trim();
    if (q.isEmpty) return entries;
    final n = int.tryParse(q.replaceAll('#', ''));
    if (n != null) return entries.where((e) => e.dex == n).toList();
    final lower = q.toLowerCase();
    return entries.where((e) => e.name.matchesSearch(lower) || e.displayName.matchesSearch(lower)).toList();
  }

  static const generations = [1, 2, 3, 4, 5, 6, 7, 8, 9];
}

extension SearchText on String {
  bool matchesSearch(String q) {
    if (toLowerCase().contains(q.toLowerCase())) return true;
    String plain(String s) {
      var v = s.toLowerCase();
      for (final group in ['aáàâäãå', 'eéèêë', 'iíìîï', 'oóòôöõ', 'uúùûü', 'nñ', 'cç', 'yýÿ']) {
        v = v.replaceAll(RegExp('[$group]'), group[0]);
      }
      return v.replaceAll(RegExp(r'[^\p{L}\p{N}♀♂]', unicode: true), '');
    }

    final parts = q.split(RegExp(r'\s+')).map(plain).where((w) => w.isNotEmpty);
    if (parts.isEmpty) return q.trim().isEmpty;
    final words = replaceAll(
      RegExp("['’ʼ‘]"),
      '',
    ).split(RegExp(r'[^\p{L}\p{N}♀♂]+', unicode: true)).map(plain).where((w) => w.isNotEmpty).toList();
    return parts.every(
      (p) => words.asMap().entries.any(
        (e) => e.value.contains(p) || p.startsWith(e.value) && words.skip(e.key).join().startsWith(p),
      ),
    );
  }
}
