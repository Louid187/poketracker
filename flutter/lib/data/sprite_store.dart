// Port of apple/PokeTracker/Shared/SpriteView.swift (SpriteStyle, SpriteStore, SpriteDownloader).
import 'dart:async';
import 'dart:collection';
import 'dart:io';

import '../models/catalog.dart';

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/pokedex.dart';

/// A sprite art style from github.com/PokeAPI/sprites.
enum SpriteStyle {
  home('Pokémon HOME'),
  pixel('Pixel'),
  blackWhite('Black/White'),
  blackWhiteMoving('Black/White (Moving)');

  SpriteStyle get still => this == blackWhiteMoving ? blackWhite : this;

  const SpriteStyle(this.displayName);
  final String displayName;

  static SpriteStyle fromRaw(String raw) => values.where((v) => v.name == raw).firstOrNull ?? home;

  /// Folder in the sprites repo.
  String remoteFolder(bool shiny) => switch (this) {
    home => shiny ? 'sprites/pokemon/other/home/shiny' : 'sprites/pokemon/other/home',
    blackWhite || blackWhiteMoving =>
      'sprites/pokemon/versions/generation-v/black-white${this == blackWhiteMoving ? '/animated' : ''}${shiny ? '/shiny' : ''}',
    pixel => shiny ? 'sprites/pokemon/shiny' : 'sprites/pokemon',
  };

  Uri remoteURL(int id, bool shiny) {
    final base = sourceID(id), i = id ~/ slotStep, forms = cosmetics(base);
    final gender = i > 0 && i >= forms.length;
    final pixelOnly =
        id >= 10080 && id <= 10085 || shiny && (id >= 10094 && id <= 10099 || [10148, 10160, 10277].contains(id));
    final style = this == home && pixelOnly
        ? pixel
        : (gender && base == 133 || id == 843 || shiny && [493, 675, 679, 687, 774, 10013, 10220].contains(id))
        ? still
        : this;
    String file = i > 0 && !gender ? forms[i][style == home ? 'home' : 'pixel'] ?? '$base' : '$base';
    if (still == blackWhite && [1012, 1013].contains(base)) file = '$base';
    if (style == blackWhiteMoving && base == 716) file = '716-active';
    return Uri.parse(
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/${style.remoteFolder(shiny)}/${gender ? 'female/' : ''}$file.${style == blackWhiteMoving ? 'gif' : 'png'}',
    );
  }

  /// HOME renders are 512 px; they're stored at this size to save space. Pixel sprites are kept as they are.
  int? get storedSize => this == home ? 256 : null;
}

/// Downloads sprites on demand and keeps them in `<app folder>/Sprites/<style>/<normal|shiny>/<id>.png`.
class SpriteStore {
  final _logos = <String, Future<Uint8List?>>{};
  Future<Uint8List?> logo(String game) => _logos.putIfAbsent(game, () async {
    final name = logos[game]?['file'];
    if (name == null) return null;
    final file = File('${root.path}/logos/$game.png');
    try {
      if (await file.exists()) return await file.readAsBytes();
      final response = await _client
          .get(Uri.https('commons.wikimedia.org', '/wiki/Special:FilePath/$name', {'width': '330'}))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200 || response.headers['content-type']?.startsWith('image/') != true) return null;
      await file.parent.create(recursive: true);
      await file.writeAsBytes(response.bodyBytes);
      return response.bodyBytes;
    } catch (_) {
      return null;
    }
  });
  Future<Uint8List?> ball(Map b) async {
    final file = File('${root.path}/Balls/${b['id']}.png');
    try {
      if (await file.exists()) return await file.readAsBytes();
      final res = await _client
          .get(Uri.parse('https://raw.githubusercontent.com/PokeAPI/sprites/master/${b['sprite']}'))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      await file.parent.create(recursive: true);
      await file.writeAsBytes(res.bodyBytes);
      return res.bodyBytes;
    } catch (_) {
      return null;
    }
  }

  SpriteStore(Directory appFolder, {http.Client? client})
    : root = Directory('${appFolder.path}${Platform.pathSeparator}Sprites'),
      _client = client ?? http.Client();

  static late SpriteStore shared;

  final Directory root;
  final http.Client _client;
  final _memory = _LruCache<String, Uint8List>(600);
  final _inFlight = <String, Future<bool>>{};
  int _running = 0;
  final _waiting = Queue<Completer<void>>();

  /// Bumped when sprites are deleted, so views reload.
  final changes = ValueNotifier<int>(0);

  Directory folder(SpriteStyle style, bool shiny) => Directory(
    '${root.path}${Platform.pathSeparator}${style.name}${Platform.pathSeparator}${shiny ? 'shiny' : 'normal'}',
  );

  File localFile(int id, bool shiny, SpriteStyle style) =>
      File('${folder(style, shiny).path}${Platform.pathSeparator}$id.png');

  String _key(int id, bool shiny, SpriteStyle style) => '${style.name}-${shiny ? 's' : 'n'}-$id';

  /// The sprite if it's in memory already (no disk or network).
  Uint8List? cached(int id, bool shiny, SpriteStyle style) => _memory.get(_key(id, shiny, style));

  /// Loads from disk, or downloads and stores the sprite first.
  Future<Uint8List?> image(int id, bool shiny, SpriteStyle style) async {
    final key = _key(id, shiny, style);
    final hit = _memory.get(key);
    if (hit != null) return hit;
    final file = localFile(id, shiny, style);
    if (!await file.exists()) {
      try {
        if (!await download(id, shiny, style)) return null;
      } catch (_) {
        return null;
      }
    }
    final bytes = await file.readAsBytes();
    _memory.set(key, bytes);
    return bytes;
  }

  /// Downloads one sprite to disk unless it's there already. Returns true when the file exists afterwards.
  Future<bool> download(int id, bool shiny, SpriteStyle style) {
    final dest = localFile(id, shiny, style);
    return _inFlight.putIfAbsent(dest.path, () async {
      try {
        if (await dest.exists()) return true;
        await _acquire();
        try {
          final response = await _client.get(style.remoteURL(id, shiny));
          if (response.statusCode != 200) return false;
          final stored = await _prepare(response.bodyBytes, style) ?? response.bodyBytes;
          await dest.parent.create(recursive: true);
          final tmp = File('${dest.path}.tmp');
          await tmp.writeAsBytes(stored, flush: true);
          await tmp.rename(dest.path);
          return true;
        } finally {
          _release();
        }
      } finally {
        _inFlight.remove(dest.path);
      }
    });
  }

  // At most 8 downloads at a time, like the iOS session.
  Future<void> _acquire() async {
    if (_running < 8) {
      _running++;
      return;
    }
    final c = Completer<void>();
    _waiting.add(c);
    await c.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeFirst().complete();
    } else {
      _running--;
    }
  }

  /// Shrinks large sprites before storing them.
  static Future<Uint8List?> _prepare(Uint8List data, SpriteStyle style) async {
    final size = style.storedSize;
    if (size == null) return null;
    try {
      final probe = await ui.instantiateImageCodec(data);
      final frame = await probe.getNextFrame();
      final width = frame.image.width;
      frame.image.dispose();
      if (width <= size) return null;
      final codec = await ui.instantiateImageCodec(data, targetWidth: size, targetHeight: size);
      final img = (await codec.getNextFrame()).image;
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      return png?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// Number of stored sprites for a style (normal + shiny).
  Future<int> downloadedCount(SpriteStyle style) async {
    var n = 0;
    for (final shiny in [false, true]) {
      final dir = folder(style, shiny);
      if (await dir.exists()) {
        n += await dir.list().where((f) => f.path.endsWith('.png')).length;
      }
    }
    return n;
  }

  Future<void> deleteAll(SpriteStyle style) async {
    final dir = Directory('${root.path}${Platform.pathSeparator}${style.name}');
    if (await dir.exists()) await dir.delete(recursive: true);
    _memory.clear();
    changes.value++;
  }
}

/// Downloads every sprite of a style, with progress, for offline use.
class SpriteDownloader extends ChangeNotifier {
  SpriteDownloader(this.store);

  final SpriteStore store;

  SpriteStyle? runningStyle;
  int done = 0;
  int total = 0;
  int failed = 0;
  bool _cancelled = false;

  final queued = <SpriteStyle>{};
  bool get isRunning => runningStyle != null;

  Future<void> start(SpriteStyle style, List<PokemonEntry> entries) async {
    if (isRunning) {
      if (style != runningStyle) queued.add(style);
      notifyListeners();
      return;
    }
    final original = entries;
    entries = [
      for (final e in entries) ...[e, ...extras(e)],
      for (final f in battleForms.values) PokemonEntry.fromJson(Map<String, dynamic>.from(f)),
    ];
    if (runningStyle != null) return;
    final jobs = [
      for (final e in entries) ...[(e.id, false), (e.id, true)],
    ];
    runningStyle = style;
    total = jobs.length;
    done = 0;
    failed = 0;
    _cancelled = false;
    notifyListeners();
    var next = 0;
    Future<void> worker() async {
      while (!_cancelled && next < jobs.length) {
        final (id, shiny) = jobs[next++];
        var ok = false;
        try {
          ok = await store.download(id, shiny, style);
        } catch (_) {}
        done++;
        if (!ok) failed++;
        notifyListeners();
      }
    }

    await Future.wait([for (var i = 0; i < 8; i++) worker()]);
    for (final b in balls) {
      if (_cancelled) break;
      await store.ball(b);
    }
    if (showLogos) {
      for (final game in logos.keys) {
        if (_cancelled) break;
        await store.logo(game);
      }
    }
    runningStyle = null;
    notifyListeners();
    if (queued.isNotEmpty) {
      final nextStyle = queued.first;
      queued.remove(nextStyle);
      await start(nextStyle, original);
    }
  }

  void cancel() => _cancelled = true;
}

class _LruCache<K, V> {
  _LruCache(this.capacity);

  final int capacity;
  final _map = <K, V>{};

  V? get(K key) {
    final v = _map.remove(key);
    if (v != null) _map[key] = v;
    return v;
  }

  void set(K key, V value) {
    _map.remove(key);
    _map[key] = value;
    if (_map.length > capacity) _map.remove(_map.keys.first);
  }

  void clear() => _map.clear();
}
