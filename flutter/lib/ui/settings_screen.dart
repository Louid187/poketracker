import 'features.dart';
import '../models/catalog.dart';

// Port of apple/PokeTracker/Features/Settings/SettingsView.swift: Sprites, Backup, About.
// App Icon is Android only: a Windows program can't change its own icon.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';

import '../data/sprite_store.dart';
import '../models/backup.dart';
import '../models/pokedex.dart';
import 'app_icon_screen.dart';
import 'customize.dart';
import 'export_file.dart';
import 'form_widgets.dart';
import 'scope.dart';
import 'sprite_view.dart';
import 'stats_screen.dart';

import '../data/sync.dart';
import 'sync_screen.dart';
import 'tabs.dart';

class SettingsScreen extends StatelessWidget {
  SettingsScreen({super.key, required this.downloader});

  final SpriteDownloader downloader;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) => SyncUpdateNotice(
        sync: syncService,
        child: OpenPage(
          title: 'Settings',
          types: const ['steel', 'water'],
          topRoom: 34,
          top: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('Settings', style: Txt.huge(48)),
                ),
              ),
              Container(
                width: 74,
                height: 74,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const RadialGradient(colors: [Color(0xff332466), Color(0xff0a0a1a)], radius: .7),
                ),
                child: SpriteView(id: 130, shiny: true, size: 58),
              ),
            ],
          ),
          children: [
            ColorTile(
              color: const Color.fromRGBO(140, 31, 102, 1),
              height: 122,
              onTap: () => openPage<void>(context, const CustomizePage()),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 40, child: TabIcons(tabLayout(AppScope.of(context)))),
                  const Spacer(),
                  Text('Customize', style: Txt.headline),
                  Opacity(
                    opacity: .8,
                    child: Text(
                      '${onWindows ? 'Sidebar' : 'Tab Bar'}, Shortcuts, Pages and Hunts',
                      style: Txt.caption.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _tiles(context),
            const SizedBox(height: 14),
            reminderTile(context),
            ToggleRow(
              title: const Text('Check for Updates'),
              value: AppScope.of(context).checks,
              onChanged: (v) => AppScope.of(context).checks = v,
            ),
            OpenFact("What's New", '', onTap: () => openWhatsNew(context)),
            ...extraSettings(context).skip(5),
            const SizedBox(height: 18),
            Builder(
              builder: (c) => DefaultTextStyle.merge(
                style: Txt.subheadline.semibold.on(Look.of(c).secondary),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [Text('PokeTracker $appVersion'), const Text('Sprites: PokeAPI')],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Six tiles that show what is behind them (SettingsView.swift).
  Widget _tiles(BuildContext context) {
    final s = AppScope.of(context);
    Widget symbol(IconData icon) => SizedBox(height: 40, child: Icon(icon, size: 30));
    Widget sprites(List<(int, bool)> list) => SizedBox(
      height: 40,
      child: FittedBox(
        child: Row(
          children: [for (final (id, shiny) in list) SpriteView(id: id, shiny: shiny, size: 44)],
        ),
      ),
    );
    Widget tile(String title, String state, Color color, Widget picture, Widget Function(BuildContext) page) =>
        ColorTile(
          color: color,
          height: 122,
          onTap: () => openPage<void>(context, Builder(builder: page)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              picture,
              const Spacer(),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.headline),
              if (state.isNotEmpty)
                Opacity(
                  opacity: .8,
                  child: Text(state, maxLines: 1, overflow: TextOverflow.ellipsis, style: Txt.caption.bold),
                ),
            ],
          ),
        );
    Widget page(String title, String type, List<Widget> children) =>
        OpenPage(title: title, types: [type], children: children);
    final trash = s.trash.length, milestones = s.local('milestones') != 'off';
    return TileGrid(
      min: 160,
      columns: MediaQuery.sizeOf(context).width >= 700 ? 3 : 2,
      children: [
        tile(
          'Look',
          s.local('colorLook') == 'off' ? 'No Color' : 'Color',
          tilePurple,
          sprites(const [(6, true), (448, true), (700, true)]),
          (c) => page('Look', 'psychic', [
            OpenSegments<bool>(
              options: const [(true, 'Color'), (false, 'No Color')],
              shown: AppScope.of(c).local('colorLook') != 'off',
              choose: (v) => AppScope.of(c).setLocal('colorLook', v ? 'on' : 'off'),
            ),
            ...extraSettings(c).take(3),
            if (Platform.isAndroid && !AppScope.of(c).testing)
              OpenFact('App Icon', '', onTap: () => openPage<void>(c, AppIconScreen())),
          ]),
        ),
        tile(
          'Hunting',
          'Milestones ${milestones ? 'On' : 'Off'}',
          tileGreen,
          symbol(Sym.scope),
          (c) => page('Hunting', 'grass', [
            extraSettings(c)[3],
            OpenFact('Chance Games', '', onTap: () => openPage<void>(c, ChanceGamesScreen())),
          ]),
        ),
        tile(
          'Sync',
          '',
          tileBlue,
          symbol(Sym.sync),
          (c) => syncService == null
              ? page('Sync', 'water', const [Text('Sync unavailable')])
              : SyncScreen(sync: syncService!),
        ),
        tile(
          'Backup',
          'Export or Import',
          const Color.fromRGBO(13, 102, 115, 1),
          symbol(Icons.storage),
          (c) => page('Backup', 'ice', [
            OpenButton('Export Backup', Sym.upload, () => _export(c)),
            const SizedBox(height: 8),
            OpenButton('Import Backup', Sym.download, () => _import(c)),
            if (Platform.isWindows && !AppScope.of(c).testing) ...[
              const DexHeading('Daily backup after sync'),
              SelectableText(AppScope.of(c).backupFolder, style: Txt.subheadline),
            ],
          ]),
        ),
        tile(
          'Downloads',
          'Sprites and Game Data',
          const Color.fromRGBO(158, 71, 13, 1),
          symbol(Sym.download),
          (c) => page('Downloads', 'fire', [
            const DexHeading('Sprites'),
            SpriteSettingsSection(downloader: downloader),
            const DexHeading('Game Data'),
            dataUpdateRow(c),
            EncounterSettings(),
          ]),
        ),
        tile(
          'Trash',
          trash == 1 ? '1 Item' : '$trash Items',
          const Color.fromRGBO(128, 31, 41, 1),
          symbol(Sym.delete),
          (c) => trashPage(),
        ),
      ],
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
      final file = await openFile(acceptedTypeGroups: [_json]);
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
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('OK'))],
    ),
  );
}

/// Sprite style and offline download.
class SpriteSettingsSection extends StatefulWidget {
  SpriteSettingsSection({super.key, required this.downloader});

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
              title: Text('Style'),
              child: DropBox<SpriteStyle>(
                isExpanded: true,
                alignment: AlignmentDirectional.centerEnd,
                value: style,
                underline: SizedBox(),
                items: [for (final s in SpriteStyle.values) DropdownMenuItem(value: s, child: Text(s.displayName))],
                onChanged: d.isRunning ? null : (s) => store.spriteStyle = s!.name,
              ),
            ),
            if (running != null) ...[
              ListTile(
                title: LinearProgressIndicator(value: d.total == 0 ? 0 : d.done / d.total),
                subtitle: Text(
                  '${running.displayName}: ${Format.number(d.done)} / ${Format.number(d.total)}',
                  style: TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ),
              ListTile(title: Text('Stop Download'), onTap: d.cancel),
            ] else ...[
              ListTile(
                title: Text('Downloaded'),
                trailing: Text('${Format.number(_downloaded)} / ${Format.number(_total)}'),
              ),
            ],
            for (final item in SpriteStyle.values)
              ListTile(
                title: Text(item.displayName),
                subtitle: d.runningStyle == item
                    ? const Text('Downloading…')
                    : d.queued.contains(item)
                    ? const Text('Queued')
                    : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(Sym.download),
                      onPressed: d.runningStyle == item || d.queued.contains(item)
                          ? null
                          : () => d.start(item, Pokedex.shared.entries),
                    ),
                    IconButton(
                      icon: Icon(Sym.delete),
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
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await SpriteStore.shared.deleteAll(style);
    _refresh(style);
  }
}
