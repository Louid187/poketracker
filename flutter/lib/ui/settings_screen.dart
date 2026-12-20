// Port of apple/PokeTracker/Features/Settings/SettingsView.swift: Sprites, Backup, About.
// Chance Games comes with Stats. App Icon has no Windows counterpart (an exe's icon is fixed).
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../data/sprite_store.dart';
import '../models/backup.dart';
import '../models/pokedex.dart';
import 'pokemon_records_screen.dart';
import 'scope.dart';
import 'stats_screen.dart';

const appVersion = '0.3.2';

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
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
        ],
      ),
      body: ListView(
        children: [
          const SectionHeader('Sprites'),
          SpriteSettingsSection(downloader: downloader),
          const SectionHeader('Stats'),
          ListTile(
            leading: const Icon(Icons.auto_awesome),
            title: const Text('Chance Games'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ChanceGamesScreen())),
          ),
          const SectionHeader('Backup'),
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
          const SectionHeader('About'),
          const ListTile(title: Text('Version'), trailing: Text(appVersion)),
          const ListTile(title: Text('Sprites'), trailing: Text('PokeAPI')),
        ],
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
      final location = await getSaveLocation(suggestedName: name, acceptedTypeGroups: const [_json]);
      if (location == null) return;
      await File(location.path).writeAsString(store.exportBackup());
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
      if (context.mounted) _message(context, added == 0 ? 'Nothing new to import.' : 'Imported $added items.');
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

  int get _total => Pokedex.shared.entries.length * 2;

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
            ListTile(
              title: const Text('Style'),
              trailing: DropdownButton<SpriteStyle>(
                value: style,
                underline: const SizedBox(),
                items: [
                  for (final s in SpriteStyle.values) DropdownMenuItem(value: s, child: Text(s.displayName)),
                ],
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
              if (_downloaded < _total)
                ListTile(
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: const Text('Download All'),
                  onTap: () => d.start(style, Pokedex.shared.entries),
                ),
              if (_downloaded > 0)
                ListTile(
                  title: const Text('Delete Downloaded Sprites', style: TextStyle(color: Colors.red)),
                  onTap: () => _confirmDelete(context, style),
                ),
            ],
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
