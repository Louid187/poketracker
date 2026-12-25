// The Hunts screen's parts (HuntCards.swift): the current hunt big at the top, the others as cards in their colors.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_store.dart';
import '../../models/catalog.dart';
import '../../models/customizing.dart';
import '../../models/game.dart';
import '../../models/hunt.dart';
import '../../models/pokedex.dart';
import '../features.dart';
import '../look.dart';
import '../scope.dart';
import '../sprite_view.dart';
import 'found_shiny_screen.dart';
import 'hunt_counter_screen.dart';
import 'hunt_edit_screen.dart';

List<String> huntTypes(Hunt h) => Pokedex.shared.entry(h.pokemonID)?.types ?? const ['normal'];
double chanceNow(Hunt h) => h.chance(h.phaseEncounters, targets: true);

const _feel = MethodChannel('poketracker/shortcuts');

/// The vibration and sound of a count, as chosen under Customize.
void countFeedback(AppStore s) {
  if (!onWindows) {
    switch (s.local('countVibration')) {
      case 'off':
        break;
      case 'strong':
        HapticFeedback.heavyImpact();
      default:
        HapticFeedback.lightImpact();
    }
  }
  final sound = s.local('countSound');
  if (sound == 'low' || sound == 'high') {
    _feel.invokeMethod<void>('sound', sound).catchError((Object _) {}, test: (e) => e is MissingPluginException);
  }
}

/// Counts an encounter and starts the timer.
void countHunt(BuildContext c, Hunt h, [int? pokemonID]) {
  final s = AppScope.of(c), before = h.milestones;
  s.expire();
  if (pokemonID != null) {
    s.areaTap(h, pokemonID);
  } else {
    h.addEncounters(h.increment);
  }
  h.startTimer();
  countFeedback(s);
  final fresh = h.milestones.difference(before);
  if (fresh.isNotEmpty && s.local('milestones') != 'off') toast(c, fresh.last);
  s.save();
}

bool canTakeBack(AppStore s, Hunt h) => h.phaseEncounters > 0 && (!h.isArea || s.areaTaps(h).isNotEmpty);
void takeBack(BuildContext c, Hunt h) {
  final s = AppScope.of(c);
  h.isArea ? s.areaTap(h, null) : h.addEncounters(-h.increment.clamp(1, h.phaseEncounters));
  s.save();
}

void toggleTimer(BuildContext c, Hunt h) {
  h.isTimerRunning ? h.pauseTimer() : h.startTimer();
  AppScope.of(c).save();
}

/// The Pokémon of an Area Hunt with a button: targets still to find first, then those met most.
List<int> buttonSlots(List<AreaSlot> slots, [int limit = 4]) {
  final open = slots.where((s) => s.isTarget && !s.found);
  final rest = slots.where((s) => !s.isTarget || s.found).indexed.toList()
    ..sort((a, b) => a.$2.count != b.$2.count ? b.$2.count.compareTo(a.$2.count) : a.$1.compareTo(b.$1));
  return [...open, for (final (_, s) in rest) s].take(limit).map((s) => s.pokemonID).toList();
}

/// One button per Pokémon of an Area Hunt; a tap counts it.
class AreaButtons extends StatefulWidget {
  const AreaButtons(this.hunt, {super.key});
  final Hunt hunt;
  @override
  State<AreaButtons> createState() => _AreaButtonsState();
}

class _AreaButtonsState extends State<AreaButtons> {
  /// Set once, so no button moves while counting.
  late final order = buttonSlots(widget.hunt.slots);
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), slots = widget.hunt.slots;
    final kept = order.where((id) => slots.any((s) => s.pokemonID == id)).toList();
    return Row(
      spacing: 7,
      children: [
        for (final id in kept.isEmpty ? buttonSlots(slots) : kept)
          if (slots.where((s) => s.pokemonID == id).firstOrNull case final slot?)
            Expanded(
              child: Tap(
                radius: 14,
                label: '${Pokedex.shared.name(id)}, ${slot.count}',
                tip: Pokedex.shared.name(id),
                onTap: () => countHunt(context, widget.hunt, id),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: look.dim(.45),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: slot.isTarget ? systemYellow : Colors.transparent, width: 2),
                  ),
                  child: Column(
                    children: [
                      SpriteView(id: id, shiny: slot.isTarget, size: 56),
                      FittedBox(child: Text(Format.number(slot.count), style: Txt.headline.on(look.ink))),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

/// The running time, on a button that starts and stops it.
class TimerButton extends StatefulWidget {
  const TimerButton(this.hunt, {super.key, this.height = 54, this.color});
  final Hunt hunt;
  final double height;
  final Color? color;
  @override
  State<TimerButton> createState() => _TimerButtonState();
}

class _TimerButtonState extends State<TimerButton> {
  late final ticker = Timer.periodic(const Duration(seconds: 1), (_) {
    if (widget.hunt.isTimerRunning && mounted) setState(() {});
  });
  @override
  void initState() {
    super.initState();
    ticker;
  }

  @override
  void dispose() {
    ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), h = widget.hunt;
    return Tap(
      radius: 27,
      tip: h.isTimerRunning ? 'Pause Timer' : 'Start Timer',
      label: h.isTimerRunning ? 'Pause Timer' : 'Start Timer',
      onTap: () => toggleTimer(context, h),
      child: Container(
        height: widget.height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: widget.color ?? look.dim(.5), borderRadius: BorderRadius.circular(27)),
        child: FittedBox(
          child: Row(
            spacing: 8,
            children: [
              Icon(h.isTimerRunning ? Sym.pause : Sym.play, size: 16, color: look.ink),
              Text(Format.duration(h.elapsed()), style: Txt.headline.on(look.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The hunt being worked on, at the top of Hunts and in the floating counter.
class CurrentHuntTop extends StatelessWidget {
  const CurrentHuntTop(this.hunt, {super.key, this.small = false});
  final Hunt hunt;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), h = hunt;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: small ? 0 : 6,
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  if (!small) Opacity(opacity: .75, child: Text('Current Hunt', style: Txt.headline)),
                  small ? Text(h.title, style: Txt.title2, maxLines: 1) : OpenTitle(h.title),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      OpenChip(child: gameText(h.game)),
                      if (!small) OpenChip.text(h.method.nameIn(h.game)),
                      if (h.chainLabel != null) OpenChip.text('${h.chainLabel}: ${Format.number(h.chain)}'),
                    ],
                  ),
                ],
              ),
            ),
            if (!h.isArea) SpriteView(id: h.pokemonID, size: small ? 84 : 128),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(Format.number(h.encounters), style: Txt.huge(small ? 46 : 60)),
                  ),
                  if (h.phaseStartEncounters > 0)
                    Opacity(
                      opacity: .7,
                      child: Text('This phase: ${Format.number(h.phaseEncounters)}', style: Txt.subheadline.bold),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(Format.percent(chanceNow(h)), style: Txt.title2),
                Opacity(opacity: .7, child: Text((h.targetOdds ?? h.odds).label, style: Txt.subheadline.bold)),
              ],
            ),
          ],
        ),
      ],
    );
    return Padding(
      // The colors end in points: the buttons stay above them.
      padding: EdgeInsets.only(bottom: small || !look.colored ? 14 : 58),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Tap(
            hover: false,
            onTap: small ? null : () => openHunt(context, h),
            onMenu: (p) => openMenu(context, p, huntMenu(context, h)),
            child: info,
          ),
          if (h.isArea) ...[
            AreaButtons(h, key: ValueKey(h.id)),
            TimerButton(h, height: 44),
          ] else
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Tap(
                    radius: 27,
                    onTap: () => countHunt(context, h),
                    child: Container(
                      height: 54,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: look.colored ? look.dim(.75) : look.chosen,
                        borderRadius: BorderRadius.circular(27),
                      ),
                      child: Text(
                        '+${h.increment}',
                        style: Txt.title2.heavy.on(look.colored ? Colors.white : look.onChosen),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 136, child: TimerButton(h)),
              ],
            ),
        ],
      ),
    );
  }
}

/// Another active hunt, on its Pokémon's colors.
class HuntCard extends StatelessWidget {
  const HuntCard(this.hunt, {super.key});
  final Hunt hunt;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), h = hunt, chance = chanceNow(h);
    return Marked(
      'hunt${h.id}',
      radius: 20,
      child: Tap(
        radius: 18,
        onTap: () => openHunt(context, h),
        onMenu: (p) => openMenu(context, p, huntMenu(context, h)),
        child: TypeTile(
          types: huntTypes(h),
          radius: 18,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              spacing: 10,
              children: [
                Row(
                  spacing: 10,
                  children: [
                    if (!h.isArea) SpriteView(id: h.pokemonID, size: 74),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Row(
                            spacing: 6,
                            children: [
                              Flexible(
                                child: Text(h.title, style: Txt.headline, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                              if (h.isTimerRunning) Icon(Sym.timer, size: 14),
                            ],
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              spacing: 8,
                              children: [
                                Text(Format.number(h.encounters), style: Txt.title),
                                Text(
                                  Format.percent(chance),
                                  style: Txt.subheadline.bold.on(look.ink.withValues(alpha: .85)),
                                ),
                                Text(
                                  (h.targetOdds ?? h.odds).label,
                                  style: Txt.subheadline.on(look.ink.withValues(alpha: .7)),
                                ),
                              ],
                            ),
                          ),
                          OpenBar(chance, height: 5),
                          Text(
                            '${h.game.displayName} · ${h.isArea ? '${h.slots.length} Pokémon · ' : ''}${h.method.nameIn(h.game)}',
                            style: Txt.caption.semibold.on(look.ink.withValues(alpha: .9)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (!h.isArea)
                      Tap(
                        radius: 25,
                        onTap: () => countHunt(context, h),
                        child: Container(
                          width: 50,
                          height: 50,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: systemYellow),
                          child: FittedBox(child: Text('+${h.increment}', style: Txt.headline.heavy.on(Colors.black))),
                        ),
                      ),
                  ],
                ),
                if (h.isArea) AreaButtons(h, key: ValueKey(h.id)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> openHunt(BuildContext c, Hunt h) =>
    openPage<void>(c, HuntCounterScreen(huntID: h.id), mark: 'hunt${h.id}');

/// The menu of holding or right-clicking a hunt.
List<Item> huntMenu(BuildContext c, Hunt h) {
  final s = AppScope.of(c);
  return [
    Item.heading(h.title),
    if (!h.isOnHold) ...[
      if (h.isArea)
        for (final slot in [...h.slots.where((v) => v.isTarget), ...h.slots.where((v) => !v.isTarget)])
          Item('+${h.increment} ${Pokedex.shared.name(slot.pokemonID)}', Sym.add, () => countHunt(c, h, slot.pokemonID))
      else
        Item('+${h.increment}', Sym.add, () => countHunt(c, h)),
      Item('Undo', Sym.undo, () => takeBack(c, h), enabled: canTakeBack(s, h)),
      Item(
        h.isTimerRunning ? 'Pause Timer' : 'Start Timer',
        h.isTimerRunning ? Sym.pause : Sym.play,
        () => toggleTimer(c, h),
      ),
    ],
    Item(h.isOnHold ? 'Resume' : 'Put on Hold', h.isOnHold ? Sym.play : Sym.pause, () {
      h.setOnHold(!h.isOnHold);
      s.save();
    }),
    if (canWidget(c)) Item('Show in Widget', Sym.phone, () => s.setLocal('widgetHunt', h.id)),
  ];
}

/// Save file, running event and wishlist beside each other.
class HuntTiles extends StatelessWidget {
  const HuntTiles({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context), profiles = s.data.profiles;
    final chosen = s.local('playing');
    final p = chosen == 'hide' ? null : profiles.where((v) => v['id'] == chosen).firstOrNull ?? profiles.lastOrNull;
    final game = p == null ? null : Game.fromRaw(p['game']);
    final events = runningEvents(s, open: true), event = events.firstOrNull;
    final open = s.data.wishes.where((w) => !fulfilled(w, s.records)).toList();
    int rank(Map w) => const ['high', 'medium', 'low'].indexOf(w['priority'] ?? 'medium');
    open.sort((a, b) => rank(a).compareTo(rank(b)));
    final card = s.data.cards.where((v) => v['id'] == s.local('card')).firstOrNull ?? s.data.cards.lastOrNull;

    Widget tile(
      String mark,
      Widget title,
      String text,
      Widget image,
      VoidCallback tap, {
      Widget? corner,
      void Function(Offset)? menu,
    }) => Expanded(
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Marked(
            mark,
            radius: 16,
            child: Tap(
              radius: 16,
              onTap: tap,
              onMenu: menu,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                decoration: BoxDecoration(color: look.box(.09), borderRadius: BorderRadius.circular(16)),
                child: Column(
                  spacing: 2,
                  children: [
                    SizedBox(width: 46, height: 46, child: FittedBox(child: image)),
                    DefaultTextStyle.merge(
                      style: Txt.subheadline.bold,
                      child: FittedBox(fit: BoxFit.scaleDown, child: title),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(text, style: Txt.caption.on(look.secondary)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (corner != null) Positioned(top: 0, right: 0, child: corner),
        ],
      ),
    );
    Widget corner(IconData icon) => SizedBox.square(dimension: 34, child: Icon(icon, size: 12, color: look.secondary));
    void dismiss(Iterable<Map> all) =>
        s.setLocal('dismissEvents', [s.local('dismissEvents'), for (final v in all) v['id']].join(','));

    final tiles = [
      if (p != null && game != null)
        tile(
          'save${p['id']}',
          gameText(game, text: profileTitle(p)),
          Progress(p, s.records).label,
          profileCover(p, game),
          () => openPage(context, ProfilePage(p['id']), mark: 'save${p['id']}'),
          corner: MenuTap(
            tip: 'Save File',
            items: () => [
              for (final v in profiles)
                Item(profileTitle(v), null, () => s.setLocal('playing', v['id']), on: v['id'] == p['id']),
              const Item.line(),
              Item('Hide', Sym.close, () => s.setLocal('playing', 'hide')),
            ],
            child: corner(Sym.sort),
          ),
        ),
      if (event != null && s.local('huntsShowsEvent') != 'off')
        tile(
          'event',
          Text(event['title']),
          'Until ${Format.date(DateTime.parse(event['end']).toLocal())}',
          event['pokemon'] == null
              ? Icon(Sym.events, size: 30)
              : SpriteView(id: event['pokemon'], shiny: event['shiny'] == true, size: 46),
          () => openPage(context, runningPage(event), mark: 'event'),
          corner: Tap(tip: 'Dismiss', label: 'Dismiss', onTap: () => dismiss([event]), child: corner(Sym.close)),
          menu: (at) => openMenu(context, at, [
            Item('Dismiss', Sym.close, () => dismiss([event])),
            if (events.length > 1) Item('Dismiss All', Sym.close, () => dismiss(events)),
          ]),
        ),
      if (s.local('huntsShowsWishlist') != 'off' && (s.data.wishes.isNotEmpty || s.data.cards.isNotEmpty))
        tile(
          'wishlist',
          const Text('Wishlist'),
          '${open.length} wanted${card == null ? '' : ' · Bingo ${cardLines(s, card)}'}',
          open.isEmpty
              ? const Icon(Icons.star_rounded, size: 34, color: systemYellow)
              : SpriteView(id: open.first['pokemonID'], size: 46),
          () => openPage(context, Wishlist(), mark: 'wishlist'),
        ),
    ];
    return tiles.isEmpty
        ? const SizedBox.shrink()
        : IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: tiles),
          );
  }
}

IconData swipeIcon(String s) => switch (s) {
  'count' => Sym.add,
  'undo' => Sym.undo,
  'timer' => Sym.timer,
  'hold' => Icons.pause_circle,
  'found' => Sym.sparkles,
  'edit' => Sym.edit,
  _ => Icons.block,
};
String swipeOf(AppStore s, String side) {
  final own = s.local(side);
  return huntSwipes.containsKey(own)
      ? own
      : side == swipeLeft
      ? 'undo'
      : 'timer';
}

void runSwipe(BuildContext c, Hunt h, String swipe) {
  final s = AppScope.of(c);
  Future<void> form(Widget w) => Navigator.of(c, rootNavigator: true).push(sheet<void>((_) => w));
  switch (swipe) {
    // Which Pokémon of an area it was is chosen on its page.
    case 'count':
      h.isArea && h.slots.length > 1
          ? openHunt(c, h)
          : countHunt(c, h, h.isArea ? h.slots.firstOrNull?.pokemonID : null);
    case 'undo':
      if (canTakeBack(s, h)) takeBack(c, h);
    case 'timer':
      toggleTimer(c, h);
    case 'hold':
      h.setOnHold(true);
      s.save();
    case 'found':
      form(h.isArea ? AreaFoundShinyScreen(huntID: h.id) : FoundShinyScreen(huntID: h.id));
    case 'edit':
      form(HuntEditScreen(huntID: h.id));
  }
}

/// Swiping a hunt on the Hunts page. The card follows the finger and shows what letting go does.
class HuntSwiping extends StatefulWidget {
  const HuntSwiping(this.hunt, {super.key, required this.child});
  final Hunt hunt;
  final Widget child;
  @override
  State<HuntSwiping> createState() => _HuntSwipingState();
}

class _HuntSwipingState extends State<HuntSwiping> {
  static const far = 84.0;
  double x = 0;
  bool held = false;

  @override
  Widget build(BuildContext context) {
    if (onWindows) return widget.child;
    final s = AppScope.of(context), left = swipeOf(s, swipeLeft), right = swipeOf(s, swipeRight);
    if (left == 'none' && right == 'none') return widget.child;
    final swipe = x < 0 ? left : right, ready = x.abs() >= far;
    void end(bool act) {
      final go = act && x.abs() >= far;
      setState(() {
        x = 0;
        held = false;
      });
      if (go) runSwipe(context, widget.hunt, swipe);
    }

    return GestureDetector(
      onHorizontalDragUpdate: (d) => setState(() {
        final before = x.abs() >= far;
        held = true;
        x = (x + d.delta.dx).clamp(left == 'none' ? 0 : -110, right == 'none' ? 0 : 110);
        if (before != (x.abs() >= far)) HapticFeedback.selectionClick();
      }),
      onHorizontalDragEnd: (_) => end(true),
      onHorizontalDragCancel: () => end(false),
      child: Stack(
        children: [
          if (x != 0 && swipe != 'none')
            Positioned.fill(
              child: Align(
                alignment: x < 0 ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 74,
                  decoration: BoxDecoration(
                    color: ready ? systemYellow : const Color(0xff4d4d4d),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      spacing: 4,
                      children: [
                        Icon(swipeIcon(swipe), size: 22, color: ready ? Colors.black : Colors.white),
                        SizedBox(
                          width: 66,
                          child: Text(
                            huntSwipes[swipe]!,
                            textAlign: TextAlign.center,
                            style: Txt.caption.bold.on(ready ? Colors.black : Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          AnimatedContainer(
            duration: Duration(milliseconds: held ? 0 : 180),
            transform: Matrix4.translationValues(x, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

/// A hunt as a row: completed or on hold.
class HuntRow extends StatelessWidget {
  const HuntRow({super.key, required this.hunt, this.onTap});
  final Hunt hunt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), h = hunt;
    return Marked(
      'hunt${h.id}',
      child: Tap(
        onTap: onTap ?? () => openHunt(context, h),
        onMenu: h.isActive ? (p) => openMenu(context, p, huntMenu(context, h)) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
          child: Row(
            spacing: 12,
            children: [
              SpriteView(id: h.pokemonID, size: 56),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(h.title, style: Txt.headline, maxLines: 1, overflow: TextOverflow.ellipsis),
                    DefaultTextStyle.merge(
                      style: Txt.subheadline.on(look.secondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      child: Row(
                        children: [
                          if (h.isArea) Text('Area · ${h.slots.length} Pokémon · '),
                          Flexible(child: gameText(h.game)),
                          Flexible(child: Text(' · ${h.method.nameIn(h.game)}')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 2,
                children: [
                  Text(Format.number(h.encounters), style: Txt.title3.semibold),
                  if (h.isActive)
                    Text(h.odds.label, style: Txt.caption.on(look.secondary))
                  else
                    Icon(Icons.auto_awesome, color: look.gold, size: 15),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
