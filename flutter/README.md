# PokeTracker for Windows and Android

Flutter app, one codebase for Windows and Android. Feature spec: `../docs/user-guide.md`;
rules and build order: `../docs/windows-start.md`. File formats it must read and write exactly:
`../shared/formats/README.md`.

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
