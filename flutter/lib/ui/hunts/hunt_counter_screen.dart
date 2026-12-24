import '../features.dart';

// Port of apple/PokeTracker/Features/Hunts/HuntCounterView.swift: big counter, odds, chain, timer,
// Area Hunt grid.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/hunt.dart';
import '../../models/odds.dart';
import '../../models/pokedex.dart';
import '../form_widgets.dart';
import '../scope.dart';
import '../sprite_view.dart';
import 'found_shiny_screen.dart';
import 'hunt_edit_screen.dart';

class HuntCounterScreen extends StatefulWidget {
  const HuntCounterScreen({super.key, required this.huntID});

  final String huntID;

  @override
  State<HuntCounterScreen> createState() => _HuntCounterScreenState();
}

class _HuntCounterScreenState extends State<HuntCounterScreen> {
  Timer? _ticker;
  bool compact = false;
  static const window = MethodChannel('poketracker/counter');
  Future<void> resize(bool small) async {
    await window.invokeMethod<void>(small ? 'compact' : 'restore');
    if (mounted) {
      setState(() => compact = small);
    } else if (small) {
      await window.invokeMethod<void>('restore');
    }
  }

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    if (compact) window.invokeMethod<void>('restore');
    super.dispose();
  }

  Hunt? _hunt(BuildContext context) => AppScope.of(context).hunts.where((h) => h.id == widget.huntID).firstOrNull;

  void _change(void Function() f) {
    final h = _hunt(context)!;
    final old = h.milestones;
    f();
    final fresh = h.milestones.difference(old);
    if (fresh.isNotEmpty && AppScope.of(context).local('milestones') != 'off') {
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(fresh.join(' · '))));
    }
    AppScope.of(context).save();
  }

  @override
  Widget build(BuildContext context) {
    final hunt = _hunt(context);
    if (compact) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Counter'),
          actions: [
            IconButton(tooltip: 'Restore Window', icon: const Icon(Icons.open_in_full), onPressed: () => resize(false)),
          ],
        ),
        body: ListView(
          children: [
            if (hunt != null && hunt.isActive && !hunt.isOnHold)
              liveHunt(context, hunt, true, () => resize(false))
            else
              const ListTile(title: Text('Hunt inactive')),
          ],
        ),
      );
    }
    if (hunt == null) return const Scaffold();
    final odds = hunt.odds;
    final label = hunt.chainLabel;

    final color = AppScope.of(context).local('counterColor') == 'off' ? null : huntColor(context, hunt);
    final base = Theme.of(context);
    return Theme(
      data: color == null
          ? base
          : base.copyWith(
              colorScheme: ColorScheme.fromSeed(seedColor: color, brightness: base.brightness),
            ),
      child: Scaffold(
        appBar: AppBar(
          title: Text(hunt.title),
          centerTitle: true,
          actions: [
            if (Platform.isWindows && hunt.isActive && !hunt.isOnHold)
              IconButton(
                icon: const Icon(Icons.picture_in_picture_alt),
                tooltip: 'Floating Counter',
                onPressed: () => resize(true),
              ),
            huntTools(context, hunt),
            IconButton(
              tooltip: 'Odds Curve',
              icon: const Icon(Icons.show_chart),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (c) => SafeArea(
                  child: FractionallySizedBox(
                    heightFactor: .82,
                    child: ListView(
                      children: [
                        const ListTile(title: Text('Odds Curve')),
                        ...curve(c, odds, hunt.phaseEncounters, hunt),
                        ...oddsDetails(c, hunt),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (hunt.isActive)
              IconButton(
                tooltip: hunt.isOnHold ? 'Resume' : 'Put on Hold',
                icon: Icon(hunt.isOnHold ? Icons.play_circle_outline : Icons.pause_circle_outline),
                onPressed: () => _change(() => hunt.setOnHold(!hunt.isOnHold)),
              ),
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.tune),
              onPressed: () async {
                final deleted = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(fullscreenDialog: true, builder: (_) => HuntEditScreen(huntID: hunt.id)),
                );
                if (deleted == true && context.mounted) Navigator.of(context).pop();
              },
            ),
          ],
        ),
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: hunt.isArea || !hunt.isActive || hunt.isOnHold
              ? null
              : () {
                  _change(() {
                    hunt.addEncounters(hunt.increment);
                    hunt.startTimer();
                  });
                  HapticFeedback.lightImpact();
                },
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: color == null
                  ? null
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [color.withAlpha(175), color.withAlpha(38)],
                    ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (hunt.isArea) ...[
                      _areaStatsRow(hunt, odds),
                      const SizedBox(height: 16),
                      _counter(hunt),
                      const SizedBox(height: 16),
                      Expanded(child: _areaGrid(hunt)),
                      if (label != null) ...[const SizedBox(height: 12), _chainRow(hunt, label)],
                    ] else ...[
                      Flexible(
                        flex: 5,
                        child: FittedBox(fit: BoxFit.scaleDown, child: _header(hunt)),
                      ),
                      const SizedBox(height: 16),
                      _statsRow(hunt, odds),
                      const SizedBox(height: 8),
                      _counter(hunt),
                      const Spacer(),
                      if (label != null) ...[const SizedBox(height: 12), _chainRow(hunt, label)],
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 16),
                    if (!hunt.isActive)
                      _completedBanner(hunt)
                    else if (hunt.isOnHold)
                      _onHoldBanner(hunt)
                    else
                      _controls(hunt),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(Hunt hunt) => Column(
    children: [
      SpriteView(id: hunt.pokemonID, size: 180),
      const SizedBox(height: 4),
      gameText(hunt.game, text: '${hunt.game.displayName} · ${hunt.method.nameIn(hunt.game)}'),
    ],
  );

  Widget _stat(String title, String value) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        Text(title, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    ),
  );

  Widget _divider() => const SizedBox(height: 32, child: VerticalDivider());

  Widget _box(List<Widget> children) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(children: children),
  );

  Widget _statsRow(Hunt hunt, Odds odds) => _box([
    _stat('Odds', odds.label),
    _divider(),
    _stat('Chance by now', Format.percent(hunt.chance(hunt.phaseEncounters))),
    _divider(),
    _stat('Time', Format.duration(hunt.elapsed())),
  ]);

  // MARK: Area Hunt

  Widget _areaStatsRow(Hunt hunt, Odds odds) {
    final target = hunt.targetOdds;
    return _box([
      _stat('Odds', odds.label),
      _divider(),
      if (target != null) ...[
        _stat('Target Odds', target.label),
        _divider(),
        _stat('Target by now', Format.percent(hunt.chance(hunt.phaseEncounters, targets: true))),
      ] else
        _stat('Chance by now', Format.percent(hunt.chance(hunt.phaseEncounters))),
      _divider(),
      _stat('Time', Format.duration(hunt.elapsed())),
    ]);
  }

  Widget _areaGrid(Hunt hunt) {
    final slots = hunt.slots;
    final shares = Hunt.shares(slots);
    final ordered = [...slots.where((s) => s.isTarget), ...slots.where((s) => !s.isTarget)];
    final fill = Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4);
    return GridView(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 120,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 128,
      ),
      children: [
        for (final slot in ordered)
          Semantics(
            label: '${Pokedex.shared.name(slot.pokemonID)}, ${slot.count}',
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                if (!hunt.isActive) return;
                _change(() {
                  AppScope.of(context).areaTap(hunt, slot.pokemonID);
                  hunt.startTimer();
                });

                HapticFeedback.lightImpact();
              },
              child: AreaSlotCell(slot: slot, share: shares[slot.pokemonID] ?? 0),
            ),
          ),
        if (hunt.isActive)
          Tooltip(
            message: 'Add Pokémon',
            child: Material(
              color: fill,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final id = await pickPokemon(context);
                  if (id != null) _change(() => hunt.addSlot(id));
                },
                child: const Center(child: Icon(Icons.add, size: 28)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _counter(Hunt hunt) => Column(
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          Format.number(hunt.encounters),
          style: const TextStyle(
            fontSize: 80,
            fontWeight: FontWeight.bold,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
      if (hunt.phaseStartEncounters > 0)
        Text(
          'This phase: ${Format.number(hunt.phaseEncounters)}',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
    ],
  );

  Widget _chainRow(Hunt hunt, String label) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Text(
        '$label: ${Format.number(hunt.chain)}',
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
      if (hunt.method.chainCanBreak && hunt.isActive) ...[
        const SizedBox(width: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
          icon: const Icon(Icons.link_off),
          label: const Text('Chain Broke'),
          onPressed: () => _change(hunt.breakChain),
        ),
      ],
    ],
  );

  Widget _controls(Hunt hunt) {
    final big = ButtonStyle(minimumSize: const WidgetStatePropertyAll(Size.fromHeight(52)));
    return Column(
      children: [
        if (hunt.isArea)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: big,
              icon: const Icon(Icons.undo),
              label: const Text('Undo'),
              onPressed: AppScope.of(context).areaTaps(hunt).isEmpty || hunt.phaseEncounters <= 0
                  ? null
                  : () => _change(() => AppScope.of(context).areaTap(hunt, null)),
            ),
          )
        else
          Row(
            children: [
              SizedBox(
                width: 64,
                height: 96,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: hunt.phaseEncounters <= 0
                      ? null
                      : () => _change(() => hunt.addEncounters(-hunt.increment)),
                  child: const Icon(Icons.remove, size: 28),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 96,
                  child: FilledButton(
                    onPressed: () {
                      _change(() {
                        hunt.addEncounters(hunt.increment);
                        hunt.startTimer();
                      });
                      HapticFeedback.lightImpact();
                    },
                    child: Text(
                      '+${hunt.increment}',
                      style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ),
            ],
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: big,
                icon: Icon(hunt.isTimerRunning ? Icons.pause : Icons.play_arrow),
                label: Text(hunt.isTimerRunning ? 'Pause' : 'Start Timer'),
                onPressed: () => _change(() => hunt.isTimerRunning ? hunt.pauseTimer() : hunt.startTimer()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                style: big.copyWith(foregroundColor: const WidgetStatePropertyAll(Colors.amber)),
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Found Shiny'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    fullscreenDialog: true,
                    builder: (_) =>
                        hunt.isArea ? AreaFoundShinyScreen(huntID: hunt.id) : FoundShinyScreen(huntID: hunt.id),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _onHoldBanner(Hunt hunt) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.pause_circle, color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text(
              'On Hold',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            icon: const Icon(Icons.play_arrow),
            label: const Text('Resume Hunt'),
            onPressed: () => _change(() => hunt.setOnHold(false)),
          ),
        ),
      ],
    ),
  );

  Widget _completedBanner(Hunt hunt) => Column(
    children: [
      const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.auto_awesome, color: Colors.amber),
          SizedBox(width: 8),
          Text(
            'Caught',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.amber),
          ),
        ],
      ),
      if (hunt.completedAt != null)
        Text(Format.date(hunt.completedAt!), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () async {
          if (await confirm(context, 'Resume Hunt?', ['Resume Hunt']) != null && mounted) {
            _change(() => hunt.completedAt = null);
          }
        },
        child: const Text('Resume Hunt'),
      ),
    ],
  );
}

/// One Pokémon in the Area Hunt grid: sprite, encounters, rate; targets outlined in gold.
class AreaSlotCell extends StatelessWidget {
  const AreaSlotCell({super.key, required this.slot, required this.share});

  final AreaSlot slot;
  final double share;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: slot.isTarget ? Colors.amber : Colors.transparent, width: 2),
      ),
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SpriteView(id: slot.pokemonID, shiny: slot.isTarget, size: 64),
                Text(
                  Format.number(slot.count),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  slot.rate != null ? '${Format.number((share * 100).round())}%' : ' ',
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (slot.found)
            const Positioned(top: 6, right: 6, child: Icon(Icons.verified, color: Colors.amber, size: 20)),
        ],
      ),
    );
  }
}
