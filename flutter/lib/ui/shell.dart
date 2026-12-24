// What stands around the screens. Windows: a sidebar, the list and a page beside it, as in the Mac app (Sidebar.swift,
// PaneStack.swift), with Windows' own controls and shortcuts. Android: the tabs of the iPhone app in a navigation bar.
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/sprite_store.dart';
import '../models/game.dart';
import '../models/route_plan.dart';
import 'collection_screen.dart';
import 'features.dart';
import 'hunts/hunt_counter_screen.dart';
import 'hunts/hunts_screen.dart';
import 'hunts/new_hunt_screen.dart';
import 'look.dart';
import 'plans/plan_screen.dart';
import 'scope.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'sync_screen.dart';

const tabNames = ['Hunts', 'Collection', 'Dex', 'Stats'];
const tabTypes = [
  ['psychic'],
  ['grass', 'electric'],
  ['fire'],
  ['electric'],
];
List<IconData> get tabIcons => [Sym.scope, Sym.sparkles, Sym.book, Sym.chart];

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

  @override
  void initState() {
    super.initState();
    currentTab.value = 0;
    opened.value = {};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || syncService == null) return;
      final store = AppScope.of(context);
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

  void open(int tab, {String scope = ''}) {
    final s = AppScope.of(context);
    if (tab == 1 && s.local('collectionScope') != scope) {
      paneNavs[1].currentState?.popUntil((r) => r.isFirst);
      s.setLocal('collectionScope', scope);
    }
    // Choosing the tab on screen again leaves its side page.
    if (currentTab.value == tab) detailNav.currentState?.popUntil((r) => r.isFirst);
    currentTab.value = tab;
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
      final store = AppScope.of(context), look = Look.of(context);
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
        index: tab,
        children: [
          HuntsScreen(settings: sidebar ? null : settings),
          const CollectionScreen(),
          DexScreen(),
          StatsScreen(),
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
                  Expanded(child: ClipRect(child: stack)),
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
                          for (int i = 0; i < 4; i++)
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
        body: body,
        bottomNavigationBar: sidebar
            ? null
            : ValueListenableBuilder<bool>(
                valueListenable: tabBarHidden,
                builder: (context, hidden, _) => hidden
                    ? const SizedBox.shrink()
                    : NavigationBar(
                        selectedIndex: tab,
                        onDestinationSelected: open,
                        destinations: [
                          for (int i = 0; i < 4; i++)
                            NavigationDestination(
                              icon: Icon(tabIcons[i]),
                              selectedIcon: Icon(tabIcons[i], color: tabColor(look, i)),
                              label: tabNames[i],
                            ),
                        ],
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
          ].indexed)
            SingleActivator(k, control: true): () => open(i),
          const SingleActivator(LogicalKeyboardKey.comma, control: true): settings,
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

Color tabColor(Look look, int tab) => look.colored ? typeColor(tabTypes[tab].first) : look.accent;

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
    final look = Look.of(context), types = tabTypes[tab];
    // The current route plan stands beside the Collection, as on the Mac.
    final s = AppScope.of(context);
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
                tabIcons[tab],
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
    final conflicts = (s.sync['conflicts'] as Map? ?? {}).length;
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
              for (int i = 0; i < 4; i++)
                row(
                  tabNames[i],
                  Icon(tabIcons[i], size: 18, color: tabColor(look, i)),
                  tab == i && !(i == 1 && inSave),
                  () => open(i),
                  mark: tabColor(look, i),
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
                    mark: tabColor(look, 1),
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
