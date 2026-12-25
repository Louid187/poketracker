// The tab bar as set under Customize (BarTabs.swift, TabBarLook.swift, TabMenus.swift, TabSymbols.swift) and the
// shortcuts. Android: its own navigation bar with a strip above and a button beside it. Windows: the sidebar's icons.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../models/customizing.dart';
import '../models/hunt.dart';
import '../models/pokedex.dart';
import '../models/route_plan.dart';
import 'features.dart';
import 'hunts/hunt_cards.dart';
import 'look.dart';
import 'plans/plan_screen.dart';
import 'scope.dart';
import 'sprite_view.dart';

TabBarLayout tabLayout(AppStore s) {
  TabBarLayout.pageColors = readPageColors(s.local('pageColors'));
  return TabBarLayout.read(s.local(TabBarLayout.key));
}

const usualTypes = {
  BarTab.hunts: ['psychic'],
  BarTab.collection: ['grass', 'electric'],
  BarTab.dex: ['fire'],
  BarTab.stats: ['electric', 'fire'],
  BarTab.teams: ['flying'],
};

Color hexColor(String hex) => Color(0xff000000 | (int.tryParse(hex.replaceFirst('#', ''), radix: 16) ?? 0x888888));
String hexText(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

/// A tab's color on the bar. `dark`: what the bar stands on.
Color barColor(String hex, bool dark) {
  if (hex == TabBarLayout.plain) return dark ? Colors.white : Colors.black;
  // Yellow can't be read on white.
  return dark ? hexColor(hex) : shade(hexColor(hex), 0, .3);
}

// MARK: Icons

IconData tabIcon(BarTab t, {bool filled = false}) => switch (t) {
  BarTab.hunts => Sym.scope,
  BarTab.collection => filled && !onWindows ? Icons.auto_awesome : Sym.sparkles,
  BarTab.dex => filled && !onWindows ? Icons.menu_book : Sym.book,
  BarTab.stats => Sym.chart,
  BarTab.teams => filled ? Icons.groups : Icons.groups_outlined,
};

/// A tab's icon as the layout has it.
class TabIcon extends StatelessWidget {
  const TabIcon(this.layout, this.tab, {super.key, this.chosen = true, this.size = 28});
  final TabBarLayout layout;
  final BarTab tab;
  final bool chosen;
  final double size;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), icons = layout['icons'];
    final tinted = chosen
        ? icons != 'color' && icons != 'lights'
        : layout.allColored && (icons == 'standard' || icons == 'drawn');
    final color = tinted ? barColor(layout.hex(tab), look.dark) : look.primary;
    if (icons == 'standard') {
      return SizedBox.square(
        dimension: size,
        child: Icon(
          tabIcon(tab, filled: chosen),
          size: size * .86,
          color: color,
        ),
      );
    }
    final style = icons == 'color' || icons == 'lights' && chosen
        ? SymbolStyle.color
        : chosen && icons == 'drawn'
        ? SymbolStyle.fill
        : SymbolStyle.line;
    return SymbolView(layout.symbol(tab), style, color: color, size: size);
  }
}

enum SymbolStyle { line, fill, color }

class SymbolView extends StatelessWidget {
  const SymbolView(this.symbol, this.style, {super.key, this.color = Colors.white, this.size = 28});
  final TabSymbol symbol;
  final SymbolStyle style;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: SymbolPainter(symbol, style, color));
}

/// The tab bar's own symbols, drawn on a 28 x 28 field.
class SymbolPainter extends CustomPainter {
  SymbolPainter(this.symbol, this.style, this.color);
  final TabSymbol symbol;
  final SymbolStyle style;

  /// For line and fill.
  final Color color;

  static const _ink = Color(0xff1f1f1f),
      _red = Color(0xffff453a),
      _yellow = Color(0xffffd60a),
      _green = Color(0xff30d158);
  static const _gold = Color(0xffffcc1a);

  @override
  bool shouldRepaint(SymbolPainter old) => old.symbol != symbol || old.style != style || old.color != color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 28);
    // A layer of its own, so a shape can be cut out of it.
    canvas.saveLayer(const Rect.fromLTWH(-1, -1, 30, 30), Paint());
    final line = style == SymbolStyle.line, colored = style == SymbolStyle.color;
    var cutting = false;
    Paint paint(Color c) => Paint()
      ..color = c
      ..blendMode = cutting ? BlendMode.clear : BlendMode.srcOver;
    void fill(Path p, [Color? c]) => canvas.drawPath(p, paint(c ?? color));
    void stroke(Path p, [double w = 2, Color? c]) => canvas.drawPath(
      p,
      paint(c ?? color)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    void cut(VoidCallback body) {
      cutting = true;
      body();
      cutting = false;
    }

    Path circle(double x, double y, double r) => Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
    Path rect(double x, double y, double w, double h, double r) =>
        Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)));
    Path way(double x, double y, double x2, double y2) => Path()
      ..moveTo(x, y)
      ..lineTo(x2, y2);
    Path star(double x, double y, double r) {
      final p = Path()..moveTo(x, y - r);
      for (final (dx, dy) in [(r, 0.0), (0.0, r), (-r, 0.0), (0.0, -r)]) {
        p.quadraticBezierTo(x + dx * .12, y + dy * .12, x + dx, y + dy);
      }
      return p..close();
    }

    // What tells the balls apart, on the upper half.
    void marks(Color c, bool thin) {
      Path arc(double a, double b, double x, double y, double mx, double my) => Path()
        ..moveTo(a, b)
        ..quadraticBezierTo(mx, my, x, y);
      final w = thin ? 1.8 : 3.0;
      switch (symbol) {
        case TabSymbol.great:
          stroke(arc(7, 4.6, 9.6, 9.4, 9.4, 6.4), w, c);
          stroke(arc(21, 4.6, 18.4, 9.4, 18.6, 6.4), w, c);
        case TabSymbol.ultra:
          stroke(arc(10, 3, 9.4, 9, 10, 6), w, c);
          stroke(arc(18, 3, 18.6, 9, 18, 6), w, c);
        case TabSymbol.master:
          for (final x in [7.8, 20.2]) {
            fill(circle(x, 8, 2), c);
          }
        default:
      }
    }

    switch (symbol) {
      case TabSymbol.ball || TabSymbol.great || TabSymbol.ultra || TabSymbol.master:
        final body = circle(14, 14, 11.5);
        switch (style) {
          case SymbolStyle.line:
            stroke(body);
            stroke(way(2.5, 14, 9.5, 14));
            stroke(way(18.5, 14, 25.5, 14));
            stroke(circle(14, 14, 4));
            marks(color, true);
          case SymbolStyle.fill:
            fill(circle(14, 14, 12.5));
            cut(() {
              fill(rect(0, 12.8, 28, 2.4, 0));
              fill(circle(14, 14, 5.4));
              marks(color, true);
            });
            fill(circle(14, 14, 3.4));
          case SymbolStyle.color:
            canvas.save();
            canvas.clipPath(body);
            fill(rect(0, 14, 28, 14, 0), Colors.white);
            fill(rect(0, 0, 28, 14, 0), switch (symbol) {
              TabSymbol.great => const Color(0xff2978e6),
              TabSymbol.ultra => const Color(0xff383838),
              TabSymbol.master => const Color(0xff7a40bf),
              _ => const Color(0xffed3333),
            });
            marks(
              symbol == TabSymbol.ultra
                  ? _gold
                  : symbol == TabSymbol.great
                  ? _red
                  : const Color(0xfff273bf),
              false,
            );
            fill(rect(0, 12.7, 28, 2.6, 0), _ink);
            canvas.restore();
            stroke(body, 1.6, _ink);
            fill(circle(14, 14, 4.6), _ink);
            fill(circle(14, 14, 2.9), Colors.white);
        }
      case TabSymbol.dex:
        if (line) {
          stroke(rect(4.5, 2.5, 19, 23, 4));
          stroke(circle(10, 8.4, 2.5), 1.8);
          fill(circle(15.8, 7.4, 1.1));
          fill(circle(19.4, 7.4, 1.1));
          stroke(rect(8.5, 14.2, 11, 7, 1.6), 1.8);
        } else {
          fill(rect(3.5, 1.5, 21, 25, 4.8), colored ? const Color(0xffe02933) : null);
          if (colored) {
            fill(circle(9.8, 8, 3.8), Colors.white);
            fill(circle(9.8, 8, 2.9), const Color(0xff40b3ff));
            fill(circle(8.9, 7, .9), Colors.white);
            fill(circle(16, 6.6, 1.2), _yellow);
            fill(circle(19.8, 6.6, 1.2), _green);
            fill(rect(7.5, 14, 13, 8.6, 1.8), Colors.white);
            fill(rect(9, 15.4, 10, 5.8, 1), _ink);
          } else {
            cut(() {
              fill(circle(9.8, 8, 3));
              fill(circle(16, 6.8, 1.2));
              fill(circle(19.8, 6.8, 1.2));
              fill(rect(7.8, 14.2, 12.4, 8, 1.8));
            });
          }
        }
      case TabSymbol.sparkles:
        for (final (i, s) in [star(11.5, 15.5, 10.5), star(22, 6.6, 5), star(23, 22.4, 3.6)].indexed) {
          line && i == 0 ? stroke(s, 1.9) : fill(s, colored ? _gold : null);
        }
      case TabSymbol.target:
        final c = colored ? _red : null, w = line ? 2.0 : 2.8;
        stroke(circle(14, 14, 8.8), w, c);
        for (final (x, y, x2, y2) in [
          (14.0, 1.8, 14.0, 7.0),
          (14.0, 21.0, 14.0, 26.2),
          (1.8, 14.0, 7.0, 14.0),
          (21.0, 14.0, 26.2, 14.0),
        ]) {
          stroke(way(x, y, x2, y2), w, c);
        }
        fill(star(14, 14, line ? 4.4 : 5.6), colored ? _gold : null);
      case TabSymbol.egg:
        final p = Path()
          ..moveTo(14, 2.5)
          ..cubicTo(23, 4, 28, 25.5, 14, 25.5)
          ..cubicTo(0, 25.5, 5, 4, 14, 2.5)
          ..close();
        final spots = [circle(10.4, 11.6, 2.3), circle(17.6, 15.4, 2.8), circle(10.6, 20, 1.9)];
        switch (style) {
          case SymbolStyle.line:
            stroke(p);
            for (final s in spots) {
              stroke(s, 1.6);
            }
          case SymbolStyle.fill:
            fill(p);
            stroke(p);
            cut(() => spots.forEach(fill));
          case SymbolStyle.color:
            fill(p, const Color(0xfffff5d9));
            for (final s in spots) {
              fill(s, const Color(0xff59bf66));
            }
            stroke(p, 1.4, _ink);
        }
      case TabSymbol.grass:
        Path blade(double x0, double tx, double ty, double x1) => Path()
          ..moveTo(x0, 25)
          ..quadraticBezierTo(x0, 13, tx, ty)
          ..quadraticBezierTo(x1, 15, x1, 25)
          ..close();
        final back = [blade(5, 1.8, 9, 11), blade(17, 26.2, 9, 23)], front = blade(10, 14, 2.5, 18);
        for (final b in back) {
          line ? stroke(b, 1.9) : fill(b, colored ? const Color(0xff1a8038) : null);
        }
        switch (style) {
          case SymbolStyle.line:
            cut(() => fill(front));
            stroke(front, 1.9);
          case SymbolStyle.fill:
            cut(() => stroke(front, 2.4));
            fill(front);
          case SymbolStyle.color:
            fill(front, const Color(0xff40bf4d));
        }
      case TabSymbol.box:
        final cells = [for (int i = 0; i < 9; i++) rect(6.6 + (i % 3) * 5.3, 6.6 + (i ~/ 3) * 5.3, 4.2, 4.2, 1.2)];
        if (line) {
          stroke(rect(3, 3, 22, 22, 5));
          cells.forEach(fill);
        } else {
          fill(rect(2, 2, 24, 24, 6), colored ? const Color(0xff4da6f2) : null);
          if (colored) {
            for (final (i, p) in cells.indexed) {
              fill(
                p,
                i == 4
                    ? _yellow
                    : i.isEven
                    ? Colors.white
                    : const Color(0x73ffffff),
              );
            }
          } else {
            cut(() => cells.forEach(fill));
          }
        }
      case TabSymbol.badge:
        Path gon(double r) => Path()
          ..addPolygon([
            for (int i = 0; i < 8; i++)
              Offset(
                14 + math.cos(i * math.pi / 4 + math.pi / 8) * r,
                14 + math.sin(i * math.pi / 4 + math.pi / 8) * r,
              ),
          ], true);
        switch (style) {
          case SymbolStyle.line:
            stroke(gon(11.8));
            stroke(gon(5.4), 1.8);
          case SymbolStyle.fill:
            fill(gon(13));
            cut(() => stroke(gon(6.4), 2));
          case SymbolStyle.color:
            fill(gon(13), const Color(0xffcc8c1a));
            fill(gon(11), const Color(0xffffcc33));
            fill(gon(6), const Color(0xfffff2b3));
        }
      case TabSymbol.chart:
        for (final (b, c) in [
          (rect(3, 14, 5.6, 11, 1.8), _green),
          (rect(11.2, 8, 5.6, 17, 1.8), _yellow),
          (rect(19.4, 3, 5.6, 22, 1.8), _red),
        ]) {
          line ? stroke(b, 1.9) : fill(b, colored ? c : null);
        }
      case TabSymbol.team:
        for (final (x, y, c) in [
          (14.0, 7.0, _red),
          (7.0, 19.6, const Color(0xff0a84ff)),
          (21.0, 19.6, const Color(0xffbf5af2)),
        ]) {
          final b = circle(x, y, 5.6);
          if (line) {
            stroke(b, 1.8);
            fill(circle(x, y, 1.7));
          } else if (colored) {
            canvas.save();
            canvas.clipPath(b);
            fill(b, Colors.white);
            fill(rect(x - 6, y - 6, 12, 6, 0), c);
            canvas.restore();
            stroke(b, 1.2, _ink);
            stroke(way(x - 5, y, x + 5, y), 1.2, _ink);
            fill(circle(x, y, 1.8), _ink);
          } else {
            fill(b);
            cut(() {
              fill(rect(x - 6, y - .7, 12, 1.4, 0));
              fill(circle(x, y, 2.4));
            });
            fill(circle(x, y, 1.3));
          }
        }
    }
    canvas.restore();
    canvas.restore();
  }
}

// MARK: Shortcuts

IconData shortcutIcon(Shortcut s) => switch (s.raw) {
  'search' => Sym.search,
  'count' => Icons.add_circle,
  'hunt' => Sym.play,
  'newHunt' => Sym.scope,
  'today' => Icons.verified_outlined,
  'wishlist' => Sym.starFill,
  'newPlan' => Icons.map_outlined,
  'addCatch' => Sym.add,
  'addShiny' => Sym.sparkles,
  'fillBoxes' => Sym.checkCircle,
  'goals' => Sym.flag,
  'calendar' => Sym.calendar,
  'year' => Icons.auto_awesome_motion,
  'newTeam' => Icons.group_add,
  'importTeam' => Sym.download,
  _ => switch (s.tool) {
    final DexTool t => toolIcon(t),
    _ => s.plan != null ? Icons.map_outlined : Sym.game,
  },
};

/// None for a save file or plan that is gone.
String? shortcutName(AppStore s, Shortcut k) {
  if (k.save case final id?) {
    final p = s.data.profiles.where((p) => p['id'] == id).firstOrNull;
    return p == null ? null : profileTitle(p);
  }
  if (k.plan case final id?) return s.plans.where((p) => p.id == id).firstOrNull?.file.title;
  return k.name;
}

/// The hunt of the strip and of "Count +1".
Hunt? stripHunt(AppStore s) => StripChoice.read(s.local(StripChoice.key)).hunt(s.hunts);

/// The plan in use: the newest with something left to do.
RoutePlan? currentPlan(AppStore s) {
  final caught = normalCaught(s.records);
  return ([...s.plans]..sort((a, b) => b.importedAt.compareTo(a.importedAt)))
      .where((p) => !PlanProgress(file: p.file, checked: p.checked, caught: caught).isComplete)
      .firstOrNull;
}

/// Hands the shortcuts of the app's icon to Android's launcher or Windows' jump list.
Future<void> sendShortcuts(List<(Shortcut, String)> items) async {
  try {
    await const MethodChannel('poketracker/shortcuts').invokeMethod<void>('set', [
      for (final (k, name) in items)
        {'id': k.raw, 'name': name, if (!onWindows) 'icon': await _iconPicture(shortcutIcon(k))},
    ]);
  } on MissingPluginException {
    // Only the real app has it.
  }
}

/// The icon on a round field, as the launcher shows it.
Future<Uint8List> _iconPicture(IconData icon) async {
  const size = 144.0;
  final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
  canvas.drawCircle(const Offset(size / 2, size / 2), size / 2, Paint()..color = const Color(0xff332466));
  final text = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: 80, color: Colors.white),
    ),
  )..layout();
  text.paint(canvas, Offset((size - text.width) / 2, (size - text.height) / 2));
  final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

// MARK: The strip above the bar

class StripPlus extends StatelessWidget {
  const StripPlus(this.step, {super.key});
  final int step;
  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    alignment: Alignment.center,
    decoration: BoxDecoration(color: systemYellow, borderRadius: BorderRadius.circular(18)),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text('+$step', style: Txt.headline.on(Colors.black)),
    ),
  );
}

/// The left part, also for the picture under Customize.
class HuntStripInfo extends StatelessWidget {
  const HuntStripInfo({
    super.key,
    required this.pokemonID,
    required this.name,
    required this.encounters,
    required this.chance,
    required this.kind,
    required this.seconds,
  });
  final int pokemonID, encounters;
  final String name, kind;
  final double chance, seconds;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), number = Format.number(encounters);
    return Row(
      spacing: 8,
      children: [
        SpriteView(id: pokemonID, size: 40),
        if (kind == 'chance')
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(number, style: Txt.subheadline.bold)),
                      Text(Format.percent(chance), style: Txt.subheadline.on(look.secondary)),
                    ],
                  ),
                  LinearProgressIndicator(
                    value: chance.clamp(0, 1),
                    color: systemYellow,
                    backgroundColor: look.track(.2),
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ],
              ),
            ),
          )
        else ...[
          Text(number, style: Txt.title3.bold),
          Expanded(
            child: Text(
              kind == 'timer' ? Format.duration(seconds) : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Txt.subheadline.on(look.secondary),
            ),
          ),
        ],
      ],
    );
  }
}

class HuntStrip extends StatefulWidget {
  const HuntStrip(this.hunt, this.kind, {super.key});
  final Hunt hunt;
  final String kind;
  @override
  State<HuntStrip> createState() => _HuntStripState();
}

class _HuntStripState extends State<HuntStrip> {
  late final Timer ticker;
  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.kind == 'timer' && widget.hunt.isTimerRunning && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), h = widget.hunt;
    final timer = h.isTimerRunning ? 'Pause Timer' : 'Start Timer', timerIcon = h.isTimerRunning ? Sym.pause : Sym.play;
    DateTime last(Hunt h) => h.lastEncounterAt ?? h.startedAt;
    final others = [...currentHunts(s)]..sort((a, b) => last(b).compareTo(last(a)));
    final slots = h.isArea && h.slots.length > 1
        ? [...h.slots.where((v) => v.isTarget), ...h.slots.where((v) => !v.isTarget)]
        : null;
    return Padding(
      padding: const EdgeInsets.only(left: 10, right: 6),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Tap(
              radius: 20,
              onTap: () => openHunt(context, h),
              onMenu: (at) => openMenu(context, at, [
                if (others.length > 1) ...[
                  for (final o in others)
                    Item(
                      o.title,
                      null,
                      () => s.setLocal(StripChoice.key, StripChoice(o.id, DateTime.now()).raw),
                      on: o.id == h.id,
                    ),
                  const Item.line(),
                ],
                Item(timer, timerIcon, () => toggleTimer(context, h)),
                Item('Undo', Sym.undo, () => takeBack(context, h), enabled: canTakeBack(s, h)),
              ]),
              child: HuntStripInfo(
                pokemonID: h.pokemonID,
                name: h.title,
                encounters: h.encounters,
                chance: chanceNow(h),
                kind: widget.kind,
                seconds: h.elapsed(),
              ),
            ),
          ),
          if (widget.kind == 'timer')
            Tap(
              radius: 18,
              label: timer,
              onTap: () => toggleTimer(context, h),
              child: SizedBox(width: 38, height: 36, child: Icon(timerIcon, size: 20)),
            ),
          if (slots != null)
            MenuTap(
              radius: 18,
              tip: '+${h.increment}',
              items: () => [
                for (final v in slots)
                  Item(Pokedex.shared.name(v.pokemonID), null, () => countHunt(context, h, v.pokemonID)),
              ],
              child: StripPlus(h.increment),
            )
          else
            Tap(
              radius: 18,
              label: '+${h.increment}',
              onTap: () => countHunt(context, h, h.isArea ? h.slots.firstOrNull?.pokemonID : null),
              child: StripPlus(h.increment),
            ),
        ],
      ),
    );
  }
}

class PlanStripInfo extends StatelessWidget {
  const PlanStripInfo(this.title, this.state, {super.key});
  final String title, state;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Row(
      spacing: 10,
      children: [
        const Icon(Icons.map, size: 20, color: systemGreen),
        Expanded(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.subheadline.bold),
        ),
        Text(state, style: Txt.subheadline.on(Look.of(context).secondary)),
        const OpenArrow(),
      ],
    ),
  );
}

class PlanStrip extends StatelessWidget {
  const PlanStrip(this.open, {super.key});
  final ValueChanged<Shortcut> open;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), plan = currentPlan(s);
    if (plan == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text('No Open Plan', style: Txt.subheadline.on(Look.of(context).secondary)),
        ),
      );
    }
    final progress = PlanProgress(file: plan.file, checked: plan.checked, caught: normalCaught(s.records));
    final next = progress.nextStop;
    final (have, total) = progress.count();
    return Tap(
      radius: 24,
      onTap: () => open(Shortcut('plan.${plan.id}')),
      child: SizedBox(
        height: 48,
        child: PlanStripInfo(
          next == null ? plan.file.title : plan.file.steps[next.$1].stops[next.$2].title,
          '$have / $total',
        ),
      ),
    );
  }
}

/// The rounded field the strip and the extra button stand on.
class BarField extends StatelessWidget {
  const BarField({super.key, required this.child, this.width, this.height = 48});
  final Widget child;
  final double? width;
  final double height;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.alphaBlend(look.primary.withValues(alpha: look.dark ? .13 : .06), look.page),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: child,
    );
  }
}

/// What the extra button shows.
class SideIcon extends StatelessWidget {
  const SideIcon(this.layout, {super.key});
  final TabBarLayout layout;
  @override
  Widget build(BuildContext context) => switch (layout['side']) {
    'plus' => Text('+1', style: Txt.title3.heavy.on(Look.of(context).primary)),
    'hunt' => const SymbolView(TabSymbol.ball, SymbolStyle.color, size: 32),
    _ => Icon(shortcutIcon(layout.button ?? const Shortcut('search')), size: 24),
  };
}

// MARK: The bar

class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.tab,
    required this.open,
    required this.run,
    required this.again,
    this.small = false,
  });
  final BarTab tab;
  final ValueChanged<BarTab> open;
  final ValueChanged<Shortcut> run;

  /// The open tab was tapped and has no shortcut for it.
  final VoidCallback again;

  /// Shrunken while the page is scrolled.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context), layout = tabLayout(s), tabs = layout.tabs;
    final shortcuts = ShortcutSettings.read(s.local(ShortcutSettings.key));
    final hunt = stripHunt(s), active = currentHunts(s).length, strip = layout['strip'];
    final bar = NavigationBarTheme.of(context);

    Widget badge(BarTab t, Widget icon) => t != BarTab.hunts || layout['badge'] == 'off' || active == 0
        ? icon
        : Badge(
            backgroundColor: systemRed,
            textColor: Colors.white,
            label: layout['badge'] == 'number' ? Text('$active') : null,
            child: icon,
          );
    List<Item> menu(BarTab t) => [
      for (final k in shortcuts.hold(t))
        // The current hunt goes by its name, and only while there is one.
        if ((k.raw == 'hunt' ? hunt?.title : shortcutName(s, k)) case final name?)
          Item(name, shortcutIcon(k), () => run(k)),
    ];

    return Material(
      color: bar.backgroundColor ?? look.page,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (strip == 'plan' ? s.plans.isNotEmpty : strip != 'off' && hunt != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: BarField(
                  child: strip == 'plan' ? PlanStrip(run) : HuntStrip(hunt!, strip, key: ValueKey(hunt.id)),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeBottom: true,
                    child: NavigationBarTheme(
                      data: bar.copyWith(
                        labelTextStyle: WidgetStateProperty.resolveWith(
                          (states) => Txt.caption.semibold.on(
                            states.contains(WidgetState.selected) ? barColor(layout.hex(tab), look.dark) : look.primary,
                          ),
                        ),
                      ),
                      child: NavigationBar(
                        height: small || !layout.names ? 58 : 74,
                        labelBehavior: small || !layout.names
                            ? NavigationDestinationLabelBehavior.alwaysHide
                            : NavigationDestinationLabelBehavior.alwaysShow,
                        selectedIndex: math.max(0, tabs.indexOf(tab)),
                        onDestinationSelected: (i) {
                          if (tabs[i] != tab) return open(tabs[i]);
                          final k = shortcuts.again(tab);
                          k == null || shortcutName(s, k) == null ? again() : run(k);
                        },
                        destinations: [
                          for (final t in tabs)
                            GestureDetector(
                              onLongPressStart: layout.hold
                                  ? (d) => openMenu(
                                      context,
                                      Offset(d.globalPosition.dx, d.globalPosition.dy - 60),
                                      menu(t),
                                    )
                                  : null,
                              child: NavigationDestination(
                                tooltip: '',
                                label: t.title,
                                icon: badge(t, TabIcon(layout, t, chosen: false, size: 26)),
                                selectedIcon: badge(t, TabIcon(layout, t, size: 26)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (layout['side'] != 'off')
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Tap(
                      radius: 28,
                      label: layout['side'] == 'plus' ? 'Count +1' : shortcutName(s, layout.button!) ?? 'Global Search',
                      onTap: () =>
                          run(shortcutName(s, layout.button!) == null ? const Shortcut('search') : layout.button!),
                      child: BarField(width: small ? 46 : 54, height: small ? 46 : 54, child: SideIcon(layout)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
