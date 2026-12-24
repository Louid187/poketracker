// Port of SpriteView (apple/PokeTracker/Shared/SpriteView.swift).
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'look.dart';

import '../data/app_store.dart';
import '../data/sprite_store.dart';
import 'scope.dart';

class SpriteView extends StatefulWidget {
  SpriteView({super.key, required this.id, this.shiny = true, this.dimmed = false, this.fixedStyle, this.size});

  final int id;
  final bool shiny;

  /// Shows the sprite greyed out (for Pokémon not caught yet).
  final bool dimmed;

  /// Forces a style instead of the one picked in Settings.
  final SpriteStyle? fixedStyle;
  final double? size;

  @override
  State<SpriteView> createState() => _SpriteViewState();
}

class _SpriteViewState extends State<SpriteView> {
  Uint8List? _image;
  String _loadedKey = '';
  String _loadingKey = '';
  bool _failed = false;
  int _generation = -1;

  static const _grey = ColorFilter.matrix([
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  SpriteStyle _style(AppStore store) => widget.fixedStyle ?? SpriteStyle.fromRaw(store.spriteStyle);

  void _load(String key, SpriteStyle style) {
    _loadingKey = key;
    _failed = false;
    SpriteStore.shared.image(widget.id, widget.shiny, style).then((img) {
      if (!mounted || _loadingKey != key) return;
      setState(() {
        _image = img;
        _loadedKey = key;
        _failed = img == null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final sprites = SpriteStore.shared;
    return ValueListenableBuilder<int>(
      valueListenable: sprites.changes,
      builder: (context, generation, _) {
        final style = widget.dimmed || MediaQuery.disableAnimationsOf(context) ? _style(store).still : _style(store);
        final key = '${style.name}-${widget.shiny}-${widget.id}';
        if (generation != _generation) {
          _generation = generation;
          _loadingKey = '';
        }
        final image = _loadedKey == key ? _image : sprites.cached(widget.id, widget.shiny, style);
        if (image == null && _loadingKey != key) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _loadingKey != key) _load(key, style);
          });
        }
        Widget child;
        if (image != null) {
          child = Image.memory(
            image,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: style != SpriteStyle.home ? FilterQuality.none : FilterQuality.medium,
          );
        } else if (_failed && _loadingKey == key) {
          child = Center(child: Icon(Sym.unknown, color: Theme.of(context).disabledColor));
        } else {
          child = const SizedBox.expand();
        }
        if (widget.dimmed) {
          child = Opacity(
            opacity: 0.25,
            child: ColorFiltered(colorFilter: _grey, child: child),
          );
        }
        return SizedBox(width: widget.size, height: widget.size, child: child);
      },
    );
  }
}
