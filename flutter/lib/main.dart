import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/app_store.dart';
import 'data/sprite_store.dart';
import 'models/pokedex.dart';
import 'ui/collection_screen.dart';
import 'ui/scope.dart';
import 'ui/settings_screen.dart';

/// A copy of shared/data/pokedex.json (Flutter can't bundle files outside its folder).
const pokedexAsset = 'assets/pokedex.json';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Pokedex.shared = Pokedex.fromJsonString(await rootBundle.loadString(pokedexAsset));
  final folder = await getApplicationSupportDirectory();
  SpriteStore.shared = SpriteStore(folder);
  final store = await AppStore.open(folder);
  runApp(PokeTrackerApp(store: store, downloader: SpriteDownloader(SpriteStore.shared)));
}

class PokeTrackerApp extends StatelessWidget {
  const PokeTrackerApp({super.key, required this.store, required this.downloader});

  final AppStore store;
  final SpriteDownloader downloader;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: store,
      child: MaterialApp(
        title: 'PokeTracker',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.blue, useMaterial3: true),
        darkTheme: ThemeData(colorSchemeSeed: Colors.blue, brightness: Brightness.dark, useMaterial3: true),
        home: RootView(downloader: downloader),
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
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HuntsPlaceholder(downloader: widget.downloader),
          const CollectionScreen(),
          const _Placeholder(title: 'Stats'),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.track_changes), label: 'Hunts'),
          NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'Collection'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Stats'),
        ],
      ),
    );
  }
}

/// Hunts isn't ported yet; it already has the Settings gear at the top left, as on iOS.
class HuntsPlaceholder extends StatelessWidget {
  const HuntsPlaceholder({super.key, required this.downloader});

  final SpriteDownloader downloader;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Hunts'),
          centerTitle: true,
          leading: IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => SettingsScreen(downloader: downloader),
            )),
          ),
        ),
        body: const SizedBox.expand(),
      );
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), centerTitle: true),
        body: const SizedBox.expand(),
      );
}
