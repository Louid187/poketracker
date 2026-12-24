import '../features.dart';

// Port of apple/PokeTracker/Features/Hunts/FoundShinyView.swift: FoundShinyView and AreaFoundShinyView.
import 'package:material_ui/material_ui.dart';

import '../look.dart';

import '../../models/hunt.dart';
import '../../models/odds.dart';
import '../../models/pokedex.dart';
import '../form_widgets.dart';
import '../pokemon_records_screen.dart';
import '../scope.dart';
import '../sprite_view.dart';

PageBar _bar(
  BuildContext context, {
  required bool canSave,
  required VoidCallback share,
  required VoidCallback onSave,
}) => PageBar(
  title: Text('Found a Shiny!'),
  types: const ['electric', 'fire'],
  automaticallyImplyLeading: false,
  leadingWidth: 90,
  leading: TextButton(onPressed: () => Navigator.maybePop(context), child: Text('Cancel')),
  actions: [
    IconButton(icon: Icon(Sym.share), onPressed: canSave ? share : null),
    TextButton(onPressed: canSave ? onSave : null, child: Text('Done')),
  ],
);

/// Records a shiny found during a hunt: the target (ends the hunt) or a phase (another shiny; the hunt goes on).
class FoundShinyScreen extends StatefulWidget {
  FoundShinyScreen({super.key, required this.huntID});

  final String huntID;

  @override
  State<FoundShinyScreen> createState() => _FoundShinyScreenState();
}

class _FoundShinyScreenState extends State<FoundShinyScreen> {
  bool isTarget = true;
  int? phasePokemonID;
  String nickname = '';
  String notes = '';
  int? wishID;
  final extra = <String, dynamic>{};

  @override
  Widget build(BuildContext context) {
    final hunt = AppScope.of(context).hunts.where((h) => h.id == widget.huntID).firstOrNull;
    if (hunt == null) return const AppPage();
    final shownID = isTarget ? hunt.pokemonID : (phasePokemonID ?? hunt.pokemonID);
    if (wishID != shownID) {
      wishID = shownID;
      fillWish(context, extra, shownID, hunt.game);
    }

    return GuardForm(
      entered: () => [isTarget, phasePokemonID, nickname, notes, extra],
      child: AppPage(
        appBar: _bar(
          context,
          canSave: isTarget || phasePokemonID != null,
          share: () => _save(hunt, shownID, preview: true),
          onSave: () => _save(hunt, shownID),
        ),
        body: ListView(
          children: [
            ListTile(
              title: Segments<bool>(
                segments: [
                  ButtonSegment(value: true, label: Text(hunt.pokemonName)),
                  ButtonSegment(value: false, label: Text('Phase')),
                ],
                selected: {isTarget},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => isTarget = s.first),
              ),
            ),
            if (!isTarget)
              ListTile(
                leading: phasePokemonID == null ? Icon(Sym.search) : SpriteView(id: phasePokemonID!, size: 44),
                title: Text(phasePokemonID == null ? 'Choose Pokémon' : Pokedex.shared.name(phasePokemonID!)),
                trailing: Icon(Sym.forward),
                onTap: () async {
                  final id = await pickPokemon(context, selection: phasePokemonID);
                  if (id != null) setState(() => phasePokemonID = id);
                },
              ),
            Divider(),
            Center(child: SpriteView(id: shownID, size: 140)),
            ValueRow(title: 'Encounters', value: Format.number(hunt.phaseEncounters)),
            ValueRow(
              title: 'Odds',
              value: hunt.stretches.length <= 1
                  ? hunt.odds.label
                  : hunt.stretches
                        .map((v) => "${v['encounters']} × ${Odds(probability: v['odds'].toDouble()).label}")
                        .join(' · '),
            ),
            Divider(),
            TextRow(hint: 'Nickname', value: nickname, onChanged: (v) => nickname = v),
            ...catchExtras(context, extra, hunt.game, shownID, () => setState(() {})),
            battleEditor(extra, hunt.game, shownID, () => setState(() {})),
            collector(context, extra, hunt.game, () => setState(() {}), profile: hunt.extra["profileID"]),
            ...details(extra, shownID, () => setState(() {})),
            TextRow(hint: 'Notes', value: notes, multiline: true, onChanged: (v) => notes = v),
          ],
        ),
      ),
    );
  }

  void _save(Hunt hunt, int shownID, {bool preview = false}) {
    final before = Hunt.fromJson(hunt.toJson(store: true));
    if (preview) hunt = before;
    final record = hunt.recordShiny(
      pokemonID: shownID,
      isTarget: isTarget,
      nickname: nickname.trim(),
      notes: notes.trim(),
    );
    applyDetails(record.extra, {
      ...extra,
      ...hunt.extra.containsKey('profileID') ? {'profileID': hunt.extra['profileID']} : <String, dynamic>{},
    }, record.pokemonID);
    if (preview) {
      shareCard(context, record);
      return;
    }
    addRecord(context, record, before: before);
    Navigator.of(context).pop();
  }
}

/// Area Hunt: pick which Pokémon is shiny, then keep hunting (phase) or complete the hunt.
class AreaFoundShinyScreen extends StatefulWidget {
  AreaFoundShinyScreen({super.key, required this.huntID});

  final String huntID;

  @override
  State<AreaFoundShinyScreen> createState() => _AreaFoundShinyScreenState();
}

class _AreaFoundShinyScreenState extends State<AreaFoundShinyScreen> {
  int? pokemonID;
  bool complete = false;
  String nickname = '';
  String notes = '';
  int? wishID;
  final extra = <String, dynamic>{};

  bool _isTarget(Hunt hunt, int id) => hunt.slots.where((s) => s.pokemonID == id).firstOrNull?.isTarget ?? false;

  /// The last open target suggests completing; anything else suggests keeping on.
  void _select(Hunt hunt, int id) => setState(() {
    pokemonID = id;
    final open = hunt.slots.where((s) => s.isTarget && !s.found).toList();
    complete = _isTarget(hunt, id) && open.length <= 1 && open.any((s) => s.pokemonID == id);
  });

  @override
  Widget build(BuildContext context) {
    final hunt = AppScope.of(context).hunts.where((h) => h.id == widget.huntID).firstOrNull;
    if (hunt == null) return const AppPage();
    final slots = hunt.slots;
    final ordered = [...slots.where((s) => s.isTarget), ...slots.where((s) => !s.isTarget)];
    final id = pokemonID;
    if (wishID != id) {
      wishID = id;
      fillWish(context, extra, id, hunt.game);
    }

    return GuardForm(
      entered: () => [pokemonID, complete, nickname, notes, extra],
      child: AppPage(
        appBar: _bar(context, canSave: id != null, share: () => _save(hunt, preview: true), onSave: () => _save(hunt)),
        body: ListView(
          children: [
            SectionHeader('Which one is shiny?'),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final slot in ordered)
                    Tooltip(
                      message: Pokedex.shared.name(slot.pokemonID),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _select(hunt, slot.pokemonID),
                        child: Container(
                          padding: EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: id == slot.pokemonID ? Colors.amber.withValues(alpha: 0.3) : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: SpriteView(id: slot.pokemonID, size: 60),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ListTile(
              leading: Icon(Sym.search),
              title: Text('Another Pokémon'),
              trailing: Icon(Sym.forward),
              onTap: () async {
                final picked = await pickPokemon(context);
                if (picked != null) _select(hunt, picked);
              },
            ),
            if (id != null) ...[
              Divider(),
              ValueRow(title: 'Pokémon', value: Pokedex.shared.name(id)),
              ValueRow(title: 'Encounters', value: Format.number(hunt.phaseEncounters)),
              ValueRow(
                title: 'Odds',
                value: hunt.stretches.length <= 1
                    ? hunt.odds.label
                    : hunt.stretches
                          .map((v) => "${v['encounters']} × ${Odds(probability: v['odds'].toDouble()).label}")
                          .join(' · '),
              ),
              ListTile(
                title: Segments<bool>(
                  expandedInsets: EdgeInsets.zero,
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(_isTarget(hunt, id) || !hunt.hasTargets ? 'Keep Hunting' : 'Phase'),
                    ),
                    ButtonSegment(value: true, label: Text('Complete Hunt')),
                  ],
                  selected: {complete},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => complete = s.first),
                ),
              ),
              Divider(),
              TextRow(hint: 'Nickname', value: nickname, onChanged: (v) => nickname = v),
              ...catchExtras(context, extra, hunt.game, id, () => setState(() {})),
              battleEditor(extra, hunt.game, id, () => setState(() {})),
              collector(context, extra, hunt.game, () => setState(() {}), profile: hunt.extra["profileID"]),
              ...details(extra, id, () => setState(() {})),
              TextRow(hint: 'Notes', value: notes, multiline: true, onChanged: (v) => notes = v),
            ],
          ],
        ),
      ),
    );
  }

  void _save(Hunt hunt, {bool preview = false}) {
    final id = pokemonID;
    if (wishID != id) {
      wishID = id;
      fillWish(context, extra, id, hunt.game);
    }
    if (id == null) return;
    final before = Hunt.fromJson(hunt.toJson(store: true));
    if (preview) hunt = before;
    if (!hunt.slots.any((s) => s.pokemonID == id)) hunt.addSlot(id);
    final record = hunt.recordShiny(
      pokemonID: id,
      isTarget: _isTarget(hunt, id),
      complete: complete,
      nickname: nickname.trim(),
      notes: notes.trim(),
    );
    applyDetails(record.extra, {
      ...extra,
      ...hunt.extra.containsKey('profileID') ? {'profileID': hunt.extra['profileID']} : <String, dynamic>{},
    }, record.pokemonID);
    if (preview) {
      shareCard(context, record);
      return;
    }
    addRecord(context, record, before: before);
    Navigator.of(context).pop();
  }
}
