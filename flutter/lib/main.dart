import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'data/sync.dart';

import 'dart:convert';

import 'models/catalog.dart';
import 'models/customizing.dart';
import 'models/terms.dart';
import 'models/game_data.dart';
import 'ui/features.dart';

import 'models/game.dart';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/app_store.dart';
import 'data/sprite_store.dart';
import 'models/pokedex.dart';
import 'ui/look.dart';
import 'ui/scope.dart';
import 'ui/shell.dart';
import 'ui/sync_screen.dart';

/// A copy of shared/data/pokedex.json (Flutter can't bundle files outside its folder).
const pokedexAsset = 'assets/pokedex.json';

Future<void> main([List<String> args = const []]) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Started from the taskbar's list.
  startShortcut = args.where((a) => a.startsWith('--shortcut=')).map((a) => Shortcut.read(a.substring(11))).firstOrNull;

  // A build made with --dart-define=DATA_DIR=... keeps its data in that folder, for trying the app beside the real one.
  const own = String.fromEnvironment('DATA_DIR');
  final folder = own.isEmpty ? await getApplicationSupportDirectory() : Directory(own);
  exitListener = AppLifecycleListener(onExitRequested: quit);
  await launch(folder, File('${folder.path}/testing').existsSync());
}

late final AppLifecycleListener exitListener;

/// Closing the window: sync leaves the network and the last save is written first. The discovery plugin
/// crashes when the engine goes away while it is still running.
Future<AppExitResponse> quit() async {
  try {
    await syncService?.shutdown().timeout(const Duration(seconds: 3));
    // The plugin takes itself apart with a message to its own window.
    await Future<void>.delayed(const Duration(milliseconds: 100));
  } catch (_) {
    // Never keep the window open.
  }
  return AppExitResponse.exit;
}

bool switching = false;
Future<void> launch(Directory base, bool test, {bool clear = false}) async {
  if (switching) return;
  switching = true;
  try {
    final marker = File('${base.path}/testing');
    final folder = test ? Directory('${base.path}/test-mode') : base;
    await syncService?.shutdown();
    if (clear && test) {
      for (final name in ['data.json', 'settings.json', 'data.json.tmp', 'settings.json.tmp']) {
        final f = File('${folder.path}/$name');
        if (await f.exists()) await f.delete();
      }
      await syncService?.storage.delete(key: 'poketest.identity');
    }
    if (test) {
      await marker.writeAsString('1');
    } else if (await marker.exists()) {
      await marker.delete();
    }
    await initializeData(folder);
    oddsTable = jsonDecode(await catalogText(folder, 'odds.json'));
    games
      ..clear()
      ..addAll({for (final g in oddsTable['games']) g['id']: g as Map});
    Pokedex.shared = Pokedex.fromJsonString(await catalogText(folder, 'pokedex.json'));
    await loadCatalog(folder);
    SpriteStore.shared = SpriteStore(folder);
    final store = await AppStore.open(folder);
    store.testing = test;
    setLanguage(store.local('language'));
    showLogos = store.local('logos') != 'off';
    store.expire();
    switchMode = (on, clear) => launch(base, on, clear: clear);
    syncService = Sync(store)..start();
    tabBarHidden.value = false;
    runApp(PokeTrackerApp(key: UniqueKey(), store: store, downloader: SpriteDownloader(SpriteStore.shared)));
  } finally {
    switching = false;
  }
}

class PokeTrackerApp extends StatelessWidget {
  const PokeTrackerApp({super.key, required this.store, required this.downloader});

  final AppStore store;
  final SpriteDownloader downloader;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: store,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final colored = store.local('colorLook') != 'off';
          return MaterialApp(
            title: 'PokeTracker',
            debugShowCheckedModeBanner: false,
            themeMode: colored ? ThemeMode.dark : ThemeMode.system,
            theme: appTheme(Brightness.light, colored: false),
            darkTheme: appTheme(Brightness.dark, colored: colored),
            home: RootView(downloader: downloader),
          );
        },
      ),
    );
  }
}
