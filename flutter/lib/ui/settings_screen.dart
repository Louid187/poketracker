import 'features.dart';
import '../models/catalog.dart';

// Port of apple/PokeTracker/Features/Settings/SettingsView.swift: Sprites, Backup, About.
// App Icon is Android only: a Windows program can't change its own icon.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../data/sprite_store.dart';
import '../models/backup.dart';
import '../models/pokedex.dart';
import 'app_icon_screen.dart';
import 'export_file.dart';
import 'form_widgets.dart';
import 'pokemon_records_screen.dart';
import 'scope.dart';
import 'stats_screen.dart';

import '../data/sync.dart';
import 'sync_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.downloader});

  final SpriteDownloader downloader;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        centerTitle: true,
        automaticallyImplyLeading: false,
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
      ),
      body: SyncUpdateNotice(
        sync: syncService,
        child: ListView(
          children: [
            LayoutBuilder(
              builder: (c, limits) => GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: limits.maxWidth >= 650 ? 3 : 2,
                childAspectRatio: 1.55,
                children: [
                  for (final (title, icon, color) in [
                    ('Look', Icons.palette, Colors.teal),
                    ('Downloads', Icons.download, Colors.blue),
                    ('Sync', Icons.sync, Colors.indigo),
                    ('Backup', Icons.inventory_2, Colors.orange),
                    ('Trash', Icons.delete, Colors.red),
                    ('Stats', Icons.bar_chart, Colors.purple),
                  ])
                    coloredPanel(
                      context,
                      color,
                      InkWell(
                        onTap: () {
                          if (title == 'Sync' && syncService != null) {
                            openPage(context, SyncScreen(sync: syncService!));
                            return;
                          }
                          if (title == 'Trash') {
                            openPage(context, trashPage());
                            return;
                          }
                          openPage(
                            context,
                            Builder(
                              builder: (context) => Scaffold(
                                appBar: AppBar(flexibleSpace: facets(context, color), title: Text(title)),
                                body: ListView(
                                  children: [
                                    if (title == 'Look') ...[
                                      const SectionHeader('Look'),
                                      SwitchRow(
                                        title: AppScope.of(context).local('colorLook') == 'off' ? 'No Color' : 'Color',
                                        value: AppScope.of(context).local('colorLook') != 'off',
                                        onChanged: (v) => AppScope.of(context).setLocal('colorLook', v ? 'on' : 'off'),
                                      ),
                                      ...extraSettings(context).take(4),
                                      SwitchRow(
                                        title: 'Counter Colors',
                                        value: AppScope.of(context).local('counterColor') != 'off',
                                        onChanged: (v) => AppScope.of(context).setLocal('counterColor', v ? '' : 'off'),
                                      ),
                                    ],
                                    if (title == 'Downloads') ...[
                                      const SectionHeader('Downloads'),
                                      SpriteSettingsSection(downloader: downloader),
                                      const SectionHeader('Game Data'),
                                      dataUpdateRow(context),
                                      const EncounterSettings(),
                                    ],
                                    if (title == 'Stats') ...[
                                      const SectionHeader('Stats'),
                                      ListTile(
                                        leading: const Icon(Icons.auto_awesome),
                                        title: const Text('Chance Games'),
                                        trailing: const Icon(Icons.chevron_right),
                                        onTap: () => Navigator.of(context)
                                            .push(MaterialPageRoute<void>(builder: (_) => const ChanceGamesScreen())),
                                      ),
                                    ],
                                    if (title == 'Backup') ...[
                                      const SectionHeader('Backup'),
                                      if (Platform.isWindows && !AppScope.of(context).testing)
                                        ListTile(
                                          title: const Text('Daily backup after sync'),
                                          subtitle: SelectableText(AppScope.of(context).backupFolder),
                                        ),
                                      ListTile(
                                        leading: const Icon(Icons.upload_file),
                                        title: const Text('Export Backup'),
                                        onTap: () => _export(context),
                                      ),
                                      ListTile(
                                        leading: const Icon(Icons.download),
                                        title: const Text('Import Backup'),
                                        onTap: () => _import(context),
                                      ),
                                    ],
                                    if (title == 'Sync') const ListTile(title: Text('Sync unavailable')),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon),
                              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ...extraSettings(context).skip(5),
            if (Platform.isAndroid && !AppScope.of(context).testing) ...[
              const Divider(),
              ListTile(
                leading: const Icon(Icons.app_shortcut_outlined),
                title: const Text('App Icon'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AppIconScreen())),
              ),
            ],
            reminderTile(context),
            const SectionHeader('About'),
            SwitchListTile(
              title: const Text('Check for Updates'),
              value: AppScope.of(context).checks,
              onChanged: (v) => AppScope.of(context).checks = v,
            ),
            const ListTile(title: Text('Version'), trailing: Text(appVersion)),
            const ListTile(title: Text('Sprites'), trailing: Text('PokeAPI')),
          ],
        ),
      ),
    );
  }

  static const _json = XTypeGroup(label: 'JSON', extensions: ['json']);

  Future<void> _export(BuildContext context) async {
    final store = AppScope.of(context);
    final now = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final name = 'PokeTracker-${now.year}-${two(now.month)}-${two(now.day)}.json';
    try {
      await exportTextFile(name, store.exportBackup(), mimeType: 'application/json', extension: 'json');
    } catch (e) {
      if (context.mounted) _message(context, '$e');
    }
  }

  Future<void> _import(BuildContext context) async {
    final store = AppScope.of(context);
    try {
      final file = await openFile(acceptedTypeGroups: const [_json]);
      if (file == null) return;
      final added = await store.restore(Backup.load(await file.readAsString()));
      if (context.mounted) {
        _message(context, added == 0 ? 'Nothing new to import.' : 'Imported $added items.');
      }
    } catch (e) {
      if (context.mounted) _message(context, 'Import failed: $e');
    }
  }

  static void _message(BuildContext context, String text) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(text),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
    ),
  );
}

/// Sprite style and offline download.
class SpriteSettingsSection extends StatefulWidget {
  const SpriteSettingsSection({super.key, required this.downloader});

  final SpriteDownloader downloader;

  @override
  State<SpriteSettingsSection> createState() => _SpriteSettingsSectionState();
}

class _SpriteSettingsSectionState extends State<SpriteSettingsSection> {
  int _downloaded = 0;
  String _countedFor = '';

  int get _total => (battleForms.length + Pokedex.shared.entries.fold<int>(0, (n, e) => n + 1 + extras(e).length)) * 2;

  Future<void> _refresh(SpriteStyle style) async {
    final n = await SpriteStore.shared.downloadedCount(style);
    if (mounted) setState(() => _downloaded = n);
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final style = SpriteStyle.fromRaw(store.spriteStyle);
    return ListenableBuilder(
      listenable: widget.downloader,
      builder: (context, _) {
        final d = widget.downloader;
        final key = '${style.name}-${d.isRunning}';
        if (key != _countedFor) {
          _countedFor = key;
          _refresh(style);
        }
        final running = d.runningStyle;
        return Column(
          children: [
            FormRow(
              title: const Text('Style'),
              child: DropdownButton<SpriteStyle>(
                isExpanded: true,
                alignment: AlignmentDirectional.centerEnd,
                value: style,
                underline: const SizedBox(),
                items: [for (final s in SpriteStyle.values) DropdownMenuItem(value: s, child: Text(s.displayName))],
                onChanged: d.isRunning ? null : (s) => store.spriteStyle = s!.name,
              ),
            ),
            if (running != null) ...[
              ListTile(
                title: LinearProgressIndicator(value: d.total == 0 ? 0 : d.done / d.total),
                subtitle: Text(
                  '${running.displayName}: ${Format.number(d.done)} / ${Format.number(d.total)}',
                  style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ),
              ListTile(title: const Text('Stop Download'), onTap: d.cancel),
            ] else ...[
              ListTile(
                title: const Text('Downloaded'),
                trailing: Text('${Format.number(_downloaded)} / ${Format.number(_total)}'),
              ),
            ],
            for (final item in SpriteStyle.values)
              ListTile(
                title: Text(item.displayName),
                subtitle: Text(
                  d.runningStyle == item
                      ? 'Downloading…'
                      : d.queued.contains(item)
                      ? 'Queued'
                      : '',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.download),
                      onPressed: d.runningStyle == item || d.queued.contains(item)
                          ? null
                          : () => d.start(item, Pokedex.shared.entries),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: d.isRunning ? null : () => _confirmDelete(context, item),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _confirmDelete(BuildContext context, SpriteStyle style) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete all downloaded ${style.displayName} sprites?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await SpriteStore.shared.deleteAll(style);
    _refresh(style);
  }
}
