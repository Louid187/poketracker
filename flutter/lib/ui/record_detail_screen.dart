import 'features.dart';
import 'pokemon_records_screen.dart' show SectionHeader;
import '../models/catalog.dart';

// Port of RecordDetailView, AddPokemonView and MassEditView
// (apple/PokeTracker/Features/Collection/RecordViews.swift).
import 'package:material_ui/material_ui.dart';

import '../models/caught_record.dart';
import '../models/game.dart';
import '../models/odds.dart';
import '../models/pokedex.dart';
import 'form_widgets.dart';
import 'scope.dart';
import 'sprite_view.dart';

/// View and edit one catch. Every change is saved right away.
class RecordDetailScreen extends StatefulWidget {
  const RecordDetailScreen({super.key, required this.recordID});

  final String recordID;

  @override
  State<RecordDetailScreen> createState() => _RecordDetailScreenState();
}

class _RecordDetailScreenState extends State<RecordDetailScreen> {
  bool editing = false;
  void _edit(CaughtRecord r, void Function() change) {
    change();
    AppScope.of(context).save();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final r = store.records.where((x) => x.id == widget.recordID).firstOrNull;
    if (r == null) return const Scaffold();
    final evolutions = Pokedex.shared.evolutions(r.pokemonID);

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: facets(context, typeColor(Pokedex.shared.entry(r.currentPokemonID)?.types.firstOrNull)),
        title: Text(r.displayName),
        centerTitle: true,
        actions: [
          TextButton(onPressed: () => setState(() => editing = !editing), child: Text(editing ? 'Done' : 'Edit')),
          IconButton(tooltip: "Share Card", icon: const Icon(Icons.share), onPressed: () => shareCard(context, r)),
        ],
      ),
      body: ListView(
        children: [
          if (r.huntID != null) timeline(context, r.huntID!),
          Center(
            child: SpriteView(id: recordSlot(r), shiny: r.isShiny, size: 160),
          ),
          if (!editing) ...[
            Center(child: Text(r.displayName, style: Theme.of(context).textTheme.headlineMedium)),
            Center(child: gameText(r.game)),
            const SectionHeader('Catch'),
            if (!r.dateUnknown) ValueRow(title: 'Date', value: Format.date(r.date)),
            if (r.encounters > 0) ValueRow(title: 'Encounters', value: Format.number(r.encounters)),
            if (r.oddsLabel.isNotEmpty) ValueRow(title: 'Odds', value: oddsText(r)),
            if (r.knownDuration != null) ValueRow(title: 'Time', value: Format.duration(r.knownDuration!)),
            if (r.notes.isNotEmpty) ListTile(title: Text(r.notes)),
            for (final group in ['Battle', 'Collector'])
              ExpansionTile(
                title: Text(group),
                children: [
                  if (group == 'Battle') catchStats(context, r),
                  for (final e in r.extra.entries)
                    if ((group == 'Battle') == battleKeys.contains(e.key) &&
                        !['profileID', 'cleared', 'oddsSoFar'].contains(e.key))
                      ListTile(title: Text(e.key), subtitle: Text('${e.value}')),
                ],
              ),
          ] else ...[
            ValueRow(title: 'Pokémon', value: r.pokemonName),
            GamePicker(
              game: r.game,
              onChanged: (g) => _edit(r, () {
                r.game = g;
                defaultSave(store, r.extra, g);
              }),
            ),
            LocationPicker(
              raw: r.currentlyInRaw,
              onChanged: (v) => _edit(r, () => r.currentlyIn = Location.fromRaw(v)),
            ),
            if (r.isShiny) ...[
              if (r.huntID == null) ...[
                FoundByPicker(
                  chance: r.isChance,
                  onChanged: (chance) => _edit(r, () {
                    r.foundByChance = chance;
                    if (chance) {
                      r.encounters = 0;
                      r.totalHuntEncounters = 0;
                      r.elapsedSeconds = 0;
                    } else if (r.method == null) {
                      r.methodRaw = r.game.methods.first.raw;
                    }
                  }),
                ),
                MethodPicker(
                  game: r.game,
                  method: r.method,
                  allowNone: r.isChance,
                  onChanged: (m) => _edit(r, () => r.methodRaw = m?.raw),
                ),
              ] else if (r.methodName != null)
                ValueRow(title: 'Method', value: r.methodName!),
              if (!r.isChance && (r.encounters > 0 || r.huntID == null))
                NumberRow(
                  key: ValueKey('enc-${r.id}'),
                  title: 'Encounters',
                  value: r.encounters,
                  onChanged: (v) => _edit(r, () => r.encounters = v ?? 0),
                ),
              if (r.totalHuntEncounters > r.encounters)
                ValueRow(title: 'Hunt Total', value: Format.number(r.totalHuntEncounters)),
              if (r.oddsLabel.isNotEmpty) ValueRow(title: 'Odds', value: oddsText(r)),
              if (!r.isChance)
                SwitchRow(
                  title: 'No Duration',
                  value: r.durationUnknown,
                  onChanged: (v) => _edit(r, () => r.durationUnknown = v),
                ),
              if (!r.durationUnknown && !r.isChance)
                if (r.huntID == null)
                  DurationField(
                    key: ValueKey('dur-${r.id}'),
                    title: 'Hunt Time',
                    seconds: r.elapsedSeconds,
                    onChanged: (s) => _edit(r, () => r.elapsedSeconds = s),
                  )
                else if (r.elapsedSeconds > 0)
                  ValueRow(title: 'Time', value: Format.duration(r.elapsedSeconds)),
            ],
            SwitchRow(title: 'No Date', value: r.dateUnknown, onChanged: (v) => _edit(r, () => r.dateUnknown = v)),
            if (!r.dateUnknown) DateField(title: 'Date', date: r.date, onChanged: (d) => _edit(r, () => r.date = d)),
            const Divider(),
            SwitchRow(title: 'Shiny', value: r.isShiny, onChanged: (v) => _edit(r, () => r.isShiny = v)),
            ExpansionTile(
              title: const Text('More'),
              initiallyExpanded:
                  r.isPhase || r.waiting || r.evolvedToPokemonID != null || r.nickname.isNotEmpty || r.notes.isNotEmpty,
              children: [
                if (r.isShiny) ...[
                  SwitchRow(title: 'Phase', value: r.isPhase, onChanged: (v) => _edit(r, () => r.isPhase = v)),
                  if (r.isPhase)
                    OptionalPokemonPicker(
                      title: 'Phase Of',
                      pokemonID: r.phaseOfPokemonID,
                      onChanged: (id) => _edit(r, () => r.phaseOfPokemonID = id),
                    ),
                ],
                ...evolutionPicker(
                  r.currentPokemonID,
                  r.extra,
                  r.location.raw,
                  r.needsEvolution,
                  (v) => _edit(r, () => r.needsEvolution = v),
                  () => _edit(r, () {}),
                ),
                if (evolutions.isNotEmpty || r.evolvedToPokemonID != null)
                  OptionalPokemonPicker(
                    title: 'Evolved To',
                    pokemonID: r.evolvedToPokemonID,
                    choices: evolutions,
                    onChanged: (id) => _edit(r, () {
                      r.evolvedToPokemonID = id;
                      if (!r.canEvolve || id == r.extra['evolvesTo'] && id != null) r.needsEvolution = false;
                    }),
                  ),
                if (r.isShiny && r.game.hasShinyCharm)
                  SwitchRow(
                    title: 'Shiny Charm',
                    value: r.shinyCharm,
                    onChanged: (v) => _edit(r, () => r.shinyCharm = v),
                  ),
                const Divider(),
                TextRow(hint: 'Nickname', value: r.nickname, onChanged: (v) => _edit(r, () => r.nickname = v)),
                TextRow(hint: 'Notes', value: r.notes, multiline: true, onChanged: (v) => _edit(r, () => r.notes = v)),
              ],
            ),
            profileChoice(context, r.game, r.extra, () => _edit(r, () {})),

            ...catchExtras(context, r.extra, r.game, r.currentPokemonID, () => _edit(r, () {})),
            catchStats(context, r),
            battleEditor(r.extra, r.game, r.pokemonID, () => _edit(r, () {})),
            collector(context, r.extra, r.game, () => _edit(r, () {}), location: r.currentlyInRaw),
            ...details(r.extra, r.pokemonID, () => _edit(r, () {})),
            if (luck(r) != null) ListTile(title: Text(luckLabel(luck(r)!))),

            const Divider(),
            ListTile(
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () => _confirmDelete(context, r),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, CaughtRecord r) async {
    final store = AppScope.of(context);
    final hunt = r.huntID == null ? null : store.hunts.where((h) => h.id == r.huntID).firstOrNull;
    final choice = await confirm(
      context,
      hunt == null ? 'Delete this Pokémon from your collection?' : 'This shiny came from a hunt. Delete the hunt too?',
      hunt == null ? ['Delete'] : ['Delete Pokémon Only', 'Delete Pokémon and Hunt'],
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'Delete Pokémon and Hunt') store.hunts.removeWhere((h) => h.id == r.huntID);
    Navigator.of(context).pop();
    await store.delete(r);
  }
}

/// Add a Pokémon caught outside the app's hunts.
class AddPokemonScreen extends StatefulWidget {
  const AddPokemonScreen({
    super.key,
    this.pokemonID,
    required this.isShiny,
    this.profile,
    this.initialGame,
    this.event,
    this.initialDetails,
  });
  final Data? event, initialDetails;
  final Game? initialGame;
  final Data? profile;

  final int? pokemonID;
  final bool isShiny;

  @override
  State<AddPokemonScreen> createState() => _AddPokemonScreenState();
}

class _AddPokemonScreenState extends State<AddPokemonScreen> {
  int? selected;
  late bool shiny = widget.isShiny;
  Game game = Game.scarlet;
  HuntMethod? method;
  bool chance = true;
  int encounters = 0;
  DateTime date = DateTime.now();
  bool noDate = false;
  double huntSeconds = 0;
  bool noDuration = false;
  bool isPhase = false;
  bool shinyCharm = false;
  int? evolvedTo;
  String? currentlyIn;
  int? phaseOf;
  bool needsEvolution = false;
  String nickname = '';
  String notes = '';
  final extra = <String, dynamic>{};
  bool _loaded = false;

  void _setGame(Game g) => setState(() {
    game = g;
    defaultSave(AppScope.of(context), extra, g);
    final m = method;
    if (m != null && !g.methods.contains(m)) method = chance ? null : g.methods.first;
  });

  void _setChance(bool c) => setState(() {
    chance = c;
    if (!c && method == null) method = game.methods.first;
  });

  void _setSelected(int id) => setState(() {
    if (selected == null) {
      final s = AppScope.of(context);
      game = catchGame(s, id);
      defaultSave(s, extra, game);
    }
    if (selected != id) extra.remove("evolvesTo");
    selected = id;
    final e = evolvedTo;
    if (e != null && !Pokedex.shared.evolutions(id).any((x) => x.id == e)) evolvedTo = null;
  });

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    if (!_loaded) {
      _loaded = true;
      selected = widget.pokemonID;
      if (widget.initialDetails != null) extra.addAll(widget.initialDetails!);
      if (widget.event != null) applyEvent(extra, widget.event!);
      game =
          Game.fromRaw(widget.profile?['game']) ??
          widget.initialGame ??
          (selected == null ? store.lastGame : catchGame(store, selected!));
      defaultSave(store, extra, game);
      if (widget.profile != null) extra['profileID'] = widget.profile!['id'];
    }
    final evolutions = selected == null ? const <PokemonEntry>[] : Pokedex.shared.evolutions(selected!);

    return GuardForm(
      child: Scaffold(
        appBar: AppBar(
          title: Text(shiny ? 'Add Shiny' : 'Add Catch'),
          centerTitle: true,
          automaticallyImplyLeading: false,
          leadingWidth: 90,
          leading: TextButton(onPressed: () => discard(context), child: const Text('Cancel')),
          actions: [TextButton(onPressed: selected == null ? null : _save, child: const Text('Done'))],
        ),
        body: ListView(
          children: [
            ListTile(
              leading: selected == null ? const Icon(Icons.search) : SpriteView(id: selected!, shiny: shiny, size: 44),
              title: Text(selected == null ? 'Choose Pokémon' : Pokedex.shared.name(selected!)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final id = await pickPokemon(context, selection: selected);
                if (id != null) _setSelected(id);
              },
            ),
            SwitchRow(title: 'Shiny', value: shiny, onChanged: (v) => setState(() => shiny = v)),
            const Divider(),
            GamePicker(game: game, onChanged: _setGame),

            if (shiny) ...[
              FoundByPicker(chance: chance, onChanged: _setChance),
              MethodPicker(game: game, method: method, allowNone: chance, onChanged: (m) => setState(() => method = m)),
              if (!chance) ...[
                NumberRow(title: 'Encounters', value: encounters, onChanged: (v) => encounters = v ?? 0),
                SwitchRow(title: 'No Duration', value: noDuration, onChanged: (v) => setState(() => noDuration = v)),
                if (!noDuration)
                  DurationField(title: 'Hunt Time', seconds: huntSeconds, onChanged: (s) => huntSeconds = s),
              ],
            ],
            SwitchRow(title: 'No Date', value: noDate, onChanged: (v) => setState(() => noDate = v)),
            if (!noDate) DateField(title: 'Date', date: date, onChanged: (d) => setState(() => date = d)),
            profileChoice(context, game, extra, () => setState(() {})),
            ...details(extra, selected, () => setState(() {})),
            ExpansionTile(
              title: const Text('More'),
              initiallyExpanded:
                  currentlyIn != null ||
                  isPhase ||
                  needsEvolution ||
                  evolvedTo != null ||
                  nickname.isNotEmpty ||
                  notes.isNotEmpty,
              children: [
                LocationPicker(raw: currentlyIn, onChanged: (v) => setState(() => currentlyIn = v)),
                if (shiny) ...[
                  SwitchRow(title: 'Phase', value: isPhase, onChanged: (v) => setState(() => isPhase = v)),
                  if (isPhase)
                    OptionalPokemonPicker(
                      title: 'Phase Of',
                      pokemonID: phaseOf,
                      onChanged: (id) => setState(() => phaseOf = id),
                    ),
                ],
                ...evolutionPicker(
                  evolvedTo ?? selected,
                  extra,
                  currentlyIn ?? game.raw,
                  needsEvolution,
                  (v) => setState(() => needsEvolution = v),
                  () => setState(() {}),
                ),
                if (evolutions.isNotEmpty)
                  OptionalPokemonPicker(
                    title: 'Evolved To',
                    pokemonID: evolvedTo,
                    choices: evolutions,
                    onChanged: (id) => setState(() {
                      evolvedTo = id;
                      if (targets(id ?? selected, extra["gender"]).isEmpty || id != null && id == extra['evolvesTo']) {
                        needsEvolution = false;
                      }
                      if (!needsEvolution) extra.remove('evolvesTo');
                    }),
                  ),
                if (shiny && game.hasShinyCharm)
                  SwitchRow(title: 'Shiny Charm', value: shinyCharm, onChanged: (v) => setState(() => shinyCharm = v)),
                const Divider(),
                TextRow(hint: 'Nickname', value: nickname, onChanged: (v) => nickname = v),
                TextRow(hint: 'Notes', value: notes, multiline: true, onChanged: (v) => notes = v),
              ],
            ),
            ...catchExtras(context, extra, game, evolvedTo ?? selected, () => setState(() {})),
            battleEditor(extra, game, selected, () => setState(() {})),
            collector(context, extra, game, () => setState(() {}), location: currentlyIn),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final id = selected;
    if (id == null) return;
    final store = AppScope.of(context);
    final message = shiny && (locks['always']?.contains(id) == true || method != null && lockApplies(method!))
        ? warning(id, game)
        : null;
    if (message != null && await confirm(context, message, ['Add Anyway']) == null) return;
    if (!mounted) return;
    if (!inGame(id, game) &&
        await confirm(context, "${Pokedex.shared.name(id)} isn't found in ${game.displayName}.", ['Add Anyway']) ==
            null) {
      return;
    }
    if (!mounted) return;
    store.lastGame = game;
    // Chance finds have no encounter count or hunt time.
    final hunted = shiny && !chance;
    final count = hunted ? encounters : 0;
    final record =
        CaughtRecord(
            pokemonID: id,
            isShiny: shiny,
            gameRaw: game.raw,
            methodRaw: shiny ? method?.raw : null,
            encounters: count,
            totalHuntEncounters: count,
            date: date,
            elapsedSeconds: hunted && !noDuration ? huntSeconds : 0,
            needsEvolution: needsEvolution && targets(evolvedTo ?? id, extra["gender"]).isNotEmpty,
            nickname: nickname.trim(),
            notes: notes.trim(),
          )
          ..dateUnknown = noDate
          ..durationUnknown = hunted && noDuration
          ..foundByChance = shiny && chance
          ..isPhase = shiny && isPhase
          ..shinyCharm = shiny && shinyCharm && game.hasShinyCharm
          ..evolvedToPokemonID = evolvedTo
          ..currentlyInRaw = currentlyIn == game.raw ? null : currentlyIn;
    final m = method;
    if (shiny && m != null) {
      record.oddsLabel = OddsCalculator.odds(game, m, HuntSettings(shinyCharm: record.shinyCharm), 0).label;
    }
    record.phaseOfPokemonID = shiny && isPhase ? phaseOf : null;
    applyDetails(record.extra, extra, record.pokemonID);
    addRecord(context, record);
    Navigator.of(context).pop();
  }
}

/// Mass edit actions that change records (kept apart from the view so they can be tested).
class MassEdit {
  /// Marks every selected Pokémon caught in [game]: adds a record for those without one and moves
  /// the ones already caught to [game] too, so the game you pick always applies to all of them.
  static List<CaughtRecord> markCaught(
    Set<int> pokemonIDs, {
    required bool isShiny,
    required Game game,
    required List<CaughtRecord> existing,
    int Function(CaughtRecord)? slot,
  }) {
    final caughtIDs = {for (final r in existing) slot?.call(r) ?? r.currentPokemonID};
    final added = [
      for (final id in pokemonIDs.toList()..sort())
        if (!caughtIDs.contains(id))
          CaughtRecord(
            pokemonID: sourceID(id),
            extra: pickSlot(id),
            isShiny: isShiny,
            gameRaw: game.raw,
            foundByChance: isShiny,
          ),
    ];
    for (final r in existing) {
      r.game = game;
    }
    return added;
  }
}

enum MassEditField {
  ball('Ball'),
  gender('Gender'),
  profile('Assign to Profile'),
  addTag('Add Tag'),
  removeTag('Remove Tag'),
  caught('Caught'),
  game('Game'),
  currentlyIn('Currently In'),
  needsEvolution('Needs Evolution'),
  date('Date');

  const MassEditField(this.displayName);
  final String displayName;
}

/// Set one field on many Pokémon at once.
class MassEditScreen extends StatefulWidget {
  const MassEditScreen({super.key, required this.pokemonIDs, this.isShiny = false});

  final Set<int> pokemonIDs;
  final bool isShiny;

  @override
  State<MassEditScreen> createState() => _MassEditScreenState();
}

class _MassEditScreenState extends State<MassEditScreen> {
  String tag = '';
  final extra = <String, dynamic>{};
  final fields = <MassEditField>{};
  bool caught = true;
  Game game = Game.scarlet;
  bool needsEvolution = true;
  DateTime date = DateTime.now();
  bool noDate = false;
  String? location;
  bool _loaded = false;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    if (!_loaded) {
      _loaded = true;
      game = store.lastGame;
    }
    final selected = store.records
        .where((r) => r.isShiny == widget.isShiny && widget.pokemonIDs.contains(recordSlot(r, store)))
        .toList();
    final caughtIDs = {for (final r in selected) recordSlot(r, store)};

    return Scaffold(
      appBar: AppBar(
        title: Text('Edit ${widget.pokemonIDs.length} Pokémon'),
        centerTitle: true,
        automaticallyImplyLeading: false,
        leadingWidth: 90,
        leading: TextButton(onPressed: () => discard(context), child: const Text('Cancel')),
        actions: [
          TextButton(
            onPressed: () async {
              // Removing shinies deletes their records: confirm first.
              if (fields.contains(MassEditField.caught) && !caught && selected.isNotEmpty) {
                final ok = await confirm(context, 'Delete ${selected.length} records?', ['Delete']);
                if (ok == null) return;
              }
              await _apply(selected);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
      body: ListView(
        children: [
          ValueRow(title: 'Selected', value: '${widget.pokemonIDs.length}'),
          ValueRow(title: 'Caught', value: '${caughtIDs.length}'),
          const Divider(),
          for (final field in MassEditField.values) ...[
            SwitchListTile(
              title: Text(field.displayName),
              subtitle: Text(fields.contains(field) ? 'Set' : 'Keep'),
              value: fields.contains(field),
              onChanged: (v) => setState(() {
                if (v) {
                  fields.add(field);
                } else {
                  fields.remove(field);
                }
              }),
            ),
            if (fields.contains(field))
              ...switch (field) {
                MassEditField.ball => [ballChoice(extra, () => setState(() {}))],
                MassEditField.gender => [genderChoice(extra, null, () => setState(() {}))],
                MassEditField.profile => [
                  choice('Profile', extra['profileID'] ?? '', {
                    '': 'None',
                    for (final p in store.data.profiles)
                      if (fields.contains(MassEditField.game)
                          ? game.raw == p['game']
                          : selected.any((r) => r.gameRaw == p['game']))
                        p['id']: "${p['name']} (${p['game']})",
                  }, (v) => setState(() => put(extra, 'profileID', v))),
                ],
                MassEditField.addTag ||
                MassEditField.removeTag => [TextRow(hint: 'Tag', value: tag, onChanged: (v) => tag = v)],
                MassEditField.caught => [
                  ListTile(
                    title: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: true, label: Text('Caught')),
                        ButtonSegment(value: false, label: Text('Not Caught')),
                      ],
                      selected: {caught},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => setState(() => caught = s.first),
                    ),
                  ),
                  if (caught) GamePicker(game: game, onChanged: (g) => setState(() => game = g)),
                ],
                MassEditField.game => [GamePicker(game: game, onChanged: (g) => setState(() => game = g))],
                MassEditField.currentlyIn => [
                  LocationPicker(raw: location, onChanged: (v) => setState(() => location = v)),
                ],
                MassEditField.needsEvolution => [
                  SwitchRow(
                    title: 'Needs Evolution',
                    value: needsEvolution,
                    onChanged: (v) => setState(() => needsEvolution = v),
                  ),
                ],
                MassEditField.date => [
                  SwitchRow(title: 'No Date', value: noDate, onChanged: (v) => setState(() => noDate = v)),
                  if (!noDate) DateField(title: 'Date', date: date, onChanged: (d) => setState(() => date = d)),
                ],
              },
          ],
        ],
      ),
    );
  }

  Future<void> _apply(List<CaughtRecord> selected) async {
    final s = AppScope.of(context);
    for (final field in [
      MassEditField.caught,
      MassEditField.game,
      ...MassEditField.values.where((f) => f != MassEditField.caught && f != MassEditField.game),
    ]) {
      if (!fields.contains(field)) continue;
      switch (field) {
        case MassEditField.ball:
        case MassEditField.gender:
        case MassEditField.profile:
          final k = field == MassEditField.profile ? 'profileID' : field.name;
          for (final r in selected) {
            final value = extra[k] ?? '';
            if (k == 'profileID' &&
                value != '' &&
                !s.data.profiles.any((p) => p['id'] == value && p['game'] == r.gameRaw)) {
              continue;
            }
            if (k == 'gender' && value != '' && !genders(r.pokemonID).contains(value)) continue;
            put(r.extra, k, value);
          }
        case MassEditField.addTag:
        case MassEditField.removeTag:
          for (final r in selected) {
            final tags = cleanTags([...r.extra['tags'] ?? [], if (field == MassEditField.addTag) tag]);
            if (field == MassEditField.removeTag) tags.removeWhere((v) => v.toLowerCase() == tag.trim().toLowerCase());
            if (tags.isEmpty) {
              r.extra.remove('tags');
            } else {
              r.extra['tags'] = tags;
            }
          }
        case MassEditField.caught:
          if (caught) {
            final created = MassEdit.markCaught(
              widget.pokemonIDs,
              isShiny: widget.isShiny,
              game: game,
              existing: selected,
              slot: (r) => recordSlot(r, s),
            );
            s.records.addAll(created);
            selected.addAll(created);
            s.lastGame = game;
          } else {
            final ids = {for (final r in selected) r.id};
            s.records.removeWhere((r) => ids.contains(r.id));
          }
        case MassEditField.game:
          for (final r in selected) {
            r.game = game;
            if (!s.data.profiles.any((p) => p['id'] == r.extra['profileID'] && p['game'] == game.raw)) {
              r.extra.remove('profileID');
            }
          }
        case MassEditField.currentlyIn:
          for (final r in selected) {
            r.currentlyInRaw = location == r.game.raw ? null : location;
          }
        case MassEditField.needsEvolution:
          for (final r in selected) {
            if (!needsEvolution || r.canEvolve) r.needsEvolution = needsEvolution;
          }
        case MassEditField.date:
          for (final r in selected) {
            r.dateUnknown = noDate;
            if (!noDate) r.date = date;
          }
      }
    }
    await s.save();
    if (mounted) Navigator.of(context).pop(true);
  }
}

/// Opens Add Pokémon as a full-screen sheet.
void showAddPokemon(BuildContext context, {int? pokemonID, required bool isShiny}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => AddPokemonScreen(pokemonID: pokemonID, isShiny: isShiny),
  ),
);
