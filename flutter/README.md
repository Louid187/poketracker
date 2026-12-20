# PokeTracker for Windows (and Android later)

Flutter app, one codebase for Windows now and Android later. Feature spec: `../docs/user-guide.md`;
rules and build order: `../docs/windows-start.md`. File formats it must read and write exactly:
`../shared/formats/README.md`.

## Build and test (on the PC)

```powershell
cd flutter
flutter pub get
flutter test
flutter run -d windows
flutter build windows --release   # output: build\windows\x64\runner\Release\
```

Needs the Flutter SDK (stable) and the Visual Studio C++ build tools. Android needs the Android SDK.

Versions: own line starting at 0.1.0 (`pubspec.yaml`), tags `windows-vX.Y.Z`.
