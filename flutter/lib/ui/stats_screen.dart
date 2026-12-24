import 'features.dart';
import 'record_detail_screen.dart';

// Port of apple/PokeTracker/Features/Stats/StatsView.swift.
import 'package:material_ui/material_ui.dart';

import '../models/caught_record.dart';
import '../models/game.dart';
import '../models/pokedex.dart';
import '../models/stats.dart';
import 'form_widgets.dart';
import 'pokemon_records_screen.dart';
import 'scope.dart';
import 'sprite_view.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final excluded = {for (final raw in store.randomShinyExcludedGames) ?Game.fromRaw(raw)};
    final s = ShinyStats(store.records.where((r) => r.isShiny).toList(), store.hunts, randomShinyExcluded: excluded);
    final normal = {
      for (final r in store.records)
        if (!r.isShiny) r.currentPokemonID,
    }.length;
    void visit(String label, bool Function(CaughtRecord) matches) {
      openPage(
        context,
        Builder(
          builder: (c) {
            final records = AppScope.of(c).records.where((r) => r.isShiny && matches(r));
            return Scaffold(
              appBar: AppBar(
                title: InkWell(onTap: () => Navigator.pop(c), child: Text(label)),
              ),
              body: ListView(
                children: [
                  const SectionHeader('Shiny Collection'),
                  for (final r in records)
                    ListTile(
                      title: RecordRow(record: r),
                      onTap: () => openPage(c, RecordDetailScreen(recordID: r.id)),
                      onLongPress: () => quickActions(c, r.currentPokemonID),
                    ),
                ],
              ),
            );
          },
        ),
      );
    }

    final luckiest = s.luckiest;
    final unluckiest = s.unluckiest;

    return Scaffold(
      appBar: AppBar(flexibleSpace: facets(context, Colors.deepPurple), title: const Text('Stats')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            title: const Text('Goals'),
            leading: const Icon(Icons.flag),
            onTap: () => openPage(context, goalScreen()),
          ),
          ...goalRows(context, pins: true),
          ListTile(
            leading: const Icon(Icons.calendar_month),
            title: const Text('Year in Shinies'),
            onTap: () => openPage(context, const Recap()),
          ),
          ...activityLinks(context),
          averageLuck(store.records),
          ValueRow(title: 'Shinies', value: Format.number(s.totalShinies)),
          ValueRow(title: 'Phases', value: Format.number(s.phases)),
          ValueRow(title: 'Unique Pokémon', value: Format.number(s.uniquePokemon)),
          ValueRow(title: 'Active Hunts', value: Format.number(s.activeHunts)),
          const SectionHeader('Normal Collection'),
          ValueRow(
            title: 'Pokémon Caught',
            value: '${Format.number(normal)} / ${Format.number(Pokedex.shared.entries.length)}',
          ),
          const SectionHeader('Encounters'),
          ValueRow(title: 'Total', value: Format.number(s.totalEncounters)),
          if (s.averageEncounters != null)
            ValueRow(title: 'Average per Shiny', value: Format.number(s.averageEncounters!)),
          ValueRow(title: 'Time Hunted', value: Format.duration(s.totalSeconds)),
          if (s.averageSeconds != null) ValueRow(title: 'Average Hunt Time', value: Format.duration(s.averageSeconds!)),
          if (luckiest != null && unluckiest != null) ...[
            const SectionHeader('Records'),
            _recordRow(context, 'Luckiest', luckiest),
            _recordRow(context, 'Longest', unluckiest),
          ],
          if (s.byGame.isNotEmpty) ...[
            const SectionHeader('By Game'),
            for (final (g, n) in s.byGame)
              ListTile(
                onTap: () => visit(g.displayName, (r) => r.game == g),
                leading: gameImage(g),
                title: gameText(g),
                trailing: Text(Format.number(n)),
              ),
          ],
          if (s.byLocation.isNotEmpty) ...[
            const SectionHeader('Where They Are Now'),
            for (final (l, n) in s.byLocation)
              ListTile(
                title: Text(l),
                trailing: Text(Format.number(n)),
                onTap: () => visit(l, (r) => r.location.displayName == l),
              ),
          ],
          if (s.byMethod.isNotEmpty) ...[
            const SectionHeader('By Method'),
            for (final (m, n) in s.byMethod)
              ListTile(
                title: Text(m),
                trailing: Text(Format.number(n)),
                onTap: () => visit(m, (r) => r.methodName == m && !(r.isChance && excluded.contains(r.game))),
              ),
          ],
        ],
      ),
    );
  }

  Widget _recordRow(BuildContext context, String title, CaughtRecord r) => ListTile(
    onTap: () => openPage(context, RecordDetailScreen(recordID: r.id)),
    leading: SpriteView(id: r.pokemonID, size: 44),
    title: Text(title, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    subtitle: Text(r.pokemonName, style: Theme.of(context).textTheme.bodyLarge),
    trailing: Text(Format.number(r.encounters), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
  );
}

/// Games whose chance finds count in Stats → By Method. Stored as the excluded games,
/// so new games count by default.
class ChanceGamesScreen extends StatelessWidget {
  const ChanceGamesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final excluded = store.randomShinyExcludedGames;
    final tint = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: const Text('Chance Games'), centerTitle: true),
      body: ListView(
        children: [
          ListTile(
            enabled: excluded.isNotEmpty,
            title: Text('Include All', style: TextStyle(color: excluded.isNotEmpty ? tint : null)),
            onTap: () => store.randomShinyExcludedGames = {},
          ),
          ListTile(
            enabled: excluded.length != Game.values.length,
            title: Text('Include None', style: TextStyle(color: excluded.length != Game.values.length ? tint : null)),
            onTap: () => store.randomShinyExcludedGames = {for (final g in Game.values) g.raw},
          ),
          for (final (gen, games) in Game.byGeneration) ...[
            SectionHeader('Generation $gen'),
            for (final g in games)
              ListTile(
                title: gameText(g),
                trailing: excluded.contains(g.raw) ? null : Icon(Icons.check, color: tint),
                onTap: () {
                  final set = {...excluded};
                  if (!set.remove(g.raw)) set.add(g.raw);
                  store.randomShinyExcludedGames = set;
                },
              ),
          ],
        ],
      ),
    );
  }
}
