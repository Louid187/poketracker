import 'features.dart';
import '../models/catalog.dart';

// Port of PokemonRecordsView, RecordRow and Badge (apple/PokeTracker/Features/Collection/RecordViews.swift).
import 'package:material_ui/material_ui.dart';

import 'look.dart';

import '../models/caught_record.dart';
import '../models/collection_filter.dart';
import '../models/pokedex.dart';
import 'record_detail_screen.dart';
import 'scope.dart';
import 'sprite_view.dart';

class PokemonRecordsScreen extends StatelessWidget {
  PokemonRecordsScreen({super.key, required this.entry, required this.mode});

  final PokemonEntry entry;
  final CollectionMode mode;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    // Listed under the current (evolved) form.
    final records = store.records.where((r) => r.isShiny == mode.isShiny && r.currentPokemonID == entry.id).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return AppPage(
      appBar: PageBar(
        title: Text(entry.displayName),
        actions: [
          IconButton(
            tooltip: 'Add',
            icon: Icon(Sym.add),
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
            SectionHeader('Caught'),
            for (final r in records)
              ListTile(
                title: RecordRow(record: r),
                trailing: Icon(Sym.forward),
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
  RecordRow({super.key, required this.record});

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
            if ((r.extra['ball'] ?? '') != '') ballImage(r.extra['ball']),
            if (effectiveGender(r) == 'female') Text('♀'),
            if (effectiveGender(r) == 'male') Text('♂'),
            Text(r.displayName, style: Theme.of(context).textTheme.titleMedium),
            if (r.isPhase)
              PillBadge(
                text: r.phaseOfPokemonID == null ? 'Phase' : 'Phase of ${dex.name(r.phaseOfPokemonID!)}',
                color: Colors.orange,
              ),
            if (r.waiting) PillBadge(text: 'Needs Evolution', color: Colors.orange),
            if (r.shinyCharm) PillBadge(text: 'Charm', color: Colors.amber),
            if (r.evolvedToPokemonID != null)
              PillBadge(text: 'Evolved to ${dex.name(r.evolvedToPokemonID!)}', color: Colors.green),
          ],
        ),
        gameText(r.game, text: [r.gameLabel, ?r.methodName].join(' · ')),
        Text(
          r.isShiny && r.encounters > 0 ? '$dateLabel · ${Format.number(r.encounters)} encounters' : dateLabel,
          style: TextStyle(fontSize: 12, color: secondary, fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}

class PillBadge extends StatelessWidget {
  PillBadge({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
  );
}

class SectionHeader extends StatelessWidget {
  SectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(rowInset(context), 20, rowInset(context), 4),
    child: Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: Semantics(header: true, child: Text(title, style: Txt.title3)),
    ),
  );
}
