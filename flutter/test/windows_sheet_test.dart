import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/ui/look.dart';
import 'package:poketracker/ui/scope.dart';

void main() {
  late AppStore store;
  setUpAll(() {
    final dir = Directory.systemTemp.createTempSync('pt_sheet');
    store = AppStore(dir);
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  for (final how in ['Close', 'Escape', 'outside']) {
    testWidgets('A window closes with $how, after going back from its second page', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        t.view.physicalSize = const Size(1340, 860);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final nav = GlobalKey<NavigatorState>();
        await t.pumpWidget(
          AppScope(
            store: store,
            child: MaterialApp(
              navigatorKey: nav,
              theme: appTheme(Brightness.dark, colored: true),
              home: const SizedBox(),
            ),
          ),
        );
        nav.currentState!.push(
          sheet<void>(
            (_) => AppPage(
              appBar: const PageBar(title: Text('First')),
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () => Navigator.of(c).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AppPage(
                        appBar: PageBar(title: Text('Second')),
                        body: SizedBox(),
                      ),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        Future<void> leave(String button) async {
          switch (how) {
            case 'Close':
              await t.tap(find.byIcon(button == 'Back' ? Sym.back : Sym.close).last);
            case 'Escape':
              await t.sendKeyEvent(LogicalKeyboardKey.escape);
            default:
              await t.tapAt(const Offset(20, 400));
          }
          await t.pumpAndSettle();
        }

        await t.pumpAndSettle();
        await t.tap(find.text('Open'));
        await t.pumpAndSettle();
        expect(find.text('Second'), findsOneWidget);
        await leave('Back');
        expect(find.text('Second'), findsNothing);
        expect(find.text('First'), findsOneWidget);
        await leave('Close');
        expect(find.text('First'), findsNothing);
        expect(nav.currentState!.canPop(), isFalse);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('A menu from a colored header opens in the colors of the app', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      int runs = 0;
      late Color text;
      await t.pumpWidget(
        AppScope(
          store: store,
          child: MaterialApp(
            theme: appTheme(Brightness.dark, colored: true),
            home: Theme(
              data: appTheme(Brightness.light, colored: true),
              child: Center(
                child: MenuTap(
                  items: () => [
                    Item(
                      'Add',
                      Sym.add,
                      () => runs++,
                      child: Builder(
                        builder: (c) {
                          text = Look.of(c).primary;
                          return const Text('Add Catch');
                        },
                      ),
                    ),
                  ],
                  child: const SizedBox(width: 40, height: 40, child: Text('+')),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('+'));
      await t.pumpAndSettle();
      expect(text, Colors.white);
      await t.tap(find.text('Add Catch'));
      await t.pumpAndSettle();
      expect(runs, 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
