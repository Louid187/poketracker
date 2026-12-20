import 'features.dart';
import '../models/catalog.dart';

// Port of PokemonRecordsView, RecordRow and Badge (apple/PokeTracker/Features/Collection/RecordViews.swift).
import 'package:material_ui/material_ui.dart';

import '../models/caught_record.dart';
import '../models/collection_filter.dart';
import '../models/pokedex.dart';
import 'record_detail_screen.dart';
import 'scope.dart';
import 'sprite_view.dart';

class PokemonRecordsScreen extends StatelessWidget {
  const PokemonRecordsScreen({super.key, required this.entry, required this.mode});

  final PokemonEntry entry;
  final CollectionMode mode;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    // Listed under the current (evolved) form.
    final records = store.records.where((r) => r.isShiny == mode.isShiny && r.currentPokemonID == entry.id).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return Scaffold(
      appBar: AppBar(
        title: Text(entry.displayName),
        actions: [
          IconButton(
            tooltip: 'Add',
            icon: const Icon(Icons.add),
            onPressed: () => showAddPokemon(context, pokemonID: entry.id, isShiny: mode.isShiny),
          ),
        ],
      ),
      body: ListView(
        children: [
          Center(
            child: SpriteView(id: entry.id, shiny: mode.isShiny, size: 160),
          ),
          if (records.isNotEmpty) ...[
            const SectionHeader('Caught'),
            for (final r in records)
              ListTile(
                title: RecordRow(record: r),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => RecordDetailScreen(recordID: r.id))),
              ),
          ],
        ],
      ),
    );
  }
}

class RecordRow extends StatelessWidget {
  const RecordRow({super.key, required this.record});

  final CaughtRecord record;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).colorScheme.onSurfaceVariant;
    final dex = Pokedex.shared;
    final r = record;
    final dateLabel = r.dateUnknown ? 'No Date' : Format.date(r.date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ballImage(r.extra['ball']),
            if (effectiveGender(r) == 'female') const Text('♀'),
            if (effectiveGender(r) == 'male') const Text('♂'),
            Text(r.displayName, style: Theme.of(context).textTheme.titleMedium),
            if (r.isPhase)
              PillBadge(
                text: r.phaseOfPokemonID == null ? 'Phase' : 'Phase of ${dex.name(r.phaseOfPokemonID!)}',
                color: Colors.orange,
              ),
            if (r.needsEvolution) const PillBadge(text: 'Needs Evolution', color: Colors.orange),
            if (r.shinyCharm) const PillBadge(text: 'Charm', color: Colors.amber),
            if (r.evolvedToPokemonID != null)
              PillBadge(text: 'Evolved to ${dex.name(r.evolvedToPokemonID!)}', color: Colors.green),
          ],
        ),
        Text([r.gameLabel, ?r.methodName].join(' · '), style: TextStyle(color: secondary)),
        Text(
          r.isShiny && r.encounters > 0 ? '$dateLabel · ${Format.number(r.encounters)} encounters' : dateLabel,
          style: TextStyle(fontSize: 12, color: secondary, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}

class PillBadge extends StatelessWidget {
  const PillBadge({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      title.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}
