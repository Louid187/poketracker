// Port of apple/PokeTracker/Models/Customizing.swift and TabBarLayout.swift. Everything here is per device.
import 'dart:convert';

import 'hunt.dart';

/// The Dex's tools, in the order of their page.
enum DexTool {
  effectiveness('Effectiveness', 'fire'),
  natures('Natures', 'grass'),
  abilities('Abilities', 'psychic'),
  ivs('IV Calculator', 'water'),
  training('EV Training', 'fighting'),
  teams('Team Builder', 'flying'),
  exclusives('Version Exclusives', 'dragon'),
  catchChance('Catch Chance', 'electric'),
  safari('Safari Zone', 'rock'),
  eggs('Egg Helper', 'fairy'),
  odds('Odds Calculator', 'ghost'),
  sandwich('Sandwich', 'ground'),
  donuts('Donuts', 'bug'),
  events('Events', 'ice');

  const DexTool(this.title, this.type);
  final String title, type;
  static const groups = {
    'Pokémon': [effectiveness, natures, abilities, ivs, training, teams],
    'Catching': [exclusives, catchChance, safari, eggs, odds],
    'Games': [sandwich, donuts, events],
  };
}

// MARK: Tab bar

/// A tab; the round button beside the bar isn't one.
enum BarTab {
  hunts('#ed802e'),
  collection('#6bbf54'),
  dex('#e04045'),
  stats('#408cf2'),
  teams('#9e66e6');

  const BarTab(this.hex);
  final String hex;
  String get title => name[0].toUpperCase() + name.substring(1);
  TabSymbol get symbol => switch (this) {
    hunts => TabSymbol.sparkles,
    collection => TabSymbol.ball,
    dex => TabSymbol.dex,
    stats => TabSymbol.chart,
    teams => TabSymbol.team,
  };
}

/// The app's own symbols. Their order is part of the codes: new ones go at the end.
enum TabSymbol {
  target('Target'),
  sparkles('Sparkles'),
  grass('Tall Grass'),
  egg('Egg'),
  ball('Poké Ball'),
  great('Great Ball'),
  ultra('Ultra Ball'),
  master('Master Ball'),
  box('Box'),
  dex('Pokédex'),
  badge('Gym Badge'),
  chart('Chart'),
  team('Team');

  const TabSymbol(this.title);
  final String title;
}

const _choices = {
  'coloring': ['page', 'one', 'each'],
  'icons': ['standard', 'drawn', 'color', 'lights'],
  'strip': ['off', 'count', 'timer', 'chance', 'plan'],
  'shrink': ['never', 'down', 'up'],
  'badge': ['off', 'dot', 'number'],
  'side': ['off', 'search', 'plus', 'hunt', 'own'],
};

class TabBarLayout {
  TabBarLayout([Map<String, dynamic> changes = const {}]) : _j = {..._usual, ...changes};
  static const key = 'tabBar';

  /// White follows the light or dark look.
  static const plain = '#ffffff';
  static const _usual = <String, dynamic>{
    'coloring': 'each',
    'color': '#ffd60a',
    'colors': {'hunts': '#ffe100'},
    'allColored': true,
    'icons': 'drawn',
    'symbols': <String, dynamic>{},
    'tabs': ['hunts', 'collection', 'dex', 'stats'],
    'names': true,
    'strip': 'count',
    'shrink': 'never',
    'hold': false,
    'badge': 'off',
    'side': 'search',
    'own': 'addShiny',
  };
  final Map<String, dynamic> _j;

  /// The page's own colors, set under Page Colors.
  static Map<String, String> pageColors = {};

  /// What is missing or unknown to this version is as in the default.
  factory TabBarLayout.read(String raw) {
    final l = TabBarLayout();
    try {
      final Map j = jsonDecode(raw);
      for (final k in _usual.keys) {
        final v = j[k];
        if (v == null) continue;
        if (_choices[k]?.contains(v) ??
            v.runtimeType.toString() == _usual[k].runtimeType.toString() || v is Map && _usual[k] is Map) {
          l._j[k] = v;
        }
      }
      if (j['tabs'] case final List t when _complete([...t])) l._j['tabs'] = List<String>.from(t);
    } catch (_) {}
    if (l.tabs.contains(BarTab.teams)) l._j['side'] = 'off';
    return l;
  }
  static bool _complete(List t) =>
      t.toSet().length == t.length &&
      t.every((x) => BarTab.values.any((b) => b.name == x)) &&
      BarTab.values.take(4).every((b) => t.contains(b.name));

  String get _text => jsonEncode({for (final k in _usual.keys) k: _j[k]});
  String get raw => _text == TabBarLayout()._text ? '' : _text;
  TabBarLayout copy() => TabBarLayout(Map<String, dynamic>.from(jsonDecode(_text)));
  @override
  bool operator ==(Object other) => other is TabBarLayout && other._text == _text;
  @override
  int get hashCode => _text.hashCode;

  String operator [](String choice) => _j[choice];
  void operator []=(String choice, String v) => choice == 'side' ? setSide(v) : _j[choice] = v;
  bool get names => _j['names'];
  set names(bool v) => _j['names'] = v;
  bool get hold => _j['hold'];
  set hold(bool v) => _j['hold'] = v;
  bool get allColored => _j['allColored'];
  set allColored(bool v) => _j['allColored'] = v;
  List<BarTab> get tabs => [for (final t in _j['tabs']) BarTab.values.byName(t)];
  set tabs(List<BarTab> v) => _j['tabs'] = [for (final t in v) t.name];

  String hex(BarTab t) => switch (_j['coloring']) {
    'page' => pageColors[t.name] ?? t.hex,
    'one' => _j['color'],
    _ => _j['colors'][t.name] ?? t.hex,
  };
  void setHex(BarTab t, String hex) => _j['colors'] = {..._j['colors'] as Map, t.name: hex}.cast<String, dynamic>();
  TabSymbol symbol(BarTab t) => TabSymbol.values.where((s) => s.name == _j['symbols'][t.name]).firstOrNull ?? t.symbol;
  void setSymbol(BarTab t, TabSymbol s) =>
      _j['symbols'] = {..._j['symbols'] as Map, t.name: s.name}.cast<String, dynamic>()
        ..removeWhere((k, v) => k == t.name && s == t.symbol);

  // The bar has five places with the round button.
  void setSide(String side) {
    _j['side'] = side;
    if (side != 'off') tabs = tabs.where((t) => t != BarTab.teams).toList();
  }

  void setTeams(bool on) {
    tabs = [...tabs.where((t) => t != BarTab.teams), if (on) BarTab.teams];
    if (on) _j['side'] = 'off';
  }

  void move(BarTab t, int place) {
    if (place < 0 || place >= tabs.length || !tabs.contains(t)) return;
    tabs = tabs
      ..remove(t)
      ..insert(place, t);
  }

  static const _ready = {'search': 'search', 'plus': 'count', 'hunt': 'newHunt'};

  /// What the extra button does.
  Shortcut? get button => switch (_j['side']) {
    'off' => null,
    'own' => Shortcut.read(_j['own']) ?? const Shortcut('search'),
    final side => Shortcut(_ready[side]!),
  };
  void setButton(Shortcut s) {
    final side = _ready.keys.where((k) => _ready[k] == s.raw).firstOrNull;
    _j['own'] = side == null ? s.raw : 'addShiny';
    setSide(side ?? 'own');
  }

  // MARK: Ready-made and codes

  /// The first one is the app's default.
  static final ready = <(String, TabBarLayout)>[
    ('Colorful', TabBarLayout()),
    (
      'Classic',
      TabBarLayout({
        'coloring': 'one',
        'colors': {},
        'allColored': false,
        'icons': 'standard',
        'strip': 'off',
        'side': 'off',
      }),
    ),
    (
      'Like the Pages',
      TabBarLayout({
        'coloring': 'page',
        'colors': {},
        'allColored': false,
        'shrink': 'down',
        'hold': true,
        'side': 'off',
      }),
    ),
    (
      'Full Color',
      TabBarLayout({
        'coloring': 'one',
        'color': plain,
        'colors': {},
        'allColored': false,
        'icons': 'color',
        'shrink': 'down',
      }),
    ),
    (
      'Full Color When Open',
      TabBarLayout({
        'coloring': 'page',
        'colors': {},
        'allColored': false,
        'icons': 'lights',
        'shrink': 'down',
        'hold': true,
        'side': 'off',
      }),
    ),
    (
      'Only Icons',
      TabBarLayout({
        'coloring': 'page',
        'colors': {},
        'allColored': false,
        'tabs': ['hunts', 'collection', 'dex', 'stats', 'teams'],
        'names': false,
        'strip': 'off',
        'shrink': 'down',
        'hold': true,
        'side': 'off',
      }),
    ),
  ];

  /// The colors to tap. Their order is part of the codes.
  static const palette = [
    ('Yellow', '#ffd60a'),
    ('White', plain),
    ('Red', '#ff453a'),
    ('Green', '#30d158'),
    ('Blue', '#0a84ff'),
    ('Purple', '#bf5af2'),
    ('Pink', '#ff375f'),
  ];

  /// "TB1-", ten choices, five symbols, the order and the colors.
  String get code {
    int place(String k) => _choices[k]!.indexOf(_j[k]);
    final own = _j['side'] == 'own';
    return [
      'TB1-',
      const {'page': 0, 'one': 8, 'each': 9}[_j['coloring']],
      allColored ? 1 : 0,
      place('icons'),
      names ? 1 : 0,
      place('strip'),
      place('shrink'),
      hold ? 1 : 0,
      place('badge'),
      // An own shortcut can be about something only this device has.
      own ? 1 : place('side'),
      0,
      for (final t in BarTab.values) symbol(t).index.toRadixString(36),
      for (final t in tabs) t.index,
      if (_j['coloring'] != 'page') '-',
      if (_j['coloring'] == 'one') (_j['color'] as String).substring(1),
      if (_j['coloring'] == 'each')
        for (final t in BarTab.values) hex(t).substring(1),
    ].join();
  }

  /// Finds a code anywhere in a text.
  static TabBarLayout? fromCode(String text) {
    final m = RegExp(
      r'TB1-([0-9]{10})([0-9a-c]{5})([0-4]{4,5})(?:-([0-9a-f]{30}|[0-9a-f]{6}))?(?![0-9a-z])',
      caseSensitive: false,
    ).firstMatch(text);
    if (m == null) return null;
    final n = [for (final c in m[1]!.split('')) int.parse(c)], hex = (m[4] ?? '').toLowerCase();
    final order = [for (final c in m[3]!.split('')) BarTab.values[int.parse(c)].name];
    if (n[1] > 1 || n[3] > 1 || n[6] > 1 || !_complete(order)) return null;
    const at = {'icons': 2, 'strip': 4, 'shrink': 5, 'badge': 7, 'side': 8};
    final j = <String, dynamic>{'colors': <String, dynamic>{}, 'symbols': <String, dynamic>{}, 'tabs': order};
    for (final e in at.entries) {
      if (n[e.value] >= _choices[e.key]!.length) return null;
      j[e.key] = _choices[e.key]![n[e.value]];
    }
    if (j['side'] == 'own' || order.length == 5 && j['side'] != 'off') return null;
    j['allColored'] = n[1] == 1;
    j['names'] = n[3] == 1;
    j['hold'] = n[6] == 1;
    if (n[0] == 0) {
      j['coloring'] = 'page';
    } else if (n[0] == 9) {
      if (hex.length != 30) return null;
      j['coloring'] = 'each';
      for (final t in BarTab.values) {
        final own = '#${hex.substring(t.index * 6, t.index * 6 + 6)}';
        if (own != t.hex) j['colors'][t.name] = own;
      }
    } else {
      if (n[0] == 8 && hex.length != 6) return null;
      j['coloring'] = 'one';
      j['color'] = n[0] == 8 ? '#$hex' : palette[n[0] - 1].$2;
    }
    for (final (i, c) in m[2]!.split('').indexed) {
      final s = TabSymbol.values[int.parse(c, radix: 36)];
      if (s != BarTab.values[i].symbol) j['symbols'][BarTab.values[i].name] = s.name;
    }
    return TabBarLayout(j);
  }
}

/// Which hunt the strip above the bar shows: the chosen one until another one is counted.
class StripChoice {
  StripChoice(this.id, this.at);
  static const key = 'tabBarHunt';
  factory StripChoice.read(String raw) {
    final p = raw.split(' '), t = p.length == 2 ? int.tryParse(p[1]) : null;
    return StripChoice(t == null ? null : p[0], DateTime.fromMillisecondsSinceEpoch(t ?? 0));
  }
  final String? id;
  final DateTime at;
  String get raw => id == null ? '' : '$id ${at.millisecondsSinceEpoch}';
  Hunt? hunt(List<Hunt> hunts) {
    final open = hunts.where((h) => h.isActive && !h.isOnHold).toList();
    final chosen = open.where((h) => h.id == id).firstOrNull;
    if (chosen != null && !open.any((h) => h.id != id && (h.lastEncounterAt?.isAfter(at) ?? false))) return chosen;
    if (open.isEmpty) return null;
    DateTime last(Hunt h) => h.lastEncounterAt ?? h.startedAt;
    return open.reduce((a, b) => last(b).isAfter(last(a)) ? b : a);
  }
}

// MARK: Shortcuts

/// Something the app can do from anywhere: for holding a tab, the extra button, tapping the open tab again and the app icon.
class Shortcut {
  const Shortcut(this.raw);
  final String raw;
  static const names = {
    'search': 'Global Search',
    'count': 'Count +1',
    'hunt': 'Current Hunt',
    'newHunt': 'New Hunt',
    'today': 'Done Today',
    'wishlist': 'Wishlist & Bingo',
    'newPlan': 'New Plan',
    'addCatch': 'Add Catch',
    'addShiny': 'Add Shiny',
    'fillBoxes': 'Fill Boxes',
    'goals': 'Goals',
    'calendar': 'Hunting Calendar',
    'year': 'Year in Shinies',
    'newTeam': 'New Team',
    'importTeam': 'Import a Team',
  };
  static Shortcut? read(Object? raw) {
    if (raw is! String) return null;
    if (names.containsKey(raw)) return Shortcut(raw);
    final m = RegExp(r'^(tool|save|plan)\.(.+)$').firstMatch(raw);
    if (m == null) return null;
    final ok = m[1] == 'tool'
        ? DexTool.values.any((t) => t.name == m[2])
        : RegExp(r'^[0-9A-Fa-f]{8}-([0-9A-Fa-f]{4}-){3}[0-9A-Fa-f]{12}$').hasMatch(m[2]!);
    return ok ? Shortcut(raw) : null;
  }

  DexTool? get tool => raw.startsWith('tool.') ? DexTool.values.byName(raw.substring(5)) : null;

  /// A save file's or plan's id.
  String? get save => raw.startsWith('save.') ? raw.substring(5) : null;
  String? get plan => raw.startsWith('plan.') ? raw.substring(5) : null;

  /// null for a save file or a plan: it has a name of its own.
  String? get name => names[raw] ?? tool?.title;

  /// To choose from, by what they are about. Save files and plans come after Collection.
  static final groups = {
    'Hunting': _all(['count', 'hunt', 'newHunt', 'today', 'wishlist', 'newPlan']),
    'Collection': _all(['addCatch', 'addShiny', 'fillBoxes']),
    'Dex': _all(['search', for (final t in DexTool.values) 'tool.${t.name}']),
    'Stats and Teams': _all(['goals', 'calendar', 'year', 'newTeam', 'importTeam']),
  };
  static List<Shortcut> _all(List<String> raws) => [for (final r in raws) Shortcut(r)];
  @override
  bool operator ==(Object other) => other is Shortcut && other.raw == raw;
  @override
  int get hashCode => raw.hashCode;
}

class ShortcutSettings {
  ShortcutSettings();
  static const key = 'shortcuts', most = 5, mostAtHome = 4;

  /// By the tab's name; as usual where there is none.
  Map<String, List<String>> _hold = {};
  Map<String, String> _again = {};
  List<String>? _home;

  factory ShortcutSettings.read(String raw) {
    final s = ShortcutSettings();
    try {
      final Map j = jsonDecode(raw);
      s._hold = {for (final e in (j['hold'] as Map? ?? {}).entries) e.key: List<String>.from(e.value)};
      s._again = Map<String, String>.from(j['again'] ?? {});
      s._home = j['home'] == null ? null : List<String>.from(j['home']);
    } catch (_) {}
    return s;
  }
  String get raw => _hold.isEmpty && _again.isEmpty && _home == null
      ? ''
      : jsonEncode({'hold': _hold, 'again': _again, 'home': ?_home});

  static List<Shortcut> usual(BarTab t) => Shortcut._all(switch (t) {
    BarTab.hunts => ['newHunt', 'newPlan', 'hunt'],
    BarTab.collection => ['addCatch', 'addShiny', 'fillBoxes'],
    BarTab.dex => ['search', 'tool.teams', 'tool.safari', 'tool.effectiveness'],
    BarTab.stats => ['goals', 'calendar', 'year'],
    BarTab.teams => ['newTeam', 'importTeam'],
  });
  static final usualHome = Shortcut._all(['count', 'addShiny', 'newHunt', 'search']);
  static bool _same(List<Shortcut> a, List<Shortcut> b) =>
      a.map((s) => s.raw).join(',') == b.map((s) => s.raw).join(',');
  static List<Shortcut> _read(List<String> l) => [for (final r in l) ?Shortcut.read(r)];

  /// Holding the tab.
  List<Shortcut> hold(BarTab t) => _hold[t.name] == null ? usual(t) : _read(_hold[t.name]!);
  void setHold(BarTab t, List<Shortcut> v) =>
      _same(v, usual(t)) ? _hold.remove(t.name) : _hold[t.name] = [for (final s in v.take(most)) s.raw];

  /// Tapping the open tab again; null = back to the top.
  Shortcut? again(BarTab t) => Shortcut.read(_again[t.name]);
  void setAgain(BarTab t, Shortcut? s) => s == null ? _again.remove(t.name) : _again[t.name] = s.raw;

  /// Holding the app's icon.
  List<Shortcut> get atHome => _home == null ? usualHome : _read(_home!);
  set atHome(List<Shortcut> v) => _home = _same(v, usualHome) ? null : [for (final s in v.take(mostAtHome)) s.raw];
}

// MARK: Parts of a page

/// A part of a page that can be moved and hidden.
class PageParts {
  const PageParts(this.key, this.names, {this.hidden = const {}, this.always = const {}});
  final String key;

  /// In their usual order.
  final Map<String, String> names;
  final Set<String> hidden;

  /// Can be moved only.
  final Set<String> always;

  /// The boxes under the number of a hunt.
  static const boxes = PageParts(
    'huntBoxes',
    {
      'odds': 'Odds',
      'now': 'Chance by Now',
      'hour': 'Encounters per Hour',
      'half': 'Time to 50 %',
      'most': 'Time to 90 %',
      'time': 'Time Hunted',
      'today': 'Encounters Today',
    },
    hidden: {'time', 'today'},
  );
  static const hunts = PageParts(
    'huntsParts',
    {
      'active': 'Active Hunts',
      'tiles': 'Save File, Event, Wishlist',
      'plans': 'Route Plans',
      'completed': 'Completed',
      'onHold': 'On Hold',
    },
    always: {'active'},
  );
  static const pokemon = PageParts('pokemonParts', {
    'catches': 'Your Catches',
    'battle': 'Stats and Weaknesses',
    'evolutions': 'Evolutions',
    'details': 'Details',
    'entry': 'Dex Entry',
    'odds': 'Best Odds',
    'places': 'Where to Find',
  });
}

/// The parts in their order, saved as "tiles,active,-plans"; the minus hides one.
class PartList {
  PartList(this.parts, [String raw = '']) : order = [], hidden = {...parts.hidden} {
    if (raw.isEmpty) {
      order.addAll(parts.names.keys);
      return;
    }
    for (final word in raw.split(',')) {
      final p = word.replaceFirst(RegExp('^-+'), '');
      if (!parts.names.containsKey(p) || order.contains(p)) continue;
      order.add(p);
      word.startsWith('-') && !parts.always.contains(p) ? hidden.add(p) : hidden.remove(p);
    }
    // Parts of a newer version stand after the one they usually follow.
    final all = parts.names.keys.toList();
    for (final (i, p) in all.indexed) {
      if (!order.contains(p)) order.insert(i == 0 ? 0 : order.indexOf(all[i - 1]) + 1, p);
    }
  }
  final PageParts parts;
  final List<String> order;
  final Set<String> hidden;
  List<String> get shown => order.where((p) => !hidden.contains(p)).toList();
  String get raw {
    String text(Iterable<String> l, Set<String> h) => [for (final p in l) h.contains(p) ? '-$p' : p].join(',');
    final own = text(order, hidden);
    return own == text(parts.names.keys, parts.hidden) ? '' : own;
  }
}

// MARK: Counting, swipes and pages

/// The step new hunts start with; without an own one by the method.
int startStep(String saved, int usual) {
  final n = int.tryParse(saved) ?? 0;
  return n >= 1 && n <= 100 ? n : usual;
}

/// What swiping a hunt on the Hunts page does.
const huntSwipes = {
  'none': 'Nothing',
  'count': 'Count +1',
  'undo': 'Undo Last Count',
  'timer': 'Start or Pause Timer',
  'hold': 'Put on Hold',
  'found': 'Found Shiny',
  'edit': 'Edit Hunt',
};
const swipeLeft = 'huntSwipeLeft', swipeRight = 'huntSwipeRight';

BarTab startTab(String raw) => BarTab.values.where((t) => t.name == raw).firstOrNull ?? BarTab.hunts;

/// Own colors for the pages, by the tab's name.
Map<String, String> readPageColors(String raw) {
  try {
    return Map<String, String>.from(jsonDecode(raw));
  } catch (_) {
    return {};
  }
}
