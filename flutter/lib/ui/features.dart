import '../models/donuts.dart';

import 'dart:math' as math;
import 'dart:async';
import 'dart:typed_data' show Float32List;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:http/http.dart' as http;

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';

import '../models/stats.dart';
import '../models/game_data.dart';

import 'dart:io';

import '../models/route_plan.dart' show counterparts;
import 'export_file.dart';
import 'sync_screen.dart';

import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../data/sprite_store.dart';

import '../models/catalog.dart';
import '../models/caught_record.dart';
import '../models/collection_filter.dart';
import '../models/game.dart';
import '../models/hunt.dart';
import '../models/odds.dart';
import '../models/pokedex.dart';
import 'scope.dart';
import 'sprite_view.dart';
import 'form_widgets.dart';
import 'record_detail_screen.dart';
import 'pokemon_records_screen.dart';
import 'hunts/new_hunt_screen.dart';
import 'hunts/hunt_counter_screen.dart';

import 'filter_sheet.dart' show MultiSelectLink, FilterSheet, OptionalNumberRow;
part 'collect.dart';
part 'catching.dart';
part 'updates.dart';
part 'viewer.dart';
part 'training.dart';
part 'profiles.dart';
part 'wishlist.dart';
part 'dex.dart';
part 'open.dart';
part 'charts.dart';
part 'tools.dart';
part 'activity.dart';
part 'boxes.dart';
part 'battle.dart';
part 'missing.dart';
part 'unified.dart';

Future<void> Function(bool, bool)? switchMode;

typedef Data = Map<String, dynamic>;
final detailNav = GlobalKey<NavigatorState>();
Future<T?> openPage<T>(BuildContext c, Widget w) {
  final pane = detailNav.currentState;
  final route = MaterialPageRoute<T>(builder: (_) => w);
  if (pane != null && w is PokemonPage && Navigator.of(c) != pane && ModalRoute.of(c)?.isFirst == true) {
    return pane.pushAndRemoveUntil(route, (r) => r.isFirst);
  }
  return Navigator.of(c).push(route);
}

Future<void> startHunt(BuildContext c, NewHuntScreen form) async {
  final h = await openPage<Hunt>(c, form);
  if (h != null && c.mounted) await openPage(c, HuntCounterScreen(huntID: h.id));
}

Widget gameImage(Game g) {
  final file = logos[g.raw]?['file'];
  final fallback = SpriteView(id: g.table['mascot'], shiny: false, size: 44);
  return !showLogos || file == null
      ? fallback
      : FutureBuilder(
          future: SpriteStore.shared.logo(g.raw),
          builder: (c, s) => s.data == null
              ? fallback
              : Image.memory(s.data!, width: 54, height: 44, errorBuilder: (_, _, _) => fallback),
        );
}

Widget choice(
  String label,
  String? value,
  Map<String, String> items,
  ValueChanged<String> change, {
  Widget Function(String)? icon,
}) => ListTile(
  title: Text(label),
  subtitle: DropdownButton<String>(
    isExpanded: true,
    value: items.containsKey(value) ? value : null,
    items: [
      for (final e in items.entries)
        DropdownMenuItem(
          value: e.key,
          child: Row(
            children: [
              if (icon != null) icon(e.key),
              Expanded(
                child: Game.fromRaw(e.key) == null
                    ? Text(e.value, overflow: TextOverflow.ellipsis)
                    : gameText(Game.fromRaw(e.key)!),
              ),
            ],
          ),
        ),
    ],
    onChanged: (v) {
      if (v != null) change(v);
    },
  ),
);
Map<String, String> gameNames(Iterable<Game> games) => {for (final g in games) g.raw: g.displayName};
void put(Data map, String key, String value) {
  if (value.isEmpty) {
    map.remove(key);
  } else {
    map[key] = value;
  }
}

Future<String?> askText(BuildContext c, String label, [String value = '']) => showDialog<String>(
  context: c,
  builder: (ctx) => AlertDialog(
    title: Text(label),
    content: TextFormField(initialValue: value, autofocus: true, onChanged: (v) => value = v),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
      FilledButton(
        onPressed: () {
          if (value.trim().isNotEmpty) Navigator.pop(ctx, value.trim());
        },
        child: const Text('Done'),
      ),
    ],
  ),
);

Widget profileChoice(BuildContext c, Game g, Data extra, VoidCallback changed) {
  final profiles = AppScope.of(c).data.profiles.where((p) => p['game'] == g.raw);

  return choice('Profile', extra['profileID'] ?? '', {'': 'None', for (final p in profiles) p['id']: p['name']}, (v) {
    put(extra, 'profileID', v);
    changed();
  });
}

Widget ballImage(String? id) {
  final b = balls.where((b) => b['id'] == id).firstOrNull;
  if (b == null) return const SizedBox.shrink();
  return FutureBuilder(
    future: SpriteStore.shared.ball(b),
    builder: (c, s) => s.data == null ? const SizedBox(width: 28) : Image.memory(s.data!, width: 28, height: 28),
  );
}

const genderNames = {'male': 'Male', 'female': 'Female', 'genderless': 'Genderless'};
Widget ballChoice(Data fields, VoidCallback update) =>
    choice('Ball', fields['ball'] ?? '', {'': 'Not Set', for (final b in balls) b['id']: b['name']}, (v) {
      put(fields, 'ball', v);
      update();
    }, icon: ballImage);
Widget genderChoice(Data fields, int? id, VoidCallback update) {
  final list = id == null ? genderNames.keys.toList() : genders(id);
  if (list.length == 1) return ValueRow(title: 'Gender', value: genderNames[list.first]!);
  return choice('Gender', fields['gender'] ?? '', {'': 'Not Set', for (final g in list) g: genderNames[g]!}, (v) {
    put(fields, 'gender', v);
    update();
  });
}

void applyDetails(Data target, Data values, int id) {
  target.addAll(values);
  if (genders(id).length == 1) {
    target['gender'] = genders(id).first;
  } else if (!genders(id).contains(target['gender'])) {
    target.remove('gender');
  }
}

List<Widget> details(Data extra, int? id, VoidCallback update) => [
  ballChoice(extra, update),
  genderChoice(extra, id, update),
  Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: TextFormField(
      decoration: const InputDecoration(labelText: 'Tags', hintText: 'Alpha, Event'),
      initialValue: (extra['tags'] ?? []).join(', '),
      onChanged: (v) {
        final tags = cleanTags(v.split(','));
        if (tags.isEmpty) {
          extra.remove('tags');
        } else {
          extra['tags'] = tags;
        }
        update();
      },
    ),
  ),
];
const themes = {
  '': 'Default',
  'type': "Target’s Type",
  'red': 'Red',
  'orange': 'Orange',
  'yellow': 'Yellow',
  'green': 'Green',
  'teal': 'Teal',
  'blue': 'Blue',
  'purple': 'Purple',
  'pink': 'Pink',
};
Color? huntColor(BuildContext c, Hunt h) {
  final key = AppScope.of(c).local('colorLook') == 'off' ? '' : 'type';
  return themeColor(key, h);
}

Color? themeColor(String key, Hunt? h) {
  if (key != 'type' || h == null) {
    return const {
      'red': Colors.red,
      'orange': Colors.orange,
      'yellow': Colors.yellow,
      'green': Colors.green,
      'teal': Colors.teal,
      'blue': Colors.blue,
      'purple': Colors.purple,
      'pink': Colors.pink,
    }[key];
  }
  final id = h.slots.where((s) => s.isTarget).firstOrNull?.pokemonID ?? h.slots.firstOrNull?.pokemonID ?? h.pokemonID;
  final type = Pokedex.shared.entry(id)?.types.firstOrNull;
  return typeColor(type);
}

Color typeColor(String? type) {
  const colors = {
    'normal': 0xa8a77a,
    'fire': 0xee8130,
    'water': 0x6390f0,
    'grass': 0x7ac74c,
    'electric': 0xf7d02c,
    'ice': 0x96d9d6,
    'fighting': 0xc22e28,
    'poison': 0xa33ea1,
    'ground': 0xe2bf65,
    'flying': 0xa98ff3,
    'psychic': 0xf95587,
    'bug': 0xa6b91a,
    'rock': 0xb6a136,
    'ghost': 0x735797,
    'dragon': 0x6f35fc,
    'dark': 0x705746,
    'steel': 0xb7b7ce,
    'fairy': 0xd685ad,
  };
  return Color(0xff000000 | (colors[type] ?? 0xa8a77a));
}
