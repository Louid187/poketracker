// Port of apple/PokeTracker/Features/Hunts/HuntCounterView.swift: a huge number on the Pokémon's colors, the odds and
// pace, and the buttons. A click anywhere above the buttons counts.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_store.dart';
import '../../models/customizing.dart';
import '../../models/hunt.dart';
import '../../models/pokedex.dart';
import '../features.dart';
import '../form_widgets.dart';
import '../look.dart';
import '../scope.dart';
import '../sprite_view.dart';
import '../sync_screen.dart';
import 'found_shiny_screen.dart';
import 'hunt_cards.dart';
import 'hunt_edit_screen.dart';

class HuntCounterScreen extends StatefulWidget {
  const HuntCounterScreen({super.key, required this.huntID, this.floating = false});
  final String huntID;

  /// The small window on top of the others (Windows).
  final bool floating;
  @override
  State<HuntCounterScreen> createState() => _HuntCounterScreenState();
}

class _HuntCounterScreenState extends State<HuntCounterScreen> {
  static const window = MethodChannel('poketracker/counter');
  late bool compact = widget.floating;

  Future<void> resize(bool small) async {
    try {
      await window.invokeMethod<void>(small ? 'compact' : 'restore');
    } on MissingPluginException {
      // Only the real window has it.
    }
  }

  @override
  void initState() {
    super.initState();
    if (compact) resize(true);
  }

  @override
  void dispose() {
    if (compact) resize(false);
    super.dispose();
  }

  void change(Hunt h, VoidCallback run) {
    run();
    AppScope.of(context).save();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final hunt = store.hunts.where((h) => h.id == widget.huntID).firstOrNull;
    if (hunt == null) return const AppPage(appBar: PageBar());
    final types = huntTypes(hunt), look = Look.of(context);
    final bright = look.colored && isBright(types.first);
    final head = look.colored
        ? appTheme(bright ? Brightness.light : Brightness.dark, colored: true)
        : Theme.of(context);
    Widget on(ThemeData t, Widget child) => Theme(
      data: t,
      child: DefaultTextStyle(
        style: Txt.body.copyWith(color: t.colorScheme.onSurface, fontFamily: t.textTheme.bodyMedium?.fontFamily),
        child: IconTheme(data: t.iconTheme, child: child),
      ),
    );
    final back = Navigator.canPop(context) && ModalRoute.of(context)?.settings.name != paneFirst.name;
    final conflict = store.sync['conflicts']?['hunt:${hunt.id}'] != null;

    return on(
      head,
      Scaffold(
        backgroundColor: look.page,
        body: CustomPaint(
          painter: look.colored ? _Whole(types) : null,
          child: SafeArea(
            child: widget.floating
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: BarButton('Restore Window', Sym.window, () => Navigator.pop(context)),
                        ),
                        Expanded(child: SingleChildScrollView(child: CurrentHuntTop(hunt, small: true))),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      SizedBox(
                        height: onWindows ? 48 : 56,
                        child: Row(
                          children: [
                            const SizedBox(width: 12),
                            if (back) BarButton('Back', Sym.back, () => Navigator.maybePop(context)),
                            const Spacer(),
                            if (onWindows && hunt.isActive && !hunt.isOnHold)
                              BarButton(
                                'Floating Counter',
                                Sym.window,
                                () => Navigator.of(context, rootNavigator: true).push(
                                  PageRouteBuilder<void>(
                                    pageBuilder: (_, _, _) => HuntCounterScreen(huntID: hunt.id, floating: true),
                                  ),
                                ),
                              ),
                            if (hunt.isActive)
                              BarButton(
                                hunt.isOnHold ? 'Resume' : 'Put on Hold',
                                hunt.isOnHold ? Sym.play : Sym.pause,
                                () => change(hunt, () => hunt.setOnHold(!hunt.isOnHold)),
                              ),
                            huntTools(context, hunt),
                            BarButton('Odds Curve', Sym.chart, () => showCurve(hunt)),
                            BarButton('Edit', Sym.edit, () async {
                              final gone = await Navigator.of(
                                context,
                                rootNavigator: true,
                              ).push(sheet<bool>((_) => HuntEditScreen(huntID: hunt.id)));
                              if (gone == true && context.mounted) Navigator.of(context).maybePop();
                            }),
                            const SizedBox(width: 9),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                          child: Column(
                            children: [
                              Expanded(
                                child: PullSearch(
                                  still: !hunt.isArea,
                                  child: hunt.isArea ? area(hunt, conflict) : single(hunt, conflict),
                                ),
                              ),
                              const SizedBox(height: 8),
                              bottom(hunt),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  void showCurve(Hunt hunt) => Navigator.of(context, rootNavigator: true).push(
    sheet<void>(
      (c) => AppPage(
        appBar: PageBar(title: const Text('Odds Curve'), types: huntTypes(hunt)),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 24),
          children: [...curve(c, hunt.odds, hunt.phaseEncounters, hunt), ...oddsDetails(c, hunt)],
        ),
      ),
    ),
  );

  Widget top(Hunt h, bool conflict) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      OpenTitle(h.title),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          OpenChip(child: gameText(h.game)),
          OpenChip.text(h.method.nameIn(h.game)),
          if (h.isArea && h.hasTargets) OpenChip.text(h.odds.label),
          if (h.increment != 1 && !h.isArea) OpenChip.text('+${h.increment}'),
          if (conflict)
            OpenChip(
              onTap: syncService == null ? null : () => openPage<void>(context, SyncScreen(sync: syncService!)),
              child: Text('Sync Conflict', style: TextStyle(color: systemOrange)),
            ),
        ],
      ),
    ],
  );

  Widget number(Hunt h, double size) => Column(
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(Format.number(h.encounters), style: Txt.huge(size), semanticsLabel: '${h.encounters} Encounters'),
      ),
      if (h.phaseStartEncounters > 0)
        Opacity(opacity: .75, child: Text('This phase: ${Format.number(h.phaseEncounters)}', style: Txt.headline)),
    ],
  );

  Widget chain(Hunt h) => h.chainLabel == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: blocks([
              HuntPill('${h.chainLabel}: ${Format.number(h.chain)}'),
              if (h.method.chainCanBreak && h.isActive)
                HuntPill('Chain Broke', icon: Icons.link_off, onTap: () => change(h, h.breakChain)),
            ]),
          ),
        );

  Widget single(Hunt h, bool conflict) {
    final counts = h.isActive && !h.isOnHold;
    return MouseRegion(
      cursor: counts ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: counts ? () => countHunt(context, h) : null,
        child: Semantics(
          button: counts,
          label: counts ? '+${h.increment}' : null,
          child: Column(
            children: [
              top(h, conflict),
              Expanded(
                child: LayoutBuilder(
                  builder: (_, size) => FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: size.maxWidth,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SpriteView(id: h.pokemonID, size: 230),
                          number(h, 130),
                          const SizedBox(height: 12),
                          HuntBlocks(h),
                          chain(h),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget area(Hunt h, bool conflict) {
    final slots = h.slots, shares = Hunt.shares(slots);
    final active = h.isActive && !h.isOnHold;
    return Column(
      children: [
        top(h, conflict),
        number(h, 100),
        const SizedBox(height: 8),
        HuntBlocks(h),
        chain(h),
        const SizedBox(height: 14),
        Expanded(
          child: SingleChildScrollView(
            child: TileGrid(
              min: 100,
              spacing: 9,
              children: [
                for (final slot in [...slots.where((s) => s.isTarget), ...slots.where((s) => !s.isTarget)])
                  Tap(
                    radius: 18,
                    label: '${Pokedex.shared.name(slot.pokemonID)}, ${slot.count}',
                    tip: onWindows ? Pokedex.shared.name(slot.pokemonID) : null,
                    onTap: active ? () => countHunt(context, h, slot.pokemonID) : null,
                    child: AreaSlotCell(slot: slot, share: shares[slot.pokemonID] ?? 0),
                  ),
                if (h.isActive)
                  Tap(
                    radius: 18,
                    tip: 'Add Pokémon',
                    label: 'Add Pokémon',
                    onTap: () async {
                      final id = await pickPokemon(context);
                      if (id != null && mounted) change(h, () => h.addSlot(id));
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 132),
                      decoration: BoxDecoration(
                        color: Look.of(context).dim(.21),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(Sym.add, size: 24, color: Look.of(context).ink),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget bottom(Hunt h) {
    Widget label(String text, IconData icon) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Icon(icon, size: 18),
        Text(text, style: Txt.headline),
      ],
    );
    if (!h.isActive) {
      return Column(
        spacing: 8,
        children: [
          label(h.completedAt == null ? 'Caught' : 'Caught · ${Format.date(h.completedAt!)}', Icons.auto_awesome),
          HuntPill(
            'Resume Hunt',
            height: 54,
            onTap: () async {
              final yes = await confirm(context, 'Resume this hunt? It moves back to Active.', ['Resume Hunt']);
              if (yes != null && mounted) change(h, () => h.completedAt = null);
            },
          ),
        ],
      );
    }
    if (h.isOnHold) {
      return Column(
        spacing: 8,
        children: [
          label('On Hold', Sym.pause),
          HuntPill('Resume Hunt', height: 54, icon: Sym.play, onTap: () => change(h, () => h.setOnHold(false))),
        ],
      );
    }
    final undo = canTakeBack(AppScope.of(context), h);
    final back = Opacity(
      opacity: undo ? 1 : .5,
      child: HuntPill(
        h.isArea ? 'Undo' : '',
        icon: h.isArea ? Sym.undo : Sym.minus,
        tip: h.isArea ? null : '−${h.increment}',
        height: 54,
        onTap: undo ? () => takeBack(context, h) : null,
      ),
    );
    return Row(
      spacing: 8,
      children: [
        if (h.isArea) Expanded(child: back) else SizedBox(width: 64, child: back),
        Expanded(child: TimerButton(h, color: Look.of(context).dim(.42))),
        Expanded(
          child: Tap(
            radius: 27,
            label: 'Found Shiny',
            onTap: () => Navigator.of(
              context,
              rootNavigator: true,
            ).push(sheet<void>((_) => h.isArea ? AreaFoundShinyScreen(huntID: h.id) : FoundShinyScreen(huntID: h.id))),
            child: Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: systemYellow, borderRadius: BorderRadius.circular(27)),
              child: FittedBox(
                child: Row(
                  spacing: 7,
                  children: [
                    const Icon(Icons.auto_awesome, size: 18, color: Colors.black),
                    Text(h.isArea ? 'Found' : 'Found Shiny', style: Txt.headline.on(Colors.black)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The angled shapes over the whole screen; the points at their end stay below it.
class _Whole extends CustomPainter {
  _Whole(this.types);
  final List<String> types;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    Facets.of(types).paint(canvas, Size(size.width, size.height * 1.7));
  }

  @override
  bool shouldRepaint(_Whole old) => old.types.join() != types.join();
}

/// A capsule on the hunt screen.
class HuntPill extends StatelessWidget {
  const HuntPill(this.text, {super.key, this.icon, this.onTap, this.height = 44, this.tip});
  final String text;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final String? tip;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final box = Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: look.dim(.42), borderRadius: BorderRadius.circular(height / 2)),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          spacing: 7,
          children: [
            if (icon != null) Icon(icon, size: 18, color: look.ink),
            if (text.isNotEmpty) Text(text, style: Txt.headline.on(look.ink)),
          ],
        ),
      ),
    );
    return onTap == null ? box : Tap(radius: height / 2, onTap: onTap, tip: tip, label: tip ?? text, child: box);
  }
}

/// Odds, chance by now, and with enough time on the timer the pace and the time left.
class HuntBlocks extends StatelessWidget {
  const HuntBlocks(this.hunt, {super.key});
  final Hunt hunt;
  @override
  Widget build(BuildContext context) {
    final h = hunt, running = h.isActive && !h.isOnHold;
    final speed = running ? pace(AppScope.of(context), h) : null;
    String left(int n) {
      final missing = h.threshold(n / 100, targets: true) - h.phaseEncounters;
      if (missing <= 0) return 'Reached';
      final minutes = (missing * 60 / speed!).round();
      return minutes < 60 ? '$minutes min' : '${Format.number((minutes / 60).round())} h';
    }

    final store = AppScope.of(context), list = PartList(PageParts.boxes, store.local(PageParts.boxes.key)).shown;
    // Running hunts show it on the timer button.
    if (!running && !list.contains('time')) list.insert(list.length < 2 ? list.length : 2, 'time');
    final paced = speed != null && speed > 0;
    return HuntBlockRows([
      for (final box in list)
        ?switch (box) {
          'odds' => ((h.targetOdds ?? h.odds).label, h.targetOdds == null ? 'Odds' : 'Target'),
          'now' => (Format.percent(chanceNow(h)), 'by Now'),
          'hour' => paced ? (Format.number(speed.round()), 'per Hour') : null,
          'half' => paced ? (left(50), 'to 50 %') : null,
          'most' => paced ? (left(90), 'to 90 %') : null,
          'time' => (Format.duration(h.elapsed()), 'Time'),
          _ => (Format.number(countedToday(store, h)), 'Today'),
        },
    ]);
  }
}

int countedToday(AppStore s, Hunt h) {
  final today = dayKey(DateTime.now());
  return s.data.days
      .where((d) => d['day'] == today && d['huntID'] == h.id)
      .fold(0, (n, d) => n + (d['encounters'] as num).toInt());
}

/// Beside each other, in two rows when there are more than five.
class HuntBlockRows extends StatelessWidget {
  const HuntBlockRows(this.list, {super.key});
  final List<(String, String)> list;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), half = list.length > 5 ? (list.length + 1) ~/ 2 : list.length;
    Widget block((String, String) b) => Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: look.dim(.42), borderRadius: BorderRadius.circular(14)),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: look.ink),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 1,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(b.$1, style: Txt.headline),
            ),
            Opacity(
              opacity: .8,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(b.$2, style: Txt.caption2),
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      spacing: 6,
      children: [
        if (list.isNotEmpty) blocks(spacing: 6, [...list.take(half).map(block)]),
        if (half < list.length) blocks(spacing: 6, [...list.skip(half).map(block)]),
      ],
    );
  }
}

/// One Pokémon in the Area Hunt grid: sprite, encounters, rate; targets outlined in yellow.
class AreaSlotCell extends StatelessWidget {
  const AreaSlotCell({super.key, required this.slot, required this.share});
  final AreaSlot slot;
  final double share;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 132),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: look.dim(.42),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: slot.isTarget ? systemYellow : Colors.transparent, width: 2.5),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SpriteView(id: slot.pokemonID, shiny: slot.isTarget, size: 74),
              FittedBox(child: Text(Format.number(slot.count), style: Txt.title2.on(look.ink))),
              if (slot.rate != null)
                Text(
                  '${Format.number((share * 100).round())} %',
                  style: Txt.caption.on(look.ink.withValues(alpha: .8)),
                ),
            ],
          ),
          if (slot.found) Positioned(top: 2, right: 6, child: Icon(Icons.verified, color: look.gold, size: 20)),
        ],
      ),
    );
  }
}
