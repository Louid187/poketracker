import 'dart:async';

import '../../models/catalog.dart';
import '../features.dart' show Boxes, openPage, evolveCatch, gameText, PlanHints, addRecord, choice;

// Port of apple/PokeTracker/Features/Plans/PlanView.swift: plan checklist, plan request, paste.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/app_store.dart';
import '../../models/caught_record.dart';
import '../../models/game.dart';
import '../../models/pokedex.dart';
import '../../models/route_plan.dart';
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
  const PlanScreen({super.key, required this.planID});

  final String planID;
  @override
  State<PlanScreen> createState() => _PlanState();
}

class PlanTicks {
  Set<String>? settled;
  final due = <String, DateTime>{};
  void update(Set<String> done, DateTime now) {
    settled ??= {...done};
    settled!.retainAll(done);
    due.removeWhere((k, v) => !done.contains(k));
    for (final k in done.difference(settled!)) {
      final time = due.putIfAbsent(k, () => now.add(const Duration(seconds: 10)));
      if (!time.isAfter(now)) {
        settled!.add(k);
        due.remove(k);
      }
    }
  }
}

class _PlanState extends State<PlanScreen> {
  String get planID => widget.planID;
  final ticks = PlanTicks();
  Timer? timer;
  final undo = <int, VoidCallback>{};
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final plan = store.plans.where((p) => p.id == planID).firstOrNull;
    if (plan == null) return const Scaffold();
    final file = plan.file;
    final progress = PlanProgress(file: file, checked: plan.checked, caught: normalCaught(store.records));
    final secondary = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);

    final done = <String>{};
    for (final (i, step) in file.steps.indexed) {
      for (final (j, stop) in step.stops.indexed) {
        for (final (k, item) in stop.items.indexed) {
          if (progress.isItemDone(item, i, j, k)) done.add('$i.$j.i$k');
        }
        for (final k in stop.tasks.asMap().keys) {
          final key = RoutePlan.taskKey(i, j, k);
          if (plan.checked.contains(key)) done.add(key);
        }
      }
    }
    final now = DateTime.now();
    ticks.update(done, now);
    timer?.cancel();
    if (ticks.due.isNotEmpty) {
      final next = ticks.due.values.reduce((a, b) => a.isBefore(b) ? a : b);
      timer = Timer(next.difference(now), () {
        if (mounted) setState(() {});
      });
    }
    List<Widget> section(bool completed) {
      final rows = <Widget>[];
      for (final (i, step) in file.steps.indexed) {
        final hasRows = step.stops.any((s) => s.items.isNotEmpty || s.tasks.isNotEmpty);
        final children = [
          for (final (j, stop) in step.stops.indexed)
            ..._stopRows(context, plan, stop, i, j, progress, secondary, completed),
        ];
        if (children.isEmpty && (completed || step.stops.isNotEmpty)) continue;
        if (!completed &&
            hasRows &&
            step.stops.asMap().entries.every((entry) {
              final stop = entry.value, j = entry.key;
              return stop.items.asMap().keys.every((k) => ticks.settled!.contains('$i.$j.i$k')) &&
                  stop.tasks.asMap().keys.every((k) => ticks.settled!.contains(RoutePlan.taskKey(i, j, k)));
            })) {
          continue;
        }
        rows.addAll([
          _stepHeader(context, step, progress.count(i)),
          if (step.note != null) Padding(padding: const EdgeInsets.all(12), child: Text(step.note!)),
          ...children,
        ]);
      }
      return rows;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(file.title),
        centerTitle: true,
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_horiz),
            onSelected: (v) async {
              if (v == 'export') {
                final name = file.title.replaceAll('/', '-').replaceAll('\\', '-');
                await exportTextFile(
                  '$name.md',
                  PlanMarkdown.make(file, progress),
                  mimeType: 'text/markdown',
                  extension: 'md',
                );
              } else if (v == 'delete' && context.mounted) {
                final ok = await confirm(context, 'Delete this plan?', ['Delete Plan']);
                if (ok == null || !context.mounted) return;
                Navigator.of(context).pop();
                store.plans.removeWhere((p) => p.id == plan.id);
                await store.save();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'export',
                child: ListTile(leading: Icon(Icons.description_outlined), title: Text('Export for Obsidian')),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.delete_outline, color: Colors.red),
                  title: Text('Delete Plan', style: TextStyle(color: Colors.red)),
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _header(context, file, progress, secondary),
          for (final game in plan.planGames)
            if (store.data.profiles.any((p) => p['game'] == game.raw))
              choice('Profile · ${game.displayName}', linked(store, plan, game) ?? '', {
                '': 'None',
                for (final p in store.data.profiles)
                  if (p['game'] == game.raw) p['id']: p['name'],
              }, (v) => link(context, store, plan, game, v)),
          ...section(false),
          if (ticks.settled!.isNotEmpty)
            ExpansionTile(title: Text('Completed (${ticks.settled!.length})'), children: section(true)),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, PlanFile file, PlanProgress progress, TextStyle secondary) {
    final (have, total) = progress.count();
    final next = progress.nextStop;
    final tint = Theme.of(context).colorScheme.primary;
    final choices = file.gameChoices;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              file.gameValue == null ? Text(file.game) : gameText(file.gameValue!),
              if (file.scope != null) Text(' · ${file.scope}', style: secondary),
              if (choices.length > 1)
                Flexible(
                  child: Text(
                    ' + ${choices.skip(1).map((g) => g.displayName).join(', ')}',
                    style: secondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const Spacer(),
              Text(
                '$have / $total',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: total == 0 ? 0 : have / total, color: Colors.green),
          if (file.note != null) ...[const SizedBox(height: 8), Text(file.note!)],
          const SizedBox(height: 8),
          if (next != null)
            Row(
              children: [
                Icon(Icons.arrow_circle_right_outlined, color: tint, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Next: ${file.steps[next.$1].stops[next.$2].title}',
                    style: TextStyle(color: tint, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            )
          else if (total > 0)
            const Row(
              children: [
                Icon(Icons.verified, color: Colors.green, size: 18),
                SizedBox(width: 6),
                Text(
                  'Plan complete',
                  style: TextStyle(color: Colors.green, fontWeight: FontWeight.w600),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _stepHeader(BuildContext context, PlanStep step, (int, int) count) {
    final (have, total) = count;
    final style = Theme.of(context).textTheme.labelLarge
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Expanded(child: Text(step.title.toUpperCase(), style: style)),
          if (total > 0) Text('$have / $total', style: style),
        ],
      ),
    );
  }

  List<Widget> _stopRows(
    BuildContext context,
    RoutePlan plan,
    PlanStop stop,
    int step,
    int j,
    PlanProgress progress,
    TextStyle secondary,
    bool completed,
  ) {
    final done = progress.isStopDone(step, j);
    bool show(String key) => ticks.settled!.contains(key) == completed;
    if (!stop.items.asMap().keys.any((k) => show('$step.$j.i$k')) &&
        !stop.tasks.asMap().keys.any((k) => show(RoutePlan.taskKey(step, j, k))) &&
        (completed || stop.items.isNotEmpty || stop.tasks.isNotEmpty)) {
      return [];
    }
    return [
      ListTile(
        leading: Icon(done ? Icons.check_circle : Icons.circle_outlined, color: done ? Colors.green : secondary.color),
        title: Row(
          children: [
            Flexible(
              child: Text(stop.title, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            if (stop.unverified) const Padding(padding: EdgeInsets.only(left: 6), child: UnverifiedBadge()),
          ],
        ),
        subtitle: stop.note == null && stop.sources.isEmpty
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (stop.note != null) Text(stop.note!),
                  if (stop.sources.isNotEmpty)
                    Wrap(
                      spacing: 10,
                      children: [
                        for (final s in stop.sources)
                          InkWell(
                            onTap: () {
                              final uri = Uri.tryParse(s.url);
                              if (uri != null) launchUrl(uri);
                            },
                            child: Text(
                              s.label,
                              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
      ),
      for (var k = 0; k < stop.items.length; k++)
        if (show('$step.$j.i$k'))
          _itemRow(context, plan, stop.items[k], step, j, k, progress.isItemDone(stop.items[k], step, j, k), secondary),
      for (var k = 0; k < stop.tasks.length; k++)
        if (show(RoutePlan.taskKey(step, j, k)))
          CheckRow(
            done: plan.checked.contains(RoutePlan.taskKey(step, j, k)),
            onToggle: () {
              plan.toggle(RoutePlan.taskKey(step, j, k));
              AppScope.of(context).save();
            },
            child: Text(stop.tasks[k]),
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
      padding: const EdgeInsets.only(left: 24),
      child: CheckRow(
        done: done,
        open: () {
          final store = AppScope.of(context);
          final pid = game == null ? null : linked(store, plan, game);
          final profile = store.data.profiles
              .where((p) => p['id'] == pid && Progress(p, store.records).total.contains(dex(item.pokemon)))
              .firstOrNull;
          openPage(
            context,
            Scaffold(
              appBar: AppBar(title: Text(profile?['name'] ?? 'Collection')),
              body: Boxes(profile: profile, focus: item.pokemon),
            ),
          );
        },
        onToggle: () => _toggleItem(context, plan, item, step, stop, index, done),
        child: Row(
          children: [
            SpriteView(id: item.pokemon, dimmed: !done && pending == null, size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(Pokedex.shared.name(item.pokemon))),
                      if (item.unverified == true)
                        const Padding(padding: EdgeInsets.only(left: 6), child: UnverifiedBadge()),
                    ],
                  ),
                  if (!done && !item.isHelper && earlier(item.pokemon).isNotEmpty)
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.orange),
                      icon: const Icon(Icons.sync_alt),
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
      final action = await evolveCatch(
        context,
        item.pokemon,
        store.records.where((r) => !r.isShiny && r.targetID == item.pokemon).toList(),
      );
      if (action != null) undo[item.pokemon] = action;
      return;
    }
    if (item.isHelper) {
      plan.toggle(RoutePlan.helperKey(step, stop, index));
      await store.save();
    } else if (done) {
      if (ticks.due.containsKey('$step.$stop.i$index')) {
        final revert = undo.remove(item.pokemon);
        if (revert != null) {
          revert();
          return;
        }
        // A tick from another device has no local undo action. Confirm before removing it.
      }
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

  String? linked(AppStore store, RoutePlan plan, Game g) => store.data.profiles
      .where((p) => p['game'] == g.raw && plan.profileIDs?.contains(p['id']) == true)
      .firstOrNull?['id'];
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
        title: const Text('Which stage?'),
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
    undo[id] = () {
      if (store.records.contains(r)) store.delete(r);
    };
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
          SimpleDialogOption(onPressed: () => Navigator.of(context).pop('other'), child: const Text('Other Game…')),
          SimpleDialogOption(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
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
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.of(context).pop(game), child: const Text('Add')),
          ],
        ),
      ),
    );
  }
}

/// A row with a checkbox on the right.
class CheckRow extends StatelessWidget {
  final VoidCallback? open;
  const CheckRow({super.key, this.open, required this.done, required this.onToggle, required this.child});

  final bool done;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Opacity(opacity: done ? 0.55 : 1, child: child),
    trailing: IconButton(
      onPressed: onToggle,
      icon: Icon(
        done ? Icons.check_box : Icons.check_box_outline_blank,
        color: done ? Colors.green : Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
    onTap: open ?? onToggle,
  );
}

class UnverifiedBadge extends StatelessWidget {
  const UnverifiedBadge({super.key});

  @override
  Widget build(BuildContext context) => const Tooltip(
    message: 'Unverified',
    child: Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 16),
  );
}

/// A plan in the Hunts list.
class PlanRow extends StatelessWidget {
  const PlanRow({super.key, required this.plan, required this.caught, this.onTap});

  final RoutePlan plan;
  final Set<int> caught;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final file = plan.file;
    final progress = PlanProgress(file: file, checked: plan.checked, caught: caught);
    final (have, total) = progress.count();
    final next = progress.nextStop;
    return ListTile(
      onTap: onTap,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.map_outlined, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  file.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '$have / $total',
                style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: total == 0 ? 0 : have / total, color: Colors.green),
          if (next != null) ...[
            const SizedBox(height: 4),
            Text(
              'Next: ${file.steps[next.$1].stops[next.$2].title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}

// MARK: - Plan request

class PlanRequestScreen extends StatefulWidget {
  const PlanRequestScreen({super.key});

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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan Request'),
        centerTitle: true,
        automaticallyImplyLeading: false,
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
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
            title: const Text('Also Allowed'),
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
                const Icon(Icons.chevron_right),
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
          const SectionHeader('Generations'),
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
          const Divider(),
          ValueRow(title: 'Missing', value: '${request.missing.length}'),
          ValueRow(title: 'Owned', value: '${request.owned.length}'),
          const Divider(),
          ListTile(
            enabled: !disabled,
            leading: Icon(sharesFiles ? Icons.ios_share : Icons.save_alt),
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
            leading: Icon(copied ? Icons.check : Icons.copy),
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
  const AllowedGamesScreen({super.key, required this.main, required this.allowed});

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
    child: Scaffold(
      appBar: AppBar(title: const Text('Also Allowed'), centerTitle: true),
      body: ListView(
        children: [
          for (final (gen, games) in Game.byGeneration) ...[
            SectionHeader('Generation $gen'),
            for (final g in games)
              if (g != widget.main)
                ListTile(
                  title: gameText(g),
                  trailing: allowed.contains(g)
                      ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                      : null,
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
  const PlanPasteScreen({super.key});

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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Paste Plan'),
      centerTitle: true,
      automaticallyImplyLeading: false,
      leadingWidth: 90,
      leading: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      actions: [
        ListenableBuilder(
          listenable: _text,
          builder: (context, _) =>
              TextButton(onPressed: _text.text.isEmpty ? null : _load, child: const Text('Import')),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            icon: const Icon(Icons.content_paste),
            label: const Text('Paste'),
            onPressed: () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              if (data?.text == null) return;
              _text.text = data!.text!;
              _load();
            },
          ),
        ),
        const SectionHeader('Plan JSON'),
        TextField(
          controller: _text,
          minLines: 10,
          maxLines: 24,
          style: const TextStyle(fontFamily: 'Consolas', fontSize: 12),
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_error!, style: const TextStyle(color: Colors.orange)),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
