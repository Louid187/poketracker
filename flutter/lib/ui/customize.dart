// Port of CustomizePage.swift and TabBarPage.swift: everything that can be set the own way, behind one tile each.
// Windows has a sidebar, so its page has the order, icons and colors only; no vibration and no swipes with a mouse.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/customizing.dart';
import '../models/pokedex.dart';
import 'app_icon_screen.dart';
import 'controls.dart';
import 'features.dart';
import 'hunts/hunt_cards.dart';
import 'hunts/hunt_counter_screen.dart';
import 'look.dart';
import 'scope.dart';
import 'sprite_view.dart';
import 'stats_screen.dart' show ColorTile, tileBlue, tileGreen, tilePurple;
import 'tabs.dart';

const _types = ['psychic', 'fairy'];

class CustomizePage extends StatelessWidget {
  const CustomizePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context), layout = tabLayout(s);
    final shortcuts = ShortcutSettings.read(s.local(ShortcutSettings.key));
    final start = s.local('startPage'), vibration = s.local('countVibration'), sound = s.local('countSound');
    final left = swipeOf(s, swipeLeft), right = swipeOf(s, swipeRight);
    final silent = sound != 'low' && sound != 'high';
    String order(PageParts p) => s.local(p.key).isEmpty ? 'Usual Order' : 'Your Order';

    Widget icons(List<IconData> list) => SizedBox(
      height: 40,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(spacing: 9, children: [for (final i in list.take(5)) Icon(i, size: 20)]),
      ),
    );
    Widget icon(IconData i) => SizedBox(height: 40, child: Icon(i, size: 30));
    Widget tile(Widget page, String title, String state, Color color, Widget picture) => ColorTile(
      color: color,
      height: 122,
      onTap: () => openPage<void>(context, page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          picture,
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title, style: Txt.headline),
          ),
          Opacity(
            opacity: .8,
            child: Text(state, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.caption.bold),
          ),
        ],
      ),
    );
    final colors = readPageColors(s.local('pageColors'));
    final tiles = [
      if (!onWindows)
        tile(
          const TabShortcutsPage(),
          'Tab Shortcuts',
          layout.hold ? 'Hold or Tap a Tab' : 'Tap a Tab Again',
          tilePurple,
          icons([for (final k in shortcuts.hold(BarTab.hunts)) shortcutIcon(k)]),
        ),
      tile(
        const IconShortcutsPage(),
        'App Icon Shortcuts',
        onWindows ? 'Right-Click in the Taskbar' : "Hold the App's Icon",
        tileBlue,
        icons([for (final k in shortcuts.atHome) shortcutIcon(k)]),
      ),
      tile(
        const StartPagePage(),
        'Start Page',
        start == 'hunt' ? 'Current Hunt' : startTab(start).title,
        tileGreen,
        icon(Icons.home),
      ),
      if (look.colored)
        tile(
          const PageColorsPage(),
          'Page Colors',
          colors.isEmpty ? 'As Usual' : 'Your Own',
          const Color(0xff333333),
          SizedBox(
            height: 40,
            child: Row(
              spacing: 5,
              children: [
                for (final t in PageColorsPage.pages)
                  _PagePicture(colors[t.name] == null ? usualTypes[t]! : [colors[t.name]!], const Size(26, 38), 6),
              ],
            ),
          ),
        ),
      tile(
        const HuntsPagePage(),
        'Hunts Page',
        order(PageParts.hunts),
        const Color.fromRGBO(158, 71, 13, 1),
        icon(Icons.view_agenda),
      ),
      tile(
        const HuntScreenPage(),
        'Hunt Screen',
        '${PartList(PageParts.boxes, s.local(PageParts.boxes.key)).shown.length} Boxes',
        const Color.fromRGBO(128, 31, 41, 1),
        icon(Icons.pin),
      ),
      tile(
        const CountingPage(),
        'Counting',
        onWindows
            ? (silent ? 'Silent' : 'Sound')
            : vibration == 'off'
            ? (silent ? 'Silent' : 'Sound')
            : silent
            ? '${vibration == 'strong' ? 'Strong' : 'Light'} Vibration'
            : 'Vibration and Sound',
        const Color.fromRGBO(120, 85, 10, 1),
        SizedBox(height: 40, child: Text('+1', style: Txt.title.heavy)),
      ),
      if (!onWindows)
        tile(
          const SwipesPage(),
          'Hunt Swipes',
          left == 'none' && right == 'none' ? 'Off' : 'Left and Right',
          const Color.fromRGBO(13, 102, 115, 1),
          icons([swipeIcon(left), Icons.swipe, swipeIcon(right)]),
        ),
      tile(
        const PokemonPagePage(),
        'Pokémon Page',
        order(PageParts.pokemon),
        const Color.fromRGBO(115, 82, 26, 1),
        SpriteView(id: 25, size: 42),
      ),
    ];
    return OpenPage(
      title: 'Customize',
      types: _types,
      children: [
        const SizedBox(height: 10),
        tile(
          const TabBarPage(),
          onWindows ? 'Sidebar' : 'Tab Bar',
          onWindows ? 'Order, Icons and Colors' : 'Tabs, Icons and Colors',
          const Color.fromRGBO(140, 31, 102, 1),
          SizedBox(height: 40, child: TabIcons(layout)),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (_, size) {
            // With an odd number the last one takes the whole width.
            final columns = size.maxWidth >= 640 ? 3 : 2, w = (size.maxWidth - 8 * (columns - 1)) / columns;
            final rest = tiles.length % columns;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, t) in tiles.indexed)
                  SizedBox(
                    width: rest != 0 && i >= tiles.length - rest
                        ? (size.maxWidth - 8 * (rest - 1)) / rest - .01
                        : w - .01,
                    child: t,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// A page behind one of the tiles, with the way back to the default at its end.
class _CustomPage extends StatelessWidget {
  const _CustomPage(this.title, {required this.reset, required this.children, this.bottom});
  final String title;

  /// null = nothing was changed.
  final VoidCallback? reset;
  final List<Widget> children;
  final Widget? bottom;
  @override
  Widget build(BuildContext context) => OpenPage(
    title: title,
    types: _types,
    bottom: bottom,
    children: [
      const SizedBox(height: 10),
      for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 8), child: c),
      const SizedBox(height: 12),
      Center(
        child: TextButton(
          onPressed: reset,
          child: Text('Back to Default', style: Txt.headline.on(systemRed.withValues(alpha: reset == null ? .35 : 1))),
        ),
      ),
      const SizedBox(height: 16),
    ],
  );
}

/// A bold line that says what can be done here.
class _HowTo extends StatelessWidget {
  const _HowTo(this.text, this.icon);
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      spacing: 8,
      children: [
        Icon(icon, size: 18),
        Expanded(child: Text(text, style: Txt.subheadline.semibold)),
      ],
    ),
  );
}

/// A field to choose, outlined when it is chosen.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.on,
    required this.onTap,
    required this.child,
    this.label,
    this.height,
    this.radius = 14,
  });
  final bool on;
  final VoidCallback onTap;
  final Widget child;
  final String? label;
  final double? height;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      selected: on,
      child: Tap(
        radius: radius,
        label: label,
        onTap: onTap,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: look.box(.1), borderRadius: BorderRadius.circular(radius)),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: on ? look.mark : Colors.transparent, width: 3),
          ),
          child: IconTheme.merge(
            data: IconThemeData(color: look.ink),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: look.ink),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A row with a symbol to choose, or what is chosen, leading to the list of choices.
class _SymbolRow extends StatelessWidget {
  const _SymbolRow(this.name, this.icon, this.onTap, {this.on = false, this.leads = false});
  final String name;
  final IconData icon;
  final VoidCallback onTap;
  final bool on, leads;
  @override
  Widget build(BuildContext context) => _Choice(
    on: on,
    onTap: onTap,
    height: 50,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        spacing: 12,
        children: [
          SizedBox(width: 26, child: Icon(icon, size: 21)),
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.headline),
          ),
          if (on) Icon(Sym.check, size: 20),
          if (leads) const OpenArrow(),
        ],
      ),
    ),
  );
}

Widget _switch(String title, bool on, ValueChanged<bool> change) => ToggleRow(
  title: Text(title, style: Txt.headline),
  value: on,
  onChanged: change,
);

// MARK: Rows to drag

/// Rows with a handle at the right to drag them into another order.
class _MoveRows extends StatelessWidget {
  const _MoveRows({required this.order, required this.name, required this.row, required this.change});
  final List<String> order;
  final String Function(String) name;
  final List<Widget> Function(String) row;
  final ValueChanged<List<String>> change;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    void put(int from, int to) {
      if (to < 0 || to >= order.length) return;
      final id = order[from];
      change(
        [...order]
          ..removeAt(from)
          ..insert(to, id),
      );
    }

    return ReorderableListView(
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: put,
      proxyDecorator: (child, _, _) => Material(color: Colors.transparent, child: child),
      children: [
        for (final (i, id) in order.indexed)
          Padding(
            key: ValueKey(id),
            padding: const EdgeInsets.only(bottom: 6),
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                color: Color.alphaBlend(look.box(.1), look.page),
                borderRadius: BorderRadius.circular(14),
              ),
              child: IconTheme.merge(
                data: IconThemeData(color: look.ink),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: look.ink),
                  child: Row(
                    children: [
                      ...row(id),
                      ReorderableDragStartListener(
                        index: i,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: Semantics(
                            label: 'Move ${name(id)}',
                            onIncrease: () => put(i, i - 1),
                            onDecrease: () => put(i, i + 1),
                            child: const SizedBox(
                              width: 50,
                              height: 50,
                              child: Opacity(opacity: .6, child: Icon(Icons.drag_handle, size: 22)),
                            ),
                          ),
                        ),
                      ),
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

const _partIcons = <String, IconData>{
  'odds': Icons.casino,
  'now': Icons.percent,
  'hour': Icons.speed,
  'half': Icons.hourglass_bottom,
  'most': Icons.hourglass_top,
  'time': Icons.timer,
  'today': Icons.wb_sunny_outlined,
  'active': Icons.my_location,
  'tiles': Icons.grid_view,
  'plans': Icons.map_outlined,
  'completed': Icons.verified_outlined,
  'onHold': Icons.pause_circle_outline,
  'catches': Icons.check_circle_outline,
  'battle': Icons.bar_chart,
  'evolutions': Icons.arrow_circle_right_outlined,
  'details': Icons.info_outline,
  'entry': Icons.format_quote,
  'places': Icons.place_outlined,
};

/// The parts of a page: drag to move, tap the eye to hide.
class _PartEditor extends StatelessWidget {
  const _PartEditor(this.parts);
  final PageParts parts;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), list = PartList(parts, s.local(parts.key));
    void save() => s.setLocal(parts.key, list.raw);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        const _HowTo('Drag to move, tap the eye to hide', Icons.swap_vert),
        _MoveRows(
          order: list.order,
          name: (p) => parts.names[p]!,
          change: (order) {
            list.order
              ..clear()
              ..addAll(order);
            save();
          },
          row: (p) {
            final on = !list.hidden.contains(p);
            return [
              const SizedBox(width: 14),
              Expanded(
                child: Opacity(
                  opacity: on ? 1 : .45,
                  child: Row(
                    spacing: 12,
                    children: [
                      SizedBox(
                        width: 26,
                        child: Icon(parts == PageParts.pokemon && p == 'odds' ? Sym.sparkles : _partIcons[p], size: 21),
                      ),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(parts.names[p]!, style: Txt.headline),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!parts.always.contains(p))
                Tap(
                  radius: 14,
                  label: 'Show ${parts.names[p]}',
                  onTap: () {
                    on ? list.hidden.add(p) : list.hidden.remove(p);
                    save();
                  },
                  child: SizedBox(
                    width: 46,
                    height: 50,
                    child: Opacity(
                      opacity: on ? 1 : .45,
                      child: Icon(on ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 21),
                    ),
                  ),
                ),
            ];
          },
        ),
      ],
    );
  }
}

/// Shortcuts to drag, take out and add.
class _ShortcutList extends StatelessWidget {
  const _ShortcutList(this.all, this.most, this.change);
  final List<Shortcut> all;
  final int most;
  final ValueChanged<List<Shortcut>> change;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // One for a save file or plan that is gone isn't shown and goes with the next change.
    final names = {for (final k in all) k.raw: ?shortcutName(s, k)}, list = names.keys.toList();
    void put(Iterable<String> raws) => change([for (final r in raws) Shortcut(r)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        _MoveRows(
          order: list,
          name: (r) => names[r]!,
          change: put,
          row: (r) => [
            Tap(
              radius: 14,
              label: 'Remove ${names[r]}',
              onTap: () => put(list.where((v) => v != r)),
              child: const SizedBox(
                width: 44,
                height: 50,
                child: Icon(Icons.remove_circle, color: systemRed, size: 22),
              ),
            ),
            SizedBox(width: 26, child: Icon(shortcutIcon(Shortcut(r)), size: 21)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(names[r]!, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.headline),
            ),
          ],
        ),
        if (list.length < most)
          wideButton(
            'Add a Shortcut',
            Sym.add,
            () => openPage<void>(
              context,
              ShortcutPicker(
                title: 'Add a Shortcut',
                hidden: list.toSet(),
                choose: (k) => k == null ? null : put([...list, k.raw]),
              ),
            ),
          )
        else
          _HowTo('$most at most. Remove one to add another', Sym.checkCircle),
      ],
    );
  }
}

/// Everything the app can open or do, to choose one.
class ShortcutPicker extends StatelessWidget {
  const ShortcutPicker({
    super.key,
    required this.title,
    required this.choose,
    this.hidden = const {},
    this.chosen,
    this.none = false,
  });
  final String title;
  final Set<String> hidden;
  final String? chosen;

  /// "Back to the Top" stands first.
  final bool none;
  final ValueChanged<Shortcut?> choose;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), known = Shortcut.groups.entries.toList();
    final plans = [...s.plans]..sort((a, b) => b.importedAt.compareTo(a.importedAt));
    final groups = [
      for (final g in known.take(2)) (g.key, g.value),
      ('Save Files', [for (final p in s.data.profiles) Shortcut('save.${p['id']}')]),
      ('Route Plans', [for (final p in plans) Shortcut('plan.${p.id}')]),
      for (final g in known.skip(2)) (g.key, g.value),
    ];
    void pick(Shortcut? k) {
      choose(k);
      Navigator.pop(context);
    }

    return OpenPage(
      title: title,
      types: _types,
      children: [
        const SizedBox(height: 10),
        if (none) _SymbolRow('Back to the Top', Icons.vertical_align_top, () => pick(null), on: chosen == null),
        for (final (name, all) in groups)
          if (all.where((k) => !hidden.contains(k.raw)).toList() case final items when items.isNotEmpty) ...[
            DexHeading(name),
            for (final k in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _SymbolRow(shortcutName(s, k) ?? '', shortcutIcon(k), () => pick(k), on: chosen == k.raw),
              ),
          ],
        const SizedBox(height: 16),
      ],
    );
  }
}

// MARK: Tab bar

/// The icons of a layout, the first one chosen.
class TabIcons extends StatelessWidget {
  const TabIcons(this.layout);
  final TabBarLayout layout;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [for (final t in layout.tabs) TabIcon(layout, t, chosen: t == layout.tabs.first)],
      ),
    ),
  );
}

/// Seven colors and any other.
class ColorDots extends StatelessWidget {
  const ColorDots(this.hex, this.name, this.choose, {super.key});
  final String hex, name;
  final ValueChanged<String> choose;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), other = !TabBarLayout.palette.any((c) => c.$2 == hex);
    Widget dot(bool on, String label, VoidCallback tap, BoxDecoration field, [Widget? child]) => Expanded(
      child: Semantics(
        selected: on,
        child: Tap(
          radius: 22,
          label: label,
          tip: onWindows ? label : null,
          onTap: tap,
          child: SizedBox(
            height: 44,
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: on ? look.mark : Colors.transparent, width: 3),
                ),
                child: DecoratedBox(decoration: field, child: child),
              ),
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        for (final (label, value) in TabBarLayout.palette)
          dot(
            value == hex,
            label,
            () => choose(value),
            BoxDecoration(
              shape: BoxShape.circle,
              color: hexColor(value),
              border: value == TabBarLayout.plain ? Border.all(color: Colors.grey.withValues(alpha: .4)) : null,
            ),
          ),
        dot(
          other,
          'Other Color',
          () async {
            final c = await showDialog<Color>(context: context, builder: (_) => _ColorPicker(name, hexColor(hex)));
            if (c != null) choose(hexText(c));
          },
          BoxDecoration(
            shape: BoxShape.circle,
            color: other ? hexColor(hex) : null,
            gradient: other
                ? null
                : const SweepGradient(
                    colors: [
                      Colors.red,
                      Colors.yellow,
                      Colors.green,
                      Colors.cyan,
                      Colors.blue,
                      Colors.purple,
                      Colors.red,
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _ColorPicker extends StatefulWidget {
  const _ColorPicker(this.title, this.start);
  final String title;
  final Color start;
  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late HSVColor color = HSVColor.fromColor(widget.start);
  @override
  Widget build(BuildContext context) {
    Widget slider(String name, double value, double max, HSVColor Function(double) change) => Row(
      children: [
        SizedBox(width: 82, child: Text(name, style: Txt.subheadline)),
        Expanded(
          child: Slider(
            value: value.clamp(0, max),
            max: max,
            label: name,
            onChanged: (v) => setState(() => color = change(v)),
          ),
        ),
      ],
    );
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 56,
              decoration: BoxDecoration(color: color.toColor(), borderRadius: BorderRadius.circular(14)),
            ),
            const SizedBox(height: 10),
            slider('Color', color.hue, 360, color.withHue),
            slider('Strength', color.saturation, 1, color.withSaturation),
            slider('Brightness', color.value, 1, color.withValue),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, color.toColor()), child: const Text('Done')),
      ],
    );
  }
}

/// Everything about the tab bar, with the bar itself always in sight at the bottom.
class TabBarPage extends StatefulWidget {
  const TabBarPage({super.key});
  @override
  State<TabBarPage> createState() => _TabBarPageState();
}

class _TabBarPageState extends State<TabBarPage> {
  /// The tab whose symbol and color are shown.
  BarTab tab = BarTab.hunts;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), l = tabLayout(s), icons = l['icons'], coloring = l['coloring'];
    if (!l.tabs.contains(tab)) tab = BarTab.hunts;
    void put(TabBarLayout v) => s.setLocal(TabBarLayout.key, v.raw);
    void edit(void Function(TabBarLayout v) run) {
      final v = l.copy();
      run(v);
      put(v);
    }

    Widget grid(int columns, double space, List<Widget> children) => LayoutBuilder(
      builder: (_, size) {
        final w = (size.maxWidth - space * (columns - 1)) / columns - .01;
        return Wrap(
          spacing: space,
          runSpacing: space,
          children: [for (final c in children) SizedBox(width: w, child: c)],
        );
      },
    );
    Widget ready(String name, TabBarLayout v, bool on) => _Choice(
      on: on,
      radius: 16,
      onTap: () => put(v),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        child: Column(
          spacing: 6,
          children: [
            SizedBox(height: 28, child: TabIcons(v)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(name, style: Txt.subheadline.bold),
            ),
          ],
        ),
      ),
    );
    Widget style(String name, String icons) {
      final v = l.copy();
      v['icons'] = icons;
      return ready(name, v, l['icons'] == icons);
    }

    Widget segments(String key, List<(String, String)> options, [VoidCallback? before]) => OpenSegments<String>(
      options: options,
      shown: l[key],
      choose: (v) {
        before?.call();
        edit((n) => n[key] = v);
      },
    );
    // Several names don't fit beside each other on a phone.
    Widget chips(String key, List<(String, String)> options, [void Function(String)? before]) => grid(2, 8, [
      for (final (id, name) in options)
        _Choice(
          on: l[key] == id,
          height: 44,
          onTap: () {
            before?.call(id);
            edit((n) => n[key] = id);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(name, style: Txt.subheadline.semibold),
            ),
          ),
        ),
    ]);
    void message(String text) => toast(context, text);

    final readyMade = <Widget>[for (final (name, v) in TabBarLayout.ready) ready(name, v, l == v)];
    return _CustomPage(
      onWindows ? 'Sidebar' : 'Tab Bar',
      reset: s.local(TabBarLayout.key).isEmpty ? null : () => s.setLocal(TabBarLayout.key, ''),
      bottom: _BarPreview(l, tab, (t) => setState(() => tab = t)),
      children: [
        const DexHeading('Ready-Made'),
        grid(2, 8, readyMade),
        const DexHeading('Your Tabs'),
        const _HowTo('Drag a tab to move it, tap it to change it', Icons.swap_horiz),
        _TabOrder(l, tab, (t) => setState(() => tab = t), (order) => edit((n) => n.tabs = order)),
        if (icons != 'standard') ...[
          DexHeading('Icon for ${tab.title}'),
          grid(7, 6, [
            for (final k in TabSymbol.values)
              Builder(
                builder: (c) {
                  final on = l.symbol(tab) == k, look = Look.of(c);
                  return Semantics(
                    selected: on,
                    child: Tap(
                      radius: 12,
                      label: k.title,
                      tip: onWindows ? k.title : null,
                      onTap: () => edit((n) => n.setSymbol(tab, k)),
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: on ? look.chosen : look.box(.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: SymbolView(
                          k,
                          icons == 'drawn' ? SymbolStyle.fill : SymbolStyle.color,
                          color: on ? look.onChosen : look.ink,
                        ),
                      ),
                    ),
                  );
                },
              ),
          ]),
        ],
        if (coloring == 'each' && icons != 'color' && (icons != 'lights' || l.names)) ...[
          DexHeading('Color for ${tab.title}'),
          ColorDots(l.hex(tab), 'Color for ${tab.title}', (v) => edit((n) => n.setHex(tab, v))),
        ],
        if (!onWindows) _switch('Show Names', l.names, (v) => edit((n) => n.names = v)),
        _switch('Show a Teams Tab', l.tabs.contains(BarTab.teams), (v) {
          if (!onWindows && v && l['side'] != 'off') message('Five fit in the bar. The extra button is now off.');
          edit((n) => n.setTeams(v));
        }),
        const DexHeading('Icon Style'),
        grid(2, 8, [
          style('One Color', 'drawn'),
          style('Full Color', 'color'),
          style('Full Color When Open', 'lights'),
          style('Simple', 'standard'),
        ]),
        const DexHeading('Colors'),
        segments('coloring', const [('each', 'One per Tab'), ('one', 'Same for All'), ('page', 'Like the Pages')]),
        if (coloring == 'one') ColorDots(l['color'], 'Color', (v) => edit((n) => n['color'] = v)),
        if (icons == 'drawn' || icons == 'standard')
          _switch('Color Only the Open Tab', !l.allColored, (v) => edit((n) => n.allColored = !v)),
        if (!onWindows) ...[
          const DexHeading('Above the Tabs'),
          chips('strip', const [
            ('off', 'Nothing'),
            ('count', 'Hunt Count'),
            ('timer', 'Hunt Timer'),
            ('chance', 'Hunt Chance'),
            ('plan', 'Route Plan'),
          ]),
          const DexHeading('Extra Button'),
          chips(
            'side',
            const [('off', 'None'), ('search', 'Search'), ('plus', 'Count +1'), ('hunt', 'New Hunt'), ('own', 'Other')],
            (v) {
              if (v != 'off' && l.tabs.contains(BarTab.teams))
                message('Five fit in the bar. The Teams tab is now off.');
            },
          ),
          if (l['side'] == 'own')
            _SymbolRow(
              shortcutName(s, l.button!) ?? 'Global Search',
              shortcutIcon(l.button!),
              () => openPage<void>(
                context,
                ShortcutPicker(
                  title: 'Extra Button',
                  chosen: l.button!.raw,
                  choose: (k) => k == null ? null : edit((n) => n.setButton(k)),
                ),
              ),
              leads: true,
            ),
          const DexHeading('Active Hunts on the Hunts Tab'),
          segments('badge', const [('off', 'Hidden'), ('dot', 'Red Dot'), ('number', 'Number')]),
          const DexHeading('When You Scroll'),
          chips('shrink', const [
            ('never', 'Keep Full Size'),
            ('down', 'Shrink on the Way Down'),
            ('up', 'Shrink on the Way Up'),
          ]),
        ],
        DexHeading(onWindows ? 'Share Your Sidebar' : 'Share Your Tab Bar'),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: wideButton('Copy Mine', Sym.copy, () {
                Clipboard.setData(ClipboardData(text: l.code));
                message('Copied. Send it to a friend, who can paste it here.');
              }),
            ),
            Expanded(
              child: wideButton("Paste a Friend's", Sym.paste, () async {
                final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
                final v = TabBarLayout.fromCode(text);
                if (!context.mounted) return;
                v == null ? message("Copy a friend's tab bar first.") : put(v);
              }),
            ),
          ],
        ),
      ],
    );
  }
}

/// The tabs beside each other: a tap chooses one, dragging moves it.
class _TabOrder extends StatefulWidget {
  const _TabOrder(this.layout, this.tab, this.choose, this.change);
  final TabBarLayout layout;
  final BarTab tab;
  final ValueChanged<BarTab> choose;
  final ValueChanged<List<BarTab>> change;
  @override
  State<_TabOrder> createState() => _TabOrderState();
}

class _TabOrderState extends State<_TabOrder> {
  List<BarTab> order = [];
  BarTab? held;
  double x = 0;
  static const height = 80.0;

  List<BarTab> moved(BarTab t, int by) {
    final l = widget.layout.copy();
    l.move(t, l.tabs.indexOf(t) + by);
    return l.tabs;
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), tabs = held == null ? widget.layout.tabs : order;
    return LayoutBuilder(
      builder: (_, size) {
        final w = size.maxWidth / tabs.length;
        Widget tab(BarTab t) {
          final on = held == t;
          return AnimatedPositioned(
            key: ValueKey(t),
            duration: Duration(milliseconds: on ? 0 : 160),
            left: on ? (x - w / 2).clamp(0, size.maxWidth - w) : tabs.indexOf(t) * w,
            width: w,
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: GestureDetector(
                onHorizontalDragStart: (d) => setState(() {
                  order = widget.layout.tabs;
                  held = t;
                  x = (order.indexOf(t) + .5) * w;
                  widget.choose(t);
                }),
                onHorizontalDragUpdate: (d) => setState(() {
                  x += d.delta.dx;
                  final to = (x / w).floor().clamp(0, order.length - 1);
                  if (to != order.indexOf(t)) {
                    HapticFeedback.selectionClick();
                    order = [...order]
                      ..remove(t)
                      ..insert(to, t);
                  }
                }),
                onHorizontalDragEnd: (_) => setState(() {
                  held = null;
                  widget.change(order);
                }),
                onHorizontalDragCancel: () => setState(() => held = null),
                child: Semantics(
                  onIncrease: () => widget.change(moved(t, 1)),
                  onDecrease: () => widget.change(moved(t, -1)),
                  child: _Choice(
                    on: t == widget.tab,
                    label: t.title,
                    onTap: () => widget.choose(t),
                    child: ColoredBox(
                      color: on ? look.box(.15) : Colors.transparent,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 2,
                        children: [
                          TabIcon(widget.layout, t),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(t.title, style: Txt.caption.bold),
                            ),
                          ),
                          const Opacity(opacity: .5, child: Icon(Icons.drag_handle, size: 14)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return SizedBox(
          height: height,
          child: Stack(
            children: [
              for (final t in BarTab.values)
                if (tabs.contains(t) && t != held) tab(t),
              if (held != null) tab(held!),
            ],
          ),
        );
      },
    );
  }
}

/// A picture of the bar as it is set; a tap chooses the tab.
class _BarPreview extends StatelessWidget {
  const _BarPreview(this.layout, this.tab, this.choose);
  final TabBarLayout layout;
  final BarTab tab;
  final ValueChanged<BarTab> choose;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context), hunt = stripHunt(s), strip = layout['strip'];
    final field = Color.alphaBlend(look.primary.withValues(alpha: look.dark ? .1 : .05), look.page);
    Widget button(BarTab t) {
      final on = t == tab;
      return Expanded(
        child: Tap(
          radius: 24,
          label: t.title,
          onTap: () => choose(t),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? look.primary.withValues(alpha: .13) : null,
              borderRadius: BorderRadius.circular(onWindows ? 8 : 27),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 1,
              children: [
                Badge(
                  isLabelVisible: !onWindows && t == BarTab.hunts && layout['badge'] != 'off',
                  backgroundColor: systemRed,
                  textColor: Colors.white,
                  label: layout['badge'] == 'number' ? Text('${currentHunts(s).length.clamp(1, 999)}') : null,
                  child: TabIcon(layout, t, chosen: on, size: 26),
                ),
                if (layout.names || onWindows)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      t.title,
                      style: Txt.caption2.semibold.on(on ? barColor(layout.hex(t), look.dark) : look.primary),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: look.page,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              if (!onWindows && strip != 'off')
                IgnorePointer(
                  child: BarField(
                    child: strip == 'plan'
                        ? const PlanStripInfo('Next Stop', '24 / 60')
                        : Padding(
                            padding: const EdgeInsets.only(left: 10, right: 6),
                            child: Row(
                              spacing: 8,
                              children: [
                                Expanded(
                                  child: HuntStripInfo(
                                    pokemonID: hunt?.pokemonID ?? 4,
                                    name: hunt?.title ?? Pokedex.shared.name(4),
                                    encounters: hunt?.encounters ?? 1204,
                                    chance: hunt == null ? .255 : chanceNow(hunt),
                                    kind: strip,
                                    seconds: hunt?.elapsed() ?? 5025,
                                  ),
                                ),
                                if (strip == 'timer') Icon(Sym.play, size: 20),
                                StripPlus(hunt?.increment ?? 1),
                              ],
                            ),
                          ),
                  ),
                ),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Container(
                      height: 62,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: field, borderRadius: BorderRadius.circular(onWindows ? 10 : 31)),
                      child: Row(children: [for (final t in layout.tabs) button(t)]),
                    ),
                  ),
                  if (!onWindows && layout['side'] != 'off') BarField(width: 62, height: 62, child: SideIcon(layout)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// MARK: The other pages

class TabShortcutsPage extends StatefulWidget {
  const TabShortcutsPage({super.key});
  @override
  State<TabShortcutsPage> createState() => _TabShortcutsPageState();
}

class _TabShortcutsPageState extends State<TabShortcutsPage> {
  BarTab tab = BarTab.hunts;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), layout = tabLayout(s);
    if (!layout.tabs.contains(tab)) tab = BarTab.hunts;
    final settings = ShortcutSettings.read(s.local(ShortcutSettings.key)), again = settings.again(tab);
    void save() => s.setLocal(ShortcutSettings.key, settings.raw);
    String raws(List<Shortcut> l) => l.map((k) => k.raw).join(',');
    final usual = BarTab.values.every(
      (t) => settings.again(t) == null && raws(settings.hold(t)) == raws(ShortcutSettings.usual(t)),
    );
    final name = again == null ? null : shortcutName(s, again);
    return _CustomPage(
      'Tab Shortcuts',
      reset: usual
          ? null
          : () {
              for (final t in BarTab.values) {
                settings
                  ..setHold(t, ShortcutSettings.usual(t))
                  ..setAgain(t, null);
              }
              save();
            },
      children: [
        const _HowTo('Choose a tab, then set its shortcuts', Icons.touch_app),
        Row(
          spacing: 6,
          children: [
            for (final t in layout.tabs)
              Expanded(
                child: _Choice(
                  on: t == tab,
                  label: t.title,
                  height: 64,
                  onTap: () => setState(() => tab = t),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 3,
                    children: [
                      TabIcon(layout, t),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(t.title, style: Txt.caption.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        DexHeading("Tap ${tab.title} Again While It's Open"),
        _SymbolRow(
          name ?? 'Back to the Top',
          name == null ? Icons.vertical_align_top : shortcutIcon(again!),
          () => openPage<void>(
            context,
            ShortcutPicker(
              title: 'Tap Again',
              chosen: again?.raw,
              none: true,
              choose: (k) {
                settings.setAgain(tab, k);
                save();
              },
            ),
          ),
          leads: true,
        ),
        const DexHeading('Hold a Tab'),
        _switch('Hold a Tab for Shortcuts', layout.hold, (v) {
          layout.hold = v;
          s.setLocal(TabBarLayout.key, layout.raw);
        }),
        if (layout.hold) ...[
          Text('When You Hold ${tab.title}', style: Txt.headline),
          _ShortcutList(settings.hold(tab), ShortcutSettings.most, (list) {
            settings.setHold(tab, list);
            save();
          }),
        ],
      ],
    );
  }
}

class IconShortcutsPage extends StatefulWidget {
  const IconShortcutsPage({super.key});
  @override
  State<IconShortcutsPage> createState() => _IconShortcutsPageState();
}

class _IconShortcutsPageState extends State<IconShortcutsPage> {
  int icon = AppIcons.defaultPokemon;
  @override
  void initState() {
    super.initState();
    if (onWindows) return;
    AppIcons.current().then((v) {
      if (mounted && v != null) setState(() => icon = v);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), settings = ShortcutSettings.read(s.local(ShortcutSettings.key));
    void put(List<Shortcut> list) {
      settings.atHome = list;
      s.setLocal(ShortcutSettings.key, settings.raw);
    }

    final usual = settings.atHome.map((k) => k.raw).join(',') == ShortcutSettings.usualHome.map((k) => k.raw).join(',');
    return _CustomPage(
      'App Icon Shortcuts',
      reset: usual ? null : () => put(ShortcutSettings.usualHome),
      children: [
        Row(
          spacing: 14,
          children: [
            ExcludeSemantics(child: IconPreview(pokemonID: icon, size: 66)),
            Expanded(
              child: _HowTo(
                onWindows
                    ? 'Right-click PokeTracker in the taskbar to see these'
                    : "Hold PokeTracker's icon on your home screen to see these",
                Icons.touch_app,
              ),
            ),
          ],
        ),
        _ShortcutList(settings.atHome, ShortcutSettings.mostAtHome, put),
      ],
    );
  }
}

class StartPagePage extends StatelessWidget {
  const StartPagePage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), layout = tabLayout(s), start = s.local('startPage');
    final tab = layout.tabs.contains(startTab(start)) ? startTab(start) : BarTab.hunts;
    Widget row(String name, bool on, String choose, Widget icon) => _Choice(
      on: on,
      height: 56,
      onTap: () => s.setLocal('startPage', choose),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          spacing: 14,
          children: [
            SizedBox(width: 36, height: 34, child: Center(child: icon)),
            Expanded(child: Text(name, style: Txt.headline)),
            if (on) Icon(Sym.check, size: 20),
          ],
        ),
      ),
    );
    return _CustomPage(
      'Start Page',
      reset: start.isEmpty ? null : () => s.setLocal('startPage', ''),
      children: [
        const _HowTo('PokeTracker opens here', Icons.home_outlined),
        for (final t in layout.tabs)
          row(t.title, start != 'hunt' && t == tab, t == BarTab.hunts ? '' : t.name, TabIcon(layout, t)),
        row('Current Hunt', start == 'hunt', 'hunt', Icon(Sym.play, size: 24)),
      ],
    );
  }
}

/// A small page in its colors.
class _PagePicture extends StatelessWidget {
  const _PagePicture(this.types, this.size, this.radius);
  final List<String> types;
  final Size size;
  final double radius;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size.width,
        height: size.height,
        color: Look.of(context).page,
        alignment: Alignment.topCenter,
        child: CustomPaint(size: Size(size.width, size.height * .55), painter: Facets.of(types)),
      ),
    ),
  );
}

class PageColorsPage extends StatelessWidget {
  const PageColorsPage({super.key});
  static const pages = [BarTab.hunts, BarTab.collection, BarTab.dex, BarTab.stats];
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), colors = readPageColors(s.local('pageColors'));
    void put(BarTab t, String? hex) {
      hex == null ? colors.remove(t.name) : colors[t.name] = hex;
      s.setLocal('pageColors', colors.isEmpty ? '' : jsonEncode(colors));
    }

    return _CustomPage(
      'Page Colors',
      reset: colors.isEmpty ? null : () => s.setLocal('pageColors', ''),
      children: [
        for (final t in pages) ...[
          Row(
            spacing: 12,
            children: [
              _PagePicture(colors[t.name] == null ? usualTypes[t]! : [colors[t.name]!], const Size(46, 62), 10),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(t.title, style: Txt.title3.bold),
                ),
              ),
              SizedBox(
                width: 176,
                child: OpenSegments<bool>(
                  options: const [(false, 'As Usual'), (true, 'My Color')],
                  shown: colors[t.name] != null,
                  choose: (v) => put(t, v ? colors[t.name] ?? t.hex : null),
                ),
              ),
            ],
          ),
          if (colors[t.name] case final own?) ColorDots(own, 'Color for ${t.title}', (v) => put(t, v)),
        ],
      ],
    );
  }
}

class HuntsPagePage extends StatelessWidget {
  const HuntsPagePage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), raw = s.local(PageParts.hunts.key);
    bool on(String key) => s.local(key) != 'off';
    void put(String key, bool v) => s.setLocal(key, v ? '' : 'off');
    const keys = ['huntsShowsCurrent', 'huntsShowsEvent', 'huntsShowsWishlist'];
    final save = s.local('playing') != 'hide';
    return _CustomPage(
      'Hunts Page',
      reset: raw.isEmpty && save && keys.every(on)
          ? null
          : () {
              s.setLocal(PageParts.hunts.key, '');
              if (!save) s.setLocal('playing', '');
              for (final k in keys) {
                s.setLocal(k, '');
              }
            },
      children: [
        _switch('Show the Current Hunt Big at the Top', on(keys[0]), (v) => put(keys[0], v)),
        const DexHeading('Parts of the Page'),
        const _PartEditor(PageParts.hunts),
        if (!PartList(PageParts.hunts, raw).hidden.contains('tiles')) ...[
          const DexHeading('Which Tiles to Show'),
          _switch('Save File', save, (v) => s.setLocal('playing', v ? '' : 'hide')),
          _switch('Event', on(keys[1]), (v) => put(keys[1], v)),
          _switch('Wishlist', on(keys[2]), (v) => put(keys[2], v)),
        ],
      ],
    );
  }
}

class HuntScreenPage extends StatelessWidget {
  const HuntScreenPage({super.key});
  static const samples = {
    'odds': ('1/512', 'Odds'),
    'now': ('25.5 %', 'by Now'),
    'hour': ('120', 'per Hour'),
    'half': ('1.8 h', 'to 50 %'),
    'most': ('8.5 h', 'to 90 %'),
    'time': ('1:23:45', 'Time'),
    'today': ('64', 'Today'),
  };
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), raw = s.local(PageParts.boxes.key), look = Look.of(context);
    return _CustomPage(
      'Hunt Screen',
      reset: raw.isEmpty ? null : () => s.setLocal(PageParts.boxes.key, ''),
      children: [
        // As on a hunt.
        ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: look.box(.1), borderRadius: BorderRadius.circular(18)),
            child: Column(
              spacing: 10,
              children: [
                Text('1,204', style: Txt.huge(64).copyWith(color: look.ink)),
                HuntBlockRows([for (final p in PartList(PageParts.boxes, raw).shown) samples[p]!]),
              ],
            ),
          ),
        ),
        const DexHeading('Boxes Under the Number'),
        const _PartEditor(PageParts.boxes),
      ],
    );
  }
}

class CountingPage extends StatefulWidget {
  const CountingPage({super.key});
  @override
  State<CountingPage> createState() => _CountingPageState();
}

class _CountingPageState extends State<CountingPage> {
  int tries = 0;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context);
    final vibration = s.local('countVibration'), sound = s.local('countSound');
    final step = int.tryParse(s.local('newHuntStep')) ?? 0,
        hunts = [...currentHunts(s)]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    Widget stepper(String name, int value, ValueChanged<int> change) => SizedBox(
      height: 48,
      child: Row(
        spacing: 6,
        children: [
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.headline),
          ),
          Text('+$value', style: Txt.headline),
          const SizedBox(width: 4),
          RoundIcon(Sym.minus, tip: 'Less', onTap: value > 1 ? () => change(value - 1) : null),
          RoundIcon(Sym.add, tip: 'More', onTap: value < 100 ? () => change(value + 1) : null),
        ],
      ),
    );
    return _CustomPage(
      'Counting',
      reset: vibration.isEmpty && sound.isEmpty && step == 0
          ? null
          : () {
              for (final k in ['countVibration', 'countSound', 'newHuntStep']) {
                s.setLocal(k, '');
              }
            },
      children: [
        Tap(
          radius: 18,
          onTap: () {
            countFeedback(s);
            setState(() => tries++);
          },
          child: Container(
            height: 84,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(color: look.box(.14), borderRadius: BorderRadius.circular(18)),
            child: Row(
              children: [
                Expanded(child: Text('Tap to Try It', style: Txt.headline.on(look.ink))),
                Text('$tries', style: Txt.huge(44).copyWith(color: look.ink)),
              ],
            ),
          ),
        ),
        if (!onWindows) ...[
          const DexHeading('Vibration'),
          OpenSegments<String>(
            options: const [('off', 'Off'), ('', 'Light'), ('strong', 'Strong')],
            shown: vibration,
            choose: (v) => s.setLocal('countVibration', v),
          ),
        ],
        const DexHeading('Sound'),
        OpenSegments<String>(
          options: const [('', 'Off'), ('low', 'Low Click'), ('high', 'High Click')],
          shown: sound,
          choose: (v) => s.setLocal('countSound', v),
        ),
        const DexHeading('New Hunts Count in Steps Of'),
        OpenSegments<int>(
          options: const [(0, 'By Method'), (1, '+1'), (5, '+5'), (-1, 'Other')],
          shown: const [0, 1, 5].contains(step) ? step : -1,
          choose: (v) => s.setLocal('newHuntStep', v == 0 ? '' : '${v < 0 ? 3 : v}'),
        ),
        if (!const [0, 1, 5].contains(step)) stepper('Step', step, (v) => s.setLocal('newHuntStep', '$v')),
        if (hunts.isNotEmpty) ...[
          const DexHeading('Steps of Your Hunts'),
          for (final h in hunts)
            Row(
              spacing: 8,
              children: [
                ExcludeSemantics(child: SpriteView(id: h.pokemonID, size: 40)),
                Expanded(
                  child: stepper(h.title, h.increment, (v) {
                    h.increment = v;
                    s.save();
                  }),
                ),
              ],
            ),
        ],
      ],
    );
  }
}

class SwipesPage extends StatelessWidget {
  const SwipesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    List<Widget> choice(String title, IconData arrow, String key) => [
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
          spacing: 8,
          children: [
            Icon(arrow, size: 22),
            Text(title, style: Txt.title2),
          ],
        ),
      ),
      LayoutBuilder(
        builder: (_, size) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in huntSwipes.entries)
              SizedBox(
                width: (size.maxWidth - 8) / 2 - .01,
                child: _Choice(
                  on: swipeOf(s, key) == e.key,
                  height: 48,
                  onTap: () => s.setLocal(key, e.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        spacing: 8,
                        children: [
                          Icon(swipeIcon(e.key), size: 19),
                          Text(e.value, style: Txt.subheadline.bold),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
    return _CustomPage(
      'Hunt Swipes',
      reset: swipeOf(s, swipeLeft) == 'undo' && swipeOf(s, swipeRight) == 'timer'
          ? null
          : () {
              s.setLocal(swipeLeft, '');
              s.setLocal(swipeRight, '');
            },
      children: [
        const _HowTo('Swipe a hunt on the Hunts page to the side', Icons.swipe),
        ...choice('Swipe Left', Icons.arrow_back, swipeLeft),
        ...choice('Swipe Right', Icons.arrow_forward, swipeRight),
      ],
    );
  }
}

class PokemonPagePage extends StatelessWidget {
  const PokemonPagePage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return _CustomPage(
      'Pokémon Page',
      reset: s.local(PageParts.pokemon.key).isEmpty ? null : () => s.setLocal(PageParts.pokemon.key, ''),
      children: const [_PartEditor(PageParts.pokemon)],
    );
  }
}
