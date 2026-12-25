import 'features.dart';
import '../models/battle_facts.dart';
import '../models/terms.dart';
import '../models/catalog.dart';

// Port of RecordDetailView, AddPokemonView and MassEditView
// (apple/PokeTracker/Features/Collection/RecordViews.swift).
import 'package:material_ui/material_ui.dart';

import 'look.dart';

import '../models/caught_record.dart';
import '../models/game.dart';
import '../models/odds.dart';
import '../models/pokedex.dart';
import 'form_widgets.dart';
import 'scope.dart';
import 'sprite_view.dart';

/// View and edit one catch. Every change is saved right away.
class RecordDetailScreen extends StatefulWidget {
  RecordDetailScreen({super.key, required this.recordID});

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
    if (r == null) return const AppPage();
    final evolutions = Pokedex.shared.evolutions(r.pokemonID);

    if (!editing) return look(context, r);
    return AppPage(
      appBar: PageBar(
        types: typesOf(r.currentPokemonID),
        title: Text(r.displayName),
        actions: [TextButton(onPressed: () => setState(() => editing = false), child: const Text('Done'))],
      ),
      body: ListView(
        children: [
          ...[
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
            Divider(),
            SwitchRow(title: 'Shiny', value: r.isShiny, onChanged: (v) => _edit(r, () => r.isShiny = v)),
            ExpansionTile(
              title: Text('More'),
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
                Divider(),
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

            Divider(),
            ListTile(
              title: Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () => _confirmDelete(context, r),
            ),
            SizedBox(height: 24),
          ],
        ],
      ),
    );
  }

  int side = 0;

  /// One catch, to look at (CatchPage.swift): big at the top, then how it was caught, its battle or its collector side.
  Widget look(BuildContext context, CaughtRecord r) {
    final name = Pokedex.shared.name(r.currentPokemonID), chance = luck(r);
    final ball = balls.where((b) => b['id'] == r.extra['ball']).firstOrNull;
    final gender = switch (r.extra['gender']) {
      'male' => '♂',
      'female' => '♀',
      _ => '',
    };
    final hunt = [
      if (r.isShiny && !r.isChance) ...[
        if (r.encounters > 0) (Format.number(r.encounters), 'Encounters'),
        if (r.oddsLabel.isNotEmpty) (oddsText(r), 'Odds'),
        if (chance != null) (Format.percent(1 - chance), 'Chance'),
        if (r.knownDuration != null) (Format.duration(r.knownDuration!), 'Time'),
      ],
    ];
    return OpenPage(
      title: r.displayName,
      types: typesOf(r.currentPokemonID),
      actions: [
        BarButton('Share Card', Sym.share, () => shareCard(context, r)),
        BarButton('Edit', Sym.edit, () => setState(() => editing = true)),
      ],
      topRoom: 34,
      top: Builder(
        builder: (context) => Column(
          spacing: 6,
          children: [
            SpriteView(id: recordSlot(r), shiny: r.isShiny, size: 160),
            FittedBox(child: Text(r.nickname.isEmpty ? name : r.nickname, style: Txt.huge(44))),
            Opacity(
              opacity: .8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  if (r.nickname.isNotEmpty || gender.isNotEmpty)
                    Text([if (r.nickname.isNotEmpty) name, gender].join(' ').trim(), style: Txt.headline),
                  if (ball != null) SizedBox.square(dimension: 28, child: FittedBox(child: ballImage(ball['id']))),
                  Text(r.dateUnknown ? 'No Date' : Format.date(r.date), style: Txt.headline),
                ],
              ),
            ),
            if (hunt.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: blocks(spacing: 6, [
                  for (final (value, title) in hunt)
                    Builder(
                      builder: (c) {
                        final tint = Look.of(c);
                        return Container(
                          constraints: const BoxConstraints(minHeight: 54),
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(color: tint.dim(.42), borderRadius: BorderRadius.circular(14)),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FittedBox(child: Text(value, style: Txt.headline.on(tint.ink))),
                              FittedBox(child: Text(title, style: Txt.caption2.on(tint.ink.withValues(alpha: .8)))),
                            ],
                          ),
                        );
                      },
                    ),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OpenSegments<int>(
                options: const [(0, 'Catch'), (1, 'Battle'), (2, 'Collector')],
                shown: side,
                onColors: true,
                choose: (v) => setState(() => side = v),
              ),
            ),
          ],
        ),
      ),
      children: switch (side) {
        0 => caught(context, r),
        1 => battle(context, r),
        _ => collectorSide(context, r),
      },
    );
  }

  List<Widget> nothing(String title, IconData icon) => [
    OpenEmpty(title, icon),
    Center(child: SizedBox(width: 200, child: OpenButton('Edit', Sym.edit, () => setState(() => editing = true)))),
  ];

  List<Widget> caught(BuildContext context, CaughtRecord r) {
    final s = AppScope.of(context), tint = Look.of(context);
    final hunt = s.hunts.where((h) => h.id == r.huntID).firstOrNull;
    final save = s.data.profiles.where((p) => p['id'] == r.extra['profileID']).firstOrNull;
    final evolved = r.evolvedToPokemonID, target = r.extra['evolvesTo'] as int?;
    final steps = <(IconData, Color, String, String, int?)>[
      if (hunt != null && (r.dateUnknown || !hunt.startedAt.isAfter(r.date)))
        (Sym.flag, tint.chosen, 'Hunt Started', Format.date(hunt.startedAt), null),
      (
        r.isShiny ? Sym.sparkles : Icons.catching_pokemon,
        r.isShiny ? systemYellow : tint.chosen,
        evolved == null ? 'Caught' : 'Caught as ${r.pokemonName}',
        [
          r.dateUnknown ? 'No Date' : Format.date(r.date),
          if (r.isShiny && r.encounters > 0) 'after ${Format.number(r.encounters)}',
          if (r.isPhase) r.phaseOfPokemonID == null ? 'Phase' : 'Phase of ${Pokedex.shared.name(r.phaseOfPokemonID!)}',
        ].join(' · '),
        evolved == null ? null : r.pokemonID,
      ),
      if (evolved != null) (Icons.arrow_upward, systemGreen, 'Evolved to ${Pokedex.shared.name(evolved)}', '', evolved),
      if (r.waiting)
        (
          Icons.arrow_upward,
          systemOrange,
          target == null ? 'Needs Evolution' : 'Evolves to ${Pokedex.shared.name(target)}',
          '',
          target,
        ),
      if (r.currentlyInRaw != null) (Icons.home, Colors.cyan, 'In ${r.location.displayName}', '', null),
    ];
    return [
      TypeTile(
        types: typesOf(r.game.table['mascot']),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(child: Text(r.game.displayName, style: Txt.title3.bold)),
              if (r.methodName != null) Text(r.methodName!, style: Txt.headline),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      for (final (i, (icon, color, title, detail, sprite)) in steps.indexed)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Column(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    child: Icon(icon, size: 19, color: Colors.black),
                  ),
                  if (i < steps.length - 1) Expanded(child: Container(width: 3, color: tint.track(.25))),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 22, top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Txt.title3.bold),
                      if (detail.isNotEmpty) Text(detail, style: Txt.subheadline.on(tint.secondary)),
                    ],
                  ),
                ),
              ),
              if (sprite != null)
                Align(
                  alignment: Alignment.topCenter,
                  child: SpriteView(id: sprite, shiny: r.isShiny, size: 58),
                ),
            ],
          ),
        ),
      if (r.huntID != null) timeline(context, r.huntID!),
      if (save != null) OpenFact('Save File', profileTitle(save)),
      if (r.totalHuntEncounters > r.encounters) OpenFact('Hunt Total', Format.number(r.totalHuntEncounters)),
      if (luck(r) != null) OpenFact('Luck', luckLabel(luck(r)!)),
      if (r.shinyCharm) const OpenFact('Shiny Charm', 'Yes'),
      if (recordSlot(r) != r.currentPokemonID) OpenFact('Form', slotLabel(recordSlot(r))),
      if ((r.extra['tags'] as List?)?.isNotEmpty == true) OpenFact('Tags', (r.extra['tags'] as List).join(', ')),
      if (r.notes.isNotEmpty) ...[const DexHeading('Notes'), SelectableText(r.notes, style: Txt.body)],
    ];
  }

  List<Widget> battle(BuildContext context, CaughtRecord r) {
    final x = r.extra, iv = x['ivs'] as List?, ev = x['evs'] as List?;
    if (!battleKeys.any((k) => x[k] != null)) return nothing('No Battle Details', Sym.bolt);
    final ability = x['ability'] == null ? null : facts['abilities']['${x['ability']}']?['n'] ?? '#${x['ability']}';
    final held = (itemBook['items'] as List).where((i) => i['id'] == x['heldItem']).firstOrNull;
    final moves = List<int>.from(x['moves'] as List? ?? const []);
    String at(List? list, int i) => list == null || i >= list.length || list[i] < 0 ? '–' : '${list[i]}';
    return [
      catchStats(context, r),
      const SizedBox(height: 8),
      blocks(spacing: 6, [
        OpenBlock('${x['level'] ?? '–'}', 'Level'),
        OpenBlock(natures.where((n) => n['id'] == x['nature']).firstOrNull?['name'] ?? '–', 'Nature'),
        OpenBlock(ability ?? '–', 'Ability'),
      ]),
      if (moves.isNotEmpty) ...[
        const DexHeading('Moves'),
        TileGrid(
          min: 100,
          columns: 2,
          children: [
            for (final id in moves)
              Builder(
                builder: (c) {
                  final m = moveInfo(id, r.game), t = m['t'] ?? 'normal';
                  return Tap(
                    radius: 14,
                    onTap: () => openPage<void>(c, movePage(id, r.game)),
                    child: Container(
                      height: 50,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Look.of(c).tile(t), borderRadius: BorderRadius.circular(14)),
                      child: FittedBox(child: Text('${m['n'] ?? '#$id'}', style: Txt.headline.on(Look.of(c).ink))),
                    ),
                  );
                },
              ),
          ],
        ),
      ],
      if (held != null) OpenFact('Held Item', held['n']),
      if (iv != null || ev != null) ...[
        const SizedBox(height: 14),
        for (final (i, row) in [
          ('Stat', 'IV', 'EV'),
          for (int i = 0; i < 6; i++) (statNames[i], at(iv, i), at(ev, i)),
        ].indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: DefaultTextStyle.merge(
              style: i == 0 ? Txt.subheadline.semibold.on(Look.of(context).secondary) : Txt.headline,
              child: Row(
                children: [
                  Expanded(
                    child: Text(row.$1, style: i == 0 ? null : TextStyle(color: statColors[i - 1])),
                  ),
                  if (iv != null) SizedBox(width: 60, child: Text(row.$2, textAlign: TextAlign.end)),
                  if (ev != null) SizedBox(width: 60, child: Text(row.$3, textAlign: TextAlign.end)),
                ],
              ),
            ),
          ),
      ],
    ];
  }

  List<Widget> collectorSide(BuildContext context, CaughtRecord r) {
    final x = Data.from(r.extra['collector'] as Map? ?? const {});
    final save = AppScope.of(context).data.profiles.where((p) => p['id'] == r.extra['profileID']).firstOrNull;
    final all = {...Data.from(save?['trainer'] as Map? ?? const {}), ...x}
      ..removeWhere((k, v) => v == null || v == '' || v == false || v is List && v.isEmpty);
    if (all.isEmpty) return nothing('No Collector Details', Sym.star);
    final names = {
      'name': 'OT',
      'trainer': 'OT',
      'id': 'ID No.',
      'trainerID': 'ID No.',
      'tera': 'Tera Type',
      'teraType': 'Tera Type',
    };
    String label(String k) =>
        names[k] ??
        k
            .replaceAllMapped(RegExp('([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
            .replaceFirstMapped(RegExp('^.'), (m) => m[0]!.toUpperCase());
    return [
      for (final e in all.entries)
        if (e.value is! List && !(names[e.key] == 'OT' && e.key == 'name' && all['trainer'] != null))
          e.key.startsWith('tera')
              ? OpenFact('Tera Type', '', child: TypeBadge('${e.value}'))
              : OpenFact(label(e.key), e.value == true ? 'Yes' : '${e.value}'),
      for (final e in all.entries)
        if (e.value case final List list) ...[
          DexHeading(label(e.key), count: list.length),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final v in list) OpenChip.text('$v')]),
        ],
    ];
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
  AddPokemonScreen({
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
    final evolutions = selected == null ? <PokemonEntry>[] : Pokedex.shared.evolutions(selected!);

    return GuardForm(
      entered: () => [
        selected,
        shiny,
        game,
        method,
        chance,
        encounters,
        date,
        noDate,
        huntSeconds,
        noDuration,
        isPhase,
        shinyCharm,
        evolvedTo,
        currentlyIn,
        phaseOf,
        needsEvolution,
        nickname,
        notes,
        extra,
      ],
      child: AppPage(
        appBar: PageBar(
          title: Text(shiny ? 'Add Shiny' : 'Add Catch'),
          types: selected == null ? const ['normal'] : typesOf(selected!),
          automaticallyImplyLeading: false,
          leadingWidth: 90,
          leading: TextButton(onPressed: () => Navigator.maybePop(context), child: Text('Cancel')),
          actions: [TextButton(onPressed: selected == null ? null : _save, child: Text('Done'))],
        ),
        body: ListView(
          children: [
            ListTile(
              leading: selected == null ? Icon(Sym.search) : SpriteView(id: selected!, shiny: shiny, size: 44),
              title: Text(selected == null ? 'Choose Pokémon' : Pokedex.shared.name(selected!)),
              trailing: Icon(Sym.forward),
              onTap: () async {
                final id = await pickPokemon(context, selection: selected);
                if (id != null) _setSelected(id);
              },
            ),
            SwitchRow(title: 'Shiny', value: shiny, onChanged: (v) => setState(() => shiny = v)),
            Divider(),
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
              title: Text('More'),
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
                Divider(),
                TextRow(hint: 'Nickname', value: nickname, onChanged: (v) => nickname = v),
                TextRow(hint: 'Notes', value: notes, multiline: true, onChanged: (v) => notes = v),
              ],
            ),
            ...catchExtras(context, extra, game, evolvedTo ?? selected, () => setState(() {})),
            battleEditor(extra, game, selected, () => setState(() {})),
            collector(context, extra, game, () => setState(() {}), location: currentlyIn),
            SizedBox(height: 24),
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

  MassEditField(this.displayName);
  final String displayName;
}

/// Set one field on many Pokémon at once.
class MassEditScreen extends StatefulWidget {
  MassEditScreen({super.key, required this.pokemonIDs, this.isShiny = false});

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

    return AppPage(
      appBar: PageBar(
        title: Text('Edit ${widget.pokemonIDs.length} Pokémon'),
        automaticallyImplyLeading: false,
        leadingWidth: 90,
        leading: TextButton(
          onPressed: () => fields.isEmpty ? Navigator.pop(context) : discard(context),
          child: Text('Cancel'),
        ),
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
            child: Text('Apply'),
          ),
        ],
      ),
      body: ListView(
        children: [
          ValueRow(title: 'Selected', value: '${widget.pokemonIDs.length}'),
          ValueRow(title: 'Caught', value: '${caughtIDs.length}'),
          Divider(),
          for (final field in MassEditField.values) ...[
            ToggleRow(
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
                        p['id']: "${profileTitle(p)} (${Game.fromRaw(p['game'])?.displayName ?? p['game']})",
                  }, (v) => setState(() => put(extra, 'profileID', v))),
                ],
                MassEditField.addTag ||
                MassEditField.removeTag => [TextRow(hint: 'Tag', value: tag, onChanged: (v) => tag = v)],
                MassEditField.caught => [
                  ListTile(
                    title: Segments<bool>(
                      segments: [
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
void showAddPokemon(BuildContext context, {int? pokemonID, required bool isShiny}) =>
    Navigator.of(context).push(sheet<void>((_) => AddPokemonScreen(pokemonID: pokemonID, isShiny: isShiny)));
