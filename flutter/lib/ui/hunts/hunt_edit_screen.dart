import '../features.dart';

// Port of apple/PokeTracker/Features/Hunts/HuntEditView.swift. Pops `true` when the hunt was deleted.
import 'package:material_ui/material_ui.dart';

import '../../models/game.dart';
import '../../models/odds.dart';
import '../../models/hunt.dart';
import '../form_widgets.dart';
import '../pokemon_records_screen.dart';
import '../scope.dart';
import 'new_hunt_screen.dart';

class HuntEditScreen extends StatefulWidget {
  const HuntEditScreen({super.key, required this.huntID});

  final String huntID;

  @override
  State<HuntEditScreen> createState() => _HuntEditScreenState();
}

class _HuntEditScreenState extends State<HuntEditScreen> {
  /// Bumped when values change outside the text fields (reset), so they show the new numbers.
  int _version = 0;

  void _change(void Function() f) {
    setState(f);
    AppScope.of(context).save();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final hunt = store.hunts.where((h) => h.id == widget.huntID).firstOrNull;
    if (hunt == null) return const Scaffold();
    final label = hunt.chainLabel;
    final settings = HuntSettings.fromJson(hunt.settings.toJson());

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Hunt'),
        centerTitle: true,
        automaticallyImplyLeading: false,
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Done'))],
      ),
      body: ListView(
        children: [
          widgetChoice(context, hunt),
          savePreset(hunt.game, hunt.method, settings),
          LabeledRow(title: 'Game', child: gameText(hunt.game)),
          profileChoice(context, hunt.game, hunt.extra, () => _change(() {})),
          LabeledRow(
            title: 'Method',
            child: GroupedDropdown<HuntMethod>(
              value: hunt.method,
              groups: [
                ('', [for (final m in rankedMethods(hunt.game, settings)) (m, rankedLabel(hunt.game, m, settings))]),
              ],
              onChanged: (m) => _change(() {
                hunt.settle();
                hunt.method = m;
              }),
            ),
          ),
          if (hunt.isArea) ...[
            const Divider(),
            TextRow(hint: 'Area Name', value: hunt.areaName, onChanged: (v) => _change(() => hunt.areaName = v)),
            AreaSlotsEditor(
              key: ValueKey('slots-$_version'),
              slots: hunt.slots,
              showCounts: true,
              onChanged: (updated) => _change(() {
                // Count edits move the hunt total; other edits (stars, rates, add, remove) don't.
                final old = hunt.slots;
                for (final slot in updated) {
                  final before = old.where((s) => s.pokemonID == slot.pokemonID).firstOrNull;
                  if (before != null && before.count != slot.count) hunt.setCount(slot.count, slot.pokemonID);
                }
                final current = hunt.slots;
                final merged = [
                  for (final s in updated)
                    s.copy()..count = current.where((c) => c.pokemonID == s.pokemonID).firstOrNull?.count ?? s.count,
                ];
                hunt.slots = merged;
                _version++;
              }),
            ),
          ],
          const SectionHeader('Counter'),
          NumberRow(
            key: ValueKey('enc-$_version-${hunt.isArea ? hunt.encounters : ''}'),
            title: 'Encounters',
            value: hunt.encounters,
            onChanged: (v) => _change(() {
              hunt.encounters = v ?? 0;
              hunt.settle();
            }),
          ),
          DurationField(
            key: ValueKey('time-$_version'),
            title: 'Time',
            seconds: hunt.elapsed(),
            onChanged: (s) => _change(() => hunt.correctTime(s)),
          ),
          if (label != null)
            NumberRow(
              key: ValueKey('chain-$_version'),
              title: label,
              value: hunt.chain,
              onChanged: (v) => _change(() {
                hunt.settle();
                hunt.chain = v ?? 0;
              }),
            ),
          ListTile(
            title: Text('Step: ${hunt.increment}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: hunt.increment > 1 ? () => _change(() => hunt.increment--) : null,
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: hunt.increment < 100 ? () => _change(() => hunt.increment++) : null,
                ),
              ],
            ),
          ),
          HuntSettingsEditor(
            game: hunt.game,
            method: hunt.method,
            settings: settings,
            onChanged: () => _change(() {
              hunt.settle();
              hunt.settings = settings;
            }),
          ),
          const SectionHeader('Notes'),
          TextRow(hint: 'Notes', value: hunt.notes, multiline: true, onChanged: (v) => _change(() => hunt.notes = v)),
          const Divider(),
          if (hunt.isActive && store.records.any((r) => r.huntID == hunt.id))
            ListTile(
              title: const Text('Mark as Completed'),
              onTap: () async {
                if (await confirm(context, 'Mark as Completed?', ['Complete']) != null && context.mounted) {
                  _change(() {
                    hunt.pauseTimer();
                    hunt.onHoldSince = null;
                    hunt.completedAt = DateTime.now();
                  });
                  Navigator.pop(context, false);
                }
              },
            ),
          ListTile(title: const Text('Reset Counter'), onTap: () => _reset(hunt)),
          ListTile(
            title: const Text('Delete Hunt', style: TextStyle(color: Colors.red)),
            onTap: () => _delete(hunt),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _reset(Hunt hunt) async {
    final ok = await confirm(context, 'Reset encounters, chain and timer to zero?', ['Reset']);
    if (ok == null) return;
    _change(() {
      hunt.extra.remove('oddsSoFar');
      hunt.encounters = 0;
      hunt.phaseStartEncounters = 0;
      hunt.chain = 0;
      hunt.elapsedSeconds = 0;
      hunt.timerStartedAt = null;
      hunt.lastShinyElapsed = 0;
      if (hunt.isArea) hunt.slots = [for (final s in hunt.slots) s..count = 0];
      _version++;
    });
  }

  Future<void> _delete(Hunt hunt) async {
    final ok = await confirm(context, 'Delete this hunt? Shinies you caught in it stay in your collection.', [
      'Delete Hunt',
    ]);
    if (ok == null || !mounted) return;
    final store = AppScope.of(context);
    Navigator.of(context).pop(true);
    store.hunts.removeWhere((h) => h.id == hunt.id);
    await store.save();
  }
}
