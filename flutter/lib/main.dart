import 'dart:io';

import 'data/sync.dart';
import 'ui/sync_screen.dart';

import 'dart:convert';

import 'models/catalog.dart';
import 'models/game_data.dart';
import 'ui/features.dart';

import 'models/game.dart';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/app_store.dart';
import 'data/sprite_store.dart';
import 'models/pokedex.dart';
import 'ui/collection_screen.dart';
import 'ui/scope.dart';
import 'ui/hunts/hunts_screen.dart';
import 'ui/stats_screen.dart';

/// A copy of shared/data/pokedex.json (Flutter can't bundle files outside its folder).
const pokedexAsset = 'assets/pokedex.json';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final folder = await getApplicationSupportDirectory();
  await launch(folder, File('${folder.path}/testing').existsSync());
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
    language = store.local('language');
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
          final color =
              themeColor(store.local('appTheme'), store.hunts.where((h) => h.isActive && !h.isOnHold).firstOrNull) ??
              Colors.blue;
          return MaterialApp(
            builder: (c, child) => store.testing
                ? Column(
                    children: [
                      SafeArea(
                        bottom: false,
                        child: Material(
                          color: Colors.orange,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(5),
                            child: const Text(
                              'Test Mode · Your real data is safe',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.black),
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: child!),
                    ],
                  )
                : child!,
            title: 'PokeTracker',
            debugShowCheckedModeBanner: false,
            theme: ThemeData(colorSchemeSeed: color, useMaterial3: true),
            darkTheme: ThemeData(colorSchemeSeed: color, brightness: Brightness.dark, useMaterial3: true),
            home: RootView(downloader: downloader),
          );
        },
      ),
    );
  }
}

/// Tabs as on iOS: Hunts · Collection · Stats (RootView in PokeTrackerApp.swift).
class RootView extends StatefulWidget {
  const RootView({super.key, required this.downloader});

  final SpriteDownloader downloader;

  @override
  State<RootView> createState() => _RootViewState();
}

class _RootViewState extends State<RootView> {
  int _tab = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && syncService != null) {
        final store = AppScope.of(context);
        checkRewards(context, store);
        store.addListener(() {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || store.closed) return;
            checkRewards(context, store);
            final deleted = store.deleted;
            store.deleted = null;
            if (deleted != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Deleted ${deleted["kind"]}'),
                  action: SnackBarAction(label: 'Undo', onPressed: () => store.undo(deleted)),
                ),
              );
            }
          });
        });
        if (store.checks) checkData(context, false);
        watchEvents(store);
        syncWidget(context, store);
        notices(context, store);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HuntsScreen(downloader: widget.downloader),
          const CollectionScreen(),
          const DexScreen(),
          const StatsScreen(),
        ],
      ),
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: tabBarHidden,
        builder: (context, hidden, _) => hidden
            ? const SizedBox.shrink()
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (i) => setState(() => _tab = i),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.track_changes), label: 'Hunts'),
                  NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'Collection'),
                  NavigationDestination(icon: Icon(Icons.menu_book), label: 'Dex'),
                  NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Stats'),
                ],
              ),
      ),
    );
  }
}
