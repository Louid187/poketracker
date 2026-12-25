import '../features.dart';
import '../../models/catalog.dart';

// Port of apple/PokeTracker/Features/Hunts/NewHuntView.swift: New Hunt, AreaSlotsEditor and
// HuntSettingsEditor.
import 'package:material_ui/material_ui.dart';

import '../look.dart';

import '../../models/customizing.dart';
import '../../models/game.dart';
import '../../models/hunt.dart';
import '../../models/odds.dart';
import '../../models/pokedex.dart';
import '../form_widgets.dart';
import '../pokemon_records_screen.dart';
import '../scope.dart';
import '../sprite_view.dart';

/// Sheet to set up a new hunt: target, game, method and odds modifiers. Returns the new hunt.
class NewHuntScreen extends StatefulWidget {
  NewHuntScreen({
    super.key,
    this.target,
    this.preset,
    this.editingPreset = false,
    this.initialGame,
    this.initialMethod,
    this.area,
    this.initialSlots,
    this.initialProfile,
  });
  final Data? preset;
  final bool editingPreset;
  final Data? initialProfile;
  final int? target;
  final Game? initialGame;
  final HuntMethod? initialMethod;
  final String? area;
  final List<AreaSlot>? initialSlots;

  @override
  State<NewHuntScreen> createState() => _NewHuntScreenState();
}

class _NewHuntScreenState extends State<NewHuntScreen> {
  final extra = <String, dynamic>{};
  void defaultProfile(Game g) {
    extra.remove('profileID');
    final list = AppScope.of(context).data.profiles.where((p) => p['game'] == g.raw);
    if (list.length == 1) extra['profileID'] = list.first['id'];
  }

  int? pokemonID;
  bool isArea = false;
  String areaName = '';
  List<AreaSlot> slots = [];
  bool carry = false;
  int startEncounters = 0;
  double startSeconds = 0;
  Game game = Game.scarlet;
  HuntMethod method = HuntMethod.randomEncounter;
  HuntSettings settings = HuntSettings();
  bool _loaded = false;

  void _loadDefaults() {
    final store = AppScope.of(context);
    game = widget.initialGame ?? store.lastGame;
    defaultProfile(game);
    if (widget.initialProfile?['game'] == game.raw) extra['profileID'] = widget.initialProfile!['id'];
    method = widget.initialMethod ?? game.methods.first;
    pokemonID = widget.target;
    isArea = widget.initialSlots != null;
    slots = widget.initialSlots ?? [];
    areaName = widget.area ?? '';
    settings.shinyCharm = store.charmGames.contains(game.raw);
    if (widget.preset != null) applyPreset(widget.preset!);
  }

  String? presetName;
  void applyPreset(Data p) {
    presetName = widget.editingPreset ? null : p['name'];
    game = Game.fromRaw(p['game'])!;
    defaultProfile(game);
    method = HuntMethod.fromRaw(p['method'])!;
    settings = HuntSettings.fromJson(p['settings']);
  }

  void _setGame(Game g) {
    final store = AppScope.of(context);
    setState(() {
      game = g;
      defaultProfile(g);
      if (!g.methods.contains(method)) method = g.methods.first;
      settings.shinyCharm = store.charmGames.contains(g.raw);
    });
  }

  bool get _canStart => isArea ? slots.isNotEmpty : pokemonID != null;

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      _loaded = true;
      _loadDefaults();
    }
    return GuardForm(
      entered: () => [
        extra,
        pokemonID,
        isArea,
        areaName,
        for (final s in slots) [s.pokemonID, s.isTarget, s.rate],
        carry,
        startEncounters,
        startSeconds,
        game,
        method,
        settings.toJson(),
        presetName,
      ],
      child: AppPage(
        appBar: PageBar(
          title: Text(widget.editingPreset ? 'Edit Preset' : 'New Hunt'),
          types: isArea ? typesOf(slots.firstOrNull?.pokemonID ?? 132) : typesOf(pokemonID ?? 132),
          automaticallyImplyLeading: false,
          leadingWidth: 90,
          leading: TextButton(onPressed: () => Navigator.maybePop(context), child: Text('Cancel')),
          actions: [if (!widget.editingPreset) TextButton(onPressed: _canStart ? _create : null, child: Text('Done'))],
        ),
        body: ListView(
          children: [
            if (!widget.editingPreset)
              ListTile(
                title: Text('Presets'),
                onTap: () async {
                  final p = await openPage<Data>(context, presetPage(pick: true));
                  if (p != null && mounted) setState(() => applyPreset(p));
                },
              ),
            if (!widget.editingPreset) ...[
              ListTile(
                title: Segments<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text('Single')),
                    ButtonSegment(value: true, label: Text('Area')),
                  ],
                  selected: {isArea},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => isArea = s.first),
                ),
              ),
              if (isArea)
                TextRow(hint: 'Area Name', value: areaName, onChanged: (v) => areaName = v)
              else
                ListTile(
                  leading: pokemonID == null ? Icon(Sym.search) : SpriteView(id: pokemonID!, size: 44),
                  title: Text(pokemonID == null ? 'Choose Pokémon' : Pokedex.shared.name(pokemonID!)),
                  trailing: Icon(Sym.forward),
                  onTap: () async {
                    final id = await pickPokemon(context, selection: pokemonID);
                    if (id != null) setState(() => pokemonID = id);
                  },
                ),
              SwitchRow(
                title: 'Carry Over',
                value: carry,
                onChanged: (v) => setState(() {
                  carry = v;
                  if (!v) {
                    startSeconds = 0;
                    startEncounters = 0;
                    for (final slot in slots) {
                      slot.count = 0;
                      slot.priorSeconds = 0;
                    }
                  }
                }),
              ),
              if (isArea)
                AreaSlotsEditor(slots: slots, showProgress: carry, onChanged: (s) => setState(() => slots = s))
              else if (carry) ...[
                NumberRow(title: 'Encounters', value: startEncounters, onChanged: (v) => startEncounters = v ?? 0),
                DurationField(title: 'Time', seconds: startSeconds, onChanged: (s) => startSeconds = s),
              ],
              Divider(),
            ],
            if (presetName != null) ...[
              Card(
                child: ListTile(
                  title: Text(presetName!),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [gameText(game), Text(rankedLabel(game, method, settings))],
                  ),
                  trailing: Icon(Sym.edit),
                  onTap: () => setState(() => presetName = null),
                ),
              ),
              profileChoice(context, game, extra, () => setState(() {})),
            ] else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final g in {game, ...AppScope.of(context).hunts.map((h) => h.game)}.take(5))
                      ActionChip(label: gameText(g), onPressed: () => _setGame(g)),
                  ],
                ),
              ),
              GamePicker(game: game, onChanged: _setGame),
              profileChoice(context, game, extra, () => setState(() {})),
              LabeledRow(
                title: 'Method',
                child: GroupedDropdown<HuntMethod>(
                  value: method,
                  groups: [
                    ('', [for (final m in rankedMethods(game, settings)) (m, rankedLabel(game, m, settings))]),
                  ],
                  onChanged: (m) => setState(() => method = m),
                ),
              ),
              if (!isArea && pokemonID != null)
                bestHunt(context, pokemonID!, (g, m) {
                  _setGame(g);
                  setState(() => method = m);
                }),
              savePreset(game, method, settings, previous: widget.editingPreset ? widget.preset : null),
              HuntSettingsEditor(game: game, method: method, settings: settings, onChanged: () => setState(() {})),
              Divider(),
              ValueRow(title: 'Odds', value: OddsCalculator.odds(game, method, settings, 0).label),
            ],
            SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  void _create() async {
    final id = isArea ? (slots.where((s) => s.isTarget).firstOrNull ?? slots.firstOrNull)?.pokemonID : pokemonID;
    if (id == null) return;
    final store = AppScope.of(context);
    final warnings = [
      for (final target
          in isArea ? slots.where((s) => s.isTarget || !slots.any((v) => v.isTarget)).map((s) => s.pokemonID) : [id])
        ?huntWarning(target, game, method),
    ];
    if (warnings.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Hunt Warning'),
          scrollable: true,
          content: Text(warnings.join('\n')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('Start Anyway')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    store.lastGame = game;
    final games = store.charmGames;
    if (settings.shinyCharm) {
      games.add(game.raw);
    } else if (game.hasShinyCharm) {
      games.remove(game.raw);
    }
    store.charmGames = games;

    final hunt = Hunt(pokemonID: id, game: game, method: method, settings: settings.copy());
    hunt.increment = startStep(AppScope.of(context).local('newHuntStep'), hunt.increment);
    if (isArea) {
      hunt.areaName = areaName.trim();
      hunt.slots = slots;
      hunt.carryOver(slots.fold(0, (a, s) => a + s.count), slots.fold(0.0, (a, s) => a + s.priorSeconds));
    } else {
      hunt.carryOver(startEncounters, startSeconds);
    }
    hunt.extra.addAll(extra);
    store.hunts.add(hunt);
    store.save();
    Navigator.of(context).pop(hunt);
  }
}

/// The Pokémon of an Area Hunt: targets (star), encounter rates in %, add and remove.
class AreaSlotsEditor extends StatelessWidget {
  AreaSlotsEditor({
    super.key,
    required this.slots,
    required this.onChanged,
    this.showProgress = false,
    this.showCounts = false,
  });

  final List<AreaSlot> slots;
  final ValueChanged<List<AreaSlot>> onChanged;

  /// When creating: each Pokémon's encounters and time so far (summed into the hunt).
  final bool showProgress;

  /// When editing: each Pokémon's encounters (changes move the hunt total).
  final bool showCounts;

  void _update(int i, void Function(AreaSlot s) change) {
    final copy = [for (final s in slots) s.copy()];
    change(copy[i]);
    onChanged(copy);
  }

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final totalRate = slots.fold<double>(0, (a, s) => a + (s.rate ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader('Pokémon'),
        for (var i = 0; i < slots.length; i++)
          Column(
            key: ValueKey(slots[i].pokemonID),
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: slots[i].isTarget ? 'Target' : 'Not a target',
                      icon: Icon(
                        slots[i].isTarget ? Sym.starFill : Sym.star,
                        color: slots[i].isTarget ? Colors.amber : secondary.color,
                      ),
                      onPressed: () => _update(i, (s) => s.isTarget = !s.isTarget),
                    ),
                    SpriteView(id: slots[i].pokemonID, shiny: slots[i].isTarget, size: 40),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        Pokedex.shared.name(slots[i].pokemonID),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DecimalField(
                      value: slots[i].rate,
                      hint: 'Rate',
                      width: 56,
                      onChanged: (v) => _update(i, (s) => s.rate = v),
                    ),
                    Text('%', style: secondary),
                    IconButton(
                      tooltip: 'Remove',
                      icon: Icon(Icons.remove_circle_outline, color: Colors.red),
                      onPressed: () => onChanged([...slots]..removeAt(i)),
                    ),
                  ],
                ),
              ),
              if (showProgress || showCounts)
                Padding(
                  padding: EdgeInsets.only(left: 56),
                  child: NumberRow(
                    key: ValueKey('count-${slots[i].pokemonID}-${slots[i].count}'),
                    title: 'Encounters',
                    value: slots[i].count,
                    onChanged: (v) => _update(i, (s) => s.count = v ?? 0),
                  ),
                ),
              if (showProgress)
                Padding(
                  padding: EdgeInsets.only(left: 56),
                  child: DurationField(
                    title: 'Time',
                    seconds: slots[i].priorSeconds,
                    onChanged: (v) => _update(i, (s) => s.priorSeconds = v),
                  ),
                ),
            ],
          ),
        ListTile(
          leading: Icon(Sym.add),
          title: Text('Add Pokémon'),
          onTap: () async {
            final id = await pickPokemon(context);
            if (id != null && !slots.any((s) => s.pokemonID == id)) {
              onChanged([...slots, AreaSlot(pokemonID: id)]);
            }
          },
        ),
        if (slots.any((s) => s.rate != null))
          ValueRow(title: 'Total Rate', value: '${Format.number(totalRate.round())}%'),
        if (showProgress && slots.any((s) => s.count > 0 || s.priorSeconds > 0)) ...[
          ValueRow(title: 'Total Encounters', value: Format.number(slots.fold(0, (a, s) => a + s.count))),
          ValueRow(title: 'Total Time', value: Format.duration(slots.fold(0.0, (a, s) => a + s.priorSeconds))),
        ],
      ],
    );
  }
}

/// The odds modifiers that apply to a game and method. Edits [settings] in place.
class HuntSettingsEditor extends StatelessWidget {
  HuntSettingsEditor({
    super.key,
    required this.game,
    required this.method,
    required this.settings,
    required this.onChanged,
  });

  final Game game;
  final HuntMethod method;
  final HuntSettings settings;
  final VoidCallback onChanged;

  void _set(void Function() change) {
    change();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final options = OddsCalculator.options(game, method);
    if (options.isEmpty && !game.hasShinyCharm) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader('Bonuses'),
        // Shown for every game that has the charm, also where it doesn't change the odds
        // (e.g. raids): the caught record still notes that you had it.
        if (game.hasShinyCharm)
          SwitchRow(
            title: 'Shiny Charm',
            value: settings.shinyCharm,
            onChanged: (v) => _set(() => settings.shinyCharm = v),
          ),
        if (options.contains(SettingOption.lure))
          SwitchRow(title: 'Lure', value: settings.lure, onChanged: (v) => _set(() => settings.lure = v)),
        if (options.contains(SettingOption.sparklingPower))
          LabeledRow(
            title: 'Sparkling Power',
            child: DropBox<int>(
              isExpanded: true,
              alignment: AlignmentDirectional.centerEnd,
              value: settings.sparklingPower.clamp(0, 3),
              underline: SizedBox(),
              items: [
                DropdownMenuItem(value: 0, child: Text('None')),
                DropdownMenuItem(value: 1, child: Text('Lv. 1')),
                DropdownMenuItem(value: 2, child: Text('Lv. 2')),
                DropdownMenuItem(value: 3, child: Text('Lv. 3')),
              ],
              onChanged: (v) => _set(() => settings.sparklingPower = v!),
            ),
          ),
        if (options.contains(SettingOption.researchLevel))
          LabeledRow(
            title: 'Research Level',
            child: DropBox<ResearchLevel>(
              isExpanded: true,
              alignment: AlignmentDirectional.centerEnd,
              value: settings.researchLevel,
              underline: SizedBox(),
              items: [for (final r in ResearchLevel.values) DropdownMenuItem(value: r, child: Text(r.displayName))],
              onChanged: (v) => _set(() => settings.researchLevel = v!),
            ),
          ),
        if (options.contains(SettingOption.diglettBonus))
          SwitchRow(
            title: 'Diglett Bonus',
            value: settings.diglettBonus,
            onChanged: (v) => _set(() => settings.diglettBonus = v),
          ),
        if (options.contains(SettingOption.shinyParent))
          SwitchRow(
            title: 'Shiny Parent',
            value: settings.shinyParent,
            onChanged: (v) => _set(() => settings.shinyParent = v),
          ),
      ],
    );
  }
}
