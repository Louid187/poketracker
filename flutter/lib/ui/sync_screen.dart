import 'dart:convert';

import 'package:flutter/foundation.dart' show kReleaseMode;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'look.dart';

import 'package:url_launcher/url_launcher.dart';

import '../models/pokedex.dart';
import '../data/app_store.dart';
import '../data/sync.dart';
import 'features.dart' show profileTitle;
import 'sprite_view.dart';

Sync? syncService;
bool newer(String version, String current) {
  final a = version.split('.').map(int.tryParse).toList(), b = current.split('.').map(int.parse).toList();
  if (a.length != 3 || a.contains(null)) return false;
  for (int i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i]! > b[i];
  }
  return false;
}

Uri? release(Map data, bool windows) {
  final tag = data['tag_name'] as String;
  if (!RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag) || data['prerelease'] == true || data['draft'] == true) {
    return null;
  }
  final v = tag.substring(1);
  final file = windows ? 'PokeTracker-Windows-$v.zip' : 'PokeTracker-Android-$v.apk';
  if (!newer(v, appVersion) || !(data['assets'] as List).any((a) => a['name'] == file)) {
    return null;
  }
  return Uri.parse('https://github.com/Louid187/poketracker/releases/tag/$tag');
}

Future<void> notices(BuildContext context, AppStore store) async {
  final finished = kReleaseMode && !const bool.fromEnvironment('LOCAL_TEST');
  final previous = store.local('lastSeenRelease');
  final news = store.seen.isEmpty
      ? store.hunts.isNotEmpty || store.records.isNotEmpty || store.data.profiles.isNotEmpty
      : newer(appVersion, store.seen) || finished && store.seen == appVersion && previous != appVersion;
  if (news) {
    final text = await rootBundle.loadString('assets/CHANGELOG.md');
    final notes = releaseNotes(text, store.seen == appVersion ? (previous.isEmpty ? '0.8.14' : previous) : store.seen);
    if (!context.mounted) return;
    await Navigator.of(context, rootNavigator: true).push(sheet<void>((_) => WhatsNewPage(notes: notes)));
  }
  if (finished) store.setLocal('lastSeenRelease', appVersion);
  await store.markSeen(appVersion);
  if (!store.checks) return;
  try {
    final res = await http
        .get(Uri.parse('https://api.github.com/repos/Louid187/poketracker/releases/latest'))
        .timeout(Duration(seconds: 8));
    if (res.statusCode != 200) return;
    final url = release(jsonDecode(res.body), Platform.isWindows);
    if (url == null || !context.mounted || !store.checks) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Update Available'),
        content: Text('PokeTracker ${url.pathSegments.last}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Later')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              launchUrl(url, mode: LaunchMode.externalApplication);
            },
            child: Text('Open Release'),
          ),
        ],
      ),
    );
  } catch (_) {
    /* Offline launches are normal. */
  }
}

String describe(Map? p, {bool compact = false}) {
  if (p != null) {
    p = {...p}..remove('oddsSoFar');
    if (compact) {
      p = {
        for (final k in [
          'game',
          'method',
          'encounters',
          'elapsedSeconds',
          'timerStartedAtMS',
          'date',
          'name',
          'title',
          'notes',
          'priority',
          'value',
        ])
          if (p[k] != null) k: p[k],
      };
    }
  }
  if (p == null) return 'Deleted';
  final lines = <String>[];
  final ms = p['timerStartedAtMS'];
  if (ms is num) {
    lines.add('Running Since: ${DateTime.fromMillisecondsSinceEpoch(ms.toInt()).toLocal()}'.split('.').first);
    p = {...p}..remove('timerStartedAtMS');
  }
  void describeField(String label, dynamic value) {
    if (value is Map) {
      for (final k in value.keys) {
        if (k == 'id') continue;
        final field = k.toString().replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}');
        describeField('${label.isEmpty ? '' : '$label / '}${field[0].toUpperCase()}${field.substring(1)}', value[k]);
      }
    } else if (value is List) {
      for (int i = 0; i < value.length; i++) {
        describeField('$label ${i + 1}', value[i]);
      }
    } else {
      final text = value is bool ? (value ? 'Yes' : 'No') : value.toString();
      if (text.isNotEmpty) lines.add('$label: $text');
    }
  }

  describeField('', p);
  return lines.join('\n');
}

class SyncScreen extends StatelessWidget {
  SyncScreen({super.key, required this.sync});
  final Sync sync;
  String conflictTitle(String k) {
    final p = sync.ledger.current[k]?['payload'] ?? sync.ledger.conflicts[k]['payload'];
    if (p == null) return 'Deleted';
    if (k.startsWith('profile:')) return profileTitle(p);
    if (k.startsWith('bingo:')) return p['name'];
    if (k.startsWith('wish:')) return 'Wish - ${Pokedex.shared.name(p['pokemonID'])}';
    if (k.startsWith('plan:')) return p['file']['title'] ?? 'Route Plan';
    if (k.startsWith('filter:')) return 'Saved Filter - ${p['name']}';
    if (k.startsWith('preference:')) return 'Setting - ${p['key']}';
    final label = k.startsWith('hunt:') ? 'Hunt' : 'Catch';
    return '$label - ${Pokedex.shared.name(p['pokemonID'])}';
  }

  Future<void> ip(BuildContext context) async {
    String host = '';
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Connect by IP Address'),
        content: TextField(
          autofocus: true,
          decoration: InputDecoration(hintText: '192.168.1.10'),
          onChanged: (v) => host = v.trim(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, host), child: Text('Connect')),
        ],
      ),
    );
    if (value != null && value.isNotEmpty) await sync.connect(value);
  }

  Future<void> remove(BuildContext context, String id, String title) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$title?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Confirm')),
        ],
      ),
    );
    if (yes == true) await sync.remove(id);
  }

  @override
  Widget build(BuildContext context) => AppPage(
    appBar: PageBar(title: Text('Sync'), types: const ['water', 'ice']),
    body: ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final s = sync;
        return ListView(
          children: [
            if (s.error != null)
              ListTile(
                leading: Icon(Sym.warning),
                title: Text(s.error!),
                trailing: s.ready
                    ? TextButton(
                        onPressed: () {
                          s.error = null;
                          s.restart();
                        },
                        child: Text('Try Again'),
                      )
                    : null,
              ),
            if (s.ready) ...[
              ToggleRow(title: Text('Find Devices'), value: s.find, onChanged: s.pairing ? null : s.setFind),
              if (s.pairing && s.code == null) LinearProgressIndicator(),
              if (s.code != null)
                Card(
                  child: Column(
                    children: [
                      Text(s.peerName ?? ''),
                      SelectableText(s.code!, style: Theme.of(context).textTheme.displaySmall),
                      if (s.prompt != null)
                        OverflowBar(
                          children: [
                            TextButton(onPressed: () => s.answer(false), child: Text('Cancel')),
                            FilledButton(onPressed: () => s.answer(true), child: Text('Link')),
                          ],
                        )
                      else
                        TextButton(onPressed: s.cancel, child: Text('Cancel')),
                    ],
                  ),
                ),
              if (s.pairing && s.code == null) TextButton(onPressed: s.cancel, child: Text('Cancel')),
              if (s.find && !s.pairing) ...[
                if (s.nearby.isEmpty) ListTile(title: Text('Searching...')),
                for (final d in s.nearby.values)
                  ListTile(
                    leading: Icon(Sym.pc),
                    title: Text(d.name),
                    trailing: Text('Link'),
                    onTap: () => s.connect(s.address(d)!, d.port),
                  ),
                ListTile(leading: Icon(Sym.network), title: Text('Connect by IP Address'), onTap: () => ip(context)),
              ],
              if (s.group != null) ...[
                Divider(),
                Center(
                  child: Column(
                    children: [
                      Icon(Platform.isWindows ? Sym.pc : Sym.phone, size: 44),
                      Text('This Device'),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          for (final m in s.active)
                            if (m['deviceId'] != s.id)
                              Column(
                                children: [
                                  Container(
                                    width: 3,
                                    height: 30,
                                    color: s.online.containsKey(m['deviceId']) ? Colors.green : Colors.grey,
                                  ),
                                  Chip(label: Text(m['name'])),
                                ],
                              ),
                        ],
                      ),
                    ],
                  ),
                ),
                ListTile(title: Text('Linked Devices')),
                for (final m in s.active)
                  if (m['deviceId'] != s.id)
                    ListTile(
                      title: Text(m['name']),
                      subtitle: Text(s.online.containsKey(m['deviceId']) ? 'Connected' : 'Offline'),
                      trailing: IconButton(
                        icon: Icon(Icons.link_off),
                        tooltip: 'Remove',
                        onPressed: () => remove(context, m['deviceId'], "Remove ${m['name']}"),
                      ),
                    ),
                Divider(),
                ListTile(title: Text('Conflicts (${s.ledger.conflicts.length})')),
                for (final k in s.ledger.conflicts.keys)
                  ExpansionTile(
                    title: Text(conflictTitle(k)),
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final choice in ['This Device', 'Other'])
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.all(8),
                                child: Column(
                                  children: [
                                    Text(choice),
                                    Text(
                                      describe(
                                        (choice == 'Other' ? s.ledger.conflicts[k] : s.ledger.current[k])?['payload'],
                                        compact:
                                            s.ledger.conflicts[k]['payload'] == null ||
                                            s.ledger.current[k]?['payload'] == null,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      Wrap(
                        children: [
                          for (final choice in [
                            'This Device',
                            'Other',
                            if ((k.startsWith('hunt:') || k.startsWith('record:')) &&
                                s.ledger.current[k]?['payload'] != null &&
                                s.ledger.conflicts[k]['payload'] != null)
                              'Both',
                          ])
                            TextButton(
                              onPressed: () async {
                                await s.ledger.resolve(k, choice);
                                s.refreshUI();
                              },
                              child: Text('Keep $choice'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ListTile(title: Text('Unlink This Device'), onTap: () => remove(context, s.id, 'Unlink This Device')),
              ],
            ],
          ],
        );
      },
    ),
  );
}

/// Shows "Sync Update Required" once per incompatible device while Settings is open.
class SyncUpdateNotice extends StatefulWidget {
  SyncUpdateNotice({super.key, required this.sync, required this.child});
  final Sync? sync;
  final Widget child;

  @override
  State<SyncUpdateNotice> createState() => _SyncUpdateNoticeState();
}

class _SyncUpdateNoticeState extends State<SyncUpdateNotice> {
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    widget.sync?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    widget.sync?.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    final s = widget.sync;
    final message = s?.updateNotice;
    if (s == null || message == null || _showing || !mounted) return;
    _showing = true;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sync Update Required'),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text('OK'))],
      ),
    );
    s.updateNotice = null;
    _showing = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

String whatsNew(String text, [String previous = '0.7.1']) => releaseNotes(
  text,
  previous,
).map((n) => '${n.$1}\n${n.$2.replaceAll('### ', '').replaceAll('**', '').trim()}').join('\n\n');

/// Every version after `previous`, newest first, with its notes in Markdown.
List<(String, String)> releaseNotes(String text, String previous) {
  if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(previous)) previous = '0.7.1';
  final sections = text.replaceAll('\r', '').split('\n## [').skip(1);
  final result = <(String, String)>[];
  for (final section in sections) {
    final version = section.split(']').first;
    if (version == 'Unreleased') continue;
    if (!newer(version, previous)) break;
    if (version == '0.8.6') {
      result.add((
        '0.8.6',
        'Windows and Android now include all updates since 0.7.9. Windows saves a dated backup each day it syncs. Find the folder in Settings under Backup.',
      ));
      continue;
    }
    var body = section
        .substring(section.indexOf('\n') + 1)
        .replaceFirst(RegExp(r'\s*Settings → New Layout .*?old one.'), '')
        .split('### Mac')
        .first
        .split('### Windows and Android')
        .first
        .replaceFirst(RegExp(r'### Test Layout[\s\S]*?### Added'), '### Added')
        .replaceFirst(RegExp(r'\s+\(Test Layout: Edit Profile\)'), '')
        .replaceAll(RegExp(r'- Sync is unchanged:[^\n]*(?:\n  [^\n]*)?'), '')
        .split(' Sync is unchanged:')
        .first
        .trim();
    body = body.replaceFirst(RegExp(r'### Changed\s*$'), '');
    if (version == '0.9.0') {
      body = body
          .replaceAll(RegExp(r'- \*\*More widgets[^\n]*(?:\n  [^\n]*)?'), '')
          .replaceAll('plain look of iOS', 'system look');
    }
    if (version == '0.9.2') {
      body = body
          .replaceFirst(' On the Mac also with Shift-Command-F.', Platform.isWindows ? ' Also with Ctrl+Shift+F.' : '')
          .replaceAll(RegExp(r'- On the Mac, [^\n]*(?:\n  [^\n]*)*\n?'), '');
    }
    if (version == '0.9.8') {
      body = body.replaceAll(', on iPhone', '').replaceAll(' (iOS 26.1 or newer)', '');
      if (Platform.isWindows) {
        body =
            '### Added\n'
            '- **Customize** in Settings: the order, icons and colors of the sidebar, with a Teams tab if you like. Copy yours for a friend, or paste theirs.\n'
            "- **App Icon Shortcuts**: up to four when you right-click PokeTracker in the taskbar.\n"
            '- **Start Page**: open PokeTracker on any tab or right in your current hunt.\n'
            '- **Page Colors**: your own color for each main page.\n'
            "- **Hunts Page**, **Hunt Screen** and **Pokémon Page**: move the parts, hide what you don't need. The hunt screen can also show the time hunted and today's encounters.\n"
            '- **Counting**: a click sound, and the steps new hunts count in.';
      }
    }
    if (version == '0.8.7') body = body.split('### Fixed').first;
    if (version == '0.8.8') {
      body = body.replaceFirst(RegExp(r'- \*\*Home Screen widget[\s\S]*?(?=- \*\*Hunt presets)'), '');
    }
    if (version == '0.8.13') {
      body = body.replaceFirst('The globe button switches the language.', 'Choose the language in Dex Entries.');
    }
    if (version == '0.8.14' && Platform.isAndroid) {
      body += '\n- Android home screen widget. Hold a hunt and choose Show in Widget. Tap the widget to open the hunt.';
    }
    result.add((version, body.trim()));
  }
  return result;
}

enum NoteKind { version, heading, bullet, text }

/// The notes as rows. A bullet runs on over its indented lines.
List<(NoteKind, String)> noteRows(List<(String, String)> notes) {
  final rows = <(NoteKind, String)>[];
  for (final (i, (version, body)) in notes.indexed) {
    // The newest version already stands big at the top.
    if (i > 0) rows.add((NoteKind.version, version));
    for (final raw in body.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('### ')) {
        rows.add((NoteKind.heading, line.substring(4)));
      } else if (line.startsWith('- ')) {
        rows.add((NoteKind.bullet, line.substring(2)));
      } else if (raw.startsWith(' ') && rows.isNotEmpty && rows.last.$1 == NoteKind.bullet) {
        rows.last = (NoteKind.bullet, '${rows.last.$2} $line');
      } else {
        rows.add((NoteKind.text, line));
      }
    }
  }
  return rows;
}

/// After an update: what changed since the version before (WhatsNewView in Updates.swift).
class WhatsNewPage extends StatefulWidget {
  const WhatsNewPage({super.key, required this.notes, this.older});
  final List<(String, String)> notes;

  /// Opened from Settings: the bundled changelog, for every version.
  final String? older;
  @override
  State<WhatsNewPage> createState() => _WhatsNewState();
}

/// The newest version's notes, with the older ones behind a button.
Future<void> openWhatsNew(BuildContext context) async {
  final text = await rootBundle.loadString('assets/CHANGELOG.md');
  if (!context.mounted) return;
  await Navigator.of(
    context,
    rootNavigator: true,
  ).push(sheet<void>((_) => WhatsNewPage(notes: releaseNotes(text, '0.0.0').take(1).toList(), older: text)));
}

class _WhatsNewState extends State<WhatsNewPage> {
  late var notes = widget.notes;
  late bool more = widget.older != null;

  Widget _text(String s) => Text.rich(
    TextSpan(
      children: [
        for (final (i, part) in s.split('**').indexed)
          TextSpan(
            text: part,
            style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null,
          ),
      ],
    ),
    style: Txt.body,
  );

  @override
  Widget build(BuildContext context) {
    var heading = '';
    final children = <Widget>[];
    for (final (kind, text) in noteRows(notes)) {
      if (kind == NoteKind.heading) heading = text;
      children.add(switch (kind) {
        NoteKind.version => Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Text(text, style: Txt.title),
        ),
        NoteKind.heading => DexHeading(text),
        NoteKind.bullet => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              SizedBox(
                width: 24,
                child: switch (heading) {
                  'Added' => const Icon(Icons.add_circle, size: 20, color: Color(0xff34c759)),
                  'Fixed' => const Icon(Icons.build, size: 18, color: Color(0xff32ade6)),
                  _ => const Icon(Icons.auto_awesome, size: 20, color: Color(0xffffcc00)),
                },
              ),
              Expanded(child: _text(text)),
            ],
          ),
        ),
        NoteKind.text => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: _text(text)),
      });
    }
    return OpenPage(
      title: "What's New",
      types: const ['electric', 'fire'],
      topRoom: 34,
      top: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("What's New", style: Txt.title3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(appVersion, style: Txt.huge(60)),
                ),
              ],
            ),
          ),
          SpriteView(id: 25, size: 116),
        ],
      ),
      children: [
        ...children,
        if (more)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: OpenButton(
              'Older Versions',
              null,
              () => setState(() {
                notes = releaseNotes(widget.older!, '0.0.0');
                more = false;
              }),
            ),
          ),
      ],
    );
  }
}
