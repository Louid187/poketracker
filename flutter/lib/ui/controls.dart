// Controls and the frame of every page behind the main screens. On Windows they look and behave like Windows' own.
import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'look.dart';

/// The bar of an [AppPage]: its buttons in one line, the title big below it.
class PageBar {
  const PageBar({
    this.title,
    this.actions = const [],
    this.leading,
    this.bottom,
    this.types = const ['normal'],
    this.automaticallyImplyLeading = true,
    this.centerTitle,
    this.leadingWidth,
  });
  final Widget? title, leading, bottom;
  final List<Widget> actions;

  /// The colors behind it.
  final List<String> types;
  final bool automaticallyImplyLeading;
  final bool? centerTitle;
  final double? leadingWidth;
}

/// A page with its title on the types' colors, which folds into the bar while scrolling.
class AppPage extends StatefulWidget {
  const AppPage({super.key, this.appBar, this.body, this.bottomNavigationBar});
  final PageBar? appBar;
  final Widget? body, bottomNavigationBar;
  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> {
  bool folded = false;

  bool scrolled(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth != 0) return false;
    // Folding makes room: only where enough is left to scroll, or it would jump back.
    final now = n.metrics.pixels > 24 && (folded || n.metrics.maxScrollExtent > 160);
    if (now != folded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => folded = now);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final bar = widget.appBar;
    final types = bar == null || bar.types.isEmpty ? const ['normal'] : bar.types;
    final bright = look.colored && isBright(types.first);
    final page = look.colored ? appTheme(Brightness.dark, colored: true) : Theme.of(context);
    final head = !look.colored || folded ? page : appTheme(bright ? Brightness.light : Brightness.dark, colored: true);
    final route = ModalRoute.of(context);
    final sheet = route is PageRoute && route.fullscreenDialog;
    final back = (route?.isFirst == false || sheet) && route?.settings.name != paneFirst.name;
    final ink = head.colorScheme.onSurface;
    final button = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(ink.withValues(alpha: .13)),
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? ink.withValues(alpha: .4) : ink,
      ),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(onWindows ? 6 : 20))),
      minimumSize: WidgetStatePropertyAll(Size(onWindows ? 36 : 40, onWindows ? 32 : 40)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      textStyle: WidgetStatePropertyAll(Txt.body.semibold),
    );
    final actions = [
      for (final a in bar?.actions ?? const <Widget>[])
        Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: a),
    ];
    return PageTint(
      color: look.label(types.first),
      child: Theme(
        data: page,
        child: Scaffold(
          backgroundColor: pageColor(context, types),
          bottomNavigationBar: widget.bottomNavigationBar,
          body: DefaultTextStyle.merge(
            style: Txt.body.on(page.colorScheme.onSurface),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (bar != null)
                  Theme(
                    data: head.copyWith(
                      textButtonTheme: TextButtonThemeData(style: button),
                      filledButtonTheme: FilledButtonThemeData(style: button),
                      iconButtonTheme: IconButtonThemeData(style: button),
                    ),
                    child: CustomPaint(
                      painter: look.colored && !folded ? Facets.of(types) : null,
                      child: SafeArea(
                        bottom: false,
                        child: DefaultTextStyle.merge(
                          style: TextStyle(color: ink),
                          child: IconTheme.merge(
                            data: IconThemeData(color: ink),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: onWindows ? 48 : 56,
                                  child: Row(
                                    children: [
                                      const SizedBox(width: 12),
                                      if (bar.leading != null)
                                        bar.leading!
                                      else if (back && bar.automaticallyImplyLeading)
                                        BarButton(
                                          sheet ? 'Close' : 'Back',
                                          sheet ? Sym.close : Sym.back,
                                          () => Navigator.maybePop(context),
                                        ),
                                      Expanded(
                                        child: folded && bar.title != null
                                            ? Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                                child: DefaultTextStyle.merge(
                                                  style: Txt.headline,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  child: bar.title!,
                                                ),
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                      ...actions,
                                      const SizedBox(width: 9),
                                    ],
                                  ),
                                ),
                                if (!folded && bar.title != null)
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(16, 4, 16, look.colored ? 38 : 10),
                                    child: DefaultTextStyle.merge(
                                      style: Txt.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      child: bar.title!,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ?bar?.bottom,
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: scrolled,
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: bar != null,
                      child: PullSearch(child: widget.body ?? const SizedBox.shrink()),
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
}

/// Buttons that share the width, with the arguments of a SegmentedButton.
class Segments<T> extends StatelessWidget {
  const Segments({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
    this.showSelectedIcon = false,
    this.expandedInsets,
  });
  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final bool showSelectedIcon;
  final EdgeInsets? expandedInsets;

  @override
  Widget build(BuildContext context) => OpenSegments<T>(
    options: [for (final s in segments) (s.value, s.label is Text ? (s.label! as Text).data ?? '' : '${s.value}')],
    shown: selected.first,
    choose: onSelectionChanged == null ? null : (v) => onSelectionChanged!({v}),
  );
}

/// A box that opens a menu to choose from, with the arguments of a DropdownButton.
class DropBox<T> extends StatelessWidget {
  const DropBox({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.hint,
    this.isExpanded = true,
    this.alignment,
    this.underline,
    this.menuMaxHeight,
    this.selectedItemBuilder,
  });
  final List<DropdownMenuItem<T>> items;
  final T? value;
  final ValueChanged<T?>? onChanged;
  final Widget? hint, underline;
  final bool isExpanded;
  final AlignmentGeometry? alignment;
  final double? menuMaxHeight;
  final List<Widget> Function(BuildContext)? selectedItemBuilder;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final shown = items.where((i) => i.value == value).firstOrNull;
    return MenuTap(
      enabled: onChanged != null,
      radius: onWindows ? 6 : 12,
      items: () => [
        for (final i in items)
          Item('', null, i.enabled ? () => onChanged!(i.value) : null, on: i.value == value, child: i.child),
      ],
      child: Container(
        constraints: BoxConstraints(minHeight: onWindows ? 34 : 42),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: look.primary.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(onWindows ? 6 : 12),
          border: onWindows ? Border.all(color: look.primary.withValues(alpha: .08)) : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: DefaultTextStyle.merge(
                style: Txt.body.on(shown == null ? look.secondary : look.primary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: shown?.child ?? hint ?? const Text(''),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Sym.down, size: onWindows ? 11 : 18, color: look.secondary),
          ],
        ),
      ),
    );
  }
}

/// A switch, drawn as on the system.
class Toggle extends StatelessWidget {
  const Toggle(this.on, {super.key});
  final bool on;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    if (!onWindows) {
      return IgnorePointer(
        child: ExcludeSemantics(
          child: Switch(
            value: on,
            onChanged: (_) {},
            activeTrackColor: systemGreen,
            activeThumbColor: Colors.white,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      );
    }
    const h = 20.0, w = 40.0;
    const knob = 12.0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: w,
      height: h,
      padding: const EdgeInsets.symmetric(horizontal: (h - knob) / 2 - 1),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? look.chosen : look.primary.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(h),
        border: Border.all(color: on ? look.chosen : look.primary.withValues(alpha: .55)),
      ),
      child: Container(
        width: knob,
        height: knob,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? look.onChosen : look.primary.withValues(alpha: .8),
        ),
      ),
    );
  }
}

/// A row with a switch, with the arguments of a SwitchListTile.
class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.secondary,
  });
  final Widget title;
  final Widget? subtitle, secondary;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    child: ListTile(
      leading: secondary,
      title: title,
      subtitle: subtitle,
      enabled: onChanged != null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      trailing: Toggle(value),
    ),
  );
}

/// Something small to choose from: a dialog on Windows, a sheet from the bottom on Android.
Future<T?> showChoices<T>(BuildContext c, WidgetBuilder builder) => onWindows
    ? showDialog<T>(
        context: c,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: builder(ctx)),
        ),
      )
    : showModalBottomSheet<T>(context: c, isScrollControlled: true, builder: builder);

OverlayEntry? _toast;

/// A short message at the bottom, with at most one button.
void toast(BuildContext c, String text, {String? action, VoidCallback? run, int seconds = 4}) {
  if (_toast?.mounted == true) _toast!.remove();
  late final OverlayEntry entry;
  void close() {
    if (entry.mounted) entry.remove();
    if (_toast == entry) _toast = null;
  }

  entry = OverlayEntry(
    builder: (ctx) {
      final theme = Theme.of(ctx), ink = theme.colorScheme.onSurface;
      return Positioned(
        left: 16,
        right: 16,
        bottom: MediaQuery.paddingOf(ctx).bottom + (onWindows ? 24 : 96),
        child: Center(
          child: Material(
            elevation: 12,
            color: theme.dialogTheme.backgroundColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(onWindows ? 8 : 22),
              side: BorderSide(color: ink.withValues(alpha: .12)),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 6, action == null ? 16 : 6, 6),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: 34, maxWidth: math.min(480, MediaQuery.sizeOf(ctx).width - 60)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    Flexible(child: Text(text, style: Txt.body.on(ink))),
                    if (action != null)
                      TextButton(
                        onPressed: () {
                          close();
                          run?.call();
                        },
                        child: Text(action),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  _toast = entry;
  Overlay.of(c, rootOverlay: true).insert(entry);
  Timer(Duration(seconds: seconds), close);
}
