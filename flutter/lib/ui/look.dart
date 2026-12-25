// The look of 0.9.0, ported from apple/PokeTracker: AppLook, OpenPage, EntryLook, DexPage and SheetBar. The same pages on
// Windows and Android; what stands around them follows the system: Fluent icons, menus, dialogs and hovering on Windows.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/terms.dart';
import 'scope.dart';
import 'sym.dart';

export 'controls.dart';
export 'sym.dart';

bool get onWindows => defaultTargetPlatform == TargetPlatform.windows;

/// Whether the app shows the types' colors ("Color") or the plain look ("No Color").
bool colorful(BuildContext c) => AppScope.of(c).local('colorLook') != 'off';

// MARK: Text

/// iOS text sizes; on Windows as small as on the Mac.
abstract final class Txt {
  static TextStyle _t(double phone, double desktop, FontWeight w) => TextStyle(
    fontFamily: onWindows ? 'Segoe UI' : 'Roboto',
    fontSize: onWindows ? desktop : phone,
    fontWeight: w,
    height: 1.22,
    letterSpacing: 0,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  static TextStyle get largeTitle => _t(34, 30, FontWeight.w700);
  static TextStyle get title => _t(28, 25, FontWeight.w700);
  static TextStyle get title2 => _t(22, 20, FontWeight.w700);
  static TextStyle get title3 => _t(20, 17, FontWeight.w700);
  static TextStyle get headline => _t(17, 14.5, FontWeight.w600);
  static TextStyle get body => _t(17, 14.5, FontWeight.w400);
  static TextStyle get subheadline => _t(15, 13, FontWeight.w400);
  static TextStyle get caption => _t(12, 12, FontWeight.w400);
  static TextStyle get caption2 => _t(11, 11, FontWeight.w400);
  static TextStyle huge(double size) =>
      _t(size, size * .9, FontWeight.w800).copyWith(height: 1.05, letterSpacing: -size * .015);
}

extension TextLook on TextStyle {
  TextStyle get semibold => copyWith(fontWeight: FontWeight.w600);
  TextStyle get bold => copyWith(fontWeight: FontWeight.w700);
  TextStyle get heavy => copyWith(fontWeight: FontWeight.w800);
  TextStyle on(Color c) => copyWith(color: c);
}

// MARK: Colors

const systemYellow = Color(0xffffd60a),
    systemGreen = Color(0xff30d158),
    systemOrange = Color(0xffff9f0a),
    systemRed = Color(0xffff453a);

const _typeHex = {
  'normal': 0xa8a77a, 'fire': 0xee8130, 'water': 0x6390f0, 'grass': 0x7ac74c, 'electric': 0xf7d02c, 'ice': 0x96d9d6, //
  'fighting': 0xc22e28,
  'poison': 0xa33ea1,
  'ground': 0xe2bf65,
  'flying': 0xa98ff3,
  'psychic': 0xf95587,
  'bug': 0xa6b91a,
  'rock': 0xb6a136, 'ghost': 0x735797, 'dragon': 0x6f35fc, 'dark': 0x705746, 'steel': 0xb7b7ce, 'fairy': 0xd685ad,
};

/// Also takes a page's own color, "#rrggbb", which stands where a type would.
Color typeColor(String? type) => Color(
  0xff000000 |
      ((type?.startsWith('#') == true ? int.tryParse(type!.substring(1), radix: 16) : _typeHex[type]) ?? 0x888888),
);

/// Black text reads better on it than white.
bool isBright(String type) => typeColor(type).computeLuminance() > .18;
Color typeText(String type) => isBright(type) ? Colors.black : Colors.white;

double _linear(double c) => c <= .04045 ? c / 12.92 : math.pow((c + .055) / 1.055, 2.4).toDouble();
double _gamma(double c) => c <= .0031308 ? c * 12.92 : 1.055 * math.pow(c, 1 / 2.4) - .055;

/// A color made lighter or darker until its luminance is in the range (`TypeShade`).
Color shade(Color color, double low, double high, {bool keepsColor = false}) {
  var c = [_linear(color.r), _linear(color.g), _linear(color.b)];
  final l = .2126 * c[0] + .7152 * c[1] + .0722 * c[2];
  if (keepsColor && l > 0 && l < low && c.reduce(math.max) * low / l <= 1) {
    c = [for (final v in c) v * low / l];
  } else if (l > high) {
    c = [for (final v in c) v * high / l];
  } else if (l < low) {
    c = [for (final v in c) v + (1 - v) * (low - l) / (1 - l)];
  }
  return Color.from(alpha: color.a, red: _gamma(c[0]), green: _gamma(c[1]), blue: _gamma(c[2]));
}

/// The color, mixed with white or black until text in it can be read (`ReadableColor`).
Color readable(Color color, {required bool dark}) {
  final background = Color(dark ? 0xff2c2c2e : 0xfff2f2f7).computeLuminance();
  for (int i = 0; i <= 20; i++) {
    final c = Color.lerp(color, dark ? Colors.white : Colors.black, i / 20)!;
    final l = c.computeLuminance();
    if ((math.max(l, background) + .05) / (math.min(l, background) + .05) >= 4.5) return c;
  }
  return dark ? Colors.white : Colors.black;
}

/// What the screens draw with (`Color.ink`, `.box`, …).
class Look {
  const Look._(this.colored, this.dark);
  final bool colored, dark;
  static Look of(BuildContext c) => Look._(colorful(c), Theme.of(c).brightness == Brightness.dark);

  /// Text of the page: follows what is behind it.
  Color get primary => dark ? Colors.white : Colors.black;
  Color get secondary => primary.withValues(alpha: .62);
  Color get tertiary => primary.withValues(alpha: .34);

  /// Text and symbols on tiles and cards.
  Color get ink => colored ? Colors.white : primary;
  Color get _fill => primary.withValues(alpha: dark ? .1 : .06);
  Color get card => dark ? const Color(0xff2b2b2b) : Colors.white;
  Color box(double strength) => colored
      ? Colors.white.withValues(alpha: strength)
      : strength < .1
      ? card
      : _fill;
  Color track(double strength) => colored ? Colors.white.withValues(alpha: strength) : primary.withValues(alpha: .16);
  Color dim(double strength) => colored ? Colors.black.withValues(alpha: strength) : _fill;
  Color get accent => dark ? const Color(0xff60cdff) : const Color(0xff005fb8);
  Color get chosen => colored ? Colors.white : accent;

  /// Text on `chosen` and on the page's label color.
  Color get onChosen => colored || dark ? Colors.black : Colors.white;
  Color get mark => colored ? Colors.white : accent;
  Color get gold => colored ? systemYellow : accent;
  Color get page => colored
      ? const Color(0xff090909)
      : dark
      ? const Color(0xff202020)
      : const Color(0xfff3f3f3);
  Color wash(Color color, double strength) => colored ? color.withValues(alpha: strength) : card;

  /// Behind a tile, dark enough for white text.
  Color tile(String type) =>
      colored ? shade(typeColor(type), .03, .16, keepsColor: type == 'dark' || type == 'ghost') : card;

  /// A page's label color.
  Color label(String type) => colored ? readable(typeColor(type), dark: true) : accent;
}

/// The label color of the page (`entryTint`).
class PageTint extends InheritedWidget {
  const PageTint({super.key, required this.color, required super.child});
  final Color color;
  static Color of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<PageTint>()?.color ?? Look.of(c).accent;
  @override
  bool updateShouldNotify(PageTint old) => old.color != color;
}

// MARK: Theme

ThemeData appTheme(Brightness brightness, {required bool colored}) {
  final dark = brightness == Brightness.dark;
  final look = Look._(colored, dark);
  final ink = look.primary;
  final raised = dark ? const Color(0xff2c2c2c) : const Color(0xfffcfcfc);
  final accent = colored ? (dark ? Colors.white : Colors.black) : look.accent;
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xff005fb8), brightness: brightness).copyWith(
    primary: accent,
    onPrimary: dark ? Colors.black : Colors.white,
    secondaryContainer: ink.withValues(alpha: .16),
    onSecondaryContainer: ink,
    surface: look.page,
    onSurface: ink,
    onSurfaceVariant: look.secondary,
    surfaceContainerLow: raised,
    surfaceContainer: raised,
    surfaceContainerHigh: raised,
    surfaceContainerHighest: ink.withValues(alpha: .1),
    outline: ink.withValues(alpha: .3),
    outlineVariant: ink.withValues(alpha: .1),
    surfaceTint: Colors.transparent,
  );
  final windows = onWindows;
  final round = BorderRadius.circular(windows ? 8 : 18);
  final small = RoundedRectangleBorder(borderRadius: BorderRadius.circular(windows ? 5 : 20));
  final edge = BorderSide(color: ink.withValues(alpha: .1));
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: windows ? 'Segoe UI' : 'Roboto',
    visualDensity: windows ? VisualDensity.compact : null,
  );
  final button = ButtonStyle(
    shape: WidgetStatePropertyAll(small),
    textStyle: WidgetStatePropertyAll(Txt.body.semibold),
    minimumSize: WidgetStatePropertyAll(Size(64, windows ? 34 : 44)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
    elevation: const WidgetStatePropertyAll(0),
  );
  return base.copyWith(
    scaffoldBackgroundColor: look.page,
    splashFactory: windows ? NoSplash.splashFactory : null,
    splashColor: windows ? Colors.transparent : null,
    highlightColor: windows ? ink.withValues(alpha: .05) : null,
    hoverColor: ink.withValues(alpha: .06),
    focusColor: ink.withValues(alpha: .1),
    dividerTheme: DividerThemeData(color: ink.withValues(alpha: .1), space: 9, thickness: 1),
    iconTheme: IconThemeData(color: ink, size: windows ? 17 : 23),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.windows: _Entrance(), TargetPlatform.android: PredictiveBackPageTransitionsBuilder()},
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: look.page,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: windows ? 50 : null,
      iconTheme: IconThemeData(color: ink, size: windows ? 17 : 23),
      titleTextStyle: Txt.title2.copyWith(color: ink, fontFamily: windows ? 'Segoe UI' : 'Roboto'),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minTileHeight: windows ? 42 : null,
      titleTextStyle: Txt.body.copyWith(color: ink, fontFamily: windows ? 'Segoe UI' : 'Roboto'),
      subtitleTextStyle: Txt.subheadline.copyWith(color: look.secondary, fontFamily: windows ? 'Segoe UI' : 'Roboto'),
      leadingAndTrailingTextStyle: Txt.body.copyWith(
        color: look.secondary,
        fontFamily: windows ? 'Segoe UI' : 'Roboto',
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(windows ? 6 : 14)),
    ),
    cardTheme: CardThemeData(
      color: look.box(.08),
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: raised,
      elevation: windows ? 24 : 6,
      shape: RoundedRectangleBorder(borderRadius: round, side: edge),
      titleTextStyle: Txt.title3.copyWith(color: ink, fontFamily: windows ? 'Segoe UI' : 'Roboto'),
      contentTextStyle: Txt.body.copyWith(color: ink, fontFamily: windows ? 'Segoe UI' : 'Roboto'),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: raised),
    popupMenuTheme: PopupMenuThemeData(
      color: raised,
      elevation: 12,
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(windows ? 8 : 14), side: edge),
      textStyle: Txt.body.copyWith(color: ink, fontFamily: windows ? 'Segoe UI' : 'Roboto'),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 600),
      textStyle: Txt.caption.copyWith(color: ink, fontFamily: windows ? 'Segoe UI' : 'Roboto'),
      decoration: BoxDecoration(
        color: raised,
        borderRadius: BorderRadius.circular(4),
        border: Border.fromBorderSide(edge),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ink.withValues(alpha: .08),
      isDense: windows,
      hintStyle: TextStyle(color: look.secondary),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(windows ? 6 : 14),
        borderSide: windows ? edge : BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(windows ? 6 : 14),
        borderSide: windows ? edge : BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(windows ? 6 : 14),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.hovered) ? 8 : 4),
      thumbColor: WidgetStatePropertyAll(ink.withValues(alpha: .35)),
      radius: const Radius.circular(4),
      crossAxisMargin: 2,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accent, linearTrackColor: ink.withValues(alpha: .13)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: raised,
      indicatorColor: ink.withValues(alpha: .14),
      surfaceTintColor: Colors.transparent,
    ),
  );
}

/// Pages of a Windows app come in with a short slide up, not with Android's zoom.
class _Entrance extends PageTransitionsBuilder {
  const _Entrance();
  @override
  Duration get transitionDuration => const Duration(milliseconds: 180);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 120);
  @override
  Widget buildTransitions<T>(route, context, animation, secondary, child) {
    final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .025), end: Offset.zero).animate(curve),
        child: child,
      ),
    );
  }
}

// MARK: Sheets

/// A form or settings: a window of its own size over the app on Windows, a full page on Android. Pages opened in it stay in it.
Route<T> sheet<T>(WidgetBuilder builder) {
  if (!onWindows) return MaterialPageRoute<T>(fullscreenDialog: true, builder: builder);
  return RawDialogRoute<T>(
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 160),
    transitionBuilder: (_, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(begin: 1.03, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
        child: child,
      ),
    ),
    pageBuilder: (outer, _, _) => _SheetFrame<T>(builder: builder),
  );
}

/// The first page of a window. Going back from it closes the window; a plain route would just stay.
class _FirstPage<T> extends MaterialPageRoute<T> {
  _FirstPage({required super.builder, super.fullscreenDialog});
  @override
  RoutePopDisposition get popDisposition {
    final d = super.popDisposition;
    return d == RoutePopDisposition.bubble ? RoutePopDisposition.pop : d;
  }
}

class _SheetFrame<T> extends StatefulWidget {
  const _SheetFrame({required this.builder});
  final WidgetBuilder builder;
  @override
  State<_SheetFrame<T>> createState() => _SheetFrameState<T>();
}

class _SheetFrameState<T> extends State<_SheetFrame<T>> {
  final nav = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (done, _) {
        if (!done) nav.currentState?.maybePop();
      },
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => nav.currentState?.maybePop()},
        child: Center(
          child: Container(
            width: math.min(640, size.width - 40),
            height: math.min(820, size.height - 48),
            clipBehavior: Clip.antiAlias,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withValues(alpha: .14)),
            ),
            decoration: BoxDecoration(
              color: Look.of(context).page,
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 40, offset: Offset(0, 12))],
            ),
            child: FocusScope(
              autofocus: true,
              child: Navigator(
                key: nav,
                onGenerateInitialRoutes: (_, _) {
                  final first = _FirstPage<T>(fullscreenDialog: true, builder: widget.builder);
                  first.popped.then((v) {
                    if (mounted) Navigator.of(context).pop(v);
                  });
                  return [first];
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// MARK: Tapping

/// Something to click: lights up under the mouse and fades while pressed. Hold or right-click opens its menu.
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    this.onTap,
    this.onMenu,
    this.radius = 10,
    this.label,
    this.tip,
    this.hover = true,
    required this.child,
  });
  final VoidCallback? onTap;
  final void Function(Offset position)? onMenu;
  final double radius;
  final String? label, tip;
  final bool hover;
  final Widget child;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool over = false, down = false, focused = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    Widget child = AnimatedOpacity(
      opacity: down ? .55 : 1,
      duration: const Duration(milliseconds: 80),
      child: widget.child,
    );
    if (onWindows && widget.hover) {
      final ink = Look.of(context).primary;
      child = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          color: over && on ? ink.withValues(alpha: .06) : null,
          border: focused ? Border.all(color: ink, width: 2) : null,
        ),
        child: child,
      );
    }
    child = FocusableActionDetector(
      enabled: on,
      mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
      onShowHoverHighlight: (v) => setState(() => over = v),
      onShowFocusHighlight: (v) => setState(() => focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: on ? (_) => setState(() => down = true) : null,
        onTapUp: on ? (_) => setState(() => down = false) : null,
        onTapCancel: on ? () => setState(() => down = false) : null,
        onLongPressStart: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
        onSecondaryTapUp: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
        child: child,
      ),
    );
    if (on) child = Semantics(button: true, label: widget.label, child: child);
    return widget.tip == null ? child : Tooltip(message: widget.tip!, child: child);
  }
}

// MARK: Menus

/// An entry of a menu; without `run` a heading, without a title a line.
class Item {
  const Item(this.title, this.icon, this.run, {this.on = false, this.enabled = true, this.child, this.detail});
  const Item.line() : this('', null, null);
  const Item.heading(String title) : this(title, null, null);
  final String title;
  final IconData? icon;
  final VoidCallback? run;
  final bool on, enabled;

  /// In place of the title, such as a game's name in its color.
  final Widget? child;
  final String? detail;
}

Future<void> openMenu(BuildContext from, Offset at, List<Item> items) async {
  // The app's own colors, not those of the header the button may be on.
  final c = Navigator.of(from, rootNavigator: true).context;
  final overlay = Overlay.of(from, rootOverlay: true).context.findRenderObject()! as RenderBox;
  final look = Look.of(c);
  final marks = items.any((i) => i.on);
  final run = await showMenu<VoidCallback>(
    context: c,
    useRootNavigator: true,
    constraints: const BoxConstraints(minWidth: 190, maxWidth: 340),
    position: RelativeRect.fromRect(at & Size.zero, Offset.zero & overlay.size),
    items: [
      for (final i in items)
        if (i.title.isEmpty && i.child == null)
          const PopupMenuDivider(height: 9)
        else
          PopupMenuItem<VoidCallback>(
            value: i.run,
            enabled: i.run != null && i.enabled,
            height: i.run == null ? 28 : (onWindows ? 34 : 46),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                if (marks && i.run != null)
                  SizedBox(width: 24, child: i.on ? Icon(Sym.check, size: 14, color: look.primary) : null),
                if (i.icon != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Icon(i.icon, size: onWindows ? 16 : 21),
                  ),
                Expanded(
                  child:
                      i.child ??
                      Text(
                        i.title,
                        overflow: TextOverflow.ellipsis,
                        style: i.run == null ? Txt.caption.semibold.on(look.secondary) : null,
                      ),
                ),
                if (i.detail != null) Text(i.detail!, style: Txt.subheadline.on(look.secondary)),
              ],
            ),
          ),
    ],
  );
  run?.call();
}

/// Opens a menu below itself.
class MenuTap extends StatelessWidget {
  const MenuTap({super.key, required this.items, required this.child, this.radius = 18, this.tip, this.enabled = true});
  final List<Item> Function() items;
  final Widget child;
  final double radius;
  final String? tip;
  final bool enabled;
  @override
  Widget build(BuildContext context) => Tap(
    radius: radius,
    tip: tip,
    onTap: !enabled
        ? null
        : () {
            final box = context.findRenderObject()! as RenderBox;
            openMenu(context, box.localToGlobal(Offset(0, box.size.height + 4)), items());
          },
    child: child,
  );
}

/// A button in the bar of a page.
class BarButton extends StatelessWidget {
  const BarButton(
    this.title,
    this.icon,
    this.onTap, {
    super.key,
    this.on = false,
    this.badge = 0,
    this.items,
    this.text = false,
  });
  final String title;
  final IconData icon;
  final VoidCallback? onTap;
  final bool on, text;
  final int badge;
  final List<Item> Function()? items;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final color = on ? Colors.black : look.primary;
    Widget child = Container(
      height: onWindows ? 32 : 40,
      constraints: BoxConstraints(minWidth: onWindows ? 36 : 40),
      padding: EdgeInsets.symmetric(horizontal: text ? 14 : 8),
      decoration: BoxDecoration(
        color: on ? systemYellow : look.primary.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(onWindows ? 6 : 20),
      ),
      alignment: Alignment.center,
      child: text
          ? Text(title, style: Txt.body.semibold.on(color))
          : Icon(icon, color: color, size: onWindows ? 16 : 21),
    );
    child = Center(widthFactor: 1, child: child);
    if (badge > 0) child = Badge(label: Text('$badge'), child: child);
    final radius = onWindows ? 6.0 : 20.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: items != null
          ? MenuTap(items: items!, radius: radius, tip: title, child: child)
          : Tap(onTap: onTap, radius: radius, tip: text ? null : title, label: title, child: child),
    );
  }
}

// MARK: Backgrounds

/// The angled shapes in one or two colors (`EntryFacets`).
class Facets extends CustomPainter {
  const Facets(this.first, this.last, {required this.darkText});
  final Color first;
  final Color? last;
  final bool darkText;

  static Facets of(List<String> types) {
    final a = types.firstOrNull ?? 'normal', b = types.lastOrNull ?? 'normal', bright = isBright(a);
    Color tone(String t, bool second) => shade(
      typeColor(t),
      bright ? (second ? .2 : .28) : 0,
      bright ? .9 : (second ? .2 : .27),
      keepsColor: t == 'dark' || t == 'ghost',
    );
    return Facets(tone(a, false), a == b ? null : tone(b, true), darkText: bright);
  }

  @override
  void paint(Canvas canvas, Size size) {
    Path shape(List<(double, double)> p) =>
        Path()..addPolygon([for (final (x, y) in p) Offset(x * size.width, y * size.height)], true);
    void fill(List<(double, double)> p, Color c) => canvas.drawPath(shape(p), Paint()..color = c);
    Color black(double a) => Colors.black.withValues(alpha: a);
    Color white(double a) => Colors.white.withValues(alpha: a);
    const all = [(0.0, 0.0), (1.0, 0.0), (1.0, .807), (.682, .952), (.295, .839), (0.0, .927)];
    fill(all, first);
    canvas.drawPath(
      shape(all),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [white(.16), black(.14)],
        ).createShader(Offset.zero & size),
    );
    fill(const [(0, 0), (.568, 0), (0, .419)], white(.08));
    fill(const [(1, .145), (1, .807), (.682, .952), (.477, .565)], last?.withValues(alpha: .92) ?? white(.07));
    fill(const [(0, .532), (.477, .565), (.682, .952), (.295, .839), (0, .927)], black(darkText ? .08 : .24));
    fill(const [(0, .758), (.295, .839), (0, .927)], black(darkText ? .1 : .36));
    fill(const [(.682, .952), (1, .677), (1, .807)], black(darkText ? .1 : .36));
  }

  @override
  bool shouldRepaint(Facets old) => old.first != first || old.last != last || old.darkText != darkText;
}

/// The page below the colors: nearly black with a little of the type's color.
Color pageColor(BuildContext c, List<String> types) {
  final look = Look.of(c);
  return look.colored
      ? Color.alphaBlend(typeColor(types.firstOrNull ?? 'normal').withValues(alpha: .06), look.page)
      : look.page;
}

/// A tile on the colors of one or two types, with the second or a darker one in its corner.
class TypeTile extends StatelessWidget {
  const TypeTile({super.key, required this.types, required this.child, this.radius = 16, this.lit = true, this.border});
  final List<String> types;
  final Widget child;
  final double radius;

  /// Dark until caught.
  final bool lit;
  final BorderSide? border;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CustomPaint(
        painter: _Corner(
          look.tile(types.firstOrNull ?? 'normal'),
          !look.colored
              ? null
              : types.length > 1
              ? look.tile(types[1])
              : Colors.black.withValues(alpha: .17),
          lit || !look.colored ? 1 : .3,
        ),
        foregroundPainter: border == null ? null : _Edge(border!, radius),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: look.ink),
          child: IconTheme.merge(
            data: IconThemeData(color: look.ink),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Corner extends CustomPainter {
  _Corner(this.color, this.corner, this.opacity);
  final Color color;
  final Color? corner;
  final double opacity;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color.withValues(alpha: color.a * opacity));
    if (corner == null) return;
    canvas.drawPath(
      Path()..addPolygon([
        Offset(size.width, size.height * .25),
        Offset(size.width, size.height),
        Offset(size.width * .3, size.height),
      ], true),
      Paint()..color = corner!.withValues(alpha: corner!.a * opacity),
    );
  }

  @override
  bool shouldRepaint(_Corner old) => old.color != color || old.corner != corner || old.opacity != opacity;
}

class _Edge extends CustomPainter {
  _Edge(this.side, this.radius);
  final BorderSide side;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius((Offset.zero & size).deflate(side.width / 2), Radius.circular(radius - side.width / 2)),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = side.width
      ..color = side.color,
  );
  @override
  bool shouldRepaint(_Edge old) => old.side != side || old.radius != radius;
}

// MARK: Pages

/// Set on the first page of the side page, which has nothing to go back to.
const paneFirst = RouteSettings(name: 'paneFirst');

/// A page like a Pokémon's: the types' colors behind the top, below them dark, without cards (`OpenPage`).
class OpenPage extends StatefulWidget {
  const OpenPage({
    super.key,
    required this.title,
    this.types = const ['normal'],
    this.barTitle,
    this.bigTitle,
    this.leading,
    this.actions = const [],
    this.top,
    this.children = const [],
    this.slivers,
    this.bottom,
    this.controller,
    this.padding = 24,
    this.onColorsTap,
    this.topRoom = 0,
    this.pullsSearch = true,
  });

  /// Pulling the page down opens the global search on a phone.
  final bool pullsSearch;
  final String title;
  final List<String> types;

  /// In the bar once the big name is scrolled away; null = the title.
  final String? barTitle;

  /// A big name in the bar on Android, on the page on Windows.
  final String? bigTitle;
  final Widget? leading;
  final List<Widget> actions;

  /// null = just the title.
  final Widget? top;
  final List<Widget> children;

  /// In place of `children`, for long lists. They get the page's padding.
  final List<Widget>? slivers;
  final Widget? bottom;
  final ScrollController? controller;
  final double padding;

  /// More room below the top, for text that reaches down to the points of the colors.
  final double topRoom;
  final VoidCallback? onColorsTap;

  @override
  State<OpenPage> createState() => _OpenPageState();
}

class _OpenPageState extends State<OpenPage> {
  late final scroll = widget.controller ?? ScrollController();
  bool scrolled = false;

  @override
  void initState() {
    super.initState();
    scroll.addListener(moved);
  }

  void moved() {
    if (!scroll.hasClients) return;
    final now = scroll.positions.last.pixels > 36;
    if (now != scrolled) setState(() => scrolled = now);
  }

  @override
  void dispose() {
    scroll.removeListener(moved);
    if (widget.controller == null) scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), types = widget.types.isEmpty ? const ['normal'] : widget.types;
    final bright = look.colored && isBright(types.first);
    final page = look.colored ? appTheme(Brightness.dark, colored: true) : Theme.of(context);
    final head = look.colored ? appTheme(bright ? Brightness.light : Brightness.dark, colored: true) : page;
    final route = ModalRoute.of(context);
    final back = route?.isFirst == false || route is PageRoute && route.fullscreenDialog;
    final isSheet = route is PageRoute && route.fullscreenDialog;
    final side = route?.settings.name == paneFirst.name;
    final bars = MediaQuery.paddingOf(context).top + (onWindows ? 48 : 56);
    final pad = MediaQuery.sizeOf(context).width < 340 ? 14.0 : widget.padding;
    final big = widget.bigTitle;
    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.top == null)
          Padding(padding: const EdgeInsets.only(bottom: 34), child: OpenTitle(widget.title))
        else ...[
          if (big != null && onWindows) Padding(padding: const EdgeInsets.only(bottom: 10), child: OpenTitle(big)),
          widget.top!,
        ],
      ],
    );
    Widget themed(ThemeData t, Widget child) => Theme(
      data: t,
      child: DefaultTextStyle(
        style: Txt.body.copyWith(color: t.colorScheme.onSurface, fontFamily: t.textTheme.bodyMedium?.fontFamily),
        child: IconTheme(data: t.iconTheme, child: child),
      ),
    );
    final bar = themed(
      scrolled ? page : head,
      AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: bars,
        color: scrolled ? pageColor(context, types).withValues(alpha: .96) : Colors.transparent,
        padding: EdgeInsets.fromLTRB(12, MediaQuery.paddingOf(context).top, 12, 0),
        child: Row(
          children: [
            if (widget.leading != null) widget.leading!,
            if (widget.leading == null && back && !side)
              BarButton(isSheet ? 'Close' : 'Back', isSheet ? Sym.close : Sym.back, () => Navigator.maybePop(context)),
            if (big != null && !onWindows && !scrolled)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(big, style: Txt.largeTitle, maxLines: 1),
                ),
              )
            else
              Expanded(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: scrolled ? 1 : 0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: ExcludeSemantics(
                      excluding: !scrolled,
                      child: scrolled
                          ? Text(
                              widget.barTitle ?? widget.title,
                              style: Txt.headline,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ...widget.actions,
          ],
        ),
      ),
    );
    return PageTint(
      color: look.label(types.first),
      child: themed(
        page,
        Scaffold(
          backgroundColor: pageColor(context, types),
          bottomNavigationBar: widget.bottom,
          body: Stack(
            children: [
              Scrollbar(
                controller: scroll,
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: PullSearch(
                    on: widget.pullsSearch,
                    child: CustomScrollView(
                      controller: scroll,
                      slivers: [
                        SliverToBoxAdapter(
                          child: GestureDetector(
                            onTap: widget.onColorsTap,
                            child: CustomPaint(
                              painter: look.colored ? Facets.of(types) : null,
                              child: Padding(
                                // The room the points of the colors take is only there with colors.
                                padding: EdgeInsets.fromLTRB(
                                  pad,
                                  bars + 6,
                                  pad,
                                  widget.top != null && look.colored
                                      ? 24 + widget.topRoom
                                      : look.colored
                                      ? 24
                                      : widget.top != null
                                      ? 12
                                      : 0,
                                ),
                                child: themed(head, top),
                              ),
                            ),
                          ),
                        ),
                        for (final s in widget.slivers ?? [SliverList.list(children: widget.children)])
                          SliverPadding(
                            padding: EdgeInsets.symmetric(horizontal: pad),
                            // On a phone, rows begin where their headings do. On Windows they keep room for the hover.
                            sliver: onWindows ? s : ListTileTheme.merge(contentPadding: EdgeInsets.zero, child: s),
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 32)),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(top: 0, left: 0, right: 0, child: bar),
            ],
          ),
        ),
      ),
    );
  }
}

/// Set by the search itself.
void Function(BuildContext)? pullSearch;

/// Pulling the page inside down past its top opens the global search, except in a form.
class PullSearch extends StatefulWidget {
  const PullSearch({super.key, this.on = true, this.still = false, required this.child});
  final bool on;

  /// For a page that doesn't scroll.
  final bool still;
  final Widget child;
  static const distance = 72.0;
  @override
  State<PullSearch> createState() => _PullState();
}

class _PullState extends State<PullSearch> {
  final pulled = ValueNotifier(0.0);

  @override
  void dispose() {
    pulled.dispose();
    super.dispose();
  }

  void pull(double by) {
    final before = pulled.value;
    pulled.value = math.max(0, before + by);
    if (before < PullSearch.distance && pulled.value >= PullSearch.distance) HapticFeedback.mediumImpact();
  }

  void let() {
    final open = pulled.value >= PullSearch.distance;
    pulled.value = 0;
    if (open) pullSearch?.call(context);
  }

  bool scrolled(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    if (n is OverscrollNotification && n.dragDetails != null && n.overscroll < 0) pull(-n.overscroll);
    if (n is ScrollUpdateNotification && pulled.value > 0) pull(-(n.scrollDelta ?? 0));
    if (n is ScrollEndNotification) let();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (onWindows || !widget.on || route is PageRoute && route.fullscreenDialog) return widget.child;
    final look = Look.of(context);
    return Stack(
      children: [
        if (widget.still)
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onVerticalDragUpdate: (d) => pull(d.delta.dy),
            onVerticalDragEnd: (_) => let(),
            onVerticalDragCancel: let,
            child: widget.child,
          )
        else
          NotificationListener<ScrollNotification>(onNotification: scrolled, child: widget.child),
        ValueListenableBuilder(
          valueListenable: pulled,
          builder: (_, v, _) => v == 0
              ? const SizedBox.shrink()
              : Positioned(
                  top: MediaQuery.paddingOf(context).top + math.min(v, 90) / 2,
                  left: 24,
                  right: 24,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: math.min(1, v / PullSearch.distance),
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: v >= PullSearch.distance ? look.chosen : look.page,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Row(
                          spacing: 8,
                          children: [
                            Icon(Sym.search, color: v >= PullSearch.distance ? look.onChosen : look.primary),
                            Text(
                              'Global Search',
                              style: Txt.body.on(v >= PullSearch.distance ? look.onChosen : look.primary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// The big name at the top of an open page.
class OpenTitle extends StatelessWidget {
  const OpenTitle(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Semantics(header: true, child: WordText(title, Txt.largeTitle));
}

/// Text on two lines that gets smaller rather than broken inside its longest word.
class WordText extends StatelessWidget {
  const WordText(this.text, this.style, {super.key});
  final String text;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final full = DefaultTextStyle.of(context).style.merge(style), scaler = MediaQuery.textScalerOf(context);
      double widest = 0;
      for (final word in text.split(' ')) {
        final p = TextPainter(
          text: TextSpan(text: word, style: full),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout();
        widest = math.max(widest, p.width);
        p.dispose();
      }
      final fit = widest > box.maxWidth ? math.max(.5, (box.maxWidth - 1) / widest) : 1.0;
      return Text(
        text,
        style: style.copyWith(fontSize: full.fontSize! * fit),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    },
  );
}

/// Buttons in a row, or on as many lines as they need; one is on.
class OpenChoice<T> extends StatelessWidget {
  const OpenChoice({super.key, required this.options, required this.shown, required this.choose, this.wraps = false});
  final List<(T, String, int?)> options;
  final T? shown;
  final ValueChanged<T> choose;
  final bool wraps;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), tint = PageTint.of(context);
    final buttons = [
      for (final (id, name, count) in options)
        Semantics(
          selected: id == shown,
          child: Tap(
            onTap: () => choose(id),
            radius: 16,
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
              decoration: BoxDecoration(
                color: id == shown ? tint : look.box(.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: DefaultTextStyle.merge(
                style: Txt.subheadline.semibold.on(id == shown ? look.onChosen : look.primary),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(name),
                    if (count != null) Opacity(opacity: .65, child: Text(' $count')),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];
    return wraps
        ? Wrap(spacing: 8, runSpacing: 8, children: buttons)
        : SideScroll(
            children: [for (final b in buttons) Padding(padding: const EdgeInsets.only(right: 8), child: b)],
          );
  }
}

/// A row to scroll sideways; on Windows with the mouse too.
class SideScroll extends StatelessWidget {
  const SideScroll({super.key, required this.children, this.controller});
  final List<Widget> children;
  final ScrollController? controller;
  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context)
        .copyWith(scrollbars: false, dragDevices: PointerDeviceKind.values.toSet()),
    child: SingleChildScrollView(
      controller: controller,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(children: children),
    ),
  );
}

/// Buttons that share the width, one is on.
class OpenSegments<T> extends StatelessWidget {
  const OpenSegments({
    super.key,
    required this.options,
    required this.shown,
    required this.choose,
    this.onColors = false,
  });
  final List<(T, String)> options;
  final T shown;
  final ValueChanged<T>? choose;

  /// On the colors at the top of a page the chosen one is black on bright colors.
  final bool onColors;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final chosen = onColors && look.colored ? look.primary : look.chosen;
    final text = onColors && look.colored ? (look.dark ? Colors.black : Colors.white) : look.onChosen;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          for (final (id, name) in options)
            Expanded(
              child: Semantics(
                selected: id == shown,
                child: Tap(
                  onTap: choose == null ? null : () => choose!(id),
                  radius: 18,
                  child: Container(
                    constraints: BoxConstraints(minHeight: onWindows ? 34 : 38),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    decoration: BoxDecoration(
                      color: id == shown
                          ? chosen
                          : onColors
                          ? look.primary.withValues(alpha: .12)
                          : look.box(.12),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        style: Txt.subheadline.semibold.on(id == shown ? text : look.primary),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A button on the colors of an open page. Dark on every type, so a game's name keeps its color.
class OpenChip extends StatelessWidget {
  const OpenChip({super.key, required this.child, this.onTap, this.items});
  OpenChip.text(String text, {super.key, this.onTap, this.items}) : child = Text(text);
  final Widget child;
  final VoidCallback? onTap;
  final List<Item> Function()? items;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final box = Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: look.colored ? Colors.black.withValues(alpha: .6) : look.dim(.6),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Theme(
        data: look.colored ? appTheme(Brightness.dark, colored: true) : Theme.of(context),
        child: DefaultTextStyle.merge(
          style: Txt.subheadline.semibold.on(look.ink),
          maxLines: 1,
          child: IconTheme.merge(
            data: IconThemeData(color: look.ink, size: 15),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [Flexible(child: child)],
            ),
          ),
        ),
      ),
    );
    if (items != null) return MenuTap(items: items!, radius: 16, child: box);
    return onTap == null ? box : Tap(onTap: onTap, radius: 16, child: box);
  }
}

/// A switch that is a button: white while it is on.
class OpenToggle extends StatelessWidget {
  const OpenToggle(this.title, this.on, this.change, {super.key});
  final String title;
  final bool on;
  final ValueChanged<bool>? change;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), color = on ? look.onChosen : look.primary;
    return Semantics(
      toggled: on,
      child: Tap(
        onTap: change == null ? null : () => change!(!on),
        radius: 18,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: on ? look.chosen : look.box(.12), borderRadius: BorderRadius.circular(18)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              Icon(on ? Sym.checkCircle : Sym.circle, size: 16, color: color),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Txt.subheadline.semibold.on(color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A number in a box with what it is below.
class OpenBlock extends StatelessWidget {
  const OpenBlock(this.value, this.title, {super.key, this.color});
  final String value, title;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
      decoration: BoxDecoration(color: color ?? look.box(.09), borderRadius: BorderRadius.circular(14)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: Txt.title3),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title, style: Txt.caption.on(look.secondary)),
          ),
        ],
      ),
    );
  }
}

/// How far the rows of a list stand in on this page.
double rowInset(BuildContext c) => (ListTileTheme.of(c).contentPadding?.horizontal ?? 32) / 2;

/// Something that isn't a row itself, standing in as far as the rows around it.
class RowPad extends StatelessWidget {
  const RowPad({super.key, required this.child, this.top = 0, this.bottom = 0});
  final Widget child;
  final double top, bottom;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: EdgeInsets.fromLTRB(rowInset(context), top, rowInset(context), bottom), child: child);
}

/// Blocks beside each other, equally wide.
Widget blocks(List<Widget> children, {double spacing = 8}) => IntrinsicHeight(
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: spacing,
    children: [for (final c in children) Expanded(child: c)],
  ),
);

/// The main button of an open page, over the full width.
class OpenButton extends StatelessWidget {
  const OpenButton(this.title, this.icon, this.onTap, {super.key, this.color});
  final String title;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), text = color == null ? look.onChosen : Colors.black;
    return Opacity(
      opacity: onTap == null ? .4 : 1,
      child: Tap(
        onTap: onTap,
        radius: 23,
        child: Container(
          constraints: BoxConstraints(minHeight: onWindows ? 42 : 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color ?? PageTint.of(context), borderRadius: BorderRadius.circular(24)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              if (icon != null) Icon(icon, size: 18, color: text),
              Text(title, style: Txt.headline.on(text)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row with a name and what it is.
class OpenFact extends StatelessWidget {
  const OpenFact(this.title, this.value, {super.key, this.child, this.onTap, this.leading});
  final String title, value;
  final Widget? child, leading;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 38),
      child: Row(
        spacing: 14,
        children: [
          ?leading,
          Expanded(child: Text(title, style: Txt.headline)),
          if (child != null || value.isNotEmpty)
            Flexible(
              child: DefaultTextStyle.merge(
                style: Txt.body.on(look.secondary),
                textAlign: TextAlign.end,
                child: Align(alignment: AlignmentDirectional.centerEnd, heightFactor: 1, child: child ?? Text(value)),
              ),
            ),
          if (onTap != null) const OpenArrow(),
        ],
      ),
    );
    return onTap == null ? row : Tap(onTap: onTap, child: row);
  }
}

/// A bar for a share of the whole.
class OpenBar extends StatelessWidget {
  const OpenBar(this.share, {super.key, this.color, this.height = 8});
  final double share, height;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: look.primary.withValues(alpha: .15),
        alignment: Alignment.centerLeft,
        child: share <= 0
            ? null
            : TweenAnimationBuilder(
                tween: Tween<double>(begin: 0, end: share.clamp(.015, 1)),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => FractionallySizedBox(
                  widthFactor: v,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: color ?? look.ink, borderRadius: BorderRadius.circular(height)),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
      ),
    );
  }
}

/// The search on the colors of an open page.
class OpenSearch extends StatefulWidget {
  const OpenSearch({super.key, required this.hint, required this.text, required this.change, this.autofocus = false});
  final String hint, text;
  final ValueChanged<String> change;
  final bool autofocus;
  @override
  State<OpenSearch> createState() => _OpenSearchState();
}

class _OpenSearchState extends State<OpenSearch> {
  late final input = TextEditingController(text: widget.text);
  @override
  void didUpdateWidget(OpenSearch old) {
    super.didUpdateWidget(old);
    if (widget.text != input.text && widget.text.isEmpty) input.clear();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    OutlineInputBorder edge(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: c, width: 1.5),
    );
    return TextField(
      controller: input,
      autofocus: widget.autofocus,
      autocorrect: false,
      onChanged: (v) => setState(() => widget.change(v)),
      style: Txt.body.on(look.primary),
      cursorColor: look.primary,
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        hintText: widget.hint,
        hintStyle: Txt.body.on(look.primary.withValues(alpha: .65)),
        fillColor: look.primary.withValues(alpha: .12),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        constraints: const BoxConstraints(minHeight: 40, maxHeight: 44),
        prefixIcon: Icon(Sym.search, size: 17, color: look.primary),
        prefixIconConstraints: const BoxConstraints(minWidth: 40),
        suffixIcon: input.text.isEmpty
            ? null
            : Tap(
                label: 'Clear',
                radius: 20,
                onTap: () => setState(() {
                  input.clear();
                  widget.change('');
                }),
                child: SizedBox.square(dimension: 38, child: Icon(Sym.close, size: 13, color: look.primary)),
              ),
        enabledBorder: edge(Colors.transparent),
        focusedBorder: edge(look.primary.withValues(alpha: .7)),
      ),
    );
  }
}

/// A round button beside the search.
class RoundIcon extends StatelessWidget {
  const RoundIcon(this.icon, {super.key, required this.tip, this.on = false, this.onTap, this.items});
  final IconData icon;
  final String tip;
  final bool on;
  final VoidCallback? onTap;
  final List<Item> Function()? items;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final child = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(shape: BoxShape.circle, color: on ? systemYellow : look.primary.withValues(alpha: .12)),
      child: Icon(icon, size: 17, color: on ? Colors.black : look.primary),
    );
    return items != null
        ? MenuTap(items: items!, radius: 20, tip: tip, child: child)
        : Tap(onTap: onTap, radius: 20, tip: tip, label: tip, child: child);
  }
}

/// Switches between a list and tiles, beside the search.
class TilesButton extends StatelessWidget {
  const TilesButton(this.tiles, this.change, {super.key});
  final bool tiles;
  final ValueChanged<bool> change;
  @override
  Widget build(BuildContext context) =>
      RoundIcon(tiles ? Sym.list : Sym.grid, tip: tiles ? 'List' : 'Tiles', onTap: () => change(!tiles));
}

/// A heading between the rows of a page.
class DexHeading extends StatelessWidget {
  const DexHeading(this.title, {super.key, this.count, this.child, this.trailing});
  final String title;
  final int? count;
  final Widget? child, trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Row(
      spacing: 8,
      children: [
        Flexible(
          // With something at the end, the title takes the room so that it stands at the edge.
          fit: trailing != null ? FlexFit.tight : FlexFit.loose,
          child: Row(
            mainAxisSize: trailing != null ? MainAxisSize.max : MainAxisSize.min,
            spacing: 8,
            children: [
              Flexible(
                child: DefaultTextStyle.merge(
                  style: Txt.title2,
                  child: Semantics(header: true, child: child ?? Text(title, style: Txt.title2)),
                ),
              ),
              if (count != null) Text('$count', style: Txt.headline.on(Look.of(context).secondary)),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// The arrow of a row that opens something.
class OpenArrow extends StatelessWidget {
  const OpenArrow({super.key, this.open});

  /// Turned down for something that folds.
  final bool? open;
  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: open == true ? .25 : 0,
    duration: const Duration(milliseconds: 150),
    child: Icon(Sym.forward, size: onWindows ? 12 : 18, color: Look.of(context).tertiary),
  );
}

/// A card of the page.
class OpenCard extends StatelessWidget {
  const OpenCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.radius = 18,
    this.strength = .07,
    this.onTap,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius, strength;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(color: Look.of(context).box(strength), borderRadius: BorderRadius.circular(radius)),
      child: child,
    );
    return onTap == null ? box : Tap(onTap: onTap, radius: radius, child: box);
  }
}

/// A smaller heading inside a section, in the page's color.
class EntryLabel extends StatelessWidget {
  const EntryLabel(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Text(title, style: Txt.subheadline.semibold.on(PageTint.of(context)));
}

class TypeBadge extends StatelessWidget {
  const TypeBadge(this.type, {super.key, this.large = false, this.onTap, this.dimmed = false});
  final String type;
  final bool large, dimmed;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final box = Container(
      constraints: BoxConstraints(minHeight: large ? 28 : 0),
      padding: EdgeInsets.symmetric(horizontal: large ? 11 : 8, vertical: large ? 4 : 2),
      decoration: BoxDecoration(
        color: typeColor(type).withValues(alpha: dimmed ? .3 : 1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        typeName(type),
        style: (large ? Txt.subheadline : Txt.caption).bold.on(dimmed ? Colors.white : typeText(type)),
      ),
    );
    return onTap == null ? box : Tap(onTap: onTap, radius: 14, child: box);
  }
}

/// Nothing to show.
class OpenEmpty extends StatelessWidget {
  const OpenEmpty(this.title, this.icon, {super.key});
  final String title;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 60),
    child: Column(
      spacing: 12,
      children: [
        Icon(icon, size: 44, color: Look.of(context).tertiary),
        Text(title, style: Txt.title2),
      ],
    ),
  );
}

/// As many equal tiles beside each other as fit; the rows are as high as their tiles.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.min, required this.children, this.spacing = 8, this.columns});
  final double min, spacing;
  final int? columns;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, size) {
      final n = columns ?? math.max(1, ((size.maxWidth + spacing) / (min + spacing)).floor());
      return Column(
        spacing: spacing,
        children: [
          for (int i = 0; i < children.length; i += n)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: spacing,
                children: [
                  for (int j = i; j < i + n; j++)
                    Expanded(child: j < children.length ? children[j] : const SizedBox.shrink()),
                ],
              ),
            ),
        ],
      );
    },
  );
}
