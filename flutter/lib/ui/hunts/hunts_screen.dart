import '../features.dart';

// Port of apple/PokeTracker/Features/Hunts/HuntsView.swift.
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/customizing.dart';
import '../../models/route_plan.dart';
import '../form_widgets.dart';
import '../look.dart';
import '../plans/plan_screen.dart';
import '../scope.dart';
import 'hunt_cards.dart';
import 'new_hunt_screen.dart';

export 'hunt_cards.dart';

class HuntsScreen extends StatefulWidget {
  const HuntsScreen({super.key, this.settings});

  /// Opens Settings, where no sidebar has them.
  final VoidCallback? settings;
  @override
  State<HuntsScreen> createState() => _HuntsScreenState();
}

void openPlan(BuildContext context, RoutePlan plan) =>
    openPage<void>(context, PlanScreen(planID: plan.id), mark: 'plan${plan.id}');

Future<void> addPlan(BuildContext context, PlanFile file) async {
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
  if (context.mounted) openPlan(context, plan);
}

Future<void> newPlan(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push(sheet<void>((_) => NewPlanPage(make: (file) => addPlan(context, file))));

class _HuntsScreenState extends State<HuntsScreen> {
  /// The hunt at the top. Chosen when the screen opens, so nothing moves while counting on the cards.
  String? currentID;

  @override
  void initState() {
    super.initState();
    currentTab.addListener(choose);
  }

  @override
  void dispose() {
    currentTab.removeListener(choose);
    super.dispose();
  }

  void choose() {
    if (currentTab.value == 0) currentID = null;
  }

  Future<void> _menu(BuildContext context, String action) async {
    switch (action) {
      case 'presets':
        await openPage(context, presetPage());
      case 'wish':
        await openPage(context, Wishlist(), mark: 'wishlist');
      case 'new':
        await startHunt(context, NewHuntScreen());
      case 'plan':
        await newPlan(context);
      case 'paste':
        final file = await Navigator.of(context).push<PlanFile>(sheet((_) => PlanPasteScreen()));
        if (file != null && context.mounted) await addPlan(context, file);
      case 'import':
        final picked = await openFile(
          acceptedTypeGroups: [
            XTypeGroup(label: 'Plan', extensions: ['json', 'txt', 'md']),
          ],
        );
        if (picked == null || !context.mounted) return;
        try {
          final file = PlanImport.load(utf8.decode(await picked.readAsBytes(), allowMalformed: true));
          if (context.mounted) await addPlan(context, file);
        } on PlanImportException catch (e) {
          if (context.mounted) await showMessage(context, "Can't Import", detail: e.toString());
        }
      case 'request':
        await Navigator.of(context).push(sheet<void>((_) => PlanRequestScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final active = currentHunts(store);
    if (!active.any((h) => h.id == currentID)) currentID = active.firstOrNull?.id;
    final shows = store.local('huntsShowsCurrent') != 'off';
    final current = shows ? active.where((h) => h.id == currentID).firstOrNull : null;
    final others = active.where((h) => h != current).toList()..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final onHold = store.hunts.where((h) => h.isActive && h.isOnHold).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final completed = store.hunts.where((h) => !h.isActive).toList()
      ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
    final plans = [...store.plans]..sort((a, b) => b.importedAt.compareTo(a.importedAt));
    final caught = normalCaught(store.records);
    bool isDone(RoutePlan p) => PlanProgress(file: p.file, checked: p.checked, caught: caught).isComplete;
    final done = plans.where(isDone).toList(), open = plans.where((p) => !done.contains(p)).toList();
    final saved = presets(store);
    Widget row(RoutePlan p) => PlanRow(plan: p, caught: caught, onTap: () => openPlan(context, p));

    final parts = <String, List<Widget>>{
      'active': [
        if (active.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: OpenButton('Start a Hunt', Sym.scope, () => _menu(context, 'new')),
          ),
        for (final h in others)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: HuntSwiping(h, key: ValueKey(h.id), child: HuntCard(h)),
          ),
        if (others.isNotEmpty) const SizedBox(height: 4),
      ],
      'tiles': [const HuntTiles()],
      'plans': [
        if (open.isNotEmpty) ...[const DexHeading('Plans'), ...open.map(row)],
      ],
      'completed': [
        if (completed.isNotEmpty || done.isNotEmpty) ...[
          DexHeading('Completed', count: completed.length + done.length),
          ...done.map(row),
          for (final h in completed) HuntRow(hunt: h),
        ],
      ],
      'onHold': [
        if (onHold.isNotEmpty) ...[
          DexHeading('On Hold', count: onHold.length),
          for (final h in onHold) Opacity(opacity: .45, child: HuntRow(hunt: h)),
        ],
      ],
    };

    return OpenPage(
      title: 'Hunts',
      types: ownTypes(store, 'hunts', current == null ? const ['psychic'] : huntTypes(current)),
      leading: widget.settings == null
          ? null
          : BarButton('Settings', Sym.settings, widget.settings, badge: (store.sync['conflicts'] as Map? ?? {}).length),
      actions: [
        BarButton('Done Today', Sym.calendar, () => openPage<void>(context, Activity(), mark: 'today')),
        BarButton(
          'Add',
          Sym.add,
          null,
          items: () => [
            Item('New Hunt', Sym.scope, () => _menu(context, 'new'), detail: onWindows ? 'Ctrl+N' : null),
            for (final p in saved) Item(p['name'], Sym.layers, () => startHunt(context, NewHuntScreen(preset: p))),
            Item(saved.isEmpty ? 'Presets' : 'Edit Presets', Sym.edit, () => _menu(context, 'presets')),
            Item('Wishlist & Bingo', Sym.star, () => _menu(context, 'wish')),
            const Item.line(),
            Item('New Plan', Icons.map, () => _menu(context, 'plan')),
            Item('Paste Plan', Sym.paste, () => _menu(context, 'paste')),
            Item('Import Plan File', Sym.openFile, () => _menu(context, 'import')),
            Item('Plan Request', Sym.share, () => _menu(context, 'request')),
          ],
        ),
      ],
      top: current == null ? null : HuntSwiping(current, key: ValueKey(current.id), child: CurrentHuntTop(current)),
      children: [
        const SizedBox(height: 10),
        for (final part in PartList(PageParts.hunts, store.local(PageParts.hunts.key)).shown) ...parts[part]!,
      ],
    );
  }
}
