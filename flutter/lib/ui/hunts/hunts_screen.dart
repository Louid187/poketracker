import '../features.dart';
import '../../models/pokedex.dart';

// Port of apple/PokeTracker/Features/Hunts/HuntsView.swift: Active · Plans · Completed · On Hold.
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/sprite_store.dart';
import '../../models/hunt.dart';
import '../../models/route_plan.dart';
import '../form_widgets.dart';
import '../plans/plan_screen.dart';
import '../pokemon_records_screen.dart';
import '../scope.dart';
import '../settings_screen.dart';
import '../sprite_view.dart';
import 'hunt_counter_screen.dart';
import 'new_hunt_screen.dart';

class HuntsScreen extends StatelessWidget {
  const HuntsScreen({super.key, required this.downloader});

  final SpriteDownloader downloader;

  void _openHunt(BuildContext context, Hunt hunt) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HuntCounterScreen(huntID: hunt.id)));

  void _openPlan(BuildContext context, RoutePlan plan) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PlanScreen(planID: plan.id)));

  Future<void> _newHunt(BuildContext context) async {
    final hunt = await Navigator.of(context)
        .push<Hunt>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const NewHuntScreen()));
    if (hunt != null && context.mounted) _openHunt(context, hunt);
  }

  Future<void> _addPlan(BuildContext context, PlanFile file) async {
    final store = AppScope.of(context);
    final plan = RoutePlan(file: file);
    final links = <String>[];
    for (final game in plan.planGames) {
      final profiles = store.data.profiles.where((p) => p['game'] == game.raw);
      if (profiles.length == 1) links.add(profiles.single['id']);
    }
    if (links.isNotEmpty) plan.profileIDs = links;
    store.plans.add(plan);
    await store.save();
    if (context.mounted) _openPlan(context, plan);
  }

  Future<void> _menu(BuildContext context, String action) async {
    switch (action) {
      case 'presets':
        await openPage(context, presetPage());
      case 'wish':
        await openPage(context, const Wishlist());
      case 'new':
        await _newHunt(context);
      case 'paste':
        final file = await Navigator.of(context)
            .push<PlanFile>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PlanPasteScreen()));
        if (file != null && context.mounted) await _addPlan(context, file);
      case 'import':
        final picked = await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(label: 'Plan', extensions: ['json', 'txt', 'md']),
          ],
        );
        if (picked == null || !context.mounted) return;
        try {
          final file = PlanImport.load(utf8.decode(await picked.readAsBytes(), allowMalformed: true));
          if (context.mounted) await _addPlan(context, file);
        } on PlanImportException catch (e) {
          if (context.mounted) await showMessage(context, "Can't Import", detail: e.toString());
        }
      case 'request':
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const PlanRequestScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final open = store.hunts.where((h) => h.completedAt == null).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final completed = store.hunts.where((h) => h.completedAt != null).toList()
      ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
    final plans = [...store.plans]..sort((a, b) => b.importedAt.compareTo(a.importedAt));
    final active = open.where((h) => !h.isOnHold).toList();
    final onHold = open.where((h) => h.isOnHold).toList();
    final caught = normalCaught(store.records);
    final planDone = {
      for (final p in plans) p.id: PlanProgress(file: p.file, checked: p.checked, caught: caught).isComplete,
    };
    final openPlans = plans.where((p) => !planDone[p.id]!).toList();
    final donePlans = plans.where((p) => planDone[p.id]!).toList();
    final empty = open.isEmpty && completed.isEmpty && plans.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hunts'),
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Settings',
          icon: Badge(
            isLabelVisible: (store.sync['conflicts'] ?? {}).isNotEmpty,
            child: const Icon(Icons.settings_outlined),
          ),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => SettingsScreen(downloader: downloader)),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Done Today',
            onPressed: () => openPage(context, const Activity()),
            icon: const Icon(Icons.today),
          ),
          PopupMenuButton<String>(
            tooltip: 'Add',
            icon: const Icon(Icons.add),
            onSelected: (v) => _menu(context, v),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'presets',
                child: ListTile(leading: Icon(Icons.bookmarks), title: Text('Presets')),
              ),
              PopupMenuItem(
                value: 'new',
                child: ListTile(leading: Icon(Icons.track_changes), title: Text('New Hunt')),
              ),
              PopupMenuItem(
                value: 'wish',
                child: ListTile(leading: Icon(Icons.star_outline), title: Text('Wishlist')),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'paste',
                child: ListTile(leading: Icon(Icons.content_paste), title: Text('Paste Plan')),
              ),
              PopupMenuItem(
                value: 'import',
                child: ListTile(leading: Icon(Icons.file_download_outlined), title: Text('Import Plan File')),
              ),
              PopupMenuItem(
                value: 'request',
                child: ListTile(leading: Icon(Icons.file_upload_outlined), title: Text('Plan Request')),
              ),
            ],
          ),
        ],
      ),
      body: empty && store.data.profiles.isEmpty && store.data.wishes.isEmpty && store.data.cards.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.track_changes, size: 48, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  const SizedBox(height: 8),
                  Text('No Hunts', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: () => _newHunt(context), child: const Text('Start a Hunt')),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (runningEvents(store, open: true).firstOrNull case final Data event)
                  runningRow(context, event, dismiss: true),
                playing(context),
                wishlistCard(context),
                if (active.isNotEmpty) ...[
                  const SectionHeader('Active'),
                  for (final h in active) _holdable(context, h, HuntRow(hunt: h, onTap: () => _openHunt(context, h))),
                ],
                if (openPlans.isNotEmpty) ...[
                  const SectionHeader('Plans'),
                  for (final p in openPlans) PlanRow(plan: p, caught: caught, onTap: () => _openPlan(context, p)),
                ],
                if (completed.isNotEmpty || donePlans.isNotEmpty) ...[
                  const SectionHeader('Completed'),
                  for (final p in donePlans) PlanRow(plan: p, caught: caught, onTap: () => _openPlan(context, p)),
                  for (final h in completed) HuntRow(hunt: h, onTap: () => _openHunt(context, h)),
                ],
                if (onHold.isNotEmpty) ...[
                  const SectionHeader('On Hold'),
                  for (final h in onHold)
                    _holdable(
                      context,
                      h,
                      Opacity(
                        opacity: 0.45,
                        child: HuntRow(hunt: h, onTap: () => _openHunt(context, h)),
                      ),
                    ),
                ],
              ],
            ),
    );
  }

  /// Swipe right (or right-click) to hold or resume, as the iOS leading swipe action.
  Widget _holdable(BuildContext context, Hunt hunt, Widget row) {
    final store = AppScope.of(context);
    void toggle() {
      hunt.setOnHold(!hunt.isOnHold);
      store.save();
    }

    Future<void> menu(Offset position) async {
      final v = await showMenu<String>(
        context: context,
        position: RelativeRect.fromLTRB(position.dx, position.dy, position.dx, 0),
        items: [
          if (canWidget(context)) const PopupMenuItem(value: 'widget', child: Text('Show in Widget')),
          if (!hunt.isOnHold) ...[
            const PopupMenuItem(value: 'count', child: Text('+1')),
            PopupMenuItem(value: 'timer', child: Text(hunt.isTimerRunning ? 'Pause Timer' : 'Start Timer')),
          ],
          PopupMenuItem(
            value: 'hold',
            child: ListTile(
              leading: Icon(hunt.isOnHold ? Icons.play_arrow : Icons.pause),
              title: Text(hunt.isOnHold ? 'Resume' : 'Hold'),
            ),
          ),
        ],
      );
      if (!context.mounted) return;
      if (v == 'widget') store.setLocal('widgetHunt', hunt.id);
      if (v == 'hold') toggle();
      if (v == 'timer') {
        hunt.isTimerRunning ? hunt.pauseTimer() : hunt.startTimer();
        await store.save();
      }
      if (v == 'count' && context.mounted && hunt.isActive && !hunt.isOnHold) {
        store.expire();
        if (hunt.isArea) {
          final id = await showDialog<int>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('Which Pokémon?'),
              children: [
                for (final slot in hunt.slots)
                  ListTile(
                    title: Text(Pokedex.shared.name(slot.pokemonID)),
                    onTap: () => Navigator.pop(ctx, slot.pokemonID),
                  ),
              ],
            ),
          );
          if (id == null || !context.mounted) return;
          store.areaTap(hunt, id);
        } else {
          hunt.addEncounters(hunt.increment);
        }
        hunt.startTimer();
        await store.save();
      }
    }

    return GestureDetector(
      onLongPressStart: (d) => menu(d.globalPosition),
      onSecondaryTapUp: (d) => menu(d.globalPosition),
      child: Dismissible(
        key: ValueKey('hold-${hunt.id}-${hunt.isOnHold}'),
        direction: DismissDirection.horizontal,
        confirmDismiss: (_) async {
          toggle();
          return false;
        },
        background: Container(
          color: hunt.isOnHold ? Colors.green : Colors.grey,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.only(left: 20),
          child: Row(
            children: [
              Icon(hunt.isOnHold ? Icons.play_arrow : Icons.pause, color: Colors.white),
              const SizedBox(width: 6),
              Text(hunt.isOnHold ? 'Resume' : 'Hold', style: const TextStyle(color: Colors.white)),
            ],
          ),
        ),
        child: row,
      ),
    );
  }
}

class HuntRow extends StatelessWidget {
  const HuntRow({super.key, required this.hunt, this.onTap});

  final Hunt hunt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return ListTile(
      onTap: onTap,
      leading: SpriteView(id: hunt.pokemonID, size: 56),
      title: Row(
        children: [
          if (hunt.isTimerRunning) const Icon(Icons.timer, color: Colors.green, size: 18),
          Expanded(
            child: Text(
              hunt.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      subtitle: gameText(
        hunt.game,
        text:
            '${hunt.isArea ? 'Area · ${hunt.slots.length} Pokémon · ' : ''}'
            '${hunt.game.displayName} · ${hunt.method.nameIn(hunt.game)}',
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            Format.number(hunt.encounters),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (hunt.isActive)
            Text(
              hunt.odds.label,
              style: secondary.copyWith(fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()]),
            )
          else
            const Icon(Icons.auto_awesome, color: Colors.amber, size: 16),
        ],
      ),
    );
  }
}
