// Opens every screen once with real data, so layout errors show up in tests and not in the app.
import 'dart:io';

import 'dart:convert';

import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/ui/features.dart';
import 'package:poketracker/ui/settings_screen.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/data/sprite_store.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/models/route_plan.dart';
import 'package:poketracker/ui/app_icon_screen.dart';
import 'package:poketracker/ui/collection_screen.dart';
import 'package:poketracker/ui/hunts/found_shiny_screen.dart';
import 'package:poketracker/ui/hunts/hunt_counter_screen.dart';
import 'package:poketracker/ui/hunts/hunt_edit_screen.dart';
import 'package:poketracker/ui/hunts/hunts_screen.dart';
import 'package:poketracker/ui/hunts/new_hunt_screen.dart';
import 'package:poketracker/ui/plans/plan_screen.dart';
import 'package:poketracker/ui/record_detail_screen.dart';
import 'package:poketracker/ui/scope.dart';
import 'package:poketracker/ui/shell.dart';
import 'package:poketracker/ui/stats_screen.dart';

late AppStore store;
late Hunt single;
late Hunt area;
late CaughtRecord record;
late RoutePlan plan;

/// Desktop window, then a small phone (portrait), so layouts are checked on both.
Size screenSize = Size(1280, 800);

Future<void> show(WidgetTester t, Widget screen) async {
  t.view.physicalSize = screenSize;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    AppScope(
      store: store,
      child: MaterialApp(home: screen),
    ),
  );
  await t.pump(Duration(milliseconds: 100));
  expect(t.takeException(), isNull);
}

void main() {
  setUpAll(() async {
    await loadCatalog();
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
    final dir = Directory.systemTemp.createTempSync('pt_smoke');
    SpriteStore.shared = SpriteStore(dir, client: MockClient((_) async => http.Response('', 404)));
    store = AppStore(dir);
    single = Hunt(pokemonID: 25, game: Game.scarlet, method: HuntMethod.masuda)..carryOver(120, 600);
    area = Hunt(pokemonID: 519, game: Game.black, method: HuntMethod.randomEncounter)
      ..slots = [AreaSlot(pokemonID: 519, isTarget: true, rate: 40), AreaSlot(pokemonID: 504, rate: 20)];
    record = CaughtRecord(pokemonID: 6, gameRaw: Game.sword.raw, methodRaw: HuntMethod.masuda.raw, encounters: 300);
    plan = RoutePlan(
      file: PlanImport.load('''
{ "title": "Test", "game": "soulSilver", "steps": [ { "title": "A", "stops": [ { "title": "Route 32",
  "items": [ { "pokemon": 194 }, { "pokemon": 132, "role": "helper" } ], "tasks": ["Task"],
  "sources": ["https://www.serebii.net/x"] } ] } ] }'''),
    );
    store.hunts.addAll([single, area]);
    store.records.add(record);
    store.plans.add(plan);
    store.data.profiles.add({...fresh(), 'game': 'scarlet', 'name': 'Test', 'registered': <int>[]});
    store.data.wishes.add({...fresh(), 'pokemonID': 25, 'priority': 'high', 'notes': ''});
    store.data.cards.add({...fresh(), 'size': 5, 'cells': List.generate(25, (i) => i), 'name': 'Test'});
    final file = Encounters(dir).file(Game.gold);
    file.parent.createSync(recursive: true);
    File('../shared/data/encounters/gold.json').copySync(file.path);
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  for (final size in [Size(1280, 800), Size(360, 740)]) {
    group('${size.width.toInt()}x${size.height.toInt()}', () {
      setUp(() => screenSize = size);
      testWidgets('New Profile and medals', (t) async {
        await show(t, NewProfile());
        await t.tap(find.text('Paldea').first);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await show(t, achievementsPage());
        await show(t, MedalMoment([for (final m in medals(store).where((m) => m.tier > 0)) m]));
        await t.pumpAndSettle();
        expect(find.text('1 Shiny'), findsOneWidget);
      });
      testWidgets('Adaptive tabs', (t) async {
        await show(t, RootView(downloader: SpriteDownloader(SpriteStore.shared)));
        await t.tap(find.text('Dex').last);
        await t.pumpAndSettle();
        expect(find.text('Places'), findsOneWidget);
      });
      testWidgets('Dex and Places', (t) async {
        await show(t, DexScreen());
        await t.tap(find.text('Places'));
        await t.pump();
      });
      testWidgets('Donuts', (t) async => show(t, donutPage()));
      testWidgets('Effectiveness', (t) async => show(t, effectiveness()));
      testWidgets('Battle form', (t) async => show(t, PokemonPage(10033, game: Game.gold)));
      testWidgets('Pokemon', (t) async => show(t, PokemonPage(25, game: Game.gold)));
      testWidgets('Location', (t) async {
        final data = jsonDecode(Encounters(store.folder).file(Game.gold).readAsStringSync());
        await show(t, LocationPage(const [Game.gold], data['locations'][0]['name'], data: {Game.gold: data}));
      });
      testWidgets('Game Profile', (t) async => show(t, ProfilePage(store.data.profiles.first['id'])));
      testWidgets('Wishlist and Bingo', (t) async {
        await show(t, Wishlist());
        await t.tap(find.text('Bingo'));
        await t.pump();
      });
      testWidgets('Card editor', (t) async => show(t, BingoEditor()));
      testWidgets('Living boxes', (t) async => show(t, Scaffold(body: Boxes())));
      testWidgets('Done Today', (t) async => show(t, Activity()));
      testWidgets('Calendar', (t) async => show(t, Activity(calendar: true)));
      testWidgets('Hunt tools', (t) async {
        await show(t, HuntCounterScreen(huntID: single.id));
        await t.tap(find.byTooltip('Hunt Tools'));
        await t.pumpAndSettle();
        expect(find.text('Egg Helper'), findsOneWidget);
      });
      testWidgets('Moves and Items', (t) async {
        await show(t, DexScreen());
        await t.tap(find.text('Moves'));
        await t.pump();
        expect(t.takeException(), isNull);
        await t.tap(find.text('Items'));
        await t.pump();
        expect(t.takeException(), isNull);
      });
      testWidgets('Battle panel', (t) async {
        await show(
          t,
          Scaffold(body: ListView(children: [factsPanel(25, Game.gold), battleEditor({}, Game.gold, 25, () {})])),
        );
        expect(t.takeException(), isNull);
      });
      testWidgets('Calculator', (t) async => show(t, Calculator()));
      testWidgets('Recap', (t) async => show(t, Recap()));
      testWidgets('Settings', (t) async => show(t, SettingsScreen(downloader: SpriteDownloader(SpriteStore.shared))));
      testWidgets('hunts list', (t) async => show(t, HuntsScreen(settings: () {})));
      testWidgets('new hunt', (t) async {
        await show(t, NewHuntScreen());
        await t.tap(find.text('Area'));
        await t.pump();
        expect(t.takeException(), isNull);
      });
      testWidgets('counter', (t) async => show(t, HuntCounterScreen(huntID: single.id)));
      testWidgets('area counter', (t) async => show(t, HuntCounterScreen(huntID: area.id)));
      testWidgets('edit hunt', (t) async => show(t, HuntEditScreen(huntID: area.id)));
      testWidgets('found shiny', (t) async {
        await show(t, FoundShinyScreen(huntID: single.id));
        await t.tap(find.text('Phase'));
        await t.pump();
        expect(t.takeException(), isNull);
      });
      testWidgets('area found shiny', (t) async => show(t, AreaFoundShinyScreen(huntID: area.id)));
      testWidgets('plan', (t) async => show(t, PlanScreen(planID: plan.id)));
      testWidgets('plan request', (t) async => show(t, PlanRequestScreen()));
      testWidgets('paste plan', (t) async => show(t, PlanPasteScreen()));
      testWidgets('stats', (t) async => show(t, StatsScreen()));
      testWidgets('chance games', (t) async => show(t, ChanceGamesScreen()));
      testWidgets('collection', (t) async => show(t, CollectionScreen()));
      testWidgets('add pokemon', (t) async => show(t, AddPokemonScreen(isShiny: true)));
      testWidgets('record detail', (t) async => show(t, RecordDetailScreen(recordID: record.id)));
      testWidgets('icon preview', (t) async => show(t, Scaffold(body: IconPreview(pokemonID: 130))));
      testWidgets('mass edit', (t) async => show(t, MassEditScreen(pokemonIDs: {1, 4})));
    });
  }
}
