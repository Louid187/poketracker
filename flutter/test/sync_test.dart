import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/data/app_store.dart';
import 'package:poketracker/data/channel.dart';
import 'package:poketracker/data/ledger.dart';
import 'package:poketracker/data/sync.dart';
import 'package:poketracker/models/caught_record.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/ui/sync_screen.dart';

class Memory extends Stream<Uint8List> implements Socket {
  final input = StreamController<Uint8List>();
  late Memory peer;
  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => input.stream.listen(
    onData,
    onDone: onDone,
    onError: onError,
    cancelOnError: cancelOnError,
  );
  @override
  void add(List<int> data) {
    peer.input.add(Uint8List.fromList(data.take(2).toList()));
    peer.input.add(Uint8List.fromList(data.skip(2).toList()));
  }

  @override
  Future<void> flush() async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test(
    'Authenticated offline sessions exchange a hunt and a deletion',
    () async {
      final dir = Directory.systemTemp.createTempSync('pt-wire');
      addTearDown(() => dir.deleteSync(recursive: true));
      final gid = newUUID();
      Future<Sync> fixture(String label) async {
        final s = Sync(AppStore(Directory('${dir.path}/$label')))
          ..id = newUUID()
          ..identity = await signing.newKeyPair();
        s.public = base64Encode((await s.identity.extractPublicKey()).bytes);
        s.state['group'] = gid;
        return s;
      }

      final a = await fixture('a'), b = await fixture('b');
      final roster = [
        await a.certify(gid, a.profile),
        await a.certify(gid, b.profile),
      ];
      a.state['members'] = roster;
      b.state['members'] = jsonDecode(jsonEncode(roster));
      final x = Memory(), y = Memory();
      x.peer = y;
      y.peer = x;
      final sender = Channel(x, true), receiver = Channel(y, false);
      final done = Future.wait([
        a.session(sender, null),
        receiver.read('hello').then((h) => b.session(receiver, h)),
      ]);
      final closed = expectLater(done, throwsA(isA<SocketException>()));
      Future<void> until(bool Function() condition) async {
        for (int i = 0; i < 500 && !condition(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(condition(), true);
      }

      await until(() => a.known[sender] != null && b.known[receiver] != null);
      a.store.hunts.add(
        Hunt(
          pokemonID: 25,
          game: Game.gold,
          method: HuntMethod.randomEncounter,
        ),
      );
      await a.tick();
      await until(() => b.store.hunts.isNotEmpty);
      expect(b.store.hunts.single.id, a.store.hunts.single.id);
      b.store.hunts.clear();
      await b.tick();
      await until(() => a.store.hunts.isEmpty);
      await Future.wait([x.input.close(), y.input.close()]);
      await closed;
      await a.store.pending;
      await b.store.pending;
    },
  );

  test('Only notify for newer releases with matching builds', () {
    final data = {
      'tag_name': 'v0.10.0',
      'assets': [
        {'name': 'PokeTracker-Android-0.10.0.apk'},
      ],
    };
    expect(release(data, true), isNull);
    expect(release(data, false), isNotNull);
    expect(release({...data, 'prerelease': true}, false), isNull);
    expect(newer('0.4.0', '0.4.0'), isFalse);
  });
  test('Fragmented frames and directional session keys in memory', () async {
    final a = Memory(), b = Memory();
    a.peer = b;
    b.peer = a;
    final x = Channel(a, true), y = Channel(b, false);
    final salt = List.generate(32, (i) => i);
    await x.secure(base64Encode(await y.publicKey), salt);
    await y.secure(base64Encode(await x.publicKey), salt);
    for (final c in [x, y, x]) {
      await c.send({'type': 'ping'});
      expect((await (c == x ? y : x).read())['type'], 'ping');
    }
    await x.reader.cancel();
    await y.reader.cancel();
  });
  test(
    'Merge counters, persist conflict, keep both and propagate deletion',
    () async {
      final dir = Directory.systemTemp.createTempSync('pt-test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = AppStore(dir);
      final id = newUUID(), other = newUUID();
      final ledger = Ledger(store, id);
      final h = Hunt(
        pokemonID: 25,
        game: Game.gold,
        method: HuntMethod.randomEncounter,
      )..encounters = 4;
      store.hunts.add(h);
      expect(ledger.refresh(), true);
      final k = 'hunt:${h.id}';
      final change = <String, dynamic>{
        'kind': 'hunt',
        'id': h.id,
        'version': {other: 1},
        'payload': {...h.toJson(), 'encounters': 7},
      };
      ledger.receive(change);
      expect(store.hunts.single.encounters, 7);
      expect(ledger.refresh(), false);
      expect(ledger.summary(false)[k], {id: 1, other: 1});
      ledger.receive({
        ...change,
        'version': {other: 2},
        'payload': {...h.toJson(), 'notes': 'new'},
      });
      await store.save();
      final restored = await AppStore.open(dir);
      final copy = Ledger(restored, id)..refresh();
      expect(copy.conflicts.keys, contains(k));
      await copy.resolve(k, 'Both');
      expect(restored.hunts.length, 2);
      expect(restored.hunts.last.notes, 'new');
      expect(jsonDecode(restored.exportBackup()).containsKey('sync'), false);
      restored.hunts.removeAt(0);
      copy.refresh();
      expect(copy.summary(true)[k], {id: 3, other: 2});
      copy.receive(change);
      expect(restored.hunts.length, 1);
    },
  );
  test('Signed roster additions and removal', () async {
    final s = Sync(AppStore(Directory.current))
      ..id = newUUID()
      ..identity = await signing.newKeyPair();
    s.public = base64Encode((await s.identity.extractPublicKey()).bytes);
    final gid = newUUID();
    s.state['group'] = gid;
    s.members.add(await s.certify(gid, s.profile));
    final who = newUUID();
    final entry = await s.certify(gid, {
      ...s.profile,
      'deviceId': who,
      'identityKey': base64Encode(
        (await (await signing.newKeyPair()).extractPublicKey()).bytes,
      ),
    });
    expect(await s.merge([entry]), true);
    final removal = {
      'by': s.id,
      'identityKey': entry['identityKey'],
      'sig': await s.sign(s.message('remove', gid, entry)),
    };
    expect(
      await s.merge([
        {...entry, 'removed': removal},
      ]),
      true,
    );
    expect(s.member(who), isNull);
  });
}
