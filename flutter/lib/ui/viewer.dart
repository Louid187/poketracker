part of 'features.dart';

const pairs = {678: 10025, 876: 10186, 902: 10248, 916: 10254};
Widget spriteViewer(int initial, bool shiny) {
  final id = sourceID(initial);
  final male = pairs.entries.where((e) => e.value == id).firstOrNull?.key ?? id;
  final other = pairs[male] ?? (hasFemale(male) ? slotStep + male : null);
  bool female = initial == other;
  String? compare;
  double split = .5;
  return StatefulBuilder(
    builder: (c, set) {
      final s = AppScope.of(c),
          style = SpriteStyle.fromRaw(s.spriteStyle),
          moving = style == SpriteStyle.blackWhiteMoving && s.local('spriteViewerMoving') != 'off';
      compare ??= other != null && s.local('spriteCompareGenders') == '1'
          ? 'gender'
          : s.local('spriteCompare') == '1'
          ? 'shiny'
          : 'off';
      final gender = compare == 'gender', on = compare != 'off';
      Widget image(bool right) => SpriteView(
        id: other == null
            ? initial
            : (gender ? right : female)
            ? other
            : male,
        shiny: compare == 'shiny' ? right : shiny,
        fixedStyle: moving ? style : style.still,
      );
      return Scaffold(
        appBar: AppBar(title: Text(Pokedex.shared.name(id))),
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: LayoutBuilder(
                    builder: (c, box) => GestureDetector(
                      onHorizontalDragUpdate: on
                          ? (d) => set(() => split = (d.localPosition.dx / box.maxWidth).clamp(0, 1))
                          : null,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          image(false),
                          if (on) ...[
                            ClipRect(clipper: SplitClip(split), child: image(true)),
                            Positioned(
                              left: box.maxWidth * split,
                              top: 0,
                              bottom: 0,
                              width: 2,
                              child: const ColoredBox(color: Colors.grey),
                            ),
                            for (final right in [false, true])
                              Align(
                                alignment: right ? Alignment.topRight : Alignment.topLeft,
                                child: Chip(
                                  label: Text(gender ? (right ? 'Female' : 'Male') : (right ? 'Shiny' : 'Normal')),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                if (other != null && !gender)
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Male')),
                      ButtonSegment(value: true, label: Text('Female')),
                    ],
                    selected: {female},
                    onSelectionChanged: (v) => set(() => female = v.first),
                  ),
                if (compare != 'shiny')
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Normal')),
                      ButtonSegment(value: true, label: Text('Shiny')),
                    ],
                    selected: {shiny},
                    onSelectionChanged: (v) => set(() => shiny = v.first),
                  ),
              ],
            ),
            choice(
              'Compare',
              compare,
              {'off': 'Off', 'shiny': 'Normal and Shiny', if (other != null) 'gender': 'Male and Female'},
              (v) {
                s.setLocal('spriteCompare', v == 'shiny' ? '1' : '');
                s.setLocal('spriteCompareGenders', v == 'gender' ? '1' : '');
                set(() => compare = v);
              },
            ),
            if (style == SpriteStyle.blackWhiteMoving)
              SwitchRow(
                title: 'Moving',
                value: moving,
                onChanged: (v) => s.setLocal('spriteViewerMoving', v ? '1' : 'off'),
              ),
          ],
        ),
      );
    },
  );
}

class SplitClip extends CustomClipper<Rect> {
  final double x;
  SplitClip(this.x);
  @override
  Rect getClip(Size size) => Rect.fromLTRB(x * size.width, 0, size.width, size.height);
  @override
  bool shouldReclip(SplitClip oldClipper) => x != oldClipper.x;
}

String spotText(String text, Game g) => [Game.brilliantDiamond, Game.shiningPearl].contains(g) && text.length == 8
    ? [for (int i = 6; i >= 0; i -= 2) text.substring(i, i + 2)].join()
    : text;
String hexSpots(int n) => n.toRadixString(16).padLeft(8, '0').toUpperCase();
const shapeStarts = [
  (15, 27, 30, [0, 1, 2, 2, 2, 2, 1, 0]),
  (17, 51, 54, [0, 1, 2, 2, 2, 2, 1, 0]),
  (33, 30, 32, [0, 1, 2, 2, 2, 2, 2, 1, 0]),
  (33, 43, 45, [0, 2, 3, 3, 3, 3, 3, 3, 2, 0]),
];
void paintSpots(Uint8List pixels, int width, int value, bool shiny) {
  for (final (i, shape) in shapeStarts.indexed) {
    final dx = (value >> (8 * i) & 15) - 2, dy = value >> (8 * i + 4) & 15;
    for (final (row, grow) in shape.$4.indexed) {
      for (int x = shape.$2 - grow + dx; x <= shape.$3 + grow + dx; x++) {
        final offset = ((shape.$1 + row + dy) * width + x) * 4;
        if (offset < 0 || offset + 3 >= pixels.length || pixels[offset + 3] != 255) continue;
        final rgb = pixels[offset] << 16 | pixels[offset + 1] << 8 | pixels[offset + 2];
        final color = switch (rgb) {
          0xE6D5A4 => shiny ? 0xA4CD10 : 0xEE524A,
          0xCDA473 => shiny ? 0x7B9C00 : 0xBD4A31,
          _ => null,
        };
        if (color != null) {
          pixels[offset] = color >> 16;
          pixels[offset + 1] = color >> 8;
          pixels[offset + 2] = color;
        }
      }
    }
  }
}

Future<Uint8List?> spotted(int value, bool shiny) async {
  final raw = await SpriteStore.shared.image(327, shiny, SpriteStyle.pixel);
  if (raw == null) return null;
  final codec = await ui.instantiateImageCodec(raw);
  final img = (await codec.getNextFrame()).image;
  codec.dispose();
  final data = (await img.toByteData())!.buffer.asUint8List();
  paintSpots(data, img.width, value, shiny);
  final next = Completer<ui.Image>();
  ui.decodeImageFromPixels(data, img.width, img.height, ui.PixelFormat.rgba8888, next.complete);
  img.dispose();
  final output = await next.future;
  final bytes = await output.toByteData(format: ui.ImageByteFormat.png);
  output.dispose();
  return bytes?.buffer.asUint8List();
}

Widget pattern(int value, bool shiny, double size) => SizedBox.square(
  dimension: size,
  child: FutureBuilder(
    future: spotted(value, shiny),
    builder: (c, s) => s.data == null
        ? const SizedBox()
        : Image.memory(s.data!, gaplessPlayback: true, filterQuality: FilterQuality.none),
  ),
);
Widget spotEditor(String? text, Game g) {
  int value = int.tryParse(text ?? '', radix: 16) ?? 0x88888888;
  int active = 0;
  bool shiny = false;
  return StatefulBuilder(
    builder: (c, set) {
      final code = spotText(hexSpots(value), g);
      Widget arrow(IconData icon, int shift, int amount) => IconButton(
        icon: Icon(icon),
        onPressed: () => set(() {
          final index = active * 8 + shift;
          final next = (((value >> index) & 15) + amount).clamp(0, 15);
          value = (value & ~(15 << index)) | (next << index);
        }),
      );
      return Scaffold(
        appBar: AppBar(
          title: const Text('Spots'),
          actions: [TextButton(onPressed: () => Navigator.pop(c, hexSpots(value)), child: const Text('Done'))],
        ),
        body: ListView(
          children: [
            Center(
              child: GestureDetector(
                onPanStart: (d) {
                  double distance(int i) {
                    final sh = shapeStarts[i],
                        x = (sh.$2 + sh.$3) / 2 - 2 + (value >> (8 * i) & 15),
                        y = sh.$1 + sh.$4.length / 2 + (value >> (8 * i + 4) & 15);
                    return (d.localPosition - Offset(x, y) * 3).distance;
                  }

                  active = [0, 1, 2, 3].reduce((a, b) => distance(a) < distance(b) ? a : b);
                },
                onPanUpdate: (d) => set(() {
                  final sh = shapeStarts[active],
                      x = (d.localPosition.dx / 3 - (sh.$2 + sh.$3) / 2 + 2).round().clamp(0, 15),
                      y = (d.localPosition.dy / 3 - sh.$1 - sh.$4.length / 2).round().clamp(0, 15);
                  value = (value & ~(255 << (active * 8))) | ((x + y * 16) << (active * 8));
                }),
                child: pattern(value, shiny, 288),
              ),
            ),
            Center(
              child: Wrap(
                children: [
                  for (int i = 0; i < 4; i++)
                    ChoiceChip(
                      label: Text('Spot ${i + 1}'),
                      selected: i == active,
                      onSelected: (_) => set(() => active = i),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                arrow(Icons.arrow_back, 0, -1),
                Column(children: [arrow(Icons.arrow_upward, 4, -1), arrow(Icons.arrow_downward, 4, 1)]),
                arrow(Icons.arrow_forward, 0, 1),
              ],
            ),
            SwitchRow(title: 'Shiny', value: shiny, onChanged: (v) => set(() => shiny = v)),
            ListTile(
              title: Text(code),
              trailing: const Icon(Icons.edit),
              onTap: () async {
                final t = await askText(c, 'Eight hex digits', code);
                if (t != null && RegExp(r'^[a-fA-F0-9]{8}$').hasMatch(t) && c.mounted) {
                  set(() => value = int.parse(spotText(t, g), radix: 16));
                }
              },
            ),
            TextButton(onPressed: () => Navigator.pop(c, ''), child: const Text('Clear')),
          ],
        ),
      );
    },
  );
}

Future<List> dexEntries(int id, Directory folder) async {
  final f = File('${folder.path}/dexEntries/$id.json');
  if (!await f.exists()) {
    final response = await http
        .get(Uri.https('pokeapi.co', '/api/v2/pokemon-species/$id/'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw const FormatException();
    final entries = jsonDecode(utf8.decode(response.bodyBytes))['flavor_text_entries'] as List;
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(entries));
  }
  return jsonDecode(await f.readAsString());
}

Widget dexText(int id) {
  String lang = language.isEmpty ? 'en' : language;
  Future<List>? future;
  return StatefulBuilder(
    builder: (c, set) => ExpansionTile(
      title: const Text('Dex Entries'),
      onExpansionChanged: (v) {
        if (v) set(() => future ??= dexEntries(id, AppScope.of(c).folder));
      },
      children: [
        FutureBuilder(
          future: future,
          builder: (ctx, s) {
            if (s.hasError) {
              return ListTile(
                title: const Text('Retry'),
                onTap: () => set(() => future = dexEntries(id, AppScope.of(c).folder)),
              );
            }
            if (!s.hasData) return const LinearProgressIndicator();
            final list = s.data!, available = {for (final row in list) row['language']['name'] as String};
            if (!available.contains(lang)) lang = 'en';
            final grouped = <String, List<String>>{};
            for (final row in list) {
              if (row['language']['name'] == lang) {
                final text = row['flavor_text'].toString().replaceAll(RegExp(r'\s+'), ' ').trim();
                (grouped[text] ??= []).add(row['version']['name']);
              }
            }
            return Column(
              children: [
                choice('Language', lang, {
                  for (final l in available) l: languageNames[l] ?? l,
                }, (v) => set(() => lang = v)),
                for (final e in grouped.entries)
                  ListTile(
                    title: Wrap(spacing: 6, children: [for (final v in e.value) versionLabel(v)]),
                    subtitle: Text(e.key),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

Widget versionLabel(String name) {
  String clean(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  final game = Game.values.where((g) => clean(g.raw) == clean(name)).firstOrNull;
  return game == null ? Text(name) : gameText(game);
}

bool validSpot(dynamic text) => text is String && RegExp(r'^[A-Fa-f0-9]{8}$').hasMatch(text);
String slotLabel(int id) {
  final d = Pokedex.shared, e = d.entry(sourceID(id));
  if (e == null || id == e.id) return battleForms[id]?['title'] ?? d.name(id);
  return extras(e).where((v) => v.id == id).firstOrNull?.displayName ?? e.displayName;
}
