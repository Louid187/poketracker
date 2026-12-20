// Part of RecordDetailView (apple/PokeTracker/Features/Collection/RecordViews.swift): shows a catch
// and deletes it. Editing comes with the Add/Edit port.
import 'package:material_ui/material_ui.dart';

import '../models/pokedex.dart';
import 'pokemon_records_screen.dart';
import 'scope.dart';
import 'sprite_view.dart';

class RecordDetailScreen extends StatelessWidget {
  const RecordDetailScreen({super.key, required this.recordID});

  final String recordID;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final r = store.records.where((x) => x.id == recordID).firstOrNull;
    if (r == null) return const Scaffold();
    final dex = Pokedex.shared;

    Widget row(String label, String value) => ListTile(
          title: Text(label),
          trailing: Text(value, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        );

    return Scaffold(
      appBar: AppBar(title: Text(r.displayName)),
      body: ListView(
        children: [
          Center(child: SpriteView(id: r.pokemonID, shiny: r.isShiny, size: 160)),
          row('Pokémon', r.pokemonName),
          row('Game', r.game.displayName),
          if (r.currentlyIn != null) row('Currently In', r.currentlyIn!.displayName),
          if (r.isShiny) ...[
            row('Found By', r.isChance ? 'Chance' : 'Hunt'),
            if (r.method != null) row('Method', r.method!.nameIn(r.game)),
            if (!r.isChance && r.encounters > 0) row('Encounters', Format.number(r.encounters)),
            if (r.totalHuntEncounters > r.encounters) row('Hunt Total', Format.number(r.totalHuntEncounters)),
            if (r.oddsLabel.isNotEmpty) row('Odds', r.oddsLabel),
            if (!r.isChance && !r.durationUnknown && r.elapsedSeconds > 0)
              row(r.huntID == null ? 'Hunt Time' : 'Time', Format.duration(r.elapsedSeconds)),
          ],
          row('Date', r.dateUnknown ? 'No Date' : Format.date(r.date)),
          const Divider(),
          row('Shiny', r.isShiny ? 'Yes' : 'No'),
          if (r.isPhase)
            row('Phase', r.phaseOfPokemonID == null ? 'Yes' : 'Of ${dex.name(r.phaseOfPokemonID!)}'),
          if (r.needsEvolution) row('Needs Evolution', 'Yes'),
          if (r.evolvedToPokemonID != null) row('Evolved To', dex.name(r.evolvedToPokemonID!)),
          if (r.isShiny && r.game.hasShinyCharm) row('Shiny Charm', r.shinyCharm ? 'Yes' : 'No'),
          if (r.nickname.isNotEmpty) row('Nickname', r.nickname),
          if (r.notes.isNotEmpty) ListTile(title: const Text('Notes'), subtitle: Text(r.notes)),
          const SectionHeader(''),
          ListTile(
            title: const Text('Delete', style: TextStyle(color: Colors.red)),
            onTap: () => _confirmDelete(context),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final store = AppScope.of(context);
    final r = store.records.where((x) => x.id == recordID).firstOrNull;
    if (r == null) return;
    final hunt = r.huntID == null ? null : store.data.hunts.where((h) => h['id'] == r.huntID).firstOrNull;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(hunt == null
            ? 'Delete this Pokémon from your collection?'
            : 'This shiny came from a hunt. Delete the hunt too?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          if (hunt != null) ...[
            TextButton(
              onPressed: () => Navigator.of(context).pop('record'),
              child: const Text('Delete Pokémon Only', style: TextStyle(color: Colors.red)),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop('both'),
              child: const Text('Delete Pokémon and Hunt', style: TextStyle(color: Colors.red)),
            ),
          ] else
            TextButton(
              onPressed: () => Navigator.of(context).pop('record'),
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'both') store.data.hunts.removeWhere((h) => h['id'] == r.huntID);
    Navigator.of(context).pop();
    await store.delete(r);
  }
}
