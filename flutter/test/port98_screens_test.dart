// Opens the screens of 0.9.1 to 0.9.8 on a phone and in a window, in Color and No Color.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/data/sprite_store.dart';
import 'package:poketracker/models/catalog.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/pokedex.dart';
import 'package:poketracker/models/plan_maker.dart';
import 'package:poketracker/models/route_plan.dart';
import 'package:poketracker/models/run.dart';
import 'package:poketracker/models/team.dart';
import 'package:poketracker/models/customizing.dart';
import 'package:poketracker/ui/customize.dart';
import 'package:poketracker/ui/features.dart';
import 'package:poketracker/ui/look.dart';
import 'package:poketracker/ui/scope.dart';
import 'package:poketracker/ui/settings_screen.dart';
import 'package:poketracker/ui/shell.dart';
import 'package:poketracker/ui/stats_screen.dart';

import 'shots_test.dart' as shots show font, out, shoot;

late AppStore store;
late Map<String, dynamic> file, team;
final runs = <String, Run>{};

/// No layout error; says which widget it was if there is one.
void fine(WidgetTester t) {
  final e = t.takeException();
  if (e != null)
    fail(
      e is FlutterError
          ? e.diagnostics.map((d) => d.toStringDeep()).join('\n')
          : '$e\n${e is Error ? e.stackTrace : ''}',
    );
}

/// Scrolls down until it is there; long pages build only what is near.
Future<void> reach(WidgetTester t, Finder f) async {
  for (int i = 0; i < 40 && f.evaluate().isEmpty; i++) {
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -150), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 60));
  }
  // In the middle, not under the bar.
  Scrollable.ensureVisible(t.element(f.first), alignment: .5);
  await t.pump(const Duration(milliseconds: 100));
  fine(t);
}

Future<void> press(WidgetTester t, Finder f) async {
  await reach(t, f);
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 100));
  await t.pump(const Duration(milliseconds: 400));
  fine(t);
}

Future<void> show(WidgetTester t, Widget screen, {Size? size}) async {
  t.view.physicalSize = size ?? const Size(390, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final colored = store.local('colorLook') != 'off';
  await t.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('shot'),
      child: AppScope(
        store: store,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(colored ? Brightness.dark : Brightness.light, colored: colored),
          home: screen,
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 100));
  fine(t);
}

/// Scrolls through the whole page, so everything is laid out once.
Future<void> through(WidgetTester t) async {
  for (int i = 0; i < 6; i++) {
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -500), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 60));
    fine(t);
  }
}

void main() {
  setUpAll(() async {
    await loadCatalog();
    Pokedex.shared = Pokedex.fromJsonString(File('assets/pokedex.json').readAsStringSync());
    final dir = Directory.systemTemp.createTempSync('pt_98');
    SpriteStore.shared = SpriteStore(dir, client: MockClient((_) async => http.Response('', 404)));
    store = AppStore(dir);
    store.lastGame = Game.scarlet;
    store.hunts.add(Hunt(pokemonID: 25, game: Game.scarlet, method: HuntMethod.masuda)..carryOver(120, 600));
    for (final (id, n) in [(6, 300), (25, 900), (194, 5), (132, 4000), (133, 1200), (1, 60)]) {
      store.records.add(
        CaughtRecord(pokemonID: id, gameRaw: Game.sword.raw, methodRaw: HuntMethod.masuda.raw, encounters: n)
          ..oddsLabel = '1/512'
          ..extra['ball'] = 'premier',
      );
    }
    store.data.profiles.add({...fresh(), 'game': 'scarlet', 'name': 'Test', 'registered': <int>[]});
    // Everything that would be downloaded.
    for (final kind in ['encounters', 'items', 'learnsets']) {
      Directory('${dir.path}/$kind').createSync();
      for (final f in Directory('../shared/data/$kind').listSync().whereType<File>()) {
        f.copySync('${dir.path}/$kind/${f.uri.pathSegments.last}');
      }
    }
    file = {...fresh(), 'game': 'soulSilver', 'name': 'Kanto and Johto', 'registered': <int>[]};
    store.data.profiles.add(file);
    CaughtRecord own(int id, String nick, int level) => CaughtRecord(
      pokemonID: id,
      gameRaw: 'soulSilver',
      nickname: nick,
      extra: {
        'profileID': file['id'],
        'level': level,
        'moves': [33],
      },
    );
    store.records.addAll([own(163, 'Hootie', 9), own(161, 'A very long nickname', 14), own(74, '', 60)]);
    final r = store.records.reversed.take(3).toList().reversed.toList();
    for (final kind in ['nuzlocke', 'soulLink']) {
      final run = Run.start(kind)
        ..set('levelCap', true)
        ..json['cap'] = 20;
      if (kind == 'soulLink') run.set('types', true);
      if (kind == 'soulLink') run.json['partner'] = {'name': 'Alexandra the Great', 'game': 'heartGold'};
      Map<String, dynamic> met(String place, CaughtRecord c, int other) => {
        ...Run.newEncounter(place, pokemon: c.pokemonID),
        'record': c.id,
        if (kind == 'soulLink') 'partner': {'result': 'caught', 'pokemon': other, 'nickname': 'Buddy', 'level': 12},
      };
      run.save(met('Route 29', r[0], 16), true);
      run.save(met('Dark Cave', r[2], 41), true);
      run.save({...Run.newEncounter('Route 30'), 'result': 'none'}, false);
      run.save({...Run.newEncounter('Route 31', pokemon: 69), 'result': 'missed'}, false);
      run.save(met('Route 32', r[1], 179), true);
      run.lose(run.encounters.last['id'], {'to': 'trainer', 'name': 'Falkner', 'level': 9, 'place': 'Violet City'});
      runs[kind] = run;
    }
    team = newTeam('Johto and a long name', Game.soulSilver, [
      memberOf(r[2])..['moves'] = [33, 89, 157, 153],
      {
        ...newMember(157),
        'moves': [52, 98],
        'level': 40,
      },
      {...newMember(130), 'shiny': true},
    ]);
    linkTeam(team, file, store.data.teams);
    store.data.teams.add(team);
    // The real fonts, where they are: the test font is far wider.
    if (Directory('C:/Windows/Fonts').existsSync()) {
      const win = 'C:/Windows/Fonts';
      final ui = ['segoeui', 'seguisb', 'segoeuib', 'seguibl', 'segoeuil'].map((f) => '$win/$f.ttf').toList();
      await shots.font('Segoe UI', ui);
      await shots.font('Roboto', ui);
      await shots.font('Segoe Fluent Icons', ['$win/SegoeIcons.ttf']);
      await shots.font('MaterialIcons', [
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      ]);
    }
    if (shots.out != null) {
      SpriteStore.shared = SpriteStore(
        Directory(Platform.environment['SHOTS_DATA']!),
        client: MockClient((_) async => http.Response('', 404)),
      );
    }
  });

  for (final (name, size, look) in [
    ('phone', const Size(360, 740), ''),
    ('phone, No Color', const Size(390, 800), 'off'),
    ('window', const Size(1000, 800), ''),
  ]) {
    final platform = TargetPlatformVariant.only(name == 'window' ? TargetPlatform.windows : TargetPlatform.android);
    void page(String title, Widget Function() build, [Future<void> Function(WidgetTester)? more]) =>
        testWidgets('$title, $name', variant: platform, (t) async {
          store.setLocal('colorLook', look);
          final old = FlutterError.onError;
          FlutterError.onError = (d) {
            debugPrint('$d'.split('\n').where((l) => l.contains('.dart:') || l.contains('constraints')).join('\n'));
            old?.call(d);
          };
          if (shots.out != null) {
            // With SHOTS set: the whole page as a picture, nothing else.
            await show(t, build(), size: Size(size.width, name == 'window' ? 1100 : 1500));
            await shots.shoot(t, '$name $title'.replaceAll(RegExp('[^A-Za-z0-9]+'), '_'));
            return;
          }
          await show(t, build(), size: size);
          if (more != null) await more(t);
          if (find.byType(CustomScrollView).evaluate().isNotEmpty) await through(t);
        });
    page('Tools', () => const ToolsPage());
    page('Tools as tiles', () {
      store.setLocal('toolTiles', '1');
      return const ToolsPage();
    });
    page('Version Exclusives', () => const ExclusivesPage(), (t) async {
      await t.tap(find.text('All'));
      await t.pumpAndSettle();
      await t.pumpAndSettle();
    });
    for (final (g, place) in [('scarlet', ''), ('gold', ''), ('black', '')]) {
      for (final tiles in ['', '1']) {
        page('Place in $g $tiles', () {
          store.setLocal('placeTiles', tiles);
          final Map<String, dynamic> data = jsonDecode(File('../shared/data/encounters/$g.json').readAsStringSync());
          final other = {'scarlet': 'violet', 'gold': 'silver', 'black': 'white'}[g]!;
          final Map<String, dynamic> more = jsonDecode(
            File('../shared/data/encounters/$other.json').readAsStringSync(),
          );
          final locations = data['locations'] as List;
          final a = Game.fromRaw(g)!, b = Game.fromRaw(other)!;
          return LocationPage(
            [a, b],
            place.isEmpty ? locations[locations.length ~/ 3]['name'] : place,
            data: {a: data, b: more},
          );
        });
      }
    }
    page('Global Search', () => const SearchView(), (t) async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await t.pump(const Duration(milliseconds: 400));
      for (final text in ['pikachu', 'thunder', 'glurak', 'zzzzz', 'leftovers']) {
        await t.enterText(find.byType(TextField), text);
        await t.pump(const Duration(milliseconds: 300));
        fine(t);
        await t.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('No Results'), text == 'zzzzz' ? findsOneWidget : findsNothing);
      }
    });
    page('Ability', () => const AbilityDetail(22));
    page('Luck Ranking', () => const LuckPage());
    page('Stats', () => const StatsScreen());
    for (final s in ['s', 'h', 'w', 'l']) {
      page('Stats, every tile in $s', () {
        store.setLocal(
          'statsLayout',
          '1;${[
            for (final k in [
              'today',
              'achievements',
              'calendar',
              'goals',
              'year',
              'luckiest',
              'longest',
              'unluckiest',
              'ranking',
              'games',
              'places',
              'methods',
              'balls',
              'types',
              'goal/shiny.dex',
              if (s != 'l') ...['unique', 'phases', 'active', 'luck', 'average', 'normal'],
            ]) '$k=$s',
          ].join(',')}',
        );
        store.setLocal('pinnedGoals', 'shiny.eevee,shiny.dex');
        return const StatsScreen();
      });
    }
    page(
      'Editing Stats',
      () {
        store.setLocal('statsLayout', '');
        return const StatsScreen();
      },
      (t) async {
        await t.tap(find.bySemanticsLabel('Edit Stats').first);
        await t.pumpAndSettle();
        expect(find.text('Change'), findsOneWidget);
        await t.tap(find.bySemanticsLabel('Remove Done Today').first);
        await t.pumpAndSettle();
        expect(store.local('statsLayout'), isNot(contains('today')));
      },
    );

    page(
      'Safari Zone',
      () {
        store.setLocal('safariGame', 'heartGold');
        return const SafariPage();
      },
      (t) async {
        await t.runAsync(() => zoneAdvice(Game.heartGold));
        await t.pump();
        await t.pump();
        expect(find.textContaining(' First'), findsWidgets);
        await t.tap(find.text('All').first);
        await t.pumpAndSettle();
      },
    );
    for (final (g, id) in [('heartGold', 113), ('fireRed', 113), ('platinum', 453)]) {
      page(
        'Safari Pokémon in $g',
        () {
          store.setLocal('safariVisits', '');
          return SafariPokemonPage(id, Game.fromRaw(g)!);
        },
        (t) async {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 900)));
          await t.pump();
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 900)));
          await t.pump();
          await reach(t, find.text('BEST'));
          await press(t, find.text('Bait'));
          expect(store.local('safariVisits'), contains('bait'));
          await t.tap(find.bySemanticsLabel('Undo').first);
          await t.pump();
          expect(store.local('safariVisits'), isNot(contains('bait')));
        },
      );
    }
    page(
      'New Plan',
      () {
        store.lastGame = Game.soulSilver;
        return NewPlanPage(make: (_) {});
      },
      (t) async {
        await t.pumpAndSettle();
        await press(t, find.text('Best Rates'));
        expect(find.text('Make Plan'), findsOneWidget);
      },
    );
    page(
      'Plan Editor',
      () {
        final data = jsonDecode(File('../shared/data/encounters/gold.json').readAsStringSync());
        final route = PlanRoute.filled(true, spotsOf(data, {}));
        final plan = RoutePlan(file: route.file('Gold Plan', Game.gold));
        return PlanEditor(plan, done: () {});
      },
      (t) async {
        await t.pumpAndSettle();
        await press(t, find.byTooltip('Open'));
        await press(t, find.text('Task'));
      },
    );
    page('Plan item', () => PlanItemPage(PlanItem(pokemon: 25, action: 'catch'), [Game.gold, Game.silver]));
    for (final kind in ['nuzlocke', 'soulLink']) {
      Widget with_(Widget w) {
        Run.put(file, runs[kind]);
        return w;
      }

      page('$kind run', () => with_(RunPage(file['id'])));
      page('$kind places', () => with_(RunPlacesPage(file['id'])));
      page('$kind graveyard', () => with_(GraveyardPage(file['id'])));
      page('$kind rules', () => with_(RunSettings(file['id'])));
      page('$kind lost', () => with_(LostForm(file['id'], runs[kind]!.encounters.last['id'])));
      page('$kind edit', () => with_(EncounterForm(file['id'], id: runs[kind]!.encounters.first['id'])));
      page('$kind save file', () => with_(ProfilePage(file['id'])));
      page('$kind new', () => with_(EncounterForm(file['id'], place: 'Route 33')), (t) async {
        await t.pumpAndSettle();
        final before = store.records.length;
        await press(t, find.text('Hoppip'));
        await t.tap(find.text(kind == 'nuzlocke' ? 'Add Encounter' : 'Add Pair'));
        await t.pump();
        expect(store.records.length, before + 1);
        expect(store.records.last.extra['collector'], {'place': 'Route 33'});
        expect(Run.of(file)!.encounters.last['record'], store.records.last.id);
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        store.records.removeLast();
        // The message goes away.
        await t.pump(const Duration(seconds: 12));
        await t.pump(const Duration(seconds: 2));
      });
    }
    page('Teams', () => const TeamsPage());
    page('Team', () => TeamPage(team['id']), (t) async {
      await press(t, find.text('Attack'));
    });
    page('Team in a save file', () => TeamInSave(file['id']), (t) async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
      await t.pump();
      await reach(t, find.text('Still to Get'));
      await reach(t, find.text('Still to Learn'));
    });
    page('Edit Team', () => TeamForm(team: team));
    page('Team Pokémon', () => TeamMemberForm(team, id: teamMembers(team)[1]['id']));
    page('Moves', () => MovePicker(157, Game.soulSilver, const {52}, 52), (t) async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await t.pump();
    });
    page('Showdown Import', () => const ShowdownImport(), (t) async {
      await reach(t, find.byType(TextField));
      await t.enterText(find.byType(TextField).first, 'Pikachu @ Light Ball\n- Thunderbolt\n\nFoo @ Bar\n');
      await t.pumpAndSettle();
      expect(find.text('of 2 recognized'), findsOneWidget);
    });
    page('Showdown Export', () => ShowdownExport(teamMembers(team), Game.soulSilver));
    page('Picking a team', () => ProfilePage(file['id']), (t) async {
      pickingTeam.value = file['id'];
      await t.pumpAndSettle();
      fine(t);
      expect(find.text('New Team'), findsOneWidget);
      pickingTeam.value = null;
      await t.pumpAndSettle();
    });

    // Customize.
    page('Settings', () => SettingsScreen(downloader: SpriteDownloader(SpriteStore.shared)));
    page('Customize', () => const CustomizePage());
    page('Page Colors', () {
      store.setLocal('pageColors', '{"dex":"#33aa55"}');
      return const PageColorsPage();
    });
    page('Tab Shortcuts', () => const TabShortcutsPage(), (t) async {
      if (!TabBarLayout.read(store.local(TabBarLayout.key)).hold) await press(t, find.text('Hold a Tab for Shortcuts'));
      await press(t, find.text('Add a Shortcut'));
      await t.pumpAndSettle();
      expect(find.byType(ShortcutPicker), findsOneWidget);
    });
    page('App Icon Shortcuts', () => const IconShortcutsPage(), (t) async {
      final all = ShortcutSettings.read(store.local(ShortcutSettings.key)).atHome.length;
      await press(t, find.byIcon(Icons.remove_circle));
      expect(ShortcutSettings.read(store.local(ShortcutSettings.key)).atHome.length, all - 1);
      await press(t, find.text('Back to Default'));
      expect(ShortcutSettings.read(store.local(ShortcutSettings.key)).atHome.length, all);
    });
    page('Start Page', () => const StartPagePage(), (t) async {
      await press(t, find.text('Dex'));
      expect(store.local('startPage'), 'dex');
      await press(t, find.text('Back to Default'));
      expect(store.local('startPage'), '');
    });
    page('Hunts Page', () => const HuntsPagePage());
    page('Hunt Screen', () => const HuntScreenPage(), (t) async {
      await press(t, find.byIcon(Icons.visibility_outlined));
      expect(PartList(PageParts.boxes, store.local(PageParts.boxes.key)).hidden, contains('odds'));
      await press(t, find.text('Back to Default'));
      expect(store.local(PageParts.boxes.key), '');
    });
    page('Counting', () => const CountingPage(), (t) async {
      await press(t, find.text('Other'));
      expect(store.local('newHuntStep'), '3');
      await press(t, find.text('Back to Default'));
    });
    page('Hunt Swipes', () => const SwipesPage());
    page('Pokemon Page', () => const PokemonPagePage());
    page('Tab Bar', () => const TabBarPage(), (t) async {
      await press(t, find.text('Show a Teams Tab'));
      // The message goes by itself.
      await t.pump(const Duration(seconds: 12));
      await t.pump(const Duration(seconds: 2));
    });
    for (final (n, raw) in TabBarLayout.ready.map((r) => (r.$1, r.$2.raw))) {
      page(
        'App with $n',
        () {
          store.setLocal(TabBarLayout.key, raw);
          store.setLocal('pageColors', '');
          return RootView(downloader: SpriteDownloader(SpriteStore.shared));
        },
        (t) async {
          for (final tab in tabNamesOf()) {
            final f = find.bySemanticsLabel(RegExp('^$tab'));
            if (f.evaluate().isEmpty) continue;
            await t.tap(f.last, warnIfMissed: false);
            await t.pump(const Duration(milliseconds: 500));
            fine(t);
          }
          store.setLocal(TabBarLayout.key, '');
          await t.pump(const Duration(seconds: 1));
        },
      );
    }
    for (final strip in ['count', 'timer', 'chance', 'plan']) {
      page(
        'App with $strip strip',
        () {
          final l = TabBarLayout.read('')
            ..['strip'] = strip
            ..['side'] = 'plus'
            ..['badge'] = 'number'
            ..['icons'] = 'color';
          store.setLocal(TabBarLayout.key, l.raw);
          return RootView(downloader: SpriteDownloader(SpriteStore.shared));
        },
        (t) async {
          await t.pump(const Duration(seconds: 1));
          store.setLocal(TabBarLayout.key, '');
          await t.pump(const Duration(seconds: 1));
        },
      );
    }
  }
}

List<String> tabNamesOf() => [for (final t in BarTab.values) t.title];
