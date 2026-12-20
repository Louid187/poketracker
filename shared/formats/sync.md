# Sync protocol (draft, protocol 1)

Up to date as of 0.4.0 (draft, not built yet). How PokeTracker apps on one network find each other,
link, and keep hunts, caught Pokémon and route plans the same. iOS (Swift) and Windows/Android
(Flutter) implement exactly this; a later sync server is just another member.

## What syncs
| kind | id | payload |
|---|---|---|
| `hunt` | Hunt UUID | the backup `HuntDTO` (`shared/formats/README.md` → Backup) |
| `record` | CaughtRecord UUID | the backup `ShinyDTO` |
| `plan` | RoutePlan UUID | the backup `PlanDTO` |

Not synced: sprites, settings, app icon, saved filters, the sync group itself (except members).

## Versions and deletes
- Every item has a **version vector**: `{ "<deviceId>": counter }`. A device adds 1 to its own entry
  whenever it changes the item locally (create, edit, delete). Applying a change received by sync
  doesn't count as a local change.
- A delete leaves a **tombstone** `{kind, id, version}` that is kept forever and synced like an item.
- Comparing vectors A and B (missing entries count as 0):
  - A **dominates** B if every entry ≥ and at least one >. Then A is newer: take A.
  - Equal: nothing to do.
  - Otherwise they're **concurrent**: both changed since they last agreed → merge rule or conflict.
- `deviceId`: a UUID made once per install, never changes.

## Merge rules for concurrent versions
1. **Hunt, counters only**: if the two payloads differ only in `encounters`, `chain`,
   `elapsedSeconds`, `lastEncounterAt`, `lastShinyElapsed` and `slots[].encounters`, take the
   maximum of each (latest date). No question asked.
2. Everything else, including edit-vs-delete, is a **conflict**: stored locally and shown in
   **Sync → Conflicts** with both versions side by side:
   - **Keep This Device** / **Keep Other**: the chosen payload (or the delete) gets the merged vector
     (entry-wise max) plus 1 for this device, so it dominates both and syncs everywhere.
   - **Keep Both** (hunts and records): the other version is kept as a new item with a new UUID.
   Until resolved, the local version stays in use.

## Discovery
- Bonjour/mDNS service type **`_poketracker._tcp`**. Listen on TCP port **47652** if free, else any
  port (the port is in the service record). **Connect by IP** uses `host:47652`.
- TXT record, always: `v=1` (protocol), `d=<dataVersion>` (backup format version, now 2).
- A device in a group also sets `g=<groupTag>`: hex of the first 8 bytes of
  HMAC-SHA256(groupKey, "poketracker group tag"). Only members can tell which group it is.
- **Find Devices** on (Settings switch): also `pair=1`, `name=<device name>`, `platform=ios|macos|windows|android`,
  and the service instance name is the device name. Off: instance name `PokeTracker-<4 random hex>`,
  no name or platform. Without a group and with Find Devices off, the app doesn't advertise.
- Members connect to every service with their own `g`. The device with the smaller `deviceId`
  (string compare) connects, so each pair has one connection.

## Framing
TCP. Every frame = 4-byte big-endian length + payload, at most 16 MiB. Payloads are UTF-8 JSON
objects with a `type` field. After the handshake, payloads are encrypted with
**ChaCha20-Poly1305**: one key per direction, 12-byte nonce = 4 zero bytes + 8-byte big-endian
frame counter (starts at 0, +1 per frame); the frame is ciphertext + 16-byte tag. Binary values in
JSON are base64 (standard, padded). Keys come from **HKDF-SHA256** (32 bytes).

## Linking (pairing)
A = the device where the user tapped, B = the device that was tapped. B must have Find Devices on.

1. A→B `{"type":"pair-hello","protocol":1,"dataVersion":2,"deviceId","name","platform","appVersion","commit":b64(SHA256(pkA))}`
   (`pkA`: a fresh X25519 public key, 32 bytes).
   B answers `{"type":"pair-error","reason":…}` and closes if `protocol`/`dataVersion` differ
   (`"version"`), or B is already in a group with other members (`"already-linked"`).
2. B→A `{"type":"pair-key","deviceId","name","platform","appVersion","publicKey":b64(pkB)}`
3. A→B `{"type":"pair-reveal","publicKey":b64(pkA)}`. B checks SHA256(pkA) = `commit`, else stops.
4. Both: `shared = X25519(own private key, other public key)`;
   `code = UInt32BE(HKDF(shared, salt=commit, info="poketracker pair code")[0..<4]) mod 1000000`,
   shown as 6 digits on both screens. Pair keys: `HKDF(shared, salt=commit, info="pair a2b" / "pair b2a")`.
   From here frames are encrypted with the pair keys.
5. B shows the code with **Link** / **Cancel**; A shows the same code and waits. Each sends
   `{"type":"pair-confirm","accept":true|false}`. The user checks the codes match (that's what stops
   a stranger on the network).
6. Both accepted: A sends `{"type":"group","groupId","groupKey":b64(32 random bytes),"members":[…]}`.
   A creates the group first if it has none. `members` includes A and B. B stores it and answers
   `{"type":"pair-done"}`; both close and start a normal sync session.

Member entry: `{"deviceId","name","platform","addedAt","removed"?:true,"server"?:true,"address"?:"host:port"}`.
Members are merged by `deviceId`; `removed` wins. The group key is stored in the OS keychain/secure storage.

## Sync session
1. Plaintext, both ways: `{"type":"hello","protocol":1,"dataVersion":2,"deviceId","groupTag","nonce":b64(16 random bytes)}`.
   Different `protocol`/`dataVersion`: close and show "Update PokeTracker on <device>".
2. Keys: `HKDF(groupKey, salt = initiatorNonce + responderNonce, info="sync i2r" / "sync r2i")`.
   The first encrypted frame each way is `{"type":"auth","deviceId"}`; if it doesn't decrypt, close
   (wrong group).
3. Both send `{"type":"summary","members":[…],"items":{"hunt:<id>":vector,…},"tombstones":{"record:<id>":vector,…}}`.
4. Each side sends what the other doesn't have or has older:
   `{"type":"items","items":[{"kind","id","version","payload"}],"tombstones":[{"kind","id","version"}]}`.
   The receiver applies dominating versions, ignores older or equal ones, and merges or records a
   conflict for concurrent ones.
5. **Live**: while connected, local changes go out as `items` frames (debounced 1 s).
   `{"type":"ping"}` every 30 s; no frame for 90 s = connection gone.
6. Changes travel through the chain: whatever a device received is in its own summary next time.

## Leaving
**Unlink** on a device: it sends `{"type":"leave"}` to connected members, marks itself `removed`,
and deletes the group key. Others drop it from their list. Protocol 1 doesn't rotate the group key,
so an unlinked device could still sync if it kept the key; the apps never do. Key rotation: later.

## Sync server (later)
A member with `"server":true` and an `address`. Members connect to it directly (no discovery) whenever
they can; otherwise it behaves like any member.

## Platform notes
- iOS: Network.framework (`NWListener`/`NWBrowser`/`NWConnection`), CryptoKit (X25519, HKDF,
  ChaChaPoly). Info.plist `NSLocalNetworkUsageDescription` and `NSBonjourServices = [_poketracker._tcp]`;
  iOS asks for local network access once. Syncs only while the app is open.
- Flutter: `bonsoir` (Android NSD, Windows DNS-SD), `dart:io` sockets, `cryptography`. Windows asks
  once to allow the app on private networks; Android may need a multicast lock while browsing.
