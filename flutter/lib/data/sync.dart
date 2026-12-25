import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bonsoir/bonsoir.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/caught_record.dart';
import 'app_store.dart';
import 'channel.dart';
import 'ledger.dart';

const appVersion = '0.9.8';

const versions = {'protocol': 4, 'dataVersion': 4};
bool compatible(Map m) => m['protocol'] == 4 && m['dataVersion'] == 4;
String updateMessage(String name) => 'Update PokeTracker on $name';

class Sync extends ChangeNotifier {
  Sync(this.store);
  Timer? _backupDelay;
  void scheduleBackup() {
    if (!Platform.isWindows || store.testing) return;
    _backupDelay ??= Timer(const Duration(seconds: 5), () async {
      _backupDelay = null;
      try {
        await store.dailyBackup(DateTime.now());
      } on FileSystemException catch (e) {
        error = 'Automatic backup failed: ${e.message}';
        notifyListeners();
      }
    });
  }

  int get defaultPort => store.testing ? 47653 : 47652;
  String get serviceType => store.testing ? '_poketest._tcp' : '_poketracker._tcp';
  Timer? clock;
  bool stopped = false;
  Future<void> shutdown() async {
    stopped = true;
    clock?.cancel();
    cancel();
    for (final s in sockets.toList()) {
      s.destroy();
    }
    await listener?.close();
    await discovery?.stop();
    await broadcast?.stop();
    store.closed = true;
    await store.pending;
  }

  final AppStore store;
  late final ledger = Ledger(store, id);
  final storage = const FlutterSecureStorage();
  late String id, public;
  late SimpleKeyPair identity;
  String get name => Platform.isAndroid ? 'Android-${id.substring(0, 4)}' : Platform.localHostname;
  Socket? linking;
  void cancel() {
    answer(false);
    linking?.destroy();
  }

  Json get profile => {'deviceId': id, 'name': name, 'platform': Platform.operatingSystem, 'identityKey': public};
  Json get state => store.sync;
  String? get group => state['group'];
  String? get tag => group == null
      ? null
      : hash(utf8.encode('poketracker group tag$group')).take(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  List get members => state['members'] ??= [];
  Iterable<Json> get active => members.cast<Json>().where((m) => m['removed'] == null);
  Json? member(String who) => active.where((m) => m['deviceId'] == who).firstOrNull;
  bool get find => state['find'] == true;
  bool ready = false;
  String? error;
  void refreshUI() => notifyListeners();
  void problem(Object e) {
    error = e.toString();
    notifyListeners();
  }

  /// Shown once per device as a pop-up (Sync Update Required); stays as the error line.
  String? updateNotice;
  final _warned = <String>{};
  void warnVersion(String name) {
    final message = updateMessage(name);
    error = message;
    if (_warned.add(message)) updateNotice = message;
    notifyListeners();
  }

  Future<void> start() async {
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      store.expire();
      if (ready) tick();
    });
    try {
      id = state['device'] ??= newUUID();
      await loadIdentity();
      check(group == null || member(id)?['identityKey'] == public, 'Device identity changed');
      if (group != null) ledger.refresh();
      ready = true;
      await restart();
    } catch (e) {
      problem(e);
    }
  }

  Future<void> loadIdentity({bool rotate = false}) async {
    final key = store.testing ? 'poketest.identity' : 'poketracker.identity';
    final seed = rotate ? null : await storage.read(key: key);
    if (seed == null) {
      check(group == null);
      identity = await signing.newKeyPair();
      await storage.write(key: key, value: base64Encode(await identity.extractPrivateKeyBytes()));
    } else {
      identity = await signing.newKeyPairFromSeed(base64Decode(seed));
    }
    public = base64Encode((await identity.extractPublicKey()).bytes);
  }

  Future<String> sign(List<int> data) async => base64Encode((await signing.sign(data, keyPair: identity)).bytes);
  List<int> message(String action, String gid, Json m) => [
    ...utf8.encode('poketracker $action$gid${m['deviceId']}'),
    ...base64Decode(m['identityKey']),
  ];
  Future<Json> certify(String gid, Json m) async => {
    for (final k in profile.keys) k: m[k],
    'addedBy': id,
    'addedAt': formatDate(DateTime.now()),
    'cert': await sign(message('member', gid, m)),
  };
  Future<bool> merge(List list) async {
    final gid = group!;
    bool changed = false, again = true;
    while (again) {
      again = false;
      for (final Json m in list) {
        final who = m['deviceId'];
        final old = members.cast<Json>().where((e) => e['deviceId'] == who).firstOrNull;
        final Json? r = m['removed'];
        if (r != null) {
          final signer = member(r['by']);
          if (old == null || old['removed'] != null || signer == null || old['identityKey'] != r['identityKey']) {
            continue;
          }
          if (!await verify(signer['identityKey'], r['sig'], message('remove', gid, old))) {
            continue;
          }
          old['removed'] = r;
        } else {
          if (old != null && (old['removed'] == null || old['addedAt'].compareTo(m['addedAt']) >= 0)) {
            continue;
          }
          final signer = member(m['addedBy']);
          if (signer == null ||
              members.any((e) => e['identityKey'] == m['identityKey']) ||
              !await verify(signer['identityKey'], m['cert'], message('member', gid, m))) {
            continue;
          }
          members.remove(old);
          members.add(m);
        }
        changed = again = true;
      }
    }
    return changed;
  }

  final online = <String, Channel>{};
  final nearby = <String, BonsoirService>{};
  final addresses = <String, (String, int)>{};
  final pending = <String>{};
  final sockets = <Socket>{};
  ServerSocket? listener;
  BonsoirDiscovery? discovery;
  BonsoirBroadcast? broadcast;
  String? instance;
  bool pairing = false, busy = false;
  String? code, peerName;
  Completer<bool>? prompt;
  Future<void> setFind(bool value) async {
    state['find'] = value;
    await restart();
  }

  Future<void> restart() async {
    notifyListeners();
    await store.save();
    try {
      await discovery?.stop();
      await broadcast?.stop();
      discovery = null;
      broadcast = null;
      nearby.clear();
      addresses.clear();
      if (stopped || !find && group == null) {
        await listener?.close();
        listener = null;
        return;
      }
      if (listener == null) {
        try {
          listener = await ServerSocket.bind(InternetAddress.anyIPv4, defaultPort);
        } on SocketException {
          listener = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
        }
        listener!.listen((s) => run(s, false, false), onError: problem);
      }
      instance = find ? name : 'PokeTracker-${newUUID().substring(0, 4)}';
      final b = broadcast = BonsoirBroadcast(
        service: BonsoirService(
          name: instance!,
          type: serviceType,
          port: listener!.port,
          attributes: {
            'v': '4',
            'd': '4',
            if (group != null) 'g': tag!,
            if (find) ...{'pair': '1', 'name': name, 'platform': Platform.operatingSystem},
          },
        ),
      );
      await b.initialize();
      await b.start();
      final d = discovery = BonsoirDiscovery(type: serviceType);
      await d.initialize();
      d.eventStream!.listen((e) {
        if (d != discovery) return;
        final s = e.service;
        if (s == null) return;
        if (e is BonsoirDiscoveryServiceFoundEvent) {
          s.resolve(d.serviceResolver);
          return;
        }
        nearby.remove(s.name);
        addresses.remove(s.name);
        if (e is BonsoirDiscoveryServiceResolvedEvent || e is BonsoirDiscoveryServiceUpdatedEvent) {
          final host = address(s);
          if (host != null && s.name != instance && (s.attributes['v'] != '4' || s.attributes['d'] != '4')) {
            warnVersion(s.attributes['name'] ?? 'the other device');
          } else if (host != null && s.name != instance) {
            if (find && s.attributes['pair'] == '1' && (tag == null || s.attributes['g'] != tag)) {
              nearby[s.name] = s;
            }
            if (group != null && s.attributes['g'] == tag) {
              addresses[s.name] = (host, s.port);
            }
          }
        }
        notifyListeners();
      }, onError: problem);
      await d.start();
    } catch (e) {
      problem(e);
    }
    notifyListeners();
  }

  String? address(BonsoirService s) =>
      s.hostAddresses.where((a) => !a.contains(':')).firstOrNull ?? s.hostAddresses.firstOrNull;
  Future<void> connect(String host, [int? port, bool link = true]) async {
    if (!pending.add('$host:$port')) return;
    try {
      final socket = await Socket.connect(host, port ?? defaultPort, timeout: const Duration(seconds: 6));
      await run(socket, true, link);
    } catch (e) {
      if (link) problem(e);
    } finally {
      pending.remove('$host:$port');
    }
  }

  Future<void> run(Socket socket, bool out, bool link) async {
    if (stopped || sockets.length >= 24) {
      socket.destroy();
      return;
    }
    sockets.add(socket);
    final c = Channel(socket, out);
    bool owned = false;
    try {
      final first = out ? null : await c.read();
      if (link || first?['type'] == 'pair-hello') {
        check(!pairing && (out || find));
        pairing = owned = true;
        linking = socket;
        error = null;
        notifyListeners();
        await pair(c, first);
      } else {
        await session(c, first);
      }
    } catch (e) {
      if (e is FormatException && e.message == 'version') {
        warnVersion(peerName ?? 'the other device');
      } else if (e is StateError && e.message.startsWith('Update PokeTracker')) {
        // warnVersion already showed it.
      } else if (owned || online.containsValue(c)) {
        problem(e);
      }
    } finally {
      if (owned) {
        answer(false);
        code = peerName = null;
        prompt = null;
        pairing = false;
        linking = null;
      }
      online.removeWhere((_, v) => v == c);
      socket.destroy();
      sockets.remove(socket);
      notifyListeners();
    }
  }

  void answer(bool result) {
    if (prompt?.isCompleted == false) prompt!.complete(result);
  }

  Future<void> pair(Channel c, Json? first) async {
    final a = c.outgoing;
    final pk = await c.publicKey;
    final info = {...profile, 'appVersion': appVersion};
    late Json other;
    late List<int> commit;
    late String remote;
    if (a) {
      commit = hash(pk);
      await c.send({'type': 'pair-hello', ...versions, ...info, 'commit': base64Encode(commit)});
      other = await c.read('pair-key');
      remote = other['publicKey'];
      await c.send({'type': 'pair-reveal', 'publicKey': base64Encode(pk)});
    } else {
      other = first!;
      if (group != null || !compatible(other)) {
        await c.send({'type': 'pair-error', 'reason': group != null ? 'already-linked' : 'version'});
        return;
      }
      commit = base64Decode(other['commit']);
      await c.send({'type': 'pair-key', ...info, 'publicKey': base64Encode(pk)});
      remote = (await c.read('pair-reveal'))['publicKey'];
      check(listEquals(commit, hash(base64Decode(remote))));
    }
    final who = other['deviceId'] as String;
    check(who != id && member(who) == null && base64Decode(other['identityKey']).length == 32);
    peerName = other['name'];
    code = await c.secure(
      remote,
      commit,
      identities: c.order(base64Decode(public), base64Decode(other['identityKey'])),
    );
    prompt = a ? null : Completer<bool>();
    notifyListeners();
    final accepted = a || await prompt!.future.timeout(const Duration(seconds: 85), onTimeout: () => false);
    await c.send({'type': 'pair-confirm', 'accept': accepted});
    check(accepted && (await c.read('pair-confirm', 90))['accept'] == true, 'Link cancelled');
    if (a) {
      check(!members.any((m) => m['identityKey'] == other['identityKey']), 'Device already known');
      final gid = group ?? newUUID();
      final list = [
        if (group == null) await certify(gid, profile) else ...members.where((m) => m['deviceId'] != who),
        await certify(gid, other),
      ];
      await c.send({'type': 'group', 'groupId': gid, 'members': list});
      await c.read('pair-done');
      state['group'] = gid;
      state['members'] = list;
      (state['hosts'] ??= <String, dynamic>{})[who] = c.socket.remoteAddress.address;
    } else {
      final msg = await c.read('group');
      final String gid = msg['groupId'];
      final list = (msg['members'] as List).cast<Json>().toList();
      final mine = list.singleWhere((m) => m['deviceId'] == id);
      final inviter = list.singleWhere((m) => m['deviceId'] == who);
      check(
        group == null &&
            list.map((m) => m['deviceId']).toSet().length == list.length &&
            list.map((m) => m['identityKey']).toSet().length == list.length &&
            mine['identityKey'] == public &&
            mine['removed'] == null &&
            mine['addedBy'] == who &&
            inviter['removed'] == null &&
            inviter['identityKey'] == other['identityKey'] &&
            await verify(other['identityKey'], mine['cert'], message('member', gid, mine)),
      );
      state['group'] = gid;
      state['members'] = list;
      await store.save();
      await c.send({'type': 'pair-done'});
    }
    await restart();
    await announce();
  }

  /// Kinds that came after protocol 4: only sent to a device whose summary lists them.
  static const announced = ['team'];
  final kinds = Expando<Set<String>>();

  /// What a device with this inventory doesn't have yet.
  static List<MapEntry<String, Json>> missing(Map<String, Json> current, Map inventory, Set<String> kinds) => [
    for (final x in current.entries)
      if ((!announced.contains(x.value['kind']) || kinds.contains(x.value['kind'])) &&
          !covers(inventory[x.key] ?? {}, x.value['version']))
        x,
  ];

  Json get summary => {
    'type': 'summary',
    'members': members,
    'items': ledger.summary(false),
    'tombstones': ledger.summary(true),
    'kinds': announced,
  };
  Future<void> announce([Channel? except]) async {
    if (ledger.refresh()) await store.save();
    for (final e in online.entries.toList()) {
      if (e.value == except) continue;
      try {
        await e.value.send(summary);
      } catch (_) {
        e.value.socket.destroy();
      }
      if (member(e.key) == null) e.value.socket.destroy();
    }
  }

  Future<void> remove(String who) async {
    final m = member(who)!;
    m['removed'] = {
      'by': id,
      'at': formatDate(DateTime.now()),
      'identityKey': m['identityKey'],
      'sig': await sign(message('remove', group!, m)),
    };
    state['hosts']?.remove(who);
    await announce();
    if (who == id) {
      await reset();
    } else {
      await store.save();
      notifyListeners();
    }
  }

  Future<void> reset() async {
    for (final s in sockets.toList()) {
      s.destroy();
    }
    for (final k in ['group', 'members', 'hosts', 'conflicts']) {
      state.remove(k);
    }
    await loadIdentity(rotate: true);
    await restart();
  }

  final known = Expando<Json>();
  Future<void> session(Channel c, Json? first) async {
    check(group != null);
    final random = Random.secure();
    final nonce = List.generate(16, (_) => random.nextInt(256));
    final local = await c.send({
      'type': 'hello',
      ...versions,
      'deviceId': id,
      'groupTag': tag,
      'ephemeralKey': base64Encode(await c.publicKey),
      'nonce': base64Encode(nonce),
    });
    final m = first ?? await c.read('hello');
    final String who = m['deviceId'];
    check(m['type'] == 'hello' && who != id && m['groupTag'] == tag);
    if (!compatible(m)) {
      final name = member(who)?['name'] ?? 'the other device';
      warnVersion(name);
      throw StateError(updateMessage(name));
    }
    final transcript = [...utf8.encode('poketracker session'), ...hash(c.order(local, c.raw))];
    await c.secure(m['ephemeralKey'], c.order(nonce, base64Decode(m['nonce'])));
    await c.send({'type': 'auth', 'deviceId': id, 'sig': await sign(transcript), 'member': member(id)});
    final auth = await c.read('auth');
    check(auth['deviceId'] == who);
    final Json? intro = auth['member'];
    final key = member(who)?['identityKey'] ?? intro?['identityKey'];
    check(key != null && await verify(key, auth['sig'], transcript));
    if (member(who) == null && intro?['deviceId'] == who && intro?['removed'] == null) {
      await merge([intro]);
    }
    check(member(who)?['identityKey'] == key);
    final old = online[who];
    if (old != null) {
      check(c.outgoing == (id.compareTo(who) < 0) && old.outgoing != c.outgoing);
      old.socket.destroy();
    }
    online[who] = c;
    ledger.refresh();
    await store.save();
    await c.send(summary);
    while (online[who] == c && member(who) != null) {
      final frame = await c.read(null, 90);
      check(member(who) != null && online[who] == c);
      if (frame['type'] == 'summary') {
        if (await merge(frame['members'])) {
          if (member(id) == null) {
            await reset();
            return;
          }
          await store.save();
          await announce(c);
        }
        check(member(who) != null);
        kinds[c] = {...?(frame['kinds'] as List?)?.whereType<String>()};
        known[c] = <String, dynamic>{...frame['items'], ...frame['tombstones']};
        error = null;
        scheduleBackup();
        notifyListeners();
      } else {
        final inventory = known[c]!;
        if (frame['type'] == 'ping') continue;
        check(frame['type'] == 'items');
        ledger.refresh();
        for (final Json item in [...frame['items'], ...frame['tombstones']]) {
          ledger.receive(item);
          // A concurrent reply must not erase the revision already sent on this connection.
          inventory[keyOf(item)] = join(inventory[keyOf(item)] ?? {}, item['version']);
        }
        await store.save();
        scheduleBackup();
        notifyListeners();
      }
    }
  }

  // Keep the 16 MiB protocol limit even for unusually large route plans.
  Future<void> publish(Channel c, List<MapEntry<String, Json>> batch, Json inventory) async {
    final frame = <String, dynamic>{
      'type': 'items',
      'items': [
        for (final x in batch)
          if (x.value['payload'] != null) x.value,
      ],
      'tombstones': [
        for (final x in batch)
          if (x.value['payload'] == null) x.value,
      ],
    };
    if (batch.length > 1 && utf8.encode(jsonEncode(frame)).length > limit - 16) {
      final half = batch.length ~/ 2;
      await publish(c, batch.sublist(0, half), inventory);
      await publish(c, batch.sublist(half), inventory);
      return;
    }
    await c.send(frame);
    for (final x in batch) {
      inventory[x.key] = join(inventory[x.key] ?? {}, x.value['version']);
    }
  }

  int ticks = 0;
  Future<void> tick() async {
    if (busy || group == null) return;
    busy = true;
    try {
      ticks++;
      if (ticks % 5 == 1 && online.length < active.length - 1) {
        for (final a in addresses.values) {
          unawaited(connect(a.$1, a.$2, false));
        }
        for (final who in (state['hosts'] as Map? ?? {}).keys) {
          if (member(who) != null && !online.containsKey(who)) {
            unawaited(connect(state['hosts'][who], defaultPort, false));
          }
        }
      }
      if (online.isEmpty) return;
      if (ledger.refresh()) await store.save();
      for (final e in online.entries.toList()) {
        final c = e.value;
        final inventory = known[c];
        if (inventory == null || member(e.key) == null) continue;
        final changes = missing(ledger.current, inventory, kinds[c] ?? {});
        if (changes.isNotEmpty) await publish(c, changes, inventory);
        if (ticks % 30 == 0) await c.send({'type': 'ping'});
      }
    } catch (e) {
      problem(e);
    } finally {
      busy = false;
    }
  }
}
