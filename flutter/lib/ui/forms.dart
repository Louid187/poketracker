part of 'features.dart';

// The parts the forms of 0.9.4 and later are made of (OpenForm.swift): a page with Cancel, a button at the bottom, fields.

/// A form on its own page. It asks before what was entered is thrown away.
class OpenForm extends StatelessWidget {
  const OpenForm({
    super.key,
    required this.title,
    required this.types,
    required this.children,
    this.top,
    this.changed = false,
    this.button,
    this.icon,
    this.onButton,
    this.onDone,
    this.close,
    this.slivers,
  });
  final String title;
  final List<String> types;
  final Widget? top;
  final List<Widget> children;
  final List<Widget>? slivers;
  final bool changed;

  /// At the bottom, for a new one.
  final String? button;
  final IconData? icon;
  final VoidCallback? onButton;

  /// In the bar, for one that is there already.
  final VoidCallback? onDone;

  /// In place of closing the page.
  final VoidCallback? close;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !changed && close == null,
    onPopInvokedWithResult: (done, _) async {
      if (done) return;
      if (changed && await confirm(context, 'Discard changes?', ['Discard']) == null) return;
      if (!context.mounted) return;
      close == null ? Navigator.pop(context) : close!();
    },
    child: OpenPage(
      title: title,
      types: types,
      pullsSearch: false,
      topRoom: 34,
      top: top ?? OpenTitle(title),
      leading: BarButton('Cancel', Sym.close, () => Navigator.maybePop(context)),
      actions: [if (onDone != null) BarButton('Done', Sym.check, onDone)],
      bottom: button == null ? null : BottomButton(button!, icon, onButton),
      slivers: slivers,
      children: [const SizedBox(height: 14), ...children],
    ),
  );
}

/// The yellow button that finishes a form, above the bottom edge.
class BottomButton extends StatelessWidget {
  const BottomButton(this.title, this.icon, this.onTap, {super.key});
  final String title;
  final IconData? icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: look.colored
              // A column, so the button keeps its own height at the bottom of the page.
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [OpenButton(title, icon, onTap, color: systemYellow)],
                )
              : SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(onPressed: onTap, child: Text(title)),
                ),
        ),
      ),
    );
  }
}

/// Text you type, on the page or in a box of its own.
class Entry extends StatefulWidget {
  const Entry(
    this.value,
    this.change, {
    super.key,
    this.hint = '',
    this.label,
    this.style,
    this.lines = 1,
    this.boxed = true,
    this.number = false,
    this.autofocus = false,
    this.width,
    this.end = false,
    this.fills = false,
  });
  final String value, hint;

  /// What it is called for a screen reader, where no text beside it says so.
  final String? label;
  final ValueChanged<String> change;
  final TextStyle? style;
  final int lines;
  final bool boxed, number, autofocus, end;

  /// All its lines are there from the start.
  final bool fills;
  final double? width;
  @override
  State<Entry> createState() => _EntryState();
}

class _EntryState extends State<Entry> {
  late final input = TextEditingController(text: widget.value);
  late String sent = widget.value;

  @override
  void didUpdateWidget(Entry old) {
    super.didUpdateWidget(old);
    if (widget.value != sent && widget.value != input.text) input.text = widget.value;
    sent = widget.value;
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), style = widget.style ?? Txt.body;
    const none = InputBorder.none;
    final field = Semantics(
      label: widget.label,
      child: TextField(
        controller: input,
        autofocus: widget.autofocus,
        autocorrect: !widget.number,
        minLines: widget.fills ? widget.lines : 1,
        maxLines: widget.lines,
        textAlign: widget.end ? TextAlign.end : TextAlign.start,
        keyboardType: widget.number ? TextInputType.number : (widget.lines > 1 ? TextInputType.multiline : null),
        inputFormatters: widget.number ? [FilteringTextInputFormatter.digitsOnly] : null,
        style: style.on(look.primary),
        cursorColor: look.primary,
        onChanged: (v) {
          sent = v;
          widget.change(v);
        },
        decoration: widget.boxed
            ? InputDecoration(
                hintText: widget.hint,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              )
            : InputDecoration(
                hintText: widget.hint,
                hintStyle: style.on(look.primary.withValues(alpha: .45)),
                isCollapsed: true,
                filled: false,
                border: none,
                enabledBorder: none,
                focusedBorder: none,
              ),
      ),
    );
    return widget.width == null ? field : SizedBox(width: widget.width, child: field);
  }
}

/// A row with a field at its end.
Widget entryRow(String title, String value, ValueChanged<String> change, {String hint = '–', double width = 200}) =>
    OpenFact(
      title,
      '',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Entry(value, change, hint: hint, label: title, width: width),
      ),
    );

/// A row with a number at its end; empty is null.
Widget numberRow(String title, int? value, ValueChanged<int?> change, {String hint = '–', int most = 100}) => OpenFact(
  title,
  '',
  child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: numberEntry(title, value, change, hint: hint, most: most),
  ),
);
Widget numberEntry(
  String title,
  int? value,
  ValueChanged<int?> change, {
  String hint = '–',
  int most = 100,
  double width = 84,
}) => Entry(
  value == null ? '' : '$value',
  (v) {
    final n = int.tryParse(v);
    change(n == null ? null : math.min(n, most));
  },
  hint: hint,
  label: title,
  number: true,
  end: true,
  width: width,
);

/// A switch with its title in the page's own text.
Widget switchRow(String title, bool on, ValueChanged<bool>? change, {String? detail}) => ToggleRow(
  title: Text(title, style: Txt.headline),
  subtitle: detail == null || detail.isEmpty ? null : Text(detail, style: Txt.caption),
  value: on,
  onChanged: change,
);

/// A game's name that opens the list of games.
Widget gameMenu(Game game, Iterable<Game> games, ValueChanged<Game> choose) => OpenChip(
  items: () => [for (final g in games) Item(g.displayName, null, () => choose(g), on: g == game, child: gameText(g))],
  child: Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Flexible(child: gameText(game)),
      Icon(Sym.down, size: 13),
    ],
  ),
);

/// Whatever fits, in the look of a chip: opens a list to choose from.
Widget pickMenu<T>(T? value, List<(T, String)> options, ValueChanged<T> choose, {String none = 'None'}) => OpenChip(
  items: () => [for (final (id, name) in options) Item(name, null, () => choose(id), on: id == value)],
  child: Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Flexible(
        child: Text(
          options.where((o) => o.$1 == value).firstOrNull?.$2 ?? none,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      Icon(Sym.down, size: 13),
    ],
  ),
);

/// Grey while it isn't there.
Widget greyed(bool on, Widget child) => !on
    ? child
    : Opacity(
        opacity: .6,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            .2126, .7152, .0722, 0, 0, //
            .2126, .7152, .0722, 0, 0, //
            .2126, .7152, .0722, 0, 0, //
            0, 0, 0, 1, 0,
          ]),
          child: child,
        ),
      );

/// A tile in a Pokémon's colors, or a dark one while it isn't there.
Widget monFill(
  int? id, {
  required Widget child,
  bool lit = true,
  double radius = 18,
  List<String>? types,
  bool on = false,
}) => Builder(
  builder: (c) {
    final look = Look.of(c), edge = on ? BorderSide(color: look.mark, width: 3) : null;
    if (id != null && lit) {
      return TypeTile(types: types ?? typesOf(id), radius: radius, border: edge, child: child);
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: look.colored ? const Color(0xff2b2b2b) : look.box(.1),
        borderRadius: BorderRadius.circular(radius),
        border: edge == null ? null : Border.fromBorderSide(edge),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: look.ink),
        child: IconTheme.merge(
          data: IconThemeData(color: look.ink),
          child: child,
        ),
      ),
    );
  },
);

/// The big number at the top of a page, with what it counts beside it.
Widget bigCount(String number, String text, {double size = 56}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    spacing: 8,
    children: [
      Text(number, style: Txt.huge(size)),
      if (text.isNotEmpty) Opacity(opacity: .75, child: Text(text, style: Txt.title3)),
    ],
  ),
);

/// A number over what it counts; several stand in a row.
Widget countOver(int n, String title, {double size = 44}) => Flexible(
  child: FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$n', style: Txt.huge(size)),
        Opacity(opacity: .75, child: Text(title, style: Txt.headline)),
      ],
    ),
  ),
);

/// A short text that shrinks before it is cut off.
Widget fitText(String text, TextStyle style, {Alignment to = Alignment.center}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: to,
  child: Text(text, style: style, maxLines: 1),
);

/// A small button in the page's look.
Widget smallButton(String title, IconData? icon, VoidCallback? run) => Builder(
  builder: (c) => Opacity(
    opacity: run == null ? .4 : 1,
    child: Tap(
      radius: 18,
      onTap: run,
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(color: Look.of(c).box(.13), borderRadius: BorderRadius.circular(18)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 7,
          children: [
            if (icon != null) Icon(icon, size: 16),
            Flexible(
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.subheadline.semibold),
            ),
          ],
        ),
      ),
    ),
  ),
);

/// A button over the full width, or beside another one.
Widget wideButton(String title, IconData? icon, VoidCallback? run, {bool filled = false, double height = 50}) =>
    Builder(
      builder: (c) {
        final look = Look.of(c), ink = filled ? look.onChosen : look.ink;
        return Opacity(
          opacity: run == null ? .4 : 1,
          child: Tap(
            radius: 16,
            onTap: run,
            child: Container(
              constraints: BoxConstraints(minHeight: height),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: filled ? look.chosen : look.box(.12),
                borderRadius: BorderRadius.circular(filled ? height / 2 : 16),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  spacing: 8,
                  children: [
                    if (icon != null) Icon(icon, size: 19, color: ink),
                    Text(title, style: Txt.headline.on(ink)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

/// The round sign that takes something out.
Widget minusButton(String title, VoidCallback run) => Tap(
  tip: title,
  radius: 16,
  onTap: run,
  child: SizedBox.square(
    dimension: 32,
    child: Center(
      child: Container(
        width: 24,
        height: 24,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Color(0x4d000000), blurRadius: 3)],
        ),
        child: Icon(Sym.minus, size: 14, color: Colors.black),
      ),
    ),
  ),
);

const genderSigns = {'male': '♂', 'female': '♀'};

/// Male or female; tapping the chosen one takes it back.
Widget genderRow(String? value, ValueChanged<String?> change) => Builder(
  builder: (c) {
    final look = Look.of(c);
    return OpenFact(
      'Gender',
      '',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          for (final g in genderSigns.entries)
            Semantics(
              selected: value == g.key,
              label: genderNames[g.key],
              child: Tap(
                radius: 10,
                onTap: () => change(value == g.key ? null : g.key),
                child: Container(
                  width: 48,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: value == g.key ? look.chosen : look.box(.13),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ExcludeSemantics(
                    child: Text(g.value, style: Txt.title3.on(value == g.key ? look.onChosen : look.ink)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  },
);

/// Opens a form over the whole page.
Future<T?> openForm<T>(BuildContext c, Widget form) => Navigator.of(c, rootNavigator: true).push(sheet<T>((_) => form));

/// "Route 2" before "Route 10", as people sort.
int naturalOrder(String a, String b) {
  final parts = RegExp(r'\d+|\D+');
  final x = [for (final m in parts.allMatches(a.toLowerCase())) m[0]!];
  final y = [for (final m in parts.allMatches(b.toLowerCase())) m[0]!];
  for (int i = 0; i < math.min(x.length, y.length); i++) {
    final m = int.tryParse(x[i]), n = int.tryParse(y[i]);
    final c = m != null && n != null ? m.compareTo(n) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length - y.length;
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
