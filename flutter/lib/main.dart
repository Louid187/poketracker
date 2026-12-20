import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const PokeTrackerApp());
}

class PokeTrackerApp extends StatelessWidget {
  const PokeTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PokeTracker',
      theme: ThemeData(colorSchemeSeed: Colors.red, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.red,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

/// Top-level tabs, in the same order as the iOS app: Hunts Â· Collection Â· Stats.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 1;

  static const _tabs = [
    (label: 'Hunts', icon: Icons.auto_awesome),
    (label: 'Collection', icon: Icons.grid_view),
    (label: 'Stats', icon: Icons.bar_chart),
  ];

  @override
  Widget build(BuildContext context) {
    final current = _tabs[_tab];
    return Scaffold(
      appBar: AppBar(title: Text(current.label)),
      body: Center(child: Text(current.label)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          for (final t in _tabs)
            NavigationDestination(icon: Icon(t.icon), label: t.label),
        ],
      ),
    );
  }
}
