import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/data/sync.dart';
import 'package:poketracker/main.dart' as app;
import 'package:poketracker/ui/sync_screen.dart';

void main() {
  test('Closing the window stops sync and saves before the app quits', () async {
    final dir = Directory.systemTemp.createTempSync('pt_quit');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = AppStore(dir), sync = Sync(store);
    syncService = sync;
    addTearDown(() => syncService = null);
    expect(await app.quit(), AppExitResponse.exit);
    expect(sync.stopped, isTrue);
    expect(store.closed, isTrue);
  });
}
