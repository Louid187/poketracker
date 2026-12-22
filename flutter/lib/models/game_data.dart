import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

typedef JsonMap = Map<String, dynamic>;
const source = 'https://raw.githubusercontent.com/Louid187/poketracker/main/shared/data/';
JsonMap bundled = {}, active = {};
Future<String> catalogText(Directory? folder, String name) async {
  if (folder != null && active['files']?[name] != null && active['files'][name] != bundled['files'][name]) {
    return File('${folder.path}/catalog/${active['files'][name]}.json').readAsString();
  }
  return rootBundle.loadString('assets/$name');
}

Future<void> initializeData(Directory folder) async {
  bundled = jsonDecode(await rootBundle.loadString('assets/versions.json'));
  active = bundled;
  try {
    final m = jsonDecode(await File('${folder.path}/catalog/current.json').readAsString());
    if (m['revision'] > bundled['revision']) {
      for (final k in bundled['files'].keys) {
        if (k.contains('/') || m['files'][k] == bundled['files'][k]) continue;
        final hash = m['files'][k];
        if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) return;
        final bytes = await File('${folder.path}/catalog/$hash.json').readAsBytes();
        if (sha256.convert(bytes).toString() != hash) return;
      }
      active = m;
    }
  } catch (_) {
    active = bundled;
  }
}

Future<List<int>> fetchData(String name, [String? hash, http.Client? client]) async {
  if (!RegExp(r'^(?:(?:items|learnsets|encounters)/)?[A-Za-z0-9_-]+\.json$').hasMatch(name)) {
    throw const FormatException();
  }
  final uri = Uri.parse('$source$name');
  final res = await (client?.get(uri) ?? http.get(uri)).timeout(const Duration(seconds: 30));
  if (res.statusCode != 200 || hash != null && sha256.convert(res.bodyBytes).toString() != hash) {
    throw const FormatException('Could not verify game data');
  }
  final value = jsonDecode(utf8.decode(res.bodyBytes));
  if (name == 'pokedex.json'
      ? value is! List || value.isEmpty || value.any((v) => v is! Map || v['id'] is! int || v['name'] is! String)
      : value is! JsonMap) {
    throw const FormatException();
  }
  if (name.startsWith('encounters/') && value['locations'] is! List ||
      name.startsWith('learnsets/') && value['pokemon'] is! Map ||
      name.startsWith('items/') && value['items'] is! Map) {
    throw const FormatException();
  }
  return res.bodyBytes;
}

Future<void> replaceFile(File dest, List<int> bytes) async {
  await dest.parent.create(recursive: true);
  final temp = File('${dest.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
  await temp.writeAsBytes(bytes, flush: true);
  await temp.rename(dest.path);
}

Future<JsonMap> gameFile(Directory folder, String name) async {
  final file = File('${folder.path}/$name');
  if (!await file.exists()) await replaceFile(file, await fetchData(name));
  return jsonDecode(await file.readAsString());
}

Future<JsonMap> refreshData(Directory folder, {http.Client? client}) async {
  final bytes = await fetchData('versions.json', null, client);
  final JsonMap manifest = jsonDecode(utf8.decode(bytes));
  if (manifest['format'] != 1 || manifest['revision'] is! int || manifest['revision'] < active['revision']) {
    throw const FormatException();
  }
  final pending = <File, List<int>>{};
  for (final String name in (bundled['files'] as Map).keys) {
    final String hash = manifest['files'][name];
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) throw const FormatException();
    final perGame = name.contains('/');
    if (!perGame && hash == bundled['files'][name]) continue;
    final dest = File('${folder.path}/${perGame ? name : "catalog/$hash.json"}');
    if (await dest.exists()) {
      if (sha256.convert(await dest.readAsBytes()).toString() == hash) continue;
    } else if (perGame) {
      continue;
    }
    final data = await fetchData(name, hash, client);
    if (!perGame) {
      final obj = jsonDecode(utf8.decode(data)), base = jsonDecode(await rootBundle.loadString('assets/$name'));
      if (base is Map && (obj is! Map || !base.keys.every((k) => obj[k]?.runtimeType == base[k]?.runtimeType))) {
        throw const FormatException();
      }
    }
    pending[dest] = data;
  }
  for (final e in pending.entries) {
    await replaceFile(e.key, e.value);
  }
  await replaceFile(File('${folder.path}/catalog/current.json'), bytes);
  return manifest;
}
