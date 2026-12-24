// Shared form controls, ported from the iOS views: GamePicker, LocationPicker, MethodPicker,
// FoundByPicker, DurationField, OptionalPokemonPicker and PokemonPickerView.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';

import '../models/caught_record.dart';
import '../models/game.dart';
import '../models/pokedex.dart';
import 'scope.dart';
import 'features.dart' show gameText;
import 'sprite_view.dart';

/// Title on the left, control on the right; the control shrinks to fit narrow (phone) screens.
class FormRow extends StatelessWidget {
  FormRow({super.key, required this.title, required this.child, this.maxControlWidth = 320, this.onTap});

  final Widget title;
  final Widget child;
  final double maxControlWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: EdgeInsets.symmetric(horizontal: rowInset(context), vertical: 4),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: DefaultTextStyle.merge(style: Theme.of(context).textTheme.bodyLarge, child: title),
            ),
            SizedBox(width: 12),
            Flexible(
              // Lists to choose from hold long names.
              flex: child is GroupedDropdown || child is DropBox ? 3 : 2,
              child: Align(
                alignment: Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxControlWidth),
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

/// A labelled row: title on the left, control on the right (iOS LabeledContent).
class LabeledRow extends StatelessWidget {
  LabeledRow({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => FormRow(title: Text(title), child: child);
}

/// A row that shows a value (iOS LabeledContent with a value).
class ValueRow extends StatelessWidget {
  ValueRow({super.key, required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) => FormRow(
    title: Text(title),
    child: Text(
      value,
      textAlign: TextAlign.end,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// A drop-down whose items can be grouped under headers.
class GroupedDropdown<T> extends StatelessWidget {
  GroupedDropdown({super.key, required this.value, required this.groups, required this.onChanged});

  final T value;

  /// (header, [(value, label)]); an empty header adds no header row.
  final List<(String, List<(T, String)>)> groups;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final header = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final items = <DropdownMenuItem<Object?>>[];
    var h = 0;
    for (final (title, options) in groups) {
      if (title.isNotEmpty) {
        items.add(
          DropdownMenuItem<Object?>(
            value: _Header(h++),
            enabled: false,
            child: Text(title.toUpperCase(), style: header),
          ),
        );
      }
      for (final (v, label) in options) {
        final game = Game.values.where((g) => g.displayName == label).firstOrNull;
        items.add(DropdownMenuItem<Object?>(value: _Value(v), child: game == null ? Text(label) : gameText(game)));
      }
    }
    return DropBox<Object?>(
      value: _Value(value),
      isExpanded: true,
      alignment: AlignmentDirectional.centerEnd,
      underline: SizedBox(),
      menuMaxHeight: 480,
      items: items,
      selectedItemBuilder: (context) => [
        for (final i in items)
          Align(
            alignment: Alignment.centerRight,
            child: i.value is _Value<T>
                ? DefaultTextStyle.merge(maxLines: 1, overflow: TextOverflow.ellipsis, child: i.child)
                : SizedBox(),
          ),
      ],
      onChanged: onChanged == null
          ? null
          : (v) {
              if (v is _Value<T>) onChanged!(v.value);
            },
    );
  }
}

class _Header {
  const _Header(this.i);
  final int i;
  @override
  bool operator ==(Object other) => other is _Header && other.i == i;
  @override
  int get hashCode => i.hashCode;
}

class _Value<T> {
  const _Value(this.value);
  final T value;
  @override
  bool operator ==(Object other) => other is _Value<T> && other.value == value;
  @override
  int get hashCode => value.hashCode;
}

List<(String, List<(T, String)>)> _gameGroups<T>(T Function(Game g) value) => [
  for (final (gen, games) in Game.byGeneration) ('Generation $gen', [for (final g in games) (value(g), g.displayName)]),
];

class GamePicker extends StatelessWidget {
  GamePicker({super.key, required this.game, required this.onChanged, this.title = 'Game'});

  final Game game;
  final ValueChanged<Game> onChanged;
  final String title;

  @override
  Widget build(BuildContext context) => LabeledRow(
    title: title,
    child: GroupedDropdown<Game>(value: game, groups: _gameGroups((g) => g), onChanged: onChanged),
  );
}

/// Where it is now: "Same as Caught", Pokémon HOME, or a game. Gives a `Location.raw` or null.
class LocationPicker extends StatelessWidget {
  LocationPicker({
    super.key,
    required this.raw,
    required this.onChanged,
    this.title = 'Currently In',
    this.sameLabel = 'Same as Caught',
  });

  final String? raw;
  final ValueChanged<String?> onChanged;
  final String title;
  final String sameLabel;

  @override
  Widget build(BuildContext context) => LabeledRow(
    title: title,
    child: GroupedDropdown<String?>(
      value: raw,
      groups: [
        ('', [(null, sameLabel), (Location.homeRaw, Location.home().displayName)]),
        ..._gameGroups<String?>((g) => g.raw),
      ],
      onChanged: onChanged,
    ),
  );
}

/// Method choice for shinies added by hand; "None" only for chance finds.
class MethodPicker extends StatelessWidget {
  MethodPicker({super.key, required this.game, required this.method, required this.onChanged, this.allowNone = true});

  final Game game;
  final HuntMethod? method;
  final ValueChanged<HuntMethod?> onChanged;
  final bool allowNone;

  @override
  Widget build(BuildContext context) {
    final methods = game.methods;
    final value = method != null && methods.contains(method) ? method : (allowNone ? null : methods.first);
    return LabeledRow(
      title: 'Method',
      child: GroupedDropdown<HuntMethod?>(
        value: value,
        groups: [
          ('', [if (allowNone) (null, 'None'), for (final m in methods) (m, m.nameIn(game))]),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

/// Hunt (counted, with a method) or Chance (found without hunting).
class FoundByPicker extends StatelessWidget {
  FoundByPicker({super.key, required this.chance, required this.onChanged});

  final bool chance;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Segments<bool>(
      segments: [
        ButtonSegment(value: false, label: Text('Hunt')),
        ButtonSegment(value: true, label: Text(CaughtRecord.chanceName)),
      ],
      selected: {chance},
      showSelectedIcon: false,
      onSelectionChanged: (s) => onChanged(s.first),
    ),
  );
}

/// A whole number typed in a field on the right.
class NumberRow extends StatefulWidget {
  NumberRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.hint = '0',
    this.allowEmpty = false,
  });

  final String title;
  final int? value;
  final ValueChanged<int?> onChanged;
  final String hint;
  final bool allowEmpty;

  @override
  State<NumberRow> createState() => _NumberRowState();
}

class _NumberRowState extends State<NumberRow> {
  late final _c = TextEditingController(text: widget.value == 0 ? '' : widget.value?.toString() ?? '');

  @override
  void didUpdateWidget(NumberRow old) {
    super.didUpdateWidget(old);
    final current = int.tryParse(_c.text);
    if (current != widget.value && !(widget.value == 0 && _c.text.isEmpty)) {
      _c.text = widget.value?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormRow(
    title: Text(widget.title),
    maxControlWidth: 140,
    child: SizedBox(
      width: 140,
      child: TextField(
        controller: _c,
        textAlign: TextAlign.end,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(hintText: widget.hint, border: InputBorder.none),
        onChanged: (v) => widget.onChanged(int.tryParse(v) ?? (widget.allowEmpty ? null : 0)),
      ),
    ),
  );
}

/// A decimal number (rates) that may be empty.
class DecimalField extends StatefulWidget {
  DecimalField({super.key, required this.value, required this.onChanged, this.hint = '', this.width = 70});

  final double? value;
  final ValueChanged<double?> onChanged;
  final String hint;
  final double width;

  @override
  State<DecimalField> createState() => _DecimalFieldState();
}

class _DecimalFieldState extends State<DecimalField> {
  late final _c = TextEditingController(text: _format(widget.value));

  static String _format(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    child: TextField(
      controller: _c,
      textAlign: TextAlign.end,
      keyboardType: TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(
        hintText: widget.hint,
        border: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      onChanged: (v) => widget.onChanged(double.tryParse(v.replaceAll(',', '.'))),
    ),
  );
}

/// Hours and minutes input.
class DurationField extends StatefulWidget {
  DurationField({super.key, required this.title, required this.seconds, required this.onChanged});

  final String title;
  final double seconds;
  final ValueChanged<double> onChanged;

  @override
  State<DurationField> createState() => _DurationFieldState();
}

class _DurationFieldState extends State<DurationField> {
  late final _h = TextEditingController(text: _hours == 0 ? '' : '$_hours');
  late final _m = TextEditingController(text: _minutes == 0 ? '' : '$_minutes');

  int get _hours => widget.seconds.toInt() ~/ 3600;
  int get _minutes => (widget.seconds.toInt() % 3600) ~/ 60;

  @override
  void dispose() {
    _h.dispose();
    _m.dispose();
    super.dispose();
  }

  void _changed() {
    final h = int.tryParse(_h.text) ?? 0;
    final m = (int.tryParse(_m.text) ?? 0).clamp(0, 59);
    widget.onChanged((h * 3600 + m * 60).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    Widget field(TextEditingController c, double width) => SizedBox(
      width: width,
      child: TextField(
        controller: c,
        textAlign: TextAlign.end,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          hintText: '0',
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        ),
        onChanged: (_) => _changed(),
      ),
    );
    return FormRow(
      title: Text(widget.title),
      maxControlWidth: 200,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            field(_h, 48),
            SizedBox(width: 4),
            Text('h', style: secondary),
            SizedBox(width: 8),
            field(_m, 40),
            SizedBox(width: 4),
            Text('min', style: secondary),
          ],
        ),
      ),
    );
  }
}

/// A text field row (nickname, notes).
class TextRow extends StatefulWidget {
  TextRow({super.key, required this.hint, required this.value, required this.onChanged, this.multiline = false});

  final String hint;
  final String value;
  final ValueChanged<String> onChanged;
  final bool multiline;

  @override
  State<TextRow> createState() => _TextRowState();
}

class _TextRowState extends State<TextRow> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListTile(
    title: TextField(
      controller: _c,
      minLines: 1,
      maxLines: widget.multiline ? 6 : 1,
      decoration: InputDecoration(hintText: widget.hint, border: InputBorder.none),
      onChanged: widget.onChanged,
    ),
  );
}

/// Searchable list of every Pokémon and form, or only of [choices] when given. Returns the pick.
Future<int?> pickPokemon(BuildContext context, {int? selection, List<PokemonEntry>? choices}) {
  // Without this, the field used before gets the keyboard back after choosing.
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push<int>(
    MaterialPageRoute(
      builder: (_) => PokemonPickerView(selection: selection, choices: choices),
    ),
  );
}

class PokemonPickerView extends StatefulWidget {
  PokemonPickerView({super.key, this.selection, this.choices});

  final int? selection;
  final List<PokemonEntry>? choices;

  @override
  State<PokemonPickerView> createState() => _PokemonPickerViewState();
}

class _PokemonPickerViewState extends State<PokemonPickerView> {
  String _search = '';

  List<PokemonEntry> get _results {
    final found = Pokedex.shared.search(_search);
    final choices = widget.choices;
    if (choices == null) return found;
    final ids = {for (final e in found) e.id};
    return choices.where((e) => ids.contains(e.id)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final tint = Theme.of(context).colorScheme.primary;
    return AppPage(
      appBar: PageBar(
        title: Text('Pokémon'),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(56),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SearchBar(
              hintText: 'Name or number',
              autoFocus: true,
              leading: Icon(Sym.search),
              elevation: WidgetStatePropertyAll(0),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
        ),
      ),
      body: ListView.builder(
        itemCount: results.length,
        itemBuilder: (context, i) {
          final e = results[i];
          return ListTile(
            leading: SpriteView(id: e.id, shiny: false, size: 44),
            title: Text(e.displayName),
            subtitle: Text(e.dexLabel, style: TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
            trailing: widget.selection == e.id ? Icon(Sym.check, color: tint) : null,
            onTap: () => Navigator.of(context).pop(e.id),
          );
        },
      ),
    );
  }
}

/// Pick a Pokémon or leave it empty.
class OptionalPokemonPicker extends StatelessWidget {
  OptionalPokemonPicker({
    super.key,
    required this.title,
    required this.pokemonID,
    required this.onChanged,
    this.choices,
  });

  final String title;
  final int? pokemonID;
  final ValueChanged<int?> onChanged;
  final List<PokemonEntry>? choices;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      FormRow(
        title: Text(title),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                pokemonID == null ? 'None' : Pokedex.shared.name(pokemonID!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
            Icon(Sym.forward),
          ],
        ),
        onTap: () async {
          final id = await pickPokemon(context, selection: pokemonID, choices: choices);
          if (id != null) onChanged(id);
        },
      ),
      if (pokemonID != null)
        ListTile(
          title: Text('Clear $title', style: TextStyle(color: Colors.red)),
          onTap: () => onChanged(null),
        ),
    ],
  );
}

/// A form switch row.
class SwitchRow extends StatelessWidget {
  SwitchRow({super.key, required this.title, required this.value, required this.onChanged});

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => ToggleRow(title: Text(title), value: value, onChanged: onChanged);
}

/// Shows a message with an OK button (iOS .alert).
Future<void> showMessage(BuildContext context, String text, {String? detail}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(text),
    content: detail == null ? null : Text(detail),
    actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('OK'))],
  ),
);

/// Asks to confirm a destructive action (iOS confirmationDialog). Returns the chosen label.
Future<String?> confirm(BuildContext context, String title, List<String> destructive) => showDialog<String>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Cancel')),
      for (final d in destructive)
        TextButton(
          onPressed: () => Navigator.of(context).pop(d),
          child: Text(d, style: TextStyle(color: Colors.red)),
        ),
    ],
  ),
);

/// The date picker row used in forms.
Future<DateTime?> pickDate(BuildContext context, DateTime initial) =>
    showDatePicker(context: context, initialDate: initial, firstDate: DateTime(1996), lastDate: DateTime(2100));

class DateField extends StatelessWidget {
  DateField({super.key, required this.title, required this.date, required this.onChanged});

  final String title;
  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => FormRow(
    title: Text(title),
    child: OutlinedButton(
      onPressed: () async {
        final d = await pickDate(context, date);
        if (d != null) onChanged(DateTime(d.year, d.month, d.day, date.hour, date.minute, date.second));
      },
      child: Text(Format.date(date)),
    ),
  );
}
