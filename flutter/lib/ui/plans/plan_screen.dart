import 'dart:async';

import '../../models/catalog.dart';
import '../features.dart'
    show
        Marked,
        Boxes,
        shownPlace,
        profileTitle,
        typesOf,
        openPage,
        evolveCatch,
        gameText,
        PlanHints,
        addRecord,
        gameImage,
        PlanEditor;

// Port of apple/PokeTracker/Features/Plans/PlanView.swift: plan checklist, plan request, paste.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../look.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../data/app_store.dart';
import '../../models/caught_record.dart';
import '../../models/game.dart';
import '../../models/pokedex.dart';
import '../../models/route_plan.dart';
import '../../models/terms.dart';
import '../export_file.dart';
import '../form_widgets.dart';
import '../pokemon_records_screen.dart';
import '../scope.dart';
import '../sprite_view.dart';

Set<int> normalCaught(List<CaughtRecord> records) => {
  for (final r in records)
    if (!r.isShiny) r.currentPokemonID,
};

/// One route plan: steps, stops, and a checkbox per Pokémon and task. Ticking a Dex Pokémon adds
/// it to the Normal collection; ticks follow the collection, so Pokémon caught elsewhere are ticked too.
class PlanScreen extends StatefulWidget {
  PlanScreen({super.key, required this.planID, this.beside = false, this.step});

  /// Only this step; none = the whole plan.
  final int? step;

  /// Beside the Collection, which shows the place of a Pokémon that is clicked.
  final bool beside;

  final String planID;
  @override
  State<PlanScreen> createState() => _PlanState();
}

class _PlanState extends State<PlanScreen> {
  String get planID => widget.planID;
  bool editing = false;
  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final plan = store.plans.where((p) => p.id == planID).firstOrNull;
    if (plan == null) return const AppPage();
    if (editing) return PlanEditor(plan, done: () => setState(() => editing = false));
    final file = plan.file;
    final progress = PlanProgress(file: file, checked: plan.checked, caught: normalCaught(store.records));
    final look = Look.of(context), step = widget.step;
    final (have, total) = progress.count(step);
    final line = store.local('planLine') == '1';
    final next = progress.nextStop;
    return OpenPage(
      title: step == null ? file.title : file.steps[step].title,
      types: file.gameValue == null ? const ['normal'] : typesOf(file.gameValue!.table['mascot']),
      topRoom: 34,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Opacity(
                      opacity: .75,
                      child: Text(
                        step == null ? ['Route Plan', ?file.scope].join(' · ') : file.title,
                        style: Txt.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    OpenTitle(step == null ? file.title : file.steps[step].title),
                  ],
                ),
              ),
              if (file.gameValue case final g?) SizedBox(width: 100, height: 90, child: FittedBox(child: gameImage(g))),
            ],
          ),
          if (step == null)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (file.gameChoices.isEmpty) OpenChip(child: Text(file.game)),
                for (final g in file.gameChoices) OpenChip(child: gameText(g)),
              ],
            ),
          Row(
            spacing: 12,
            children: [
              Text('$have / $total', style: Txt.title2.copyWith(fontWeight: FontWeight.w800)),
              Expanded(
                child: Builder(
                  builder: (c) =>
                      OpenBar(total == 0 ? 0 : have / total, color: Theme.of(c).colorScheme.onSurface, height: 10),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        if (step == null) ...[
          BarButton('Edit Plan', Sym.edit, () => setState(() => editing = true)),
          BarButton(
            line ? 'Steps' : 'Route Line',
            line ? Sym.list : Icons.timeline,
            () => store.setLocal('planLine', line ? '' : '1'),
          ),
          BarButton(
            'More',
            Sym.more,
            null,
            items: () => [
              Item('Export for Obsidian', Sym.page, () {
                final name = file.title.replaceAll('/', '-').replaceAll('\\', '-');
                exportTextFile(
                  '$name.md',
                  PlanMarkdown.make(file, progress),
                  mimeType: 'text/markdown',
                  extension: 'md',
                );
              }),
            ],
          ),
        ],
      ],
      children: [
        const SizedBox(height: 14),
        if (step != null) ...[
          if (file.steps[step].note case final n?) _note(n),
          ..._line(context, plan, step, progress),
        ] else ...[
          if (file.note case final n?) _note(n),
          if (line)
            for (final i in file.steps.indexed.map((e) => e.$1)) ...[
              _stepHeading(file.steps[i], progress.count(i)),
              if (file.steps[i].note case final n?) _note(n),
              ..._line(context, plan, i, progress),
            ]
          else ...[
            if (next != null)
              OpenCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text('Next Stop', style: Txt.caption.semibold.on(look.gold)),
                    _stopTitle(file.steps[next.$1].stops[next.$2], Txt.title2),
                    ..._stopContent(context, plan, next.$1, next.$2, progress),
                  ],
                ),
              )
            else if (total > 0)
              OpenCard(
                child: Row(
                  spacing: 10,
                  children: [
                    const Icon(Icons.verified, color: Colors.green),
                    Text('Plan complete', style: Txt.title3.on(Colors.green)),
                  ],
                ),
              ),
            const DexHeading('Steps'),
            for (final (i, st) in file.steps.indexed)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: _stepCard(context, st, i, progress)),
          ],
          if (plan.planGames.any((g) => store.data.profiles.any((p) => p['game'] == g.raw))) ...[
            const DexHeading('Save Files'),
            for (final game in plan.planGames)
              if (store.data.profiles.any((p) => p['game'] == game.raw))
                Row(
                  spacing: 12,
                  children: [
                    Expanded(child: gameText(game)),
                    SizedBox(
                      width: 220,
                      child: DropBox<String>(
                        isExpanded: true,
                        value: linked(store, plan, game) ?? '',
                        items: [
                          const DropdownMenuItem(value: '', child: Text('None')),
                          for (final p in store.data.profiles)
                            if (p['game'] == game.raw) DropdownMenuItem(value: p['id'], child: Text(profileTitle(p))),
                        ],
                        onChanged: (v) {
                          if (v != null) link(context, store, plan, game, v);
                        },
                      ),
                    ),
                  ],
                ),
          ],
          const SizedBox(height: 14),
          OpenFact(
            'Delete',
            '',
            onTap: () async {
              final nav = Navigator.of(context);
              if (await confirm(context, 'Delete this plan?', ['Delete']) == null) return;
              if (!widget.beside) nav.pop();
              store.plans.removeWhere((p) => p.id == plan.id);
              await store.save();
            },
            child: Icon(Sym.delete, color: Colors.red),
          ),
        ],
      ],
    );
  }

  /// Stops opened or closed by hand; otherwise the next one is open.
  final opened = <(int, int), bool>{};

  /// Steps whose finished stops are unfolded.
  final unfolded = <int>{};

  Widget _note(String text) => Builder(
    builder: (c) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(text, style: Txt.subheadline.on(Look.of(c).secondary)),
    ),
  );

  Widget _stopTitle(PlanStop stop, TextStyle style) => Row(
    spacing: 6,
    children: [
      Flexible(child: Text(placeName(stop.title), style: style)),
      if (stop.unverified) UnverifiedBadge(),
    ],
  );

  Widget _stepHeading(PlanStep step, (int, int) count) => DexHeading(
    step.title,
    trailing: Builder(
      builder: (c) => count.$2 == 0
          ? const SizedBox.shrink()
          : count.$1 == count.$2
          ? const Icon(Icons.check_circle, color: Colors.green)
          : Text('${count.$1} / ${count.$2}', style: Txt.headline.on(Look.of(c).secondary)),
    ),
  );

  Widget _stepCard(BuildContext context, PlanStep step, int i, PlanProgress progress) {
    final (have, total) = progress.count(i);
    final finished = step.stops.indexed.every((e) => progress.isStopDone(i, e.$1));
    final items = [for (final s in step.stops) ...s.items];
    final id = (items.where((v) => !v.isHelper).lastOrNull ?? items.lastOrNull)?.pokemon;
    final look = Look.of(context);
    return OpenCard(
      padding: const EdgeInsets.all(10),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlanScreen(planID: planID, beside: widget.beside, step: i),
        ),
      ),
      child: Row(
        spacing: 12,
        children: [
          SizedBox.square(
            dimension: 58,
            child: id == null ? Icon(Sym.list, color: look.secondary) : SpriteView(id: id, shiny: false, size: 58),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(step.title, style: Txt.title3, maxLines: 2, overflow: TextOverflow.ellipsis),
                OpenBar(
                  total == 0 ? (finished ? 1 : 0) : have / total,
                  color: finished ? Colors.green : null,
                  height: 7,
                ),
                Text(
                  step.stops.length == 1 ? '1 stop' : '${step.stops.length} stops',
                  style: Txt.caption.on(look.secondary),
                ),
              ],
            ),
          ),
          if (total > 0) Text('$have / $total', style: Txt.headline),
          const OpenArrow(),
        ],
      ),
    );
  }

  /// A step's stops along a line, the finished ones folded.
  List<Widget> _line(BuildContext context, RoutePlan plan, int i, PlanProgress progress) {
    final stops = plan.file.steps[i].stops, look = Look.of(context);
    final done = [
      for (var j = 0; j < stops.length; j++)
        if (progress.isStopDone(i, j)) j,
    ];
    final all = done.length == stops.length;
    final foldable = widget.step != null && all ? const <int>[] : done;
    final open = unfolded.contains(i);
    final shown = [
      for (var j = 0; j < stops.length; j++)
        if (open || !foldable.contains(j)) j,
    ];
    final next = widget.step == null
        ? progress.nextStop
        : [
            for (var j = 0; j < stops.length; j++)
              if (!done.contains(j)) (i, j),
          ].firstOrNull;
    return [
      if (foldable.isNotEmpty)
        _OnLine(
          color: Colors.green,
          first: true,
          last: shown.isEmpty,
          child: Tap(
            onTap: () => setState(() => open ? unfolded.remove(i) : unfolded.add(i)),
            child: SizedBox(
              height: 32,
              child: Row(
                children: [
                  Expanded(child: Text('${foldable.length} Completed', style: Txt.headline.on(look.secondary))),
                  OpenArrow(open: open),
                ],
              ),
            ),
          ),
        ),
      for (final j in shown)
        _OnLine(
          color: done.contains(j)
              ? Colors.green
              : (i, j) == next
              ? look.gold
              : const Color(0xff737373),
          first: foldable.isEmpty && j == shown.first,
          last: j == shown.last,
          child: _stopRow(context, plan, i, j, progress, (i, j) == next),
        ),
    ];
  }

  Widget _stopRow(BuildContext context, RoutePlan plan, int i, int j, PlanProgress progress, bool isNext) {
    final stop = plan.file.steps[i].stops[j], look = Look.of(context);
    final open = opened[(i, j)] ?? isNext;
    final count = stop.items.length + stop.tasks.length;
    final have =
        stop.items.indexed.where((e) => progress.isItemDone(e.$2, i, j, e.$1)).length +
        [
          for (var k = 0; k < stop.tasks.length; k++)
            if (plan.checked.contains(RoutePlan.taskKey(i, j, k))) k,
        ].length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tap(
          onTap: () => setState(() => opened[(i, j)] = !open),
          child: Opacity(
            opacity: have == count && !open ? .55 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 32),
                  child: Row(
                    spacing: 6,
                    children: [
                      Expanded(child: _stopTitle(stop, open ? Txt.title2 : Txt.headline)),
                      if (isNext) Text('Next', style: Txt.caption.semibold.on(look.gold)),
                      if (count > 0) Text('$have / $count', style: Txt.subheadline.on(look.secondary)),
                    ],
                  ),
                ),
                if (!open && stop.items.isNotEmpty)
                  Wrap(
                    children: [
                      for (final (k, item) in stop.items.indexed)
                        SpriteView(
                          id: item.pokemon,
                          shiny: false,
                          dimmed: !progress.isItemDone(item, i, j, k),
                          size: 46,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (open) ..._stopContent(context, plan, i, j, progress),
      ],
    );
  }

  /// A stop's note, sources, Pokémon and tasks.
  List<Widget> _stopContent(BuildContext context, RoutePlan plan, int step, int j, PlanProgress progress) {
    final stop = plan.file.steps[step].stops[j], look = Look.of(context);
    return [
      if (stop.note != null) Text(stop.note!, style: Txt.subheadline.on(look.secondary)),
      if (stop.sources.isNotEmpty)
        Wrap(
          spacing: 12,
          children: [
            for (final s in stop.sources)
              InkWell(
                onTap: () {
                  final uri = Uri.tryParse(s.url);
                  if (uri != null) launchUrl(uri);
                },
                child: Text(s.label, style: Txt.caption.semibold.on(look.gold)),
              ),
          ],
        ),
      for (var k = 0; k < stop.items.length; k++)
        _itemRow(
          context,
          plan,
          stop.items[k],
          step,
          j,
          k,
          progress.isItemDone(stop.items[k], step, j, k),
          TextStyle(color: look.secondary),
        ),
      for (var k = 0; k < stop.tasks.length; k++)
        CheckRow(
          done: plan.checked.contains(RoutePlan.taskKey(step, j, k)),
          onToggle: () {
            plan.toggle(RoutePlan.taskKey(step, j, k));
            AppScope.of(context).save();
          },
          child: Text(stop.tasks[k], style: Txt.headline),
        ),
    ];
  }

  Widget _itemRow(
    BuildContext context,
    RoutePlan plan,
    PlanItem item,
    int step,
    int stop,
    int index,
    bool done,
    TextStyle secondary,
  ) {
    final gameLabel = switch (item.target) {
      PlanGameTarget() => null,
      GameTarget(:final game) => game.displayName,
      UnknownTarget() => 'Other game',
    };
    final game = item.target is GameTarget ? (item.target as GameTarget).game : plan.file.gameValue;
    final pending = evolving(AppScope.of(context), plan, item.pokemon);
    final action = item.action;
    final details = [
      if (item.isHelper)
        'Helper'
      else if (action != null && action.isNotEmpty)
        action[0].toUpperCase() + action.substring(1),
      ?gameLabel,
      ?item.note,
    ];
    return Padding(
      padding: EdgeInsets.zero,
      child: CheckRow(
        done: done,
        open: () {
          final store = AppScope.of(context);
          final pid = game == null ? null : linked(store, plan, game);
          final profile = store.data.profiles
              .where((p) => p['id'] == pid && Progress(p, store.records).total.contains(dex(item.pokemon)))
              .firstOrNull;
          if (widget.beside) {
            shownPlace.value = (id: item.pokemon, profile: profile?['id']);
            return;
          }
          openPage<void>(
            context,
            Boxes(
              profile: profile,
              focus: item.pokemon,
              page: (_, v) => OpenPage(
                title: profile == null ? 'Collection' : profileTitle(profile),
                types: typesOf(item.pokemon),
                children: [const SizedBox(height: 12), ...v.items],
              ),
            ),
          );
        },
        onToggle: () => _toggleItem(context, plan, item, step, stop, index, done),
        child: Row(
          children: [
            SpriteView(id: item.pokemon, shiny: false, dimmed: !done && pending == null, size: 52),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(Pokedex.shared.name(item.pokemon), style: Txt.headline)),
                      if (item.unverified == true) Padding(padding: EdgeInsets.only(left: 6), child: UnverifiedBadge()),
                    ],
                  ),
                  if (!done && !item.isHelper && earlier(item.pokemon).isNotEmpty)
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.orange),
                      icon: Icon(Sym.swap),
                      label: Text(pending == null ? 'Caught an earlier stage?' : 'Evolve ${pending.pokemonName}'),
                      onPressed: () => pending == null
                          ? earlierCatch(context, plan, item, game)
                          : _toggleItem(context, plan, item, step, stop, index, done),
                    ),
                  if (!done &&
                      game != null &&
                      item.target is! UnknownTarget &&
                      !['evolve', 'breed', 'trade', 'transfer'].contains(action?.toLowerCase()))
                    PlanHints(
                      game,
                      item.pokemon,
                      plan.file.steps[step].stops[stop].title,
                      key: ValueKey((game, item.pokemon, step, stop)),
                    ),
                  if (details.isNotEmpty) Text(details.join(' · '), style: secondary.copyWith(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleItem(
    BuildContext context,
    RoutePlan plan,
    PlanItem item,
    int step,
    int stop,
    int index,
    bool done,
  ) async {
    final store = AppScope.of(context);
    final pending = evolving(store, plan, item.pokemon);
    if (!done && !item.isHelper && pending != null) {
      await evolveCatch(
        context,
        item.pokemon,
        store.records.where((r) => !r.isShiny && r.targetID == item.pokemon).toList(),
      );

      return;
    }
    if (item.isHelper) {
      plan.toggle(RoutePlan.helperKey(step, stop, index));
      await store.save();
    } else if (done) {
      final ok = await confirm(context, 'Remove ${Pokedex.shared.name(item.pokemon)} from your Normal collection?', [
        'Remove from Collection',
      ]);
      if (ok != null) {
        // Removes the newest Normal record listed as this Pokémon.
        final mine = store.records.where((r) => !r.isShiny && r.currentPokemonID == item.pokemon).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
        if (mine.isNotEmpty) await store.delete(mine.last);
      }
    } else {
      switch (item.target) {
        case PlanGameTarget():
          _record(context, plan, item.pokemon, plan.file.gameValue ?? Game.scarlet);
        case GameTarget(:final game):
          _record(context, plan, item.pokemon, game);
        case UnknownTarget():
          final game = await _chooseGame(context, plan.file, item.pokemon);
          if (game != null && context.mounted) _record(context, plan, item.pokemon, game);
      }
    }
  }

  Future<void> link(BuildContext c, AppStore store, RoutePlan plan, Game game, String id) async {
    final ids = Set<String>.from(plan.profileIDs ?? []);
    ids.remove(linked(store, plan, game));
    if (id != '') ids.add(id);
    plan.profileIDs = ids.toList()..sort();
    final targets = {
      for (final step in plan.file.steps)
        for (final stop in step.stops)
          for (final item in stop.items)
            if (!item.isHelper) item.pokemon,
    };
    final list = store.records
        .where(
          (r) =>
              !r.isShiny &&
              r.game == game &&
              r.extra['profileID'] == null &&
              (targets.contains(r.currentPokemonID) || plan.checked.any((key) => key.endsWith('.${r.id}'))),
        )
        .toList();
    if (id != '' &&
        list.isNotEmpty &&
        await confirm(c, 'Add ${list.length} earlier catches from this plan?', ['Add']) != null) {
      for (final r in list) {
        r.extra['profileID'] = id;
      }
    }
    await store.save();
  }

  List<int> earlier(int id) {
    final list = <int>[];
    int? n = Pokedex.shared.entry(id)?.from;
    while (n != null && !list.contains(n)) {
      list.insert(0, n);
      n = Pokedex.shared.entry(n)?.from;
    }
    return list;
  }

  CaughtRecord? evolving(AppStore s, RoutePlan p, int id) =>
      s.records.where((r) => !r.isShiny && r.targetID == id).firstOrNull;
  Future<void> earlierCatch(BuildContext c, RoutePlan p, PlanItem item, Game? g) async {
    final id = await showDialog<int>(
      context: c,
      builder: (ctx) => SimpleDialog(
        title: Text('Which stage?'),
        children: [
          for (final n in earlier(item.pokemon))
            ListTile(title: Text(Pokedex.shared.name(n)), onTap: () => Navigator.pop(ctx, n)),
        ],
      ),
    );
    if (id == null || !c.mounted) return;
    if (g == null || item.target is UnknownTarget) g = await _chooseGame(c, p.file, id);
    if (g != null && c.mounted) _record(c, p, id, g, target: item.pokemon);
  }

  void _record(BuildContext c, RoutePlan plan, int id, Game game, {int? target}) {
    final store = AppScope.of(c);
    final r = CaughtRecord(
      pokemonID: id,
      isShiny: false,
      gameRaw: game.raw,
      needsEvolution: target != null,
      extra: {'evolvesTo': ?target, 'profileID': ?linked(store, plan, game)},
    );
    if (target != null) plan.checked.add('e$target.${r.id}');
    addRecord(c, r);
  }

  /// "Where did you catch X?": the plan's games, or Other Game… with the full picker.
  Future<Game?> _chooseGame(BuildContext context, PlanFile file, int id) async {
    final choice = await showDialog<Object>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Where did you catch ${Pokedex.shared.name(id)}?'),
        children: [
          for (final g in file.gameChoices)
            SimpleDialogOption(onPressed: () => Navigator.of(context).pop(g), child: gameText(g)),
          SimpleDialogOption(onPressed: () => Navigator.of(context).pop('other'), child: Text('Other Game…')),
          SimpleDialogOption(onPressed: () => Navigator.of(context).pop(), child: Text('Cancel')),
        ],
      ),
    );
    if (choice is Game) return choice;
    if (choice != 'other' || !context.mounted) return null;
    var game = file.gameValue ?? Game.scarlet;
    return showDialog<Game>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(Pokedex.shared.name(id)),
          content: SizedBox(
            width: 420,
            child: GamePicker(game: game, onChanged: (g) => setState(() => game = g)),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Cancel')),
            TextButton(onPressed: () => Navigator.of(context).pop(game), child: Text('Add')),
          ],
        ),
      ),
    );
  }
}

/// A row with a checkbox on the right.
class CheckRow extends StatelessWidget {
  final VoidCallback? open;
  CheckRow({super.key, this.open, required this.done, required this.onToggle, required this.child});

  final bool done;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Tap(
          onTap: open ?? onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Opacity(opacity: done ? 0.55 : 1, child: child),
          ),
        ),
      ),
      Semantics(
        checked: done,
        child: IconButton(
          onPressed: onToggle,
          icon: Icon(
            done ? Icons.check_circle : Sym.circle,
            size: 26,
            color: done ? Colors.green : Look.of(context).secondary,
          ),
        ),
      ),
    ],
  );
}

/// A stop on the line of its route.
class _OnLine extends StatelessWidget {
  const _OnLine({required this.color, required this.first, required this.last, required this.child});
  final Color color;
  final bool first, last;
  final Widget child;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _LinePainter(color, first, last, Look.of(context).primary.withValues(alpha: .18)),
    child: Padding(padding: const EdgeInsets.only(left: 30, bottom: 14), child: child),
  );
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.color, this.first, this.last, this.line);
  final Color color, line;
  final bool first, last;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Paint()
      ..color = line
      ..strokeWidth = 4;
    if (!first) canvas.drawLine(const Offset(9, 0), const Offset(9, 16), path);
    if (!last) canvas.drawLine(const Offset(9, 16), Offset(9, size.height), path);
    canvas.drawCircle(const Offset(9, 16), 8, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.color != color || old.first != first || old.last != last || old.line != line;
}

class UnverifiedBadge extends StatelessWidget {
  UnverifiedBadge({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Unverified',
    child: Icon(Sym.warning, color: Colors.orange, size: 16),
  );
}

/// A plan in the Hunts list.
class PlanRow extends StatelessWidget {
  PlanRow({super.key, required this.plan, required this.caught, this.onTap});

  final RoutePlan plan;
  final Set<int> caught;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final file = plan.file;
    final progress = PlanProgress(file: file, checked: plan.checked, caught: caught);
    final (have, total) = progress.count();
    final next = progress.nextStop, look = Look.of(context);
    return Marked(
      'plan${plan.id}',
      child: Tap(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        Icon(Sym.place, size: 17),
                        Expanded(
                          child: Text(file.title, style: Txt.headline, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        Text('$have / $total', style: Txt.headline),
                      ],
                    ),
                    OpenBar(total == 0 ? 0 : have / total, color: systemGreen, height: 6),
                    if (next != null)
                      Text(
                        'Next: ${file.steps[next.$1].stops[next.$2].title}',
                        style: Txt.subheadline.on(look.secondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              const OpenArrow(),
            ],
          ),
        ),
      ),
    );
  }
}

// MARK: - Plan request

class PlanRequestScreen extends StatefulWidget {
  PlanRequestScreen({super.key});

  @override
  State<PlanRequestScreen> createState() => _PlanRequestScreenState();
}

class _PlanRequestScreenState extends State<PlanRequestScreen> {
  Game game = Game.scarlet;
  Set<int> generations = {};
  bool includeForms = false;
  Set<Game> allowed = {};
  bool copied = false;
  bool _loaded = false;

  PlanRequest _request(Set<int> caught) => PlanRequest.make(
    game: game,
    generations: generations,
    includeForms: includeForms,
    caught: caught,
    allowed: [
      for (final g in Game.values)
        if (allowed.contains(g) && g != game) g,
    ],
  );

  String get _allowedSummary {
    final names = [
      for (final g in Game.values)
        if (allowed.contains(g) && g != game) g.displayName,
    ];
    return names.isEmpty ? 'None' : names.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    if (!_loaded) {
      _loaded = true;
      game = store.lastGame;
      generations = {for (var g = 1; g <= game.generation; g++) g};
      allowed = counterparts(game).toSet();
    }
    final request = _request(normalCaught(store.records));
    final disabled = generations.isEmpty;

    return AppPage(
      appBar: PageBar(
        title: Text('Plan Request'),
        automaticallyImplyLeading: false,
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Done'))],
      ),
      body: ListView(
        children: [
          GamePicker(
            game: game,
            onChanged: (g) => setState(() {
              game = g;
              allowed = counterparts(g).toSet();
              copied = false;
            }),
          ),
          FormRow(
            title: Text('Also Allowed'),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _allowedSummary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
                Icon(Sym.forward),
              ],
            ),
            onTap: () async {
              final result = await Navigator.of(context).push<Set<Game>>(
                MaterialPageRoute(
                  builder: (_) => AllowedGamesScreen(main: game, allowed: {...allowed}),
                ),
              );
              if (result != null) {
                setState(() {
                  allowed = result;
                  copied = false;
                });
              }
            },
          ),
          SectionHeader('Generations'),
          for (var gen = 1; gen <= 9; gen++)
            SwitchRow(
              title: 'Generation $gen',
              value: generations.contains(gen),
              onChanged: (v) => setState(() {
                generations = {...generations};
                v ? generations.add(gen) : generations.remove(gen);
                copied = false;
              }),
            ),
          SwitchRow(title: 'Include Forms', value: includeForms, onChanged: (v) => setState(() => includeForms = v)),
          Divider(),
          ValueRow(title: 'Missing', value: '${request.missing.length}'),
          ValueRow(title: 'Owned', value: '${request.owned.length}'),
          Divider(),
          ListTile(
            enabled: !disabled,
            leading: Icon(sharesFiles ? Sym.share : Sym.save),
            title: Text(sharesFiles ? 'Share Request' : 'Save Request'),
            onTap: () => exportTextFile(
              'Plan Request - ${game.displayName} ${request.scope}.json',
              request.encode(),
              mimeType: 'application/json',
              extension: 'json',
            ),
          ),
          ListTile(
            enabled: !disabled,
            leading: Icon(copied ? Sym.check : Sym.copy),
            title: Text(copied ? 'Copied' : 'Copy Request'),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: request.encode()));
              setState(() => copied = true);
            },
          ),
        ],
      ),
    );
  }
}

/// Other games a plan may use, grouped by generation. Pops the chosen set.
class AllowedGamesScreen extends StatefulWidget {
  AllowedGamesScreen({super.key, required this.main, required this.allowed});

  final Game main;
  final Set<Game> allowed;

  @override
  State<AllowedGamesScreen> createState() => _AllowedGamesScreenState();
}

class _AllowedGamesScreenState extends State<AllowedGamesScreen> {
  late final Set<Game> allowed = widget.allowed;

  @override
  Widget build(BuildContext context) => PopScope<Set<Game>>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) Navigator.of(context).pop(allowed);
    },
    child: AppPage(
      appBar: PageBar(title: Text('Also Allowed')),
      body: ListView(
        children: [
          for (final (gen, games) in Game.byGeneration) ...[
            SectionHeader('Generation $gen'),
            for (final g in games)
              if (g != widget.main)
                ListTile(
                  title: gameText(g),
                  trailing: allowed.contains(g) ? Icon(Sym.check, color: Theme.of(context).colorScheme.primary) : null,
                  onTap: () => setState(() => allowed.contains(g) ? allowed.remove(g) : allowed.add(g)),
                ),
          ],
        ],
      ),
    ),
  );
}

// MARK: - Paste

/// Paste a plan copied from a chat. Pops the imported plan file.
class PlanPasteScreen extends StatefulWidget {
  PlanPasteScreen({super.key});

  @override
  State<PlanPasteScreen> createState() => _PlanPasteScreenState();
}

class _PlanPasteScreenState extends State<PlanPasteScreen> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _load() {
    try {
      final file = PlanImport.load(_text.text);
      Navigator.of(context).pop(file);
    } on PlanImportException catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    appBar: PageBar(
      title: Text('Paste Plan'),
      automaticallyImplyLeading: false,
      leadingWidth: 90,
      leading: TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Cancel')),
      actions: [
        ListenableBuilder(
          listenable: _text,
          builder: (context, _) => TextButton(onPressed: _text.text.isEmpty ? null : _load, child: Text('Import')),
        ),
      ],
    ),
    body: ListView(
      padding: EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            icon: Icon(Sym.paste),
            label: Text('Paste'),
            onPressed: () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              if (data?.text == null) return;
              _text.text = data!.text!;
              _load();
            },
          ),
        ),
        SectionHeader('Plan JSON'),
        TextField(
          controller: _text,
          minLines: 10,
          maxLines: 24,
          style: TextStyle(fontFamily: 'Consolas', fontSize: 12),
          decoration: InputDecoration(border: OutlineInputBorder()),
        ),
        if (_error != null)
          Padding(
            padding: EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Icon(Sym.warning, color: Colors.orange),
                SizedBox(width: 8),
                Expanded(
                  child: Text(_error!, style: TextStyle(color: Colors.orange)),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

String? linked(AppStore store, RoutePlan plan, Game g) => store.data.profiles
    .where((p) => p['game'] == g.raw && plan.profileIDs?.contains(p['id']) == true)
    .firstOrNull?['id'];
