# Sync protocol

Up to date as of 0.6.0. [Protocol 4](#protocol-4-060) extends [protocol 3](#protocol-3-050), which extends [protocol 2](#protocol-2-041), which
extends the 0.4.0 baseline below.

## Protocol 1 baseline (0.4.0)

How PokeTracker apps on one network find each other,
link, and keep hunts, caught Pokémon and route plans the same. iOS (Swift) and Windows/Android
(Flutter) implement exactly this; a later sync server is just another member.

## Wire conventions
Use uppercase hyphenated UUID strings everywhere, including vector keys, inventory keys, group
tags and signature inputs. Concatenate UTF-8 labels and UUID text directly with raw key or digest
bytes. Timestamps use UTC ISO 8601 whole seconds, as in the iOS backup. Hash the exact transmitted
hello JSON bytes, excluding the length prefix. The iOS encoder uses sorted keys and pretty printing.
The automatic counter join uses the entry-wise maximum vector without an additional increment.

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
   `elapsedSeconds`, `lastEncounterAt`, `lastShinyElapsed` and `slots[].count`, take the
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
- **Test mode** (since 0.6.7) is a separate channel: service type **`_poketest._tcp`**, TCP port **47653**, and a device id, key
  and group of its own. The protocol is the same. Test and real devices must never use each other's channel.
- TXT record, always: `v=1` (protocol), `d=<dataVersion>` (backup format version, now 2).
- A device in a group also sets `g=<groupTag>`: hex of the first 8 bytes of
  SHA-256("poketracker group tag" + groupId). `groupId` is a random UUID only members know, so only
  they can tell which group it is.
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

## Identity
Every device makes an **Ed25519 identity key pair** once (private key in the OS keychain/secure
storage). The group is a list of members, each with its identity public key. A member is trusted
when its key is in the list and it isn't `removed`; nothing else is secret. Removing a device cuts it
off from everyone who has heard about the removal, without handing out new keys.

Member entry:
```
{"deviceId", "name", "platform", "identityKey": b64(Ed25519 public key), "addedAt",
 "addedBy": deviceId, "cert": b64(signature by addedBy over "poketracker member" + groupId + deviceId + identityKey),
 "removed"?: {"at", "by": deviceId, "identityKey": the revoked key, "sig": b64(signature by `by` over "poketracker remove" + groupId + deviceId + identityKey)},
 "server"?: true, "address"?: "host:port"}
```
The first member's `cert` is self-signed. Members merge by `deviceId`: a valid `removed` wins over
the same `identityKey`; an entry with a different `identityKey` and a later `addedAt` replaces a
removed one (that's a re-link).
A device accepts a member it doesn't know yet if the `cert` verifies with the key of a member it
trusts (so a new device introduced by A is trusted by B before A and B meet again).

## Linking (pairing)
A = the device where the user tapped, B = the device that was tapped. B must have Find Devices on.

1. A→B `{"type":"pair-hello","protocol":1,"dataVersion":2,"deviceId","name","platform","appVersion","identityKey","commit":b64(SHA256(pkA))}`
   (`pkA`: a fresh X25519 public key, 32 bytes).
   B answers `{"type":"pair-error","reason":…}` and closes if `protocol`/`dataVersion` differ
   (`"version"`), or B is already in a group with other members (`"already-linked"`).
2. B→A `{"type":"pair-key","deviceId","name","platform","appVersion","identityKey","publicKey":b64(pkB)}`
3. A→B `{"type":"pair-reveal","publicKey":b64(pkA)}`. B checks SHA256(pkA) = `commit`, else stops.
4. Both: `shared = X25519(own private key, other public key)`;
   `code = UInt32BE(HKDF(shared, salt=commit, info="poketracker pair code" + both identityKeys, A first)[0..<4]) mod 1000000`,
   shown as 6 digits on both screens. Pair keys: `HKDF(shared, salt=commit, info="pair a2b" / "pair b2a")`.
   From here frames are encrypted with the pair keys.
5. B shows the code with **Link** / **Cancel**; A shows the same code and waits. Each sends
   `{"type":"pair-confirm","accept":true|false}`. The user checks the codes match (that's what stops
   a stranger on the network).
6. Both accepted: A sends `{"type":"group","groupId","members":[…]}`, with B added (`addedBy` = A,
   `cert` signed by A). A creates the group first if it has none (random `groupId`, itself as the
   first member). B stores it and answers `{"type":"pair-done"}`; both close and start a normal
   sync session. The code check in step 5 is what makes B's and A's identity keys trustworthy.

## Sync session
1. Plaintext, both ways: `{"type":"hello","protocol":1,"dataVersion":2,"deviceId","groupTag","ephemeralKey":b64(fresh X25519 public key),"nonce":b64(16 random bytes)}`.
   Different `protocol`/`dataVersion`: close and show "Update PokeTracker on <device>".
2. Keys: `HKDF(X25519(own ephemeral, other ephemeral), salt = initiatorNonce + responderNonce,
   info="sync i2r" / "sync r2i")`. The first encrypted frame each way is
   `{"type":"auth","deviceId","sig":b64(Ed25519 signature over "poketracker session" + SHA-256(initiator hello bytes + responder hello bytes)),"member"?:entry}`.
   Close unless the signature verifies with a trusted member's `identityKey` (the optional `member`
   entry lets a device introduce itself through its `cert`).
3. Both send `{"type":"summary","members":[…],"items":{"hunt:<id>":vector,…},"tombstones":{"record:<id>":vector,…}}`.
4. Each side sends what the other doesn't have or has older:
   `{"type":"items","items":[{"kind","id","version","payload"}],"tombstones":[{"kind","id","version"}]}`.
   The receiver applies dominating versions, ignores older or equal ones, and merges or records a
   conflict for concurrent ones.
5. **Live**: while connected, local changes go out as `items` frames (debounced 1 s).
   `{"type":"ping"}` every 30 s; no frame for 90 s = connection gone.
6. Changes travel through the chain: whatever a device received is in its own summary next time.

## Removing a device
- **Remove** a device from the list on any member, or **Unlink This Device** on the device itself:
  the member entry gets a signed `removed`, which spreads with the next summaries.
- Every device that knows of the removal refuses the removed device's sessions from then on: its
  identity key stops working, which is the key rotation. Devices that were offline learn it on their
  next sync and don't need re-linking.
- The unlinked device deletes its group data and makes a **new identity key**; its own items stay on
  it. Linking it again (with a code) adds it with the new key; the revoked key never works again.

## Sync server (later)
A member with `"server":true` and an `address`. Members connect to it directly (no discovery) whenever
they can; otherwise it behaves like any member.

## Platform notes
- iOS: Network.framework (`NWListener`/`NWBrowser`/`NWConnection`), CryptoKit (X25519, HKDF,
  ChaChaPoly). Info.plist `NSLocalNetworkUsageDescription` and `NSBonjourServices = [_poketracker._tcp]`;
  iOS asks for local network access once. Syncs only while the app is open.
- Flutter: `bonsoir` (Android NSD, Windows DNS-SD), `dart:io` sockets, `cryptography`. Windows asks
  once to allow the app on private networks; Android may need a multicast lock while browsing.

## 0.4.1 live sync plan

Approved scope (option A). Aim for one second from a saved action to the visible change
on each connected, foreground device. Each device stays on its own screen.

### Shared state

- Hunts include counters, chain, increment, bonuses, targets, area slots, phases, timers,
  hold, completion and reopening. Send related changes together, including the catch and
  hunt changes when recording a shiny. Refresh open counters, collection and Stats.
- Sync individual catches, mass edits, deletes, plans, imports and checklist changes.
  Derive catch ticks, progress, odds and statistics locally from the resulting data.
- Share Shiny Charm and Stats chance-game choices per game, saved filters by ID, and
  hunt preferences. Changing a default must not rewrite existing hunts.
- Keep navigation, current selection, collection mode/layout, active filters, sprites and
  style, app icon, update checks, What's New history and Find Devices local.

### Timers and edits

- Send accumulated seconds and a nullable UTC start instant as one atomic value. A start
  instant means running. Display accumulated seconds plus time since start, computed locally.
  A tick never increments a version or sends a change. Persist the same start across restarts.
- Stop once on the acting device, fold elapsed time into the total and clear the start.
  Receivers use that total directly. A time correction while running rebases the start.
  Hold and completion stop the timer. Preserve time since the last shiny for phase calculations.
- Apply newer edits exactly, including intentional decrements and resets. Merge independent
  edits (for example a stop and a notes edit). Keep the higher count for concurrent increases.
  Surface incompatible concurrent edits, including reset versus increase, for resolution.
  Never treat a received change as a fresh local edit.
- Persist offline changes, forward them to other peers, and reconcile on reconnect. A stale
  running snapshot cannot restart a timer after a newer stop. Duplicate delivery is harmless.

### Implementation and acceptance

1. Before coding, specify the next wire version, field-level change tracking, timestamp
   precision, clock skew handling, preferences and migration fixtures. Keep backup v2 separate.
   Preserve existing identities and memberships. Show an update prompt for incompatible peers
   before exchanging data, so older apps cannot silently discard timer state.
2. Implement iOS first, then Windows and Android against the same fixtures. Coordinate release
   on all three platforms. Keep physical linking and LAN checks with the user.
3. Use offline tests with controlled clocks. Start at 14:00 on A, stop at 14:08 on B,
   resume at 14:10 on C and verify 10 minutes everywhere at 14:12. Cover delayed delivery,
   relaunch, reconnect, conflicting offline edits, deletion, preference isolation, and A to B
   to C forwarding without feedback loops.

## Protocol 2 (0.4.1)

Use protocol 2 for TXT v, hello and pair-hello, dataVersion 2. Require both versions before
sync. Keep protocol 1 framing, credentials, membership and inventory. Backup v2 stays unchanged.
The following rules supersede protocol 1 merge and payload rules.

- Hunt payload elapsedSeconds is the accumulated base, never a clock sample. timerStartedAtMS
  is an optional signed integer UTC Unix millisecond timestamp (absent or null = stopped).
  Use base + max(0, nowMS - startMS)/1000. Save a stop once, preserve the base on receipt.
  Use wall time only for display and folding, never for causality. Correcting a running
  timer replaces the base and rebases its start to now. Hold and completion clear the start.
- Each live item carries fields, a map from top-level payload key to version vector. Use
  elapsedSeconds for both timer fields. Treat nested values as units. Retain stamps for
  removed keys. On creation stamp all present keys. On local edits increment the item
  vector once and copy it to changed keys only. Keep the last canonical payload locally.
  Also carry decreases, a map of vectors recording the most recent decreases to encounters,
  chain or slots (any slot count reduced). Missing maps are empty for old conflicts.
- Dominating revisions apply exactly. For concurrent live revisions choose the dominating
  field stamp independently. Equal values coalesce. Concurrent increases to encounters,
  chain and corresponding slots take maxima only if both sides have seen all decreases
  (each item vector covers the other side's decrease stamp). Require identical non-count
  slot data for that join. Take the later concurrent lastEncounterAt. Otherwise conflict,
  including incompatible timer states, reset vs increase, and edit vs delete. Join all
  vectors by componentwise maximum. Explicit conflict resolution stamps every field.
- Kind filter carries a SavedFilter with its UUID, name and filter. Encode set arrays sorted,
  dates UTC whole seconds. Kind preference carries {id,key,value}, all strings. Keys are
  lastGame (game raw value, the current saved hunt default), charmGames/GAME and
  randomShinyExcludedGames/GAME (GAME = raw game, values "1" or "0"). ID = first 16 bytes
  of SHA256 of the UTF-8 key formatted directly as an uppercase UUID without bit changes.
  Omit untouched defaults. Once shared, send explicit changes back to defaults.
- On upgrade keep vectors, tombstones, pending conflicts, installation ID and group.
  Seed each existing payload's fields from its version. Advance once for a changed digest
  or a running timer. Legacy pending snapshots are stopped. Backups keep elapsed snapshots.
  Shared acceptance examples are in sync-v2.json.

## Protocol 3 (0.5.0)

Use protocol 3 for TXT v, hello and pair-hello, dataVersion 3. Everything in protocol 2 stays.
Peers on protocol 2 get the update prompt and exchange nothing (older apps would drop the new
fields and could not decode the new kind).

- New kind `profile`: id = profile UUID, payload = the backup Profile `{id, game, name, createdAt,
  registered}`. `registered` is encoded sorted and is a single field (concurrent different edits
  conflict). Profiles support Keep This Device / Keep Other, not Keep Both.
- Record payloads may carry `profileID`, `ball`, `gender`; hunt payloads `profileID`. Saved filters may
  carry `balls` and `genders` (sorted string arrays, omitted when empty; `"none"` = not set). Field-level
  stamps as in protocol 2.
- Deleting a profile sends its tombstone and the edited records (profileID cleared) in one batch.
- Upgrading from 2 keeps everything; no payload changes until a field is set.

## Protocol 4 (0.6.0)

Use protocol 4 for TXT v, hello and pair-hello, dataVersion 4. Everything in protocol 3 stays.
Peers on protocol 3 get the update prompt and exchange nothing.

- New kind `wish`: id = wish UUID, payload = the backup Wish. Keep This Device / Keep Other, not Keep Both.
- New kind `bingo`: id = card UUID, payload = the backup BingoCard. `cells` is a single field
  (concurrent different edits conflict). Keep This Device / Keep Other, not Keep Both.
- Record payloads may carry `tags` (sorted as in the backup, omitted when empty; one field). Saved
  filters may carry `tags` (sorted string array, omitted when empty; `"none"` = no tags).
- Not synced (per device): the hunt screen theme.

### Announced kinds (0.9.7, protocol 4 stays)
Apps before this can't decode a kind they don't know, so a new kind is only sent to devices that say they know it: the `summary` frame has an optional
`"kinds": ["team"]`. Items and tombstones of an announced kind go only to a device whose summary lists it. Its keys (`team:<id>`) may stand in every summary; older apps
ignore them. Without `kinds` in the summary: send none. Every kind added from now on works like this.

- New kind `team`: id = team UUID, payload = the backup Team. Fields merge one by one, `members` is a single field. Concurrent `currentSince`: the later one wins.

### Added in 0.7.0 (protocol 4 stays)
Hunt payloads may carry `oddsSoFar` (see README.md), one field. Never a conflict: concurrent changes take the list of the side
with more `encounters`. A payload without it comes from an app before 0.7.0: keep the local list and make it add up again.

### Added in 0.9.0 (protocol 4 stays)
Profile payloads may carry `asRegion` and `cover` (see README.md), normal fields. Missing = keep the local value; one that only one side has is kept and is never a conflict.

Record payloads may carry `evs` (see README.md), a normal field like `ivs`: missing = keep the local value, only `evs` in `cleared` empties it.

Profile payloads may carry `run` (0.9.5, see README.md → Runs), one field: a run is played on one device at a time. Missing = keep the local value; one that only one side
has is kept and is never a conflict. A deleted run is sent as a run without `kind`.

Wish payloads may carry `lists` (see README.md), one field. Missing = keep the local value; in a merge, one that only one side has is kept and is never
a conflict.

### Added in 0.8.7 (protocol 4 stays)
Record payloads may carry `event` (see README.md), a normal field: missing = keep the local value, `""` = taken out. Saved filters may carry `isEvent` (`true`),
omitted when not set.

### Added in 0.8.5 (protocol 4 stays)
Record payloads may carry `collector` and `cleared`, profile payloads `trainer`, wish payloads `ball` (see README.md), each a normal field. Missing = keep the
local value; in a merge, one that only one side has is kept and is never a conflict. Saved filters may carry `marks`, `ribbons`, `teraTypes`, `sizes`
(sorted string arrays, `"none"` = not set) and `isAlpha` (`true`), omitted when not set.

The Apple apps before 0.8.5 did not take over `level`, `nature`, `ability`, `heldItem`, `moves` and `ivs` from a payload, and sent the record back without
them. A missing battle detail therefore never empties the field; only `cleared` does.

### Added in 0.8.4 (protocol 4 stays)
Saved filters may carry `eggGroups` (numbers), `profiles`, `natures`, `abilities`, `heldItems`, `moves` (sorted string arrays; ids as text, `"none"` = not
set), `minLevel`, `maxLevel`, `perfectIVs`, `minMinutes`, `maxMinutes` (numbers) and `hasNotes` (`true`). All are omitted when not set. Apps before 0.8.4
ignore them. Never add a value to `flags`: older apps can't read a filter with a flag they don't know.

### Added in 0.7.5 (protocol 4 stays)
Profile payloads may carry `machines` (see README.md), a normal field. Missing = keep the local value; in a merge, `machines` that only
one side has is kept and is never a conflict.

### Added in 0.7.4 (protocol 4 stays)
Profile payloads may carry `goal` (see README.md), a normal field. Missing = keep the local value; in a merge, a `goal` that only
one side has is kept and is never a conflict.

### Added in 0.7.2 (protocol 4 stays)
Record payloads may carry `oddsSoFar` (see README.md), a normal field. Missing = keep the local value. In a merge, a record's
`oddsSoFar` or a profile's `newOnly` that only one side has is kept and is never a conflict.

### Added in 0.7.1 (protocol 4 stays)
Plan payloads may carry `profileIDs` (see README.md), a normal field. Missing = keep the local value; one that only one side has is kept and is never a conflict.

Profile payloads may carry `newOnly` (see README.md), a normal field. Missing = keep the local value.
