import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart';

import 'ledger.dart';

void check(bool valid, [String message = 'Invalid sync message']) {
  if (!valid) throw FormatException(message);
}

List<int> hash(List<int> data) => sha256.convert(data).bytes;
final signing = Ed25519();
Future<bool> verify(String key, String sig, List<int> bytes) => signing.verify(
  bytes,
  signature: Signature(
    base64Decode(sig),
    publicKey: SimplePublicKey(base64Decode(key), type: KeyPairType.ed25519),
  ),
);
const limit = 16 * 1024 * 1024;
Stream<Uint8List> frames(Stream<Uint8List> stream) async* {
  var buffer = Uint8List(4);
  int offset = 0;
  bool header = true;
  await for (final chunk in stream) {
    int i = 0;
    while (i < chunk.length) {
      final n = (buffer.length - offset).clamp(0, chunk.length - i);
      buffer.setRange(offset, offset + n, chunk, i);
      offset += n;
      i += n;
      if (offset == buffer.length) {
        if (header) {
          final size = ByteData.sublistView(buffer).getUint32(0);
          check(size > 0 && size <= limit);
          buffer = Uint8List(size);
        } else {
          yield buffer;
          buffer = Uint8List(4);
        }
        offset = 0;
        header = !header;
      }
    }
  }
}

class Channel {
  Channel(this.socket, this.outgoing) : reader = StreamIterator(frames(socket));
  final Socket socket;
  final bool outgoing;
  final StreamIterator<Uint8List> reader;
  final cipher = Chacha20.poly1305Aead();
  final exchange = X25519();
  late final ephemeral = exchange.newKeyPair();
  Future<List<int>> get publicKey async =>
      (await (await ephemeral).extractPublicKey()).bytes;
  SecretKey? tx, rx;
  int sent = 0, received = 0;
  Uint8List nonce(int i) =>
      (ByteData(12)..setUint64(4, i)).buffer.asUint8List();
  List<int> order(List<int> a, List<int> b) =>
      outgoing ? [...a, ...b] : [...b, ...a];
  Future<String?> secure(
    String remote,
    List<int> salt, {
    List<int>? identities,
  }) async {
    final secret = await exchange.sharedSecretKey(
      keyPair: await ephemeral,
      remotePublicKey: SimplePublicKey(
        base64Decode(remote),
        type: KeyPairType.x25519,
      ),
    );
    check((await secret.extractBytes()).any((x) => x != 0));
    Future<SecretKey> key(String label, [List<int> tail = const []]) =>
        Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
          secretKey: secret,
          nonce: salt,
          info: [...utf8.encode(label), ...tail],
        );
    final forward = await key(identities == null ? 'sync i2r' : 'pair a2b');
    final reverse = await key(identities == null ? 'sync r2i' : 'pair b2a');
    tx = outgoing ? forward : reverse;
    rx = outgoing ? reverse : forward;
    if (identities == null) return null;
    final bytes = await (await key(
      'poketracker pair code',
      identities,
    )).extractBytes();
    return (ByteData.sublistView(Uint8List.fromList(bytes)).getUint32(0) %
            1000000)
        .toString()
        .padLeft(6, '0');
  }

  late List<int> raw;
  Future<Json> read([String? type, int seconds = 15]) async {
    if (!await reader.moveNext().timeout(Duration(seconds: seconds))) {
      throw const SocketException('Disconnected');
    }
    final data = reader.current;
    raw = rx == null
        ? data
        : await cipher.decrypt(
            SecretBox.fromConcatenation(
              [...nonce(received++), ...data],
              nonceLength: 12,
              macLength: 16,
            ),
            secretKey: rx!,
          );
    final Json m = jsonDecode(utf8.decode(raw));
    if (m['type'] == 'pair-error') throw FormatException(m['reason']);
    check(type == null || m['type'] == type);
    return m;
  }

  Future<void> queue = Future.value();
  Future<List<int>> send(Json m) async {
    final bytes = utf8.encode(jsonEncode(m));
    final key = tx;
    await (queue = queue.then((_) async {
      final data = key == null
          ? bytes
          : (await cipher.encrypt(
              bytes,
              secretKey: key,
              nonce: nonce(sent++),
            )).concatenation(nonce: false);
      check(data.length <= limit);
      socket.add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List());
      socket.add(data);
      await socket.flush().timeout(const Duration(seconds: 15));
    }));
    return bytes;
  }
}
