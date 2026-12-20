// Port of apple/PokeTracker/Features/Plans/PlanView.swift: plan checklist, plan request, paste.
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/app_store.dart';
import '../../models/caught_record.dart';
import '../../models/game.dart';
import '../../models/pokedex.dart';
import '../../models/route_plan.dart';
import '../form_widgets.dart';
import '../pokemon_records_screen.dart';
import '../scope.dart';
import '../sprite_view.dart';

Set<int> normalCaught(List<CaughtRecord> records) =>
    {for (final r in records) if (!r.isShiny) r.currentPokemonID};

/// One route plan: steps, stops, and a checkbox per Pokémon and task. Ticking a Dex Pokémon adds
/// it to the Normal collection; ticks follow the collection, so Pokémon caught elsewhere are ticked too.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key, required this.planID});

  final String planID;

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final plan = store.plans.where((p) => p.id == planID).firstOrNull;
    if (plan == null) return const Scaffold();
    final file = plan.file;
    final progress = PlanProgress(file: file, checked: plan.checked, caught: normalCaught(store.records));
    final secondary = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);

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
                final loc = await getSaveLocation(
                  suggestedName: '$name.md',
                  acceptedTypeGroups: const [XTypeGroup(label: 'Markdown', extensions: ['md'])],
                );
                if (loc == null) return;
                await XFile.fromData(
                  Uint8List.fromList(utf8.encode(PlanMarkdown.make(file, progress))),
                  mimeType: 'text/markdown',
                ).saveTo(loc.path);
              } else if (v == 'delete' && context.mounted) {
                final ok = await confirm(context, 'Delete this plan?', ['Delete Plan']);
                if (ok == null || !context.mounted) return;
                Navigator.of(context).pop();
                store.plans.removeWhere((p) => p.id == plan.id);
                await store.save();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'export', child: ListTile(leading: Icon(Icons.description_outlined), title: Text('Export for Obsidian'))),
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
          for (var i = 0; i < file.steps.length; i++) ...[
            _stepHeader(context, file.steps[i], progress.count(i)),
            if (file.steps[i].note != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(file.steps[i].note!),
              ),
            for (var j = 0; j < file.steps[i].stops.length; j++)
              ..._stopRows(context, plan, file.steps[i].stops[j], i, j, progress, secondary),
          ],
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
              Text(file.gameValue?.displayName ?? file.game, style: Theme.of(context).textTheme.titleMedium),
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
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, fontFeatures: [FontFeature.tabularFigures()]),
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
                Text('Plan complete', style: TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _stepHeader(BuildContext context, PlanStep step, (int, int) count) {
    final (have, total) = count;
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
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
  ) {
    final done = progress.isStopDone(step, j);
    return [
      ListTile(
        leading: Icon(done ? Icons.check_circle : Icons.circle_outlined, color: done ? Colors.green : secondary.color),
        title: Row(
          children: [
            Flexible(child: Text(stop.title, style: const TextStyle(fontWeight: FontWeight.w600))),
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
        _itemRow(context, plan, stop.items[k], step, j, k, progress.isItemDone(stop.items[k], step, j, k), secondary),
      for (var k = 0; k < stop.tasks.length; k++)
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
    final action = item.action;
    final details = [
      if (item.isHelper) 'Helper' else if (action != null && action.isNotEmpty) action[0].toUpperCase() + action.substring(1),
      ?gameLabel,
      ?item.note,
    ];
    return Padding(
      padding: const EdgeInsets.only(left: 24),
      child: CheckRow(
        done: done,
        onToggle: () => _toggleItem(context, plan, item, step, stop, index, done),
        child: Row(
          children: [
            SpriteView(id: item.pokemon, dimmed: !done, size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(Pokedex.shared.name(item.pokemon))),
                      if (item.unverified == true) const Padding(padding: EdgeInsets.only(left: 6), child: UnverifiedBadge()),
                    ],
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
    if (item.isHelper) {
      plan.toggle(RoutePlan.helperKey(step, stop, index));
      await store.save();
    } else if (done) {
      final ok = await confirm(
        context,
        'Remove ${Pokedex.shared.name(item.pokemon)} from your Normal collection?',
        ['Remove from Collection'],
      );
      if (ok != null) {
        // Removes the newest Normal record listed as this Pokémon.
        final mine = store.records.where((r) => !r.isShiny && r.currentPokemonID == item.pokemon).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
        if (mine.isNotEmpty) await store.delete(mine.last);
      }
    } else {
      switch (item.target) {
        case PlanGameTarget():
          _record(store, item.pokemon, plan.file.gameValue ?? Game.scarlet);
        case GameTarget(:final game):
          _record(store, item.pokemon, game);
        case UnknownTarget():
          final game = await _chooseGame(context, plan.file, item.pokemon);
          if (game != null) _record(store, item.pokemon, game);
      }
    }
  }

  void _record(AppStore store, int id, Game game) =>
      store.add(CaughtRecord(pokemonID: id, isShiny: false, gameRaw: game.raw));

  /// "Where did you catch X?": the plan's games, or Other Game… with the full picker.
  Future<Game?> _chooseGame(BuildContext context, PlanFile file, int id) async {
    final choice = await showDialog<Object>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Where did you catch ${Pokedex.shared.name(id)}?'),
        children: [
          for (final g in file.gameChoices)
            SimpleDialogOption(onPressed: () => Navigator.of(context).pop(g), child: Text(g.displayName)),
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
          content: SizedBox(width: 420, child: GamePicker(game: game, onChanged: (g) => setState(() => game = g))),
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
  const CheckRow({super.key, required this.done, required this.onToggle, required this.child});

  final bool done;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListTile(
        title: child,
        trailing: Icon(
          done ? Icons.check_box : Icons.check_box_outline_blank,
          color: done ? Colors.green : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        onTap: onToggle,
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
              Text('$have / $total', style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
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
        allowed: [for (final g in Game.values) if (allowed.contains(g) && g != game) g],
      );

  String get _allowedSummary {
    final names = [for (final g in Game.values) if (allowed.contains(g) && g != game) g.displayName];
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
          ListTile(
            title: const Text('Also Allowed'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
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
              final result = await Navigator.of(context).push<Set<Game>>(MaterialPageRoute(
                builder: (_) => AllowedGamesScreen(main: game, allowed: {...allowed}),
              ));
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
            leading: const Icon(Icons.save_alt),
            title: const Text('Save Request'),
            onTap: () async {
              final loc = await getSaveLocation(
                suggestedName: 'Plan Request - ${game.displayName} ${request.scope}.json',
                acceptedTypeGroups: const [XTypeGroup(label: 'JSON', extensions: ['json'])],
              );
              if (loc == null) return;
              await XFile.fromData(
                Uint8List.fromList(utf8.encode(request.encode())),
                mimeType: 'application/json',
              ).saveTo(loc.path);
            },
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
                      title: Text(g.displayName),
                      trailing: allowed.contains(g) ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary) : null,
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
                    Expanded(child: Text(_error!, style: const TextStyle(color: Colors.orange))),
                  ],
                ),
              ),
          ],
        ),
      );
}
