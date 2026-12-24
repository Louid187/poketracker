// Draws screens with sample data into PNG files, to compare them with the iOS and Mac app.
// Runs only when SHOTS (output folder) and SHOTS_DATA (folder with sprites) are set. No network, no real data.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/data/sprite_store.dart';
import 'package:poketracker/main.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/models/route_plan.dart';
import 'package:poketracker/ui/features.dart';
import 'package:poketracker/ui/hunts/found_shiny_screen.dart';
import 'package:poketracker/ui/hunts/hunt_counter_screen.dart';
import 'package:poketracker/ui/hunts/hunt_edit_screen.dart';
import 'package:poketracker/ui/hunts/hunts_screen.dart';
import 'package:poketracker/ui/hunts/new_hunt_screen.dart';
import 'package:poketracker/ui/look.dart';
import 'package:poketracker/ui/plans/plan_screen.dart';
import 'package:poketracker/ui/record_detail_screen.dart';
import 'package:poketracker/ui/settings_screen.dart';

final out = Platform.environment['SHOTS'];
final data = Platform.environment['SHOTS_DATA'];
final only = Platform.environment['SHOTS_ONLY']?.split(',');

late AppStore store;

Future<void> font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    if (File(f).existsSync()) loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await loader.load();
}

Future<void> settle(WidgetTester t, [int rounds = 12]) async {
  for (int i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<void> shoot(WidgetTester t, String name) async {
  await settle(t);
  final box = t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await box.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() => shots('win', const Size(1340, 860));

/// The phone's run in a file of their own, at the same time.
void shots(String suffix, Size size) {
  if (out == null || data == null) {
    test('Screenshots', () {}, skip: 'SHOTS is not set');
    return;
  }
  setUpAll(() async {
    const win = 'C:/Windows/Fonts';
    final ui = ['segoeui', 'seguisb', 'segoeuib', 'seguibl', 'segoeuil'].map((f) => '$win/$f.ttf').toList();
    await font('Segoe UI', ui);
    await font('Roboto', ui);
    await font('Segoe Fluent Icons', ['$win/SegoeIcons.ttf']);
    final cache = '${File(Platform.resolvedExecutable).parent.parent.parent.path}/artifacts/material_fonts';
    final icons = [
      '$cache/materialicons-regular.otf',
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    ].firstWhere((f) => File(f).existsSync());
    await font('MaterialIcons', [icons]);
    final dir = Directory(data!);
    await loadCatalog();
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
    SpriteStore.shared = SpriteStore(dir, client: MockClient((_) async => http.Response('', 404)));
    final work = Directory.systemTemp.createTempSync('pt_shots');
    for (final d in ['items', 'encounters', 'learnsets']) {
      final from = Directory('${dir.path}/$d');
      if (!from.existsSync()) continue;
      Directory('${work.path}/$d').createSync();
      for (final f in from.listSync().whereType<File>()) {
        f.copySync('${work.path}/$d/${f.uri.pathSegments.last}');
      }
    }
    store = AppStore(work);
    final now = DateTime.now();
    store.hunts.addAll([
      Hunt(pokemonID: 6, game: Game.scarlet, method: HuntMethod.masuda)..carryOver(1243, 18600),
      Hunt(pokemonID: 131, game: Game.shiningPearl, method: HuntMethod.randomEncounter)..carryOver(412, 5400),
      Hunt(pokemonID: 519, game: Game.black, method: HuntMethod.randomEncounter)
        ..slots = [
          AreaSlot(pokemonID: 519, isTarget: true, rate: 40),
          AreaSlot(pokemonID: 504, rate: 20),
          AreaSlot(pokemonID: 506, isTarget: true, rate: 40),
        ]
        ..carryOver(230, 3000),
    ]);
    for (final (i, id) in [1, 4, 6, 7, 25, 133, 134, 135, 143, 149, 150, 249, 250, 282, 448, 700, 5, 17].indexed) {
      store.records.add(
        CaughtRecord(
          pokemonID: id,
          gameRaw: [Game.scarlet, Game.soulSilver, Game.sword][i % 3].raw,
          methodRaw: HuntMethod.randomEncounter.raw,
          encounters: 200 + i * 173,
          isShiny: i.isEven,
          date: now.subtract(Duration(days: i * 9)),
        ),
      );
    }
    store.plans.add(
      RoutePlan(
        file: PlanImport.load(
          '''
{ "title": "Johto Dex", "game": "soulSilver", "steps": [ { "title": "New Bark to Violet", "stops": [ { "title": "Route 32",
  "items": [ { "pokemon": 194 }, { "pokemon": 179 } ], "tasks": ["Get the Old Rod"] },
  { "title": "Union Cave", "items": [ { "pokemon": 74 }, { "pokemon": 95 } ] } ] },
  { "title": "Azalea", "stops": [ { "title": "Ilex Forest", "items": [ { "pokemon": 46 }, { "pokemon": 43 } ] } ] } ] }''',
        ),
      ),
    );
    store.data.profiles.add({...fresh(), 'game': 'soulSilver', 'name': 'SoulSilver', 'registered': <int>[]});
    store.data.profiles.add({...fresh(), 'game': 'scarlet', 'name': 'Scarlet', 'registered': <int>[]});
    store.data.wishes.addAll([
      {...fresh(), 'pokemonID': 384, 'priority': 'high', 'notes': ''},
      {...fresh(), 'pokemonID': 94, 'priority': 'medium', 'notes': ''},
      {...fresh(), 'pokemonID': 197, 'priority': 'low', 'notes': ''},
    ]);
  });

  Future<void> app(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    if (Platform.environment['SHOTS_PLAIN'] == '1') store.setLocal('colorLook', 'off');
    await t.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: PokeTrackerApp(store: store, downloader: SpriteDownloader(SpriteStore.shared)),
      ),
    );
  }

  final pages = <String, Widget Function()>{
    'pokemon': () => PokemonPage(6),
    'pokemon2': () => PokemonPage(25, initialShiny: true),
    'catch': () => RecordDetailScreen(recordID: store.records.first.id),
    'counter': () => HuntCounterScreen(huntID: store.hunts.first.id),
    'area': () => HuntCounterScreen(huntID: store.hunts[2].id),
    'save': () => ProfilePage(store.data.profiles.first['id']),
    'plan': () => PlanScreen(planID: store.plans.first.id),
    'wishlist': () => Wishlist(),
    'region': () => RegionPage('Johto', const [Game.heartGold, Game.soulSilver]),
    'move': () => movePage(53, Game.scarlet),
    'missing': () => MissingPage(store.data.profiles.first),
    'goals': () => goalScreen(),
    'achievements': () => achievementsPage(),
    'calendar': () => Activity(calendar: true),
    'effectiveness': () => effectiveness(),
    'iv': () => ivPage(6, Game.scarlet),
  };
  final sheets = <String, Widget Function()>{
    'settings': () => SettingsScreen(downloader: SpriteDownloader(SpriteStore.shared)),
    'newhunt': () => NewHuntScreen(target: 6),
    'addcatch': () => AddPokemonScreen(isShiny: true, pokemonID: 25),
    'edithunt': () => HuntEditScreen(huntID: store.hunts.first.id),
    'found': () => FoundShinyScreen(huntID: store.hunts.first.id),
  };
  void shot(String name, Future<void> Function(WidgetTester) run) => testWidgets('$name $suffix', (t) async {
    debugDefaultTargetPlatformOverride = suffix == 'win' ? TargetPlatform.windows : TargetPlatform.android;
    try {
      await app(t, size);
      await settle(t, 6);
      await run(t);
      await shoot(t, '$name-$suffix');
      final e = t.takeException();
      if (e != null) File('$out/errors-$suffix.txt').writeAsStringSync('$name-$suffix: $e\n', mode: FileMode.append);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }, skip: only != null && !only!.contains(name));

  for (final (i, tab) in ['hunts', 'collection', 'dex', 'stats'].indexed) {
    shot(tab, (t) async {
      currentTab.value = i;
      await settle(t, 4);
    });
  }
  for (final e in pages.entries) {
    shot(e.key, (t) async {
      final c = t.element(find.byType(HuntsScreen, skipOffstage: false).first);
      openPage<void>(c, e.value());
      await settle(t, 6);
    });
  }
  for (final e in sheets.entries) {
    shot(e.key, (t) async {
      final c = t.element(find.byType(HuntsScreen, skipOffstage: false).first);
      Navigator.of(c, rootNavigator: true).push(sheet<void>((_) => e.value()));
      await settle(t, 6);
    });
  }
}
