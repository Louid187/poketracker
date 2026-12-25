// Port of apple/PokeTracker/Models/Showdown.swift: teams as Pokémon Showdown text, always in English.
import 'dart:math';

import 'backup.dart';
import 'battle_facts.dart';
import 'catalog.dart';
import 'game.dart';
import 'pokedex.dart';
import 'team.dart';

const _stats = ['HP', 'Atk', 'Def', 'SpA', 'SpD', 'Spe'];
const _regions = {'Alolan': 'Alola', 'Galarian': 'Galar', 'Hisuian': 'Hisui', 'Paldean': 'Paldea'};
const _fillers = {
  'Form', 'Forme', 'Cloak', 'Style', 'Mask', 'Size', 'Plumage', 'Cap', 'Rider', 'Flower', 'Breed', //
};

class Showdown {
  String? name;
  final members = <Payload>[];

  /// Pokémon in the text, also those that weren't recognized.
  int found = 0;
  final unknown = <String>[];

  /// Letters and digits only, so spelling and accents don't matter.
  static String key(String s) {
    var v = s.replaceAll('♀', 'f').replaceAll('♂', 'm').toLowerCase();
    for (final g in ['aáàâäãå', 'eéèêë', 'iíìîï', 'oóòôöõ', 'uúùûü', 'nñ', 'cç']) {
      v = v.replaceAll(RegExp('[$g]'), g[0]);
    }
    return v.replaceAll(RegExp('[^a-z0-9]'), '');
  }

  /// "Ninetales-Alola", "Rotom-Wash"
  static String nameOf(PokemonEntry e) {
    final plain = e.name.replaceAll('♀', '-F').replaceAll('♂', '-M').replaceAll('’', "'"), form = e.form;
    // Its plain name is the family of three there.
    if (e.dex == 925) return form == null ? 'Maushold-Four' : 'Maushold';
    if (form == null) return plain;
    if (form == 'Female') return '$plain-F';
    return [
      plain,
      for (final w in form.replaceAll(RegExp('[()]'), '').split(' '))
        if (w.isNotEmpty && !_fillers.contains(w) && w != e.name) _regions[w] ?? w,
    ].join('-');
  }

  static Map<String, int> _table(Iterable<(String, int)> rows) {
    final out = <String, int>{};
    for (final (n, id) in rows) {
      final k = key(n);
      if ((out[k] ?? 1 << 40) > id) out[k] = id;
    }
    return out;
  }

  static final Map<String, int> _pokemon = () {
    final out = <String, int>{};
    for (final e in Pokedex.shared.entries) {
      out.putIfAbsent(key(nameOf(e)), () => e.id);
    }
    for (final e in Pokedex.shared.entries) {
      if (e.form == null) out.putIfAbsent(key(e.name), () => e.id);
    }
    return out;
  }();
  static final _moves = _table([for (final e in (facts['moves'] as Map).entries) (e.value['en'], int.parse(e.key))]);
  static final _abilities = _table([
    for (final e in (facts['abilities'] as Map).entries) (e.value['en'], int.parse(e.key)),
  ]);
  static final _items = _table([for (final i in itemBook['items']) (i['en'], i['id'])]);

  /// A form the app doesn't keep apart, like a Mega Evolution, becomes its Pokémon.
  static int? pokemonNamed(String name) {
    final parts = name.trim().split('-');
    while (parts.isNotEmpty) {
      final id = _pokemon[key(parts.join('-'))];
      if (id != null) return id;
      parts.removeLast();
    }
    return null;
  }

  Showdown.read(String text, Game game) {
    final block = <String>[];
    void finish() {
      if (block.isEmpty) return;
      final lines = List.of(block);
      block.clear();
      found++;
      if (members.length >= teamSize) return;
      final m = _header(lines.first);
      if (m == null) return;
      for (final l in lines.skip(1)) {
        _add(l, m, game);
      }
      // Left out means level 100 there.
      m['level'] ??= 100;
      members.add(m);
    }

    for (final raw in text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) {
        finish();
      } else if (line.startsWith('===')) {
        finish();
        final title = line.replaceAll(RegExp(r'^[= ]+|[= ]+$'), '').replaceFirst(RegExp(r'^\[[^\]]*\]\s*'), '');
        if (title.isNotEmpty) name ??= title;
      } else {
        block.add(line);
      }
    }
    finish();
  }

  /// "Nickname (Species) (M) @ Item"
  Payload? _header(String line) {
    var text = line, item = '';
    final at = text.lastIndexOf(' @ ');
    if (at >= 0) {
      item = text.substring(at + 3).trim();
      text = text.substring(0, at);
    }
    text = text.trim();
    String? gender, nickname;
    for (final (end, g) in [('(M)', 'male'), ('(F)', 'female'), ('(N)', 'genderless')]) {
      if (!text.endsWith(end)) continue;
      gender = g;
      text = text.substring(0, text.length - 3).trim();
      break;
    }
    var species = text;
    final open = text.lastIndexOf('(');
    if (text.endsWith(')') && open >= 0) {
      final inside = text.substring(open + 1, text.length - 1);
      if (pokemonNamed(inside) != null) {
        species = inside;
        nickname = text.substring(0, open).trim();
      }
    }
    final id = pokemonNamed(species);
    if (id == null) {
      unknown.add(species);
      return null;
    }
    final m = newMember(id);
    if ((nickname ?? '').isNotEmpty) m['nickname'] = nickname;
    if (gender != null) m['gender'] = gender;
    if (item.isNotEmpty) {
      final i = _items[key(item)];
      i == null ? unknown.add(item) : m['item'] = i;
    }
    return m;
  }

  void _add(String line, Payload m, Game game) {
    if (line.startsWith('-') || line.startsWith('~')) {
      final name = line.substring(1).trim().replaceFirst(RegExp(r'\s*\[[^\]]*\]$'), '').split(' / ').first;
      if (name.isEmpty) return;
      final id = _moves[key(name)] ?? (key(name).startsWith('hiddenpower') ? _moves['hiddenpower'] : null);
      final List moves = m['moves'] ?? <int>[];
      if (id == null) {
        unknown.add(name);
      } else if (!moves.contains(id) && moves.length < 4) {
        m['moves'] = [...moves, id];
      }
      return;
    }
    if (line.endsWith(' Nature')) {
      final n = key(line.substring(0, line.length - 7)), found = natures.where((v) => key(v['en']) == n).firstOrNull;
      if (found != null) m['nature'] = found['id'];
      return;
    }
    final colon = line.indexOf(':');
    if (colon < 0) return;
    final value = line.substring(colon + 1).trim();
    switch (line.substring(0, colon).toLowerCase()) {
      case 'ability':
        final a = _abilities[key(value)];
        if (a != null) {
          m['ability'] = a;
        } else if (key(value) != 'noability') {
          unknown.add(value);
        }
      case 'level':
        final n = int.tryParse(value);
        if (n != null) m['level'] = n.clamp(1, 100);
      case 'shiny':
        if (value.toLowerCase() == 'yes') m['shiny'] = true;
      case 'tera type':
        final t = value.toLowerCase();
        if (t == 'stellar' || facts['types'].containsKey(t)) m['tera'] = t;
      case 'evs':
        // Stat experience is counted in another way.
        if (game.generation > 2 && hasEVs(game)) m['evs'] = _numbers(value, 0, maxEV(game));
      case 'ivs':
        m['ivs'] = [for (final n in _numbers(value, 31, 31)) game.generation < 3 ? n ~/ 2 : n];
    }
  }

  static List<int> _numbers(String text, int other, int most) {
    final out = List.filled(6, other);
    for (final part in text.split('/')) {
      final words = part.trim().split(RegExp(r'\s+'));
      if (words.length != 2) continue;
      final n = int.tryParse(words[0]), i = _stats.indexWhere((s) => s.toLowerCase() == words[1].toLowerCase());
      if (n != null && i >= 0) out[i] = min(max(n, 0), most);
    }
    return out;
  }

  static String write(List<Payload> members, Game game) =>
      '${[for (final m in members) ?text(m, game)].join('\n\n')}\n';

  static String? text(Payload m, Game game) {
    final entry = Pokedex.shared.entry(m['pokemon']);
    if (entry == null) return null;
    String plain(String s) => s.replaceAll('’', "'");
    final species = nameOf(entry);
    var head = (m['nickname'] ?? '') == '' ? species : '${m['nickname']} ($species)';
    head += switch (m['gender']) {
      'male' => ' (M)',
      'female' => ' (F)',
      _ => '',
    };
    final item = (itemBook['items'] as List).where((i) => i['id'] == m['item']).firstOrNull;
    if (item != null) head += ' @ ${plain(item['en'])}';
    final out = [head];
    final ability = facts['abilities']['${m['ability']}'];
    if (ability != null) out.add('Ability: ${plain(ability['en'])}');
    if (m['level'] != null && m['level'] != 100) out.add('Level: ${m['level']}');
    if (m['shiny'] == true) out.add('Shiny: Yes');
    if (m['tera'] case final String t) out.add('Tera Type: ${t[0].toUpperCase()}${t.substring(1)}');
    void line(String title, List<int> values, bool Function(int) keep) {
      final parts = [
        for (final (i, v) in values.indexed)
          if (v >= 0 && keep(v)) '$v ${_stats[i]}',
      ];
      if (parts.isNotEmpty && values.length == 6) out.add('$title: ${parts.join(' / ')}');
    }

    if (game.generation > 2 && hasEVs(game)) line('EVs', List<int>.from(m['evs'] ?? []), (v) => v > 0);
    final nature = natures.where((n) => n['id'] == m['nature']).firstOrNull;
    if (nature != null) out.add('${nature['en']} Nature');
    line('IVs', [
      for (final int v in m['ivs'] ?? [])
        game.generation < 3 && v >= 0
            ? v == 15
                  ? 31
                  : v * 2
            : v,
    ], (v) => v != 31);
    for (final id in memberMoves(m)) {
      if (facts['moves']['$id'] case final move?) out.add('- ${plain(move['en'])}');
    }
    return out.join('\n');
  }
}
