// What stands around the screens. Windows: a sidebar, the list and a page beside it, as in the Mac app (Sidebar.swift,
// PaneStack.swift), with Windows' own controls and shortcuts. Android: the tabs of the iPhone app in a navigation bar.
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/sprite_store.dart';
import '../data/app_store.dart';
import '../models/customizing.dart';
import '../models/game.dart';
import 'collection_screen.dart';
import 'features.dart';
import 'hunts/hunt_counter_screen.dart';
import 'hunts/hunts_screen.dart';
import 'hunts/new_hunt_screen.dart';
import 'look.dart';
import '../models/route_plan.dart';
import 'plans/plan_screen.dart';
import 'record_detail_screen.dart';
import 'scope.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'sync_screen.dart';
import 'tabs.dart';

/// Set by Android's launcher shortcuts and Windows' jump list, and run by the shell.
const shortcutBridge = MethodChannel('poketracker/shortcuts');

/// What the app was started for (Windows' jump list).
Shortcut? startShortcut;

class RootView extends StatefulWidget {
  const RootView({super.key, required this.downloader});
  final SpriteDownloader downloader;
  @override
  State<RootView> createState() => _RootViewState();
}

class _RootViewState extends State<RootView> {
  static const window = MethodChannel('poketracker/window');
  String titleBar = '';

  /// Width of the side page while its edge is dragged.
  double? dragged;

  /// The bar shrinks while the page is scrolled.
  bool small = false, started = false;
  String home = '';
  final stackKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    opened.value = {};
    searchOpen.value = false;
    pullSearch = openSearch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || syncService == null) return;
      final store = AppScope.of(context);
      takeShortcuts(store);
      checkRewards(context, store);
      store.addListener(() {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || store.closed) return;
          checkRewards(context, store);
          final deleted = store.deleted;
          store.deleted = null;
          if (deleted != null) {
            toast(context, 'Deleted ${deleted["kind"]}', action: 'Undo', run: () => store.undo(deleted));
          }
        });
      });
      if (store.checks) checkData(context, false);
      watchEvents(store);
      syncWidget(context, store);
      notices(context, store);
    });
  }

  /// The app opens on the chosen page, unless it was opened for something.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    final s = AppScope.of(context), start = s.local('startPage'), tab = startTab(start);
    currentTab.value = tabLayout(s).tabs.contains(tab) ? tab.index : 0;
    if (start != 'hunt') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final hunt = mounted && startShortcut == null ? currentHunts(s).firstOrNull : null;
      if (hunt != null && Navigator.of(context).canPop() == false) openHunt(context, hunt);
    });
  }

  Future<void> takeShortcuts(AppStore store) async {
    shortcutBridge.setMethodCallHandler((call) async {
      final k = call.method == 'run' ? Shortcut.read(call.arguments) : null;
      if (k != null && mounted && !store.closed) runFromOutside(k);
    });
    void icons() {
      if (!mounted || store.closed || store.testing) return;
      final items = [
        for (final k in ShortcutSettings.read(store.local(ShortcutSettings.key)).atHome)
          if (shortcutName(store, k) case final name?) (k, name),
      ];
      final now = items.map((v) => '${v.$1.raw}=${v.$2}').join('\n');
      if (now != home) {
        home = now;
        sendShortcuts(items);
      }
    }

    store.addListener(icons);
    icons();
    var first = startShortcut;
    startShortcut = null;
    if (!onWindows) {
      try {
        first ??= Shortcut.read(await shortcutBridge.invokeMethod<String>('take'));
      } on MissingPluginException {
        // Only the real app has it.
      }
    }
    if (first != null && mounted) runFromOutside(first);
  }

  void runFromOutside(Shortcut k) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    // What was counted from the app's icon is to be seen.
    if (k.raw == 'count') currentTab.value = 0;
    run(k);
  }

  /// Does what a shortcut says, from anywhere.
  void run(Shortcut k) {
    final s = AppScope.of(context), hunt = stripHunt(s);
    void go(BarTab t, void Function(BuildContext c) then) {
      if (!tabLayout(s).tabs.contains(t)) t = BarTab.dex;
      searchOpen.value = false;
      currentTab.value = t.index;
      then(context);
    }

    void form(BuildContext c, Widget w) => openForm<void>(c, w);
    switch (k.raw) {
      case 'search':
        openSearch(context);
      case 'count' when hunt != null:
        // Which Pokémon of an area it was is chosen on its page.
        hunt.isArea && hunt.slots.length > 1
            ? go(BarTab.hunts, (c) => openHunt(c, hunt))
            : countHunt(context, hunt, hunt.isArea ? hunt.slots.firstOrNull?.pokemonID : null);
      case 'hunt' when hunt != null:
        go(BarTab.hunts, (c) => openHunt(c, hunt));
      case 'count' || 'hunt' || 'newHunt':
        go(BarTab.hunts, (c) => startHunt(c, NewHuntScreen()));
      case 'today':
        go(BarTab.hunts, (c) => openPage<void>(c, Activity(), mark: 'today'));
      case 'wishlist':
        go(BarTab.hunts, (c) => openPage<void>(c, Wishlist(), mark: 'wishlist'));
      case 'newPlan':
        go(BarTab.hunts, newPlan);
      case 'addCatch' || 'addShiny':
        go(BarTab.collection, (c) => showAddPokemon(c, isShiny: k.raw == 'addShiny'));
      case 'fillBoxes':
        // A save file has its own.
        s.setLocal('collectionScope', '');
        s.collectionLayout = 'boxes';
        go(BarTab.collection, (_) => askFill.value = true);
      case 'goals':
        go(BarTab.stats, (c) => openPage<void>(c, goalScreen()));
      case 'calendar':
        go(BarTab.stats, (c) => openPage<void>(c, Activity(calendar: true)));
      case 'year':
        go(BarTab.stats, (c) => openPage<void>(c, Recap()));
      case 'newTeam':
        go(BarTab.teams, (c) => form(c, const TeamForm()));
      case 'importTeam':
        go(BarTab.teams, (c) => form(c, const ShowdownImport()));
      default:
        if (k.tool case final t?) go(BarTab.dex, (c) => openTool(c, t));
        if (k.save case final id? when s.data.profiles.any((p) => p['id'] == id)) {
          onWindows ? open(1, scope: id) : go(BarTab.hunts, (c) => openPage<void>(c, ProfilePage(id), mark: 'save$id'));
        }
        if (s.plans.where((p) => p.id == k.plan).firstOrNull case final plan?) {
          go(BarTab.hunts, (c) => openPlan(c, plan));
        }
    }
  }

  /// The open tab was tapped again: back to the top.
  void toTop() {
    void visit(Element e) {
      if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        final p = (e.state as ScrollableState).position;
        if (p.axis == Axis.vertical) {
          p.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
          return;
        }
      }
      e.debugVisitOnstageChildren(visit);
    }

    stackKey.currentContext?.visitChildElements(visit);
  }

  void open(int tab, {String scope = ''}) {
    final s = AppScope.of(context);
    if (tab == 1 && s.local('collectionScope') != scope) {
      paneNavs[1].currentState?.popUntil((r) => r.isFirst);
      s.setLocal('collectionScope', scope);
    }
    // Choosing the tab on screen again leaves its side page.
    if (currentTab.value == tab) detailNav.currentState?.popUntil((r) => r.isFirst);
    currentTab.value = tab;
    searchOpen.value = false;
  }

  void settings() => openPage(context, SettingsScreen(downloader: widget.downloader));

  void floatingCounter() {
    final hunt = currentHunts(AppScope.of(context)).firstOrNull;
    if (hunt == null) return toast(context, 'No Active Hunt');
    Navigator.of(context)
        .push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => HuntCounterScreen(huntID: hunt.id, floating: true)));
  }

  /// The window's own bar in the colors of the app.
  void paintTitleBar(Color color, bool dark) {
    if (!onWindows || titleBar == '$color$dark') return;
    titleBar = '$color$dark';
    window
        .invokeMethod<void>('look', {'dark': dark, 'color': color.toARGB32() & 0xffffff})
        .catchError((Object _) {}, test: (e) => e is MissingPluginException);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: currentTab,
    builder: (context, tab, _) {
      final store = AppScope.of(context), look = Look.of(context), layout = tabLayout(store);
      if (!layout.tabs.any((t) => t.index == tab)) {
        // The Teams tab was turned off while it was open.
        WidgetsBinding.instance.addPostFrameCallback((_) => currentTab.value = 0);
        tab = 0;
      }
      final width = MediaQuery.sizeOf(context).width;
      final wide = width >= 850, sidebar = wide || onWindows, pane = width >= 1100;
      final rail = Color.alphaBlend(look.primary.withValues(alpha: look.dark ? .045 : .03), look.page);
      paintTitleBar(rail, look.dark);
      final left = !sidebar
          ? 0.0
          : wide
          ? 212.0
          : 56.0;
      final side = math.min<double>(
        math.max(
          dragged ?? double.tryParse(store.local('sideWidth')) ?? ((width - left) * .4).clamp(480.0, 820.0),
          380,
        ),
        math.max(380.0, width - left - 400),
      );
      final stack = IndexedStack(
        key: stackKey,
        index: tab,
        children: [
          HuntsScreen(settings: sidebar ? null : settings),
          const CollectionScreen(),
          DexScreen(),
          StatsScreen(),
          layout.tabs.contains(BarTab.teams) ? const TeamsPage() : const SizedBox.shrink(),
        ],
      );
      final strip = !store.testing
          ? null
          : Container(
              color: systemOrange,
              width: double.infinity,
              padding: const EdgeInsets.all(5),
              child: Text(
                'Test Mode · Your real data is safe',
                textAlign: TextAlign.center,
                style: Txt.subheadline.on(Colors.black),
              ),
            );
      final body = Column(
        children: [
          if (!sidebar && strip != null)
            ColoredBox(
              color: systemOrange,
              child: SafeArea(bottom: false, child: strip),
            ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: !sidebar && strip != null,
              child: Row(
                children: [
                  if (sidebar)
                    ColoredBox(
                      color: rail,
                      child: SizedBox(
                        width: left,
                        child: SafeArea(
                          right: false,
                          child: Sidebar(
                            tab: tab,
                            compact: !wide,
                            open: open,
                            settings: settings,
                            counter: onWindows ? floatingCounter : null,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: ClipRect(
                      child: ValueListenableBuilder(
                        valueListenable: searchOpen,
                        builder: (_, searching, _) => Stack(
                          children: [
                            Offstage(offstage: searching, child: stack),
                            if (searching) const SearchView(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (pane) ...[
                    MouseRegion(
                      cursor: SystemMouseCursors.resizeColumn,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragUpdate: (d) => setState(() => dragged = side - d.delta.dx),
                        onHorizontalDragEnd: (_) => store.setLocal('sideWidth', '${side.round()}'),
                        child: Container(
                          width: 5,
                          color: look.page,
                          alignment: Alignment.center,
                          child: Container(width: 1, color: look.primary.withValues(alpha: .1)),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: side,
                      child: IndexedStack(
                        index: tab,
                        children: [
                          for (int i = 0; i < BarTab.values.length; i++)
                            ClipRect(
                              child: Navigator(
                                key: paneNavs[i],
                                observers: [_Closed(i)],
                                onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => _Nothing(i)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (sidebar && strip != null) strip,
        ],
      );
      final page = Scaffold(
        body: NotificationListener<UserScrollNotification>(
          onNotification: (n) {
            final shrink = layout['shrink'];
            if (n.metrics.axis == Axis.vertical && n.direction != ScrollDirection.idle) {
              final now = shrink != 'never' && (n.direction == ScrollDirection.reverse) == (shrink == 'down');
              if (now != small) setState(() => small = now);
            }
            return false;
          },
          child: body,
        ),
        bottomNavigationBar: sidebar
            ? null
            : ValueListenableBuilder<bool>(
                valueListenable: tabBarHidden,
                builder: (context, hidden, _) => hidden
                    ? const SizedBox.shrink()
                    : AppTabBar(
                        tab: BarTab.values[tab],
                        open: (t) => open(t.index),
                        run: run,
                        again: toTop,
                        small: small,
                      ),
              ),
      );
      if (!onWindows) return page;
      void back() => detailNav.currentState?.maybePop();
      return CallbackShortcuts(
        bindings: {
          for (final (i, k) in const [
            LogicalKeyboardKey.digit1,
            LogicalKeyboardKey.digit2,
            LogicalKeyboardKey.digit3,
            LogicalKeyboardKey.digit4,
            LogicalKeyboardKey.digit5,
          ].indexed)
            if (i < layout.tabs.length) SingleActivator(k, control: true): () => open(layout.tabs[i].index),
          const SingleActivator(LogicalKeyboardKey.comma, control: true): settings,
          const SingleActivator(LogicalKeyboardKey.keyF, control: true, shift: true): () => openSearch(context),
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): () => startHunt(context, NewHuntScreen()),
          const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): back,
        },
        child: Listener(
          onPointerDown: (e) {
            if (e.buttons & kBackMouseButton != 0) back();
          },
          child: Focus(autofocus: true, child: page),
        ),
      );
    },
  );
}

/// Takes the mark off a row once its page is closed.
class _Closed extends NavigatorObserver {
  _Closed(this.tab);
  final int tab;
  @override
  void didPop(Route route, Route? previousRoute) {
    if (previousRoute?.isFirst == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) => opened.value = {...opened.value}..remove(tab));
    }
  }
}

/// The side page before anything is opened.
class _Nothing extends StatelessWidget {
  const _Nothing(this.tab);
  final int tab;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context), t = BarTab.values[tab];
    final types = ownTypes(s, t.name, usualTypes[t]!);
    // The current route plan stands beside the Collection, as on the Mac.
    if (tab == 1) {
      final caught = normalCaught(s.records), scope = s.local('collectionScope');
      final profile = s.data.profiles.where((p) => p['id'] == scope).firstOrNull;
      final plan = ([...s.plans]..sort((a, b) => b.importedAt.compareTo(a.importedAt))).where((p) {
        if (PlanProgress(file: p.file, checked: p.checked, caught: caught).isComplete) return false;
        return profile == null || p.planGames.any((g) => linked(s, p, g) == scope);
      }).firstOrNull;
      if (plan != null) return PlanScreen(planID: plan.id, beside: true);
    }
    return Material(
      color: pageColor(context, types),
      child: CustomPaint(
        painter: look.colored ? Facets.of(types) : null,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Icon(
                tabIcon(t),
                size: 52,
                color: (look.colored ? typeText(types.first) : look.primary).withValues(alpha: .7),
              ),
              Text(
                'Nothing Open',
                style: Txt.title2.on((look.colored ? typeText(types.first) : look.primary).withValues(alpha: .8)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The tabs and the save files.
class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.tab,
    required this.compact,
    required this.open,
    required this.settings,
    required this.counter,
  });
  final int tab;
  final bool compact;
  final void Function(int tab, {String scope}) open;
  final VoidCallback settings;
  final VoidCallback? counter;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context), look = Look.of(context);
    final scope = s.local('collectionScope'), profiles = s.data.profiles;
    final inSave = tab == 1 && profiles.any((p) => p['id'] == scope);
    final conflicts = (s.sync['conflicts'] as Map? ?? {}).length, layout = tabLayout(s);
    bool here(BarTab t) => tab == t.index && !(t == BarTab.collection && inSave) && !searchOpen.value;
    Widget row(String title, Widget icon, bool on, VoidCallback tap, {Widget? label, Color? mark, int badge = 0}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Tap(
            radius: 6,
            tip: compact ? title : null,
            label: title,
            onTap: tap,
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: on ? look.primary.withValues(alpha: .09) : null,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  // Windows' mark of the chosen entry.
                  Container(
                    width: 3,
                    height: 16,
                    decoration: BoxDecoration(
                      color: on ? mark ?? look.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Badge(
                    isLabelVisible: compact && badge > 0,
                    child: SizedBox(width: 20, height: 20, child: icon),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: DefaultTextStyle.merge(
                        style: Txt.body.on(look.primary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child: label ?? Text(title),
                      ),
                    ),
                    if (badge > 0) Badge(label: Text('$badge')),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final t in layout.tabs)
                row(
                  t.title,
                  TabIcon(layout, t, size: 20, chosen: here(t)),
                  here(t),
                  () => open(t.index),
                  mark: barColor(layout.hex(t), look.dark),
                ),
              if (onWindows)
                ValueListenableBuilder(
                  valueListenable: searchOpen,
                  builder: (_, on, _) => row(
                    'Global Search',
                    Icon(Sym.search, size: 18, color: look.colored ? typeColor('water') : look.accent),
                    on,
                    () => on ? searchOpen.value = false : openSearch(context),
                  ),
                ),
              if (compact)
                const Divider(height: 17, indent: 12, endIndent: 12)
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 12, 6),
                  child: Text('Save Files', style: Txt.caption.semibold.on(look.secondary)),
                ),
              for (final p in profiles)
                if (Game.fromRaw(p['game']) case final game?)
                  row(
                    profileTitle(p),
                    FittedBox(child: gameImage(game)),
                    inSave && scope == p['id'],
                    () => open(1, scope: p['id']),
                    label: gameText(game, text: profileTitle(p)),
                    mark: barColor(layout.hex(BarTab.collection), look.dark),
                  ),
              row(
                'New Profile',
                Icon(Sym.add, size: 16, color: look.secondary),
                false,
                () => newProfile(context),
                label: Text('New Profile', style: TextStyle(color: look.secondary)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        const SizedBox(height: 4),
        if (counter != null) row('Floating Counter', Icon(Sym.window, size: 17), false, counter!),
        row('Settings', Icon(Sym.settings, size: 17), false, settings, badge: conflicts),
        const SizedBox(height: 6),
      ],
    );
  }

  Future<void> newProfile(BuildContext context) async {
    final before = AppScope.of(context).data.profiles.length;
    await createProfile(context);
    if (context.mounted && AppScope.of(context).data.profiles.length > before) {
      open(1, scope: AppScope.of(context).data.profiles.last['id']);
    }
  }
}
