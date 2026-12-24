part of 'features.dart';

const widgetBridge = MethodChannel('poketracker/widget');
Hunt? widgetHunt(AppStore s) {
  final selected = s.hunts.where((h) => h.id == s.local('widgetHunt')).firstOrNull;
  return selected ?? currentHunts(s).firstOrNull;
}

List<Hunt> currentHunts(AppStore s) => s.hunts.where((h) => h.isActive && !h.isOnHold).toList()
  ..sort((a, b) {
    if (a.isTimerRunning != b.isTimerRunning) return a.isTimerRunning ? -1 : 1;
    return (b.lastEncounterAt ?? b.startedAt).compareTo(a.lastEncounterAt ?? a.startedAt);
  });
String widgetBackground(AppStore s, Hunt h) =>
    (s.local('colorLook') == 'off'
            ? const Color(0xff171d2c)
            : Color.alphaBlend((themeColor('type', h) ?? Colors.blue).withValues(alpha: .5), Colors.black))
        .toARGB32()
        .toString();

Future<void> syncWidget(BuildContext c, AppStore s) async {
  if (!Platform.isAndroid || s.testing) return;
  void launch(String? id) {
    if (c.mounted && !s.closed && s.hunts.any((h) => h.id == id)) {
      Navigator.of(c).popUntil((route) => route.isFirst);
      openPage(c, HuntCounterScreen(huntID: id!));
    }
  }

  widgetBridge.setMethodCallHandler((call) async {
    if (call.method == 'open') launch(call.arguments);
  });
  String? last;
  int version = 0;
  Future<void> refresh() async {
    if (s.closed) return;
    final h = widgetHunt(s);
    final payload = <String, String>{
      if (h != null) ...{
        'id': h.id,
        'title': h.title,
        'background': widgetBackground(s, h),
        'chance': Format.percent(h.chance(h.phaseEncounters)),
        'ratio': '${(1000 * h.chance(h.phaseEncounters)).round()}',
        for (final (i, item) in currentHunts(s).take(3).indexed) ...{
          'id$i': item.id,
          'label$i': '${item.title}    ·    ${Format.number(item.encounters)}',
          'bg$i': widgetBackground(s, item),
        },
        'count': '${h.isActive ? "" : "✦ "}${Format.number(h.encounters)}',
        'game': h.game.displayName,
        'color': (0xff000000 | int.parse(h.game.table['color'].substring(1), radix: 16)).toString(),
      },
    };
    final key = '$payload-${h?.pokemonID}-${s.spriteStyle}';
    if (last == key) return;
    last = key;
    final current = ++version;
    await widgetBridge.invokeMethod('update', payload);
    if (h == null) return;
    final style = SpriteStyle.fromRaw(s.spriteStyle).still;
    final sprite = SpriteStore.shared;
    final data = await sprite.image(h.pokemonID, true, style);
    if (data != null && !s.closed && version == current) {
      await widgetBridge.invokeMethod('update', {...payload, 'image': sprite.localFile(h.pokemonID, true, style).path});
    }
  }

  s.addListener(refresh);
  refresh();
  launch(await widgetBridge.invokeMethod<String>('open'));
}

List<Data> runningEvents(AppStore s, {bool open = false, DateTime? time}) {
  final now = time ?? DateTime.now(),
      games = s.data.profiles.map((v) => v['game']).toSet(),
      dismissed = s.local('dismissEvents').split(',');
  return List<Data>.from(runningBook['items'] ?? []).where((v) {
    if (now.isBefore(DateTime.parse(v['start'])) || now.isAfter(DateTime.parse(v['end']))) return false;
    if (!open) return true;
    return !dismissed.contains(v['id']) &&
        (v['games'] as List).any(games.contains) &&
        !s.records.any(
          (r) => v['event'] != null
              ? r.extra['event'] == v['event']
              : r.pokemonID == v['pokemon'] && v['games'].contains(r.gameRaw),
        );
  }).toList()..sort((a, b) => a['end'].compareTo(b['end']));
}

final notifications = FlutterLocalNotificationsPlugin();
Future<void> reminders(AppStore s, {bool request = false}) async {
  if (s.testing || (!Platform.isAndroid && !Platform.isWindows)) return;
  final enabled = s.local('eventReminders') == '1';
  if (!request && !enabled) return;
  await notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      windows: WindowsInitializationSettings(
        appName: 'PokeTracker',
        appUserModelId: 'app.louid.poketracker',
        guid: '91df2b87-a883-49bc-9303-b1e86ca2889b',
      ),
    ),
  );
  if (request && enabled && Platform.isAndroid) {
    final allowed = await notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    if (allowed != true) {
      s.setLocal('eventReminders', '');
      return;
    }
  }
  await notifications.cancelAll();
  if (!enabled) return;
  int i = 0;
  for (final item in runningEvents(s, open: true)) {
    final end = DateTime.parse(item['end']).toLocal();
    final at = DateTime(end.year, end.month, end.day - 2, 18);
    if (at.isBefore(DateTime.now())) continue;
    await notifications.zonedSchedule(
      id: ++i,
      title: item['title'],
      body: 'Ends in two days · ${item["how"]}',
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails('events', 'Events'),
        windows: WindowsNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}

void watchEvents(AppStore s) {
  if (s.testing) return;
  String last = '';
  void check() {
    final key = runningEvents(s, open: true).map((v) => v['id']).join(',');
    if (key != last && s.local('eventReminders') == '1') {
      reminders(s).catchError((Object e) => debugPrint('Reminder: $e'));
    }
    last = key;
  }

  check();
  s.addListener(check);
}

Widget reminderTile(BuildContext c) {
  final s = AppScope.of(c);
  if (s.testing) return const SizedBox.shrink();
  return SwitchListTile(
    title: const Text('Remind Me Before They End'),
    subtitle: const Text('Two days before an event ends'),
    value: s.local('eventReminders') == '1',
    onChanged: (v) async {
      s.setLocal('eventReminders', v ? '1' : '');
      try {
        await reminders(s, request: true);
      } catch (e) {
        s.setLocal('eventReminders', '');
        if (c.mounted) {
          ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('Could not schedule reminders: $e')));
        }
      }
    },
  );
}

String eventName(Data v) => v['n'] == '' ? Pokedex.shared.name(v['p']) : v['n'];
List<Game> eventGames(Data v) => [for (final i in v['g']) ?Game.fromRaw(eventsBook['games'][i])];
void applyEvent(Data d, Data v) {
  d['event'] = v['id'];
  if (v['b'] != null) d['ball'] ??= v['b'];
  if (v['v']?.length == 1) d['level'] ??= v['v'].first;
  final Data info = Data.from(d['collector'] ?? {});
  final ot = v['o']?['all'] ?? v['o']?[info['language'] ?? 'en'];
  if (ot != null) info['trainer'] ??= ot;
  if (v['i']?.length == 1) info['trainerID'] ??= v['i'].first.toString();
  if (info.isNotEmpty) d['collector'] = info;
}

Widget eventFields(BuildContext c, Data extra, int? id, Game game, VoidCallback change) {
  final key = extra['event'] ?? '',
      row = (eventsBook['events'] as List? ?? []).where((e) => e['id'] == key).firstOrNull;
  return Column(
    children: [
      SwitchRow(
        title: 'Event',
        value: key != '',
        onChanged: (v) {
          extra['event'] = v ? 'other' : '';
          change();
        },
      ),
      if (key != '')
        ListTile(
          title: Text(
            row != null
                ? eventName(row)
                : key == 'other'
                ? 'Choose Event'
                : key,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final v = await openPage<Data>(c, eventsPage(id: id, game: game, pick: true));
            if (v != null && c.mounted) {
              if (v.isEmpty) {
                extra['event'] = 'other';
              } else {
                applyEvent(extra, v);
              }
              change();
            }
          },
        ),
    ],
  );
}

Widget runningRow(BuildContext c, Data v, {bool dismiss = false}) {
  final s = AppScope.of(c);
  return ListTile(
    title: Text(v['title']),
    subtitle: Text('Ends ${v["end"].substring(0, 10)} UTC · ${v["how"]}'),
    trailing: dismiss
        ? IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => s.setLocal('dismissEvents', '${s.local("dismissEvents")},${v["id"]}'),
          )
        : null,
    onTap: () => openPage(
      c,
      Scaffold(
        appBar: AppBar(title: Text(v['title'])),
        body: ListView(
          children: [
            for (final g in v['games']) ListTile(title: gameText(Game.fromRaw(g)!)),
            ListTile(title: Text(v['how']), subtitle: Text('Ends ${v["end"].substring(0, 10)} UTC')),
            if (v['code'] != null)
              ListTile(
                title: SelectableText(v['code']),
                trailing: IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () => Clipboard.setData(ClipboardData(text: v['code'])),
                ),
              ),
            if (v['pokemon'] != null)
              ListTile(
                title: const Text('Add Catch'),
                onTap: () => openPage(
                  c,
                  AddPokemonScreen(
                    pokemonID: v['pokemon'],
                    isShiny: v['shiny'] == true,
                    initialGame: Game.fromRaw(v['games'].first),
                    event: (eventsBook['events'] as List).where((e) => e['id'] == v['event']).firstOrNull,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

Widget eventsPage({int? id, Game? game, bool pick = false}) {
  var q = '';
  return StatefulBuilder(
    builder: (c, set) {
      final list = (eventsBook['events'] as List)
          .where(
            (v) =>
                (id == null || v['p'] == id) &&
                (game == null || eventGames(v).contains(game)) &&
                (q.isEmpty ||
                    '${Pokedex.shared.name(v["p"])} ${v["n"]} ${v["o"] ?? ""} ${v["i"] ?? ""}'.matchesSearch(q)),
          )
          .toList();
      return Scaffold(
        appBar: AppBar(title: const Text('Events')),
        body: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Pokémon, event, trainer or ID No.',
              ),
              onChanged: (v) => set(() => q = v),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: list.length + 1,
                itemBuilder: (ctx, i) {
                  if (i == 0) {
                    return Column(
                      children: [
                        if (pick)
                          ListTile(title: const Text('Other'), onTap: () => Navigator.pop(c, <String, dynamic>{})),
                        if (!pick && id == null && q.isEmpty)
                          for (final v in runningEvents(AppScope.of(c))) runningRow(c, v),
                      ],
                    );
                  }
                  final Data v = list[i - 1];
                  final games = eventGames(v);
                  return ListTile(
                    leading: SpriteView(id: v['p'], shiny: v['s'] == 1, size: 44),
                    title: Text(eventName(v)),
                    subtitle: Text([Pokedex.shared.name(v['p']), ...?v['i']].join(' · ')),
                    onTap: () {
                      if (pick) {
                        Navigator.pop(c, v);
                        return;
                      }
                      openPage(
                        c,
                        Scaffold(
                          appBar: AppBar(title: Text(eventName(v))),
                          body: ListView(
                            children: [
                              SpriteView(id: v['p'], shiny: v['s'] == 1, size: 140),
                              for (final (k, t) in [
                                ('o', 'OT'),
                                ('i', 'ID No.'),
                                ('v', 'Level'),
                                ('b', 'Ball'),
                                ('l', 'Languages'),
                              ])
                                if (v[k] != null)
                                  ListTile(
                                    title: Text(t),
                                    subtitle: Text(v[k] is List ? v[k].join(', ') : v[k].toString()),
                                  ),
                              for (final g in games)
                                ListTile(
                                  title: gameText(g),
                                  trailing: const Text('Add Catch'),
                                  onTap: () => openPage(
                                    c,
                                    AddPokemonScreen(pokemonID: v['p'], isShiny: v['s'] == 1, initialGame: g, event: v),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}

Widget herbaPage() {
  String kind = '', area = '';
  return StatefulBuilder(
    builder: (c, set) => Scaffold(
      appBar: AppBar(title: const Text('Where to Get Herba Mystica')),
      body: ListView(
        children: [
          choice('Kind', kind, {
            '': 'All',
            for (final (i, n) in (herbaBook['kinds'] as List).indexed) '$i': n,
          }, (v) => set(() => kind = v)),
          choice('Area', area, {
            '': 'All',
            'paldea': 'Paldea',
            'kitakami': 'Kitakami',
            'terarium': 'Terarium',
          }, (v) => set(() => area = v)),
          for (final r in herbaBook['raids'])
            if ((kind == '' || r['k'].contains(int.parse(kind))) && (area == '' || r['a'] == area))
              ListTile(
                leading: SpriteView(id: r['p'], shiny: false, size: 40),
                title: Text('${Pokedex.shared.name(r["p"])} · ${r["s"]}★'),
                subtitle: Text(
                  '${r["a"]} · ${[for (final i in r["k"]) herbaBook["kinds"][i]].join(", ")} · ${herbaBook["chance"]["${r["s"]}"]}% each',
                ),
                trailing: r['g'] == null ? null : gameText(Game.fromRaw(r['g'])!),
              ),
        ],
      ),
    ),
  );
}

List<Data> presets(AppStore s) => s.local('presets').isEmpty ? [] : List<Data>.from(jsonDecode(s.local('presets')));
Widget savePreset(Game game, HuntMethod method, HuntSettings settings, {Data? previous}) => Builder(
  builder: (c) => ListTile(
    title: const Text('Save as Preset'),
    onTap: () async {
      final s = AppScope.of(c), name = await askText(c, 'Preset Name', previous?['name'] ?? method.nameIn(game));
      if (name == null) return;
      final list = presets(s)..removeWhere((p) => previous != null && p['id'] == previous['id']);
      list.add({
        'id': previous?['id'] ?? newUUID(),
        'name': name,
        'game': game.raw,
        'method': method.raw,
        'settings': settings.toJson(),
      });
      s.setLocal('presets', jsonEncode(list));
      if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('Preset saved')));
    },
  ),
);
Widget presetPage({bool pick = false}) {
  bool edit = false;
  return StatefulBuilder(
    builder: (c, set) {
      final s = AppScope.of(c), list = presets(s);
      return Scaffold(
        appBar: AppBar(
          title: const Text('Presets'),
          actions: [
            IconButton(
              icon: Icon(s.local('presetTiles') == '1' ? Icons.list : Icons.grid_view),
              onPressed: () => s.setLocal('presetTiles', s.local('presetTiles') == '1' ? '' : '1'),
            ),
            TextButton(onPressed: () => set(() => edit = !edit), child: Text(edit ? 'Done' : 'Edit Presets')),
          ],
        ),
        body: GridView.extent(
          maxCrossAxisExtent: s.local('presetTiles') == '1' ? 320 : MediaQuery.sizeOf(c).width,
          mainAxisExtent: 160,
          children: [
            if (list.isEmpty) const ListTile(title: Text('No Presets')),
            for (final p in list)
              coloredPanel(
                c,
                Color(0xff000000 | int.parse(Game.fromRaw(p['game'])!.table['color'].substring(1), radix: 16)),
                ListTile(
                  title: Text(p['name']),
                  subtitle: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      gameText(Game.fromRaw(p['game'])!),
                      Text(
                        rankedLabel(
                          Game.fromRaw(p['game'])!,
                          HuntMethod.fromRaw(p['method'])!,
                          HuntSettings.fromJson(p['settings']),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  trailing: edit
                      ? IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () {
                            list.remove(p);
                            s.setLocal('presets', jsonEncode(list));
                          },
                        )
                      : null,
                  onTap: () {
                    if (pick && !edit) {
                      Navigator.pop(c, p);
                      return;
                    }
                    final screen = NewHuntScreen(preset: p, editingPreset: edit);
                    if (edit) {
                      openPage(c, screen);
                    } else {
                      startHunt(c, screen);
                    }
                  },
                ),
              ),
          ],
        ),
      );
    },
  );
}

bool canWidget(BuildContext c) => Platform.isAndroid && !AppScope.of(c).testing;
Widget widgetChoice(BuildContext c, Hunt h) {
  final s = AppScope.of(c);
  return canWidget(c)
      ? SwitchRow(
          title: 'Show in Widget',
          value: s.local('widgetHunt') == h.id,
          onChanged: (v) => s.setLocal('widgetHunt', v ? h.id : ''),
        )
      : const SizedBox.shrink();
}

List<Widget> catchExtras(BuildContext c, Data extra, Game game, int? id, VoidCallback change) {
  final forms = cosmetics(id);
  return [
    if (forms.isNotEmpty)
      choice('Form', extra['form'] ?? '', {'': 'Unknown', for (final v in forms) v['id']: v['name']}, (v) {
        extra['form'] = v;
        change();
      }),
    if (id == 327)
      ListTile(
        title: const Text('Spots'),
        subtitle: Text(spotText(extra['spots'] ?? '', game)),
        onTap: () async {
          final v = await openPage<String>(c, spotEditor(extra['spots'], game));
          if (v != null && c.mounted) {
            extra['spots'] = v;
            change();
          }
        },
      ),
    eventFields(c, extra, id, game, change),
  ];
}

bool own(AppStore s, String key) => s.local('slot$key') == '1';
void slotOptions(BuildContext c) {
  final s = AppScope.of(c);
  showDialog<void>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Own Slots'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final k in ['Forms', 'Genders', 'After the Main Dex'])
              SwitchListTile(
                title: Text(k),
                value: own(s, k),
                onChanged: (v) => set(() => s.setLocal('slot$k', v ? '1' : '')),
              ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))],
      ),
    ),
  );
}

int recordSlot(CaughtRecord r, [AppStore? s, int gen = 99]) {
  final id = r.currentPokemonID;
  if (s == null || own(s, 'Forms')) {
    final i = cosmetics(id).indexWhere((f) => f['id'] == r.extra['form'] && (f['gen'] ?? 0) <= gen);
    if (i >= 0) return id + i * slotStep;
  }
  return gen >= 4 && (s == null || own(s, 'Genders')) && r.extra['gender'] == 'female' && hasFemale(id)
      ? slotStep + id
      : id;
}

List<PokemonEntry> withSlots(List<PokemonEntry> entries, AppStore s) {
  final base = <PokemonEntry>[], tail = <PokemonEntry>[];
  for (final e in entries) {
    base.add(e);
    (own(s, 'After the Main Dex') ? tail : base).addAll(extras(e, forms: own(s, 'Forms'), genders: own(s, 'Genders')));
  }
  return [...base, ...tail];
}
