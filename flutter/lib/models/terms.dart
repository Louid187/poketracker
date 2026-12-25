// Port of apple/PokeTracker/Models/Terms.swift: the games' own names in the chosen language (assets/terms.json).
// The catalog's own rows are renamed in place: 'n' (or 'name') is the shown name, 'en' always the English one.
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'catalog.dart';
import 'game.dart';
import 'game_data.dart';
import 'pokedex.dart';

/// Code → language, in the file's order.
Map<String, Map> terms = {};
Map? get currentTerms => terms[language];

const englishStats = ['HP', 'Attack', 'Defense', 'Sp. Atk', 'Sp. Def', 'Speed'];
List<String> statNames = englishStats;
Map _englishGroups = {};
List _englishCharacteristics = [];

/// After the catalog was read: the English names are kept beside the shown ones.
void keepEnglish() {
  for (final table in [facts['moves'], facts['abilities']]) {
    for (final row in (table as Map? ?? {}).values) {
      row['en'] = row['n'];
    }
  }
  for (final row in itemBook['items'] as List? ?? []) {
    row['en'] = row['n'];
  }
  for (final row in [...natures, ...balls]) {
    row['en'] = row['name'];
  }
  _englishGroups = Map.of(facts['eggGroups'] ?? {});
  _englishCharacteristics = characteristics;
  applyTerms();
}

void setLanguage(String code) {
  language = code;
  applyTerms();
}

void applyTerms() {
  final t = currentTerms;
  for (final k in ['moves', 'abilities']) {
    for (final e in (facts[k] as Map? ?? {}).entries) {
      e.value['n'] = t?[k][e.key] ?? e.value['en'];
    }
  }
  for (final row in itemBook['items'] as List? ?? []) {
    row['n'] = t?['items']['${row['id']}'] ?? row['en'];
  }
  for (final (rows, k) in [(natures, 'natures'), (balls, 'balls')]) {
    for (final row in rows) {
      row['name'] = t?[k][row['id']] ?? row['en'];
    }
  }
  if (_englishGroups.isNotEmpty) {
    facts['eggGroups'] = {for (final e in _englishGroups.entries) e.key: t?['eggGroups'][e.key] ?? e.value};
  }
  characteristics = t?['characteristics'] ?? _englishCharacteristics;
  statNames = t == null ? englishStats : List<String>.from(t['stats']);
  gameNamesNow = Map<String, String>.from(t?['games'] ?? const {});
}

String typeName(String id) => currentTerms?['types'][id] ?? (id.isEmpty ? '' : id[0].toUpperCase() + id.substring(1));

/// By the English name: "Kanto", "Galar · Hisui".
String regionName(String name) {
  final Map? t = currentTerms?['regions'];
  return t == null ? name : name.split(' · ').map((r) => t[r.toLowerCase()] ?? r).join(' · ');
}

/// "Route 44 (Dept. Store)": the place in the chosen language, the rest as it is.
String placeName(String text, [Map? lang]) {
  final Map? t = (lang ?? currentTerms)?['places'];
  if (t == null) return text;
  if (t[text] case final String name) return name;
  final open = text.indexOf(' (');
  if (open < 0) return text;
  final name = t[text.substring(0, open)];
  return name == null ? text : '$name${text.substring(open)}';
}

/// "Use Fire Stone", "Level up knowing Rollout": with the item, move or place in the chosen language.
String stepText(String how, [Map? lang]) {
  final t = lang ?? currentTerms;
  if (t == null) return how;
  for (final word in ['Use ', 'use ', 'holding ', 'knowing ', 'Level up at ']) {
    final at = how.indexOf(word);
    if (at < 0) continue;
    final start = at + word.length, words = how.substring(start).split(' ');
    // The longest name first: "Dragon Scale", not "Dragon".
    for (int n = words.length; n > 0; n--) {
      final name = words.take(n).join(' ');
      final String? found = word == 'Level up at '
          ? t['places'][name]
          : switch (_things[name]) {
              (final bool move, final String id) => t[move ? 'moves' : 'items'][id],
              _ => null,
            };
      if (found == null) continue;
      return [how.substring(0, start) + found, ...words.skip(n)].join(' ');
    }
  }
  return how;
}

Map<String, (bool, String)>? _made;
Map<String, (bool, String)> get _things => _made ??= {
  for (final e in (facts['moves'] as Map).entries) e.value['en']: (true, e.key as String),
  for (final row in itemBook['items']) row['en']: (false, '${row['id']}'),
};

/// "Cheri Berry" in the chosen language; Hyper stays, it has no translated name.
String berryName(String name) {
  final t = currentTerms, hyper = name.startsWith('Hyper ');
  if (t == null) return name;
  return switch (_things[hyper ? name.substring(6) : name]) {
    (false, final String id) when t['items'][id] != null => '${hyper ? 'Hyper ' : ''}${t['items'][id]}',
    _ => name,
  };
}

/// A name in every other language, each spelling once.
List<(String, String)> foreignNames(String key, String table, List<String> without) {
  final seen = {...without};
  return [
    for (final l in terms.values)
      if (l[table][key] case final String name when seen.add(name)) (l['name'] as String, name),
  ];
}

/// What a move, ability or item does in the games' own words. Downloaded from PokeAPI when a page is opened, never in the repo.
class GameTexts {
  static final _loaded = <String, Map<String, String>>{};

  static String clean(String text, String code) {
    final asian = code.startsWith('ja') || code.startsWith('zh');
    return text
        .replaceAll('\u00ad\n', '')
        .replaceAll('\u00ad', '')
        .replaceAll(RegExp(asian ? r'[\n\f\r]+' : r'\s+'), asian ? '' : ' ')
        .trim();
  }

  /// The newest text of every language; PokeAPI lists the games oldest first.
  static Map<String, String> read(String text) {
    final out = <String, String>{};
    for (final row in jsonDecode(text)['flavor_text_entries'] as List) {
      final code = (row['language']['name'] as String).toLowerCase();
      final t = clean(row['flavor_text'] ?? row['text'] ?? '', code);
      if (t.isNotEmpty) out[code] = t;
    }
    return out;
  }

  /// null in English, and where there is no text in the language.
  static Future<String?> text(Directory folder, String kind, int id, {http.Client? client}) async {
    if (language.isEmpty) return null;
    final key = '$kind-$id', file = File('${folder.path}/gametexts/$key.json');
    var texts = _loaded[key];
    if (texts == null) {
      try {
        if (await file.exists()) {
          texts = Map<String, String>.from(jsonDecode(await file.readAsString()));
        } else {
          final uri = Uri.parse('https://pokeapi.co/api/v2/$kind/$id');
          final res = await (client?.get(uri) ?? http.get(uri)).timeout(const Duration(seconds: 30));
          if (res.statusCode != 200) return null;
          texts = read(utf8.decode(res.bodyBytes));
          if (texts.isNotEmpty) await replaceFile(file, utf8.encode(jsonEncode(texts)));
        }
      } catch (_) {
        // The English text stays, and the next visit asks again.
        return null;
      }
      _loaded[key] = texts;
    }
    final code = language.toLowerCase();
    return texts[code] ?? (code == 'ja' ? texts['ja-hrkt'] : null);
  }
}
