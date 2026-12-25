// Port of AppIconPicker and IconPreview (apple/PokeTracker/Features/Settings/SettingsView.swift).
// Android only: each icon is a launcher alias in AndroidManifest.xml, switched by MainActivity.kt.
// Windows has no counterpart (a program can't change its own icon).
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';

import '../data/sprite_store.dart';
import '../models/pokedex.dart';
import 'form_widgets.dart';
import 'sprite_view.dart';

class AppIcons {
  static const iconPokemon = [
    130,
    6,
    25,
    94,
    133,
    149,
    150,
    151,
    197,
    249,
    384,
    445,
    448,
    658,
    700,
    1007,
    1008,
    718,
    10181,
    10120,
    10301,
  ];

  /// The primary icon (shiny Gyarados).
  static const defaultPokemon = 130;

  static const _channel = MethodChannel('poketracker/app_icon');

  /// The chosen alternate icon's Pokémon, or null for the default.
  static Future<int?> current() => _channel.invokeMethod<int>('get');

  static Future<void> set(int? pokemonID) => _channel.invokeMethod('set', {'id': pokemonID});
}

class AppIconScreen extends StatefulWidget {
  AppIconScreen({super.key});

  @override
  State<AppIconScreen> createState() => _AppIconScreenState();
}

class _AppIconScreenState extends State<AppIconScreen> {
  int? _current;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    AppIcons.current().then((v) {
      if (mounted) {
        setState(() {
          _current = v;
          _loaded = true;
        });
      }
    });
  }

  Future<void> _set(int? name) async {
    if (name == _current) return;
    try {
      await AppIcons.set(name);
      setState(() => _current = name);
    } on PlatformException catch (e) {
      if (mounted) await showMessage(context, e.message ?? 'Could not change the icon.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return AppPage(
      appBar: PageBar(title: Text('App Icon'), types: const ['dragon', 'fairy']),
      body: !_loaded
          ? SizedBox.shrink()
          : GridView(
              padding: EdgeInsets.all(16),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 106,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                mainAxisExtent: 112,
              ),
              children: [
                for (final id in AppIcons.iconPokemon)
                  InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => _set(id == AppIcons.defaultPokemon ? null : id),
                    child: Column(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(21),
                            border: Border.all(
                              color: (_current ?? AppIcons.defaultPokemon) == id ? accent : Colors.transparent,
                              width: 3,
                            ),
                          ),
                          child: IconPreview(pokemonID: id),
                        ),
                        SizedBox(height: 6),
                        Text(
                          Pokedex.shared.name(id),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Looks like the bundled icon: the shiny sprite on the dark purple background.
class IconPreview extends StatelessWidget {
  IconPreview({super.key, required this.pokemonID, this.size = 80});

  final int pokemonID;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.16),
          radius: 0.75,
          colors: [Color.fromRGBO(51, 36, 102, 1), Color.fromRGBO(10, 10, 26, 1)],
        ),
      ),
      padding: EdgeInsets.all(8),
      child: SpriteView(id: pokemonID, shiny: true, fixedStyle: SpriteStyle.home),
    ),
  );
}
