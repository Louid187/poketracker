# Build from source

The code is on [GitHub](https://github.com/Louid187/poketracker).

=== "iPhone and Mac"

    You need a Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

    ```bash
    git clone https://github.com/Louid187/poketracker.git
    cd poketracker/apple
    xcodegen generate
    open PokeTracker.xcodeproj
    ```

    The scheme `PokeTracker` is the iPhone app, `PokeTrackerMac` the Mac app. A debug build of the Mac app keeps its data apart from the released app.

=== "Windows"

    You need the Flutter SDK and the Visual Studio C++ build tools.

    ```powershell
    git clone https://github.com/Louid187/poketracker.git
    cd poketracker/flutter
    flutter pub get
    flutter build windows --release
    ```

=== "Android"

    You need the Flutter SDK and Android Studio.

    ```bash
    git clone https://github.com/Louid187/poketracker.git
    cd poketracker/flutter
    flutter pub get
    flutter build apk --release
    ```

    Your build has a different signature than the released app, so it can't be installed over it.

## Folders

| Folder | What's in it |
|---|---|
| `apple/` | The iPhone and Mac apps, in Swift |
| `flutter/` | The Windows and Android app, in Dart |
| `shared/` | Data and file formats all apps use |
| `tools/` | Scripts that build the shared data |
| `website/` | These pages |

## For developers

- [Technical notes](https://github.com/Louid187/poketracker/blob/main/docs/technical.md): architecture, data and tests
- [File formats](https://github.com/Louid187/poketracker/blob/main/shared/formats/README.md): backups and route plans
- [Sync protocol](https://github.com/Louid187/poketracker/blob/main/shared/formats/sync.md)
