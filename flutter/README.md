# PokeTracker for Windows and Android

Flutter app, one codebase for Windows and Android. Feature spec: `../docs/user-guide.md`;
rules and build order: `../docs/windows-start.md`. File formats it must read and write exactly:
`../shared/formats/README.md`.

## 0.9.8

Covers 0.9.1 to 0.9.8 (release build 14). Catalog revision 24, protocol 4, with the sync kind `team`, which only goes to devices that announce it.

The tab bar, sidebar and shortcuts live in `lib/ui/tabs.dart` and `lib/models/customizing.dart`, the pages behind Settings → Customize in `lib/ui/customize.dart`, and `shell.dart` runs a shortcut from anywhere. The channel `poketracker/shortcuts` connects them to the system: launcher shortcuts in `MainActivity.kt`, the taskbar's jump list in `windows/runner/jump_list.cpp`. A jump list entry starts the app with `--shortcut=<id>`, which is handed to the window that is already open.

`test/port98_screens_test.dart` opens every new page on a phone and in a window, in Color and No Color, and draws them when `SHOTS` is set.

## 0.9.0

Test builds use `--release --dart-define=LOCAL_TEST=true`, which leaves the last finished release marker alone. The release (build 13) is built without it.

The port includes the 0.8.15 forms, revision 19, Color and No Color, five Android home screen widgets and the Windows compact counter. Protocol 4 carries optional EVs, region presentation, cover and wish lists. The Android widgets share a snapshot and do not read Test Mode data.

The look lives in `lib/ui/look.dart` (pages, tiles, colors, themes), `controls.dart` (controls that are Windows' own on Windows and Android's own on Android), `sym.dart` (Segoe Fluent or Material icons) and `shell.dart` (sidebar and side page, or tab bar). `test/shots_test.dart` and `shots_phone_test.dart` draw every main page to PNGs, offline, when `SHOTS`, `SHOTS_DATA` and `FLUTTER_ROOT` are set.

## 0.8.14

Includes 0.8.7 through 0.8.14 in What's New. The Android home screen widget uses a private snapshot of the chosen hunt and opens it on tap. Test Mode leaves the snapshot alone. Event reminders and presets stay on the device. Sync stays at protocol 4 with optional catch fields for forms, patterns and events.

## 0.8.6

The bundled What's New covers the upgrade from 0.7.9. Protocol 4 carries evolution targets, battle clears, collector details, trainer information and wish balls. The bundled catalog uses revision 6.

Windows writes one JSON backup per local calendar day after sync, in the app data folder under Backups. Settings shows the full path. The file stays local and is never replaced by a later sync that day. Test Mode skips automatic backups. Area hunt undo stays on this device.

## 0.7.9

The unified Pokémon page is now the only layout. Hold a Pokémon to open quick actions.
Profiles support goals, What's Missing and TM checklists. Route plans can link to profiles.
Game data updates use the shared revision manifest. Bundled updates take effect on restart.
The app fetches encounter tables, learnsets and item locations on demand or through Settings.
Sync protocol 4 and backup version 2 retain the new optional fields.

## 0.7.1

Windows and Android include updates since 0.6.0 except the iOS Test Layout.
Open the hunt's three-dot menu for pace, phases, egg and sandwich helpers and odds history.
The Collection view menu and profile menu offer Boxes. Settings includes Trash and Test Mode.
Test Mode uses a separate store and sync identity. Test devices use `_poketest._tcp` and port
47653 for manual connections. The normal channel still uses 47652. Sync stays at protocol 4.
The daily activity log travels in backups only.

## Build and test (on the PC)

```powershell
cd flutter
flutter pub get
flutter test
flutter run -d windows
flutter build windows --release   # output: build\windows\x64\runner\Release\
flutter build apk --release       # output: build\app\outputs\flutter-apk\app-release.apk
```

Needs the Flutter SDK (stable) and the Visual Studio C++ build tools; Android needs Android Studio
(SDK, emulator). App icons come from the iOS ones: `powershell -File ..\tools\make_flutter_icons.ps1`
writes the Android launcher icons (one launcher alias per icon for the App Icon picker, see
`android/app/src/main/AndroidManifest.xml` and `MainActivity.kt`) and the Windows `.ico`.

Android release signing: `android/key.properties` (git-ignored) points at a keystore kept outside the
repo on the PC. Without it, release builds are signed with the debug key and must not be published:
every Android release has to use the same key, or phones refuse it as an update.

Versions: the same number as the iOS app (`pubspec.yaml`). Releases: `tools/package_windows.ps1` makes
`PokeTracker-Windows-X.Y.Z.zip` (portable: unzip and run `poketracker.exe`), attached to the iOS
app's `vX.Y.Z` GitHub Release.

## Local sync and updates (0.4.0)

The protocol and wire format are in [sync.md](../shared/formats/sync.md). The OS secure store
holds the private key. The local data file stores item versions, conflicts and signed membership.
Backup exports exclude this metadata. Offline tests use memory streams and temporary stores.
Leave linking and LAN checks to the user.

Refresh the bundled odds and changelog before a release from the Flutter directory.

```powershell
foreach ($name in 'odds', 'pokedex', 'availability', 'regional-dexes', 'shiny-locks', 'balls') {
    Copy-Item "../shared/data/$name.json" assets/
}
Copy-Item ../CHANGELOG.md assets/CHANGELOG.md
```

Update the version in pubspec.yaml and lib/data/sync.dart. Increment the Android build number.
The Windows secure storage plugin uses two ATL string conversions. On build tools without ATL,
CMake supplies equivalents in windows/storage_compat for that plugin only.

## 0.6.0

Protocol 4 adds profiles, wishes, bingo cards, catch metadata and filter fields.
Backups keep schema version 2 with optional fields. The 0.6.0 in-app notes include
0.4.1 and 0.5.0 for direct upgrades. Encounter files are downloaded per game and
stored locally. Offline tests read the repository fixtures without bundling them.
