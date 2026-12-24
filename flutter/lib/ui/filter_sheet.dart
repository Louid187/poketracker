import 'features.dart';
import '../models/caught_record.dart' show cleanTags;
import '../models/catalog.dart';

// Port of FilterSheet, MultiSelectLink, OptionalDateRow, OptionalNumberRow
// (apple/PokeTracker/Features/Collection/CollectionFilter.swift).
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/collection_filter.dart';
import '../models/game.dart';
import '../models/pokedex.dart';
import 'form_widgets.dart';
import 'scope.dart';

const pokemonTypes = [
  'normal',
  'fire',
  'water',
  'grass',
  'electric',
  'ice',
  'fighting',
  'poison',
  'ground',
  'flying',
  'psychic',
  'bug',
  'rock',
  'ghost',
  'dragon',
  'dark',
  'steel',
  'fairy',
];

String typeName(String id) => id[0].toUpperCase() + id.substring(1);

typedef OptionGroup = (String title, List<(String value, String name)> options);

List<OptionGroup> get gameGroups => [
  for (final (gen, games) in Game.byGeneration) ('Generation $gen', [for (final g in games) (g.raw, g.displayName)]),
];

void showFilterSheet(BuildContext context, CollectionMode mode) {
  Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => FilterSheet(mode: mode)));
}

/// The filter sheet: saved filters, then every section. Every change is stored right away.
class FilterSheet extends StatefulWidget {
  const FilterSheet({super.key, required this.mode, this.profile = false});
  final bool profile;

  final CollectionMode mode;

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  CollectionFilter? _filter;

  CollectionFilter get filter => _filter!;

  void _update(void Function(CollectionFilter f) change) {
    setState(() => change(filter));
    if (widget.profile) {
      AppScope.of(context).setLocal('saveFilter', encodeFilter(filter));
    } else {
      AppScope.of(context).setFilter(widget.mode, filter.copy());
    }
  }

  void _replace(CollectionFilter f) {
    setState(() => _filter = f.copy());
    if (widget.profile) {
      AppScope.of(context).setLocal('saveFilter', encodeFilter(f));
    } else {
      AppScope.of(context).setFilter(widget.mode, f.copy());
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    _filter ??= widget.profile ? saveFilter(store) : store.filter(widget.mode);
    final shiny = widget.mode.isShiny;
    final saved = store.savedFilters;
    final current = filter.toJson().toString();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Filter'),
        centerTitle: true,
        automaticallyImplyLeading: false,
        leadingWidth: 110,
        leading: TextButton(
          onPressed: filter.isEmpty ? null : () => _replace(CollectionFilter()),
          child: const Text('Reset All'),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
      ),
      body: ListView(
        children: [
          if (!filter.isEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final e in filter.toJson().entries)
                  if (e.value.toString() != CollectionFilter().toJson()[e.key].toString())
                    InputChip(
                      label: Text('${e.key} · ${e.value}', overflow: TextOverflow.ellipsis),
                      onDeleted: () => _replace(CollectionFilter.fromJson(filter.toJson()..remove(e.key))),
                    ),
              ],
            ),
          const _Header('Saved Filters'),
          for (final s in saved)
            Dismissible(
              key: ValueKey(s.id),
              direction: DismissDirection.endToStart,
              background: Container(
                color: Colors.red,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 16),
                child: const Icon(Icons.delete, color: Colors.white),
              ),
              onDismissed: (_) => store.savedFilters = [
                for (final x in saved)
                  if (x.id != s.id) x,
              ],
              child: ListTile(
                title: Text(s.name),
                trailing: s.filter.toJson().toString() == current
                    ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                    : null,
                onTap: () => _replace(s.filter),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Save Current Filter'),
            enabled: !filter.isEmpty,
            onTap: () => _save(context),
          ),
          const Divider(),
          FormRow(
            title: const Text('Show'),
            child: DropdownButton<FilterStatus>(
              isExpanded: true,
              alignment: AlignmentDirectional.centerEnd,
              value: filter.status,
              underline: const SizedBox(),
              items: [for (final s in FilterStatus.values) DropdownMenuItem(value: s, child: Text(s.displayName))],
              onChanged: (v) => _update((f) => f.status = v!),
            ),
          ),
          const _Header('Pokémon'),
          MultiSelectLink(
            title: 'Generation',
            selection: {for (final g in filter.generations) '$g'},
            groups: [
              ('', [for (final g in Pokedex.generations) ('$g', 'Generation $g')]),
            ],
            onChanged: (s) => _update((f) => f.generations = {for (final x in s) int.parse(x)}),
          ),
          MultiSelectLink(
            title: 'Type',
            selection: filter.types,
            groups: [
              ('', [for (final t in pokemonTypes) (t, typeName(t))]),
            ],
            onChanged: (s) => _update((f) => f.types = s),
          ),
          if (!widget.profile)
            SwitchListTile(
              title: const Text('Include Forms'),
              value: filter.includeForms,
              onChanged: (v) => _update((f) => f.includeForms = v),
            ),
          const _Header('Caught'),
          MultiSelectLink(
            title: 'Ball',
            selection: filter.balls,
            groups: [
              ('', [('none', 'Not Set'), for (final b in balls) (b['id'] as String, b['name'] as String)]),
            ],
            onChanged: (v) => _update((f) => f.balls = v),
          ),
          MultiSelectLink(
            title: 'Gender',
            selection: filter.genders,
            groups: [
              ('', [('none', 'Not Set'), for (final g in genderNames.entries) (g.key, g.value)]),
            ],
            onChanged: (v) => _update((f) => f.genders = v),
          ),
          MultiSelectLink(
            title: 'Tags',
            selection: filter.tags,
            groups: [
              (
                '',
                [
                  ('none', 'No Tags'),
                  for (final tag in cleanTags([for (final r in AppScope.of(context).records) ...r.extra['tags'] ?? []]))
                    (tag, tag),
                ],
              ),
            ],
            onChanged: (v) => _update((f) => f.tags = v),
          ),
          MultiSelectLink(
            title: 'Caught In',
            selection: filter.caughtIn,
            groups: gameGroups,
            onChanged: (s) => _update((f) => f.caughtIn = s),
          ),
          MultiSelectLink(
            title: 'Currently In',
            selection: filter.currentlyIn,
            groups: [
              ('', [(Location.homeRaw, const Location.home().displayName)]),
              ...gameGroups,
            ],
            onChanged: (s) => _update((f) => f.currentlyIn = s),
          ),
          if (shiny) ...[
            FormRow(
              title: const Text('Found By'),
              child: DropdownButton<FoundBy>(
                isExpanded: true,
                alignment: AlignmentDirectional.centerEnd,
                value: filter.foundBy,
                underline: const SizedBox(),
                items: [for (final s in FoundBy.values) DropdownMenuItem(value: s, child: Text(s.displayName))],
                onChanged: (v) => _update((f) => f.foundBy = v!),
              ),
            ),
            MultiSelectLink(
              title: 'Method',
              selection: filter.methods,
              groups: [
                ('', [(CollectionFilter.noMethod, 'None'), for (final m in HuntMethod.values) (m.raw, m.displayName)]),
              ],
              onChanged: (s) => _update((f) => f.methods = s),
            ),
          ],
          MultiSelectLink(
            title: 'Flags',
            matchAll: true,
            selection: {for (final f in filter.flags) f.name},
            groups: [
              (
                '',
                [
                  for (final f in FilterFlag.values)
                    if (shiny || (f != FilterFlag.phase && f != FilterFlag.shinyCharm && f != FilterFlag.noDuration))
                      (f.name, f.displayName),
                ],
              ),
            ],
            onChanged: (s) => _update((f) => f.flags = {for (final x in s) FilterFlag.values.byName(x)}),
          ),
          ...advancedFilters(
            context,
            filter,
            (k, v) => _update((f) {
              if (v == null) {
                f.advanced.remove(k);
              } else {
                f.advanced[k] = v;
              }
            }),
          ),
          const _Header('Date'),
          OptionalDateRow(title: 'From', date: filter.dateFrom, onChanged: (d) => _update((f) => f.dateFrom = d)),
          OptionalDateRow(title: 'To', date: filter.dateTo, onChanged: (d) => _update((f) => f.dateTo = d)),
          if (shiny) ...[
            const _Header('Encounters'),
            OptionalNumberRow(
              title: 'At Least',
              value: filter.minEncounters,
              onChanged: (v) => _update((f) => f.minEncounters = v),
            ),
            OptionalNumberRow(
              title: 'At Most',
              value: filter.maxEncounters,
              onChanged: (v) => _update((f) => f.maxEncounters = v),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _save(BuildContext context) async {
    final store = AppScope.of(context);
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save Filter'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Name'),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(context).pop(controller.text), child: const Text('Save')),
        ],
      ),
    );
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return;
    store.savedFilters = [...store.savedFilters, SavedFilter(name: trimmed, filter: filter.copy())];
    setState(() {});
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      title.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// A row that opens a checklist; shows how many are chosen.
class MultiSelectLink extends StatelessWidget {
  const MultiSelectLink({
    super.key,
    required this.title,
    required this.selection,
    required this.groups,
    required this.onChanged,
    this.matchAll = false,
  });

  final String title;
  final Set<String> selection;
  final List<OptionGroup> groups;
  final ValueChanged<Set<String>> onChanged;

  /// Shown as "all of" (flags) rather than "any of".
  final bool matchAll;

  String get _summary {
    final names = [
      for (final g in groups)
        for (final (value, name) in g.$2)
          if (selection.contains(value)) name,
    ];
    return switch (names.length) {
      0 => matchAll ? 'None' : 'Any',
      1 => names[0],
      _ => '${names.length} chosen',
    };
  }

  @override
  Widget build(BuildContext context) => FormRow(
    title: Text(title),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            _summary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    ),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _MultiSelectPage(title: title, initial: selection, groups: groups, onChanged: onChanged),
      ),
    ),
  );
}

class _MultiSelectPage extends StatefulWidget {
  const _MultiSelectPage({required this.title, required this.initial, required this.groups, required this.onChanged});

  final String title;
  final Set<String> initial;
  final List<OptionGroup> groups;
  final ValueChanged<Set<String>> onChanged;

  @override
  State<_MultiSelectPage> createState() => _MultiSelectPageState();
}

class _MultiSelectPageState extends State<_MultiSelectPage> {
  late Set<String> _selection = {...widget.initial};

  void _set(Set<String> s) {
    setState(() => _selection = s);
    widget.onChanged({...s});
  }

  @override
  Widget build(BuildContext context) {
    final tint = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        children: [
          ListTile(title: const Text('Clear'), enabled: _selection.isNotEmpty, onTap: () => _set({})),
          for (final (groupTitle, options) in widget.groups) ...[
            if (groupTitle.isNotEmpty) _Header(groupTitle) else const Divider(),
            for (final (value, name) in options)
              ListTile(
                title: Text(name),
                trailing: _selection.contains(value) ? Icon(Icons.check, color: tint) : null,
                onTap: () =>
                    _set(_selection.contains(value) ? ({..._selection}..remove(value)) : {..._selection, value}),
              ),
          ],
        ],
      ),
    );
  }
}

/// Toggle that adds a date, then the date itself.
class OptionalDateRow extends StatelessWidget {
  const OptionalDateRow({super.key, required this.title, required this.date, required this.onChanged});

  final String title;
  final DateTime? date;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final value = date;
    return Column(
      children: [
        SwitchListTile(
          title: Text(title),
          value: value != null,
          onChanged: (on) => onChanged(on ? (value ?? DateTime.now()) : null),
        ),
        if (value != null) DateRow(title: title, date: value, onChanged: onChanged, labelHidden: true),
      ],
    );
  }
}

/// A date with a calendar picker.
class DateRow extends StatelessWidget {
  const DateRow({
    super.key,
    required this.title,
    required this.date,
    required this.onChanged,
    this.labelHidden = false,
  });

  final String title;
  final DateTime date;
  final ValueChanged<DateTime> onChanged;
  final bool labelHidden;

  @override
  Widget build(BuildContext context) => ListTile(
    title: labelHidden ? null : Text(title),
    trailing: OutlinedButton(
      onPressed: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(1996),
          lastDate: DateTime(2100),
        );
        if (picked != null) onChanged(picked);
      },
      child: Text(Format.date(date)),
    ),
  );
}

/// A whole number that may be left empty ("Any").
class OptionalNumberRow extends StatefulWidget {
  const OptionalNumberRow({super.key, required this.title, required this.value, required this.onChanged});

  final String title;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  State<OptionalNumberRow> createState() => _OptionalNumberRowState();
}

class _OptionalNumberRowState extends State<OptionalNumberRow> {
  late final _controller = TextEditingController(text: widget.value?.toString() ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(widget.title),
    trailing: SizedBox(
      width: 120,
      child: TextField(
        controller: _controller,
        textAlign: TextAlign.end,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(hintText: 'Any', border: InputBorder.none),
        onChanged: (v) => widget.onChanged(int.tryParse(v)),
      ),
    ),
  );
}
