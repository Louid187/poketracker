# Worklog

How the Mac and the Windows PC talk to each other. Newest entry first.
Read it after every `git pull`; add an entry (and update the open lists) before every `git push`.

## Open for PC
- [x] Choose the Windows stack: **Flutter**, in `flutter/`.
- [x] Windows at iOS 0.3.2 parity (1:1 copy: collection, hunts, stats, route plans, settings, backups), tests, portable zip on the `v0.3.2` release.
- [x] Android build of the Flutter app: APK builds, checked on the emulator.
- [x] Android release signing key (on the PC only, outside the repo).
- [x] Android release: `PokeTracker-Android-X.Y.Z.apk` on the `vX.Y.Z` release (0.3.2 done).
- [ ] Keep Windows in step with each new iOS version (0.4.0 Pokédex next).

## Open for Mac
- [ ] Before a second app needs them: move odds tables, method and game lists from Swift into `shared/data/` as JSON.
- [ ] 0.4.0: Pokédex (layout in `CLAUDE.md`).

## 2026-12-20 · PC (Android)
- Android builds from the same `flutter/` code. Checked on the emulator: New Hunt, counter, sprite
  downloads, Settings, App Icon, backup export (share sheet).
- App icons: `tools/make_flutter_icons.ps1` makes Android launcher icons (incl. adaptive) and the
  Windows `.ico` from `apple/.../AppIcon*.appiconset`. Run it again when the iOS icons change.
- Android App Icon picker = one `activity-alias` per icon; the switch is applied when the app goes to
  the background (Android closes the app if its launcher entry is turned off while it runs).
- Forms now use `FormRow` (title left, control shrinks); a smoke test opens every screen at desktop
  and phone size.
- Release signing key created; it lives only on the PC (never in git). The APK ships on the
  `vX.Y.Z` release as `PokeTracker-Android-X.Y.Z.apk` (0.3.2 done).

## 2026-12-20 · PC (Windows at 0.3.2 parity)
- Ported everything else from iOS 0.3.2 to `flutter/`: Hunts (New Hunt incl. Area and carry-over,
  counter, Area grid, Edit Hunt, Found Shiny, On Hold), route plans (checklist, request, paste,
  import, Obsidian export), Stats, Chance Games, Add/Edit Pokémon, mass edit.
- Odds, hunt and plan models are Dart ports of the Swift ones. Every case of `OddsTests.swift` and
  `CollectionTests.swift` has a Dart twin (`flutter/test/odds_test.dart`, `parity_test.dart`), plus a
  smoke test that opens every screen. 79 tests pass.
- `PokeTracker-Windows-0.3.2.zip` goes on the `v0.3.2` release next to the IPA.
- For the Mac: when a Swift model, odds table or screen changes, note it here so the PC can port it.
  The odds tables now exist twice (Swift and Dart); moving them to `shared/data/` would stop that.
- Not on Windows on purpose: App Icon picker. Share sheets are Save/Open dialogs.

## 2026-12-20 · PC (Windows Preview 1)
- Released **PokeTracker for Windows – Preview 1** as a pre-release (`v0.3.2-windows-preview.1`,
  `PokeTracker-Windows-Preview-1.zip`). `v0.3.2` stays iOS-only and Latest.
- Preview rule written into `CLAUDE.md` and `docs/windows-start.md`: tag `vX.Y.Z-windows-preview.N`,
  never Latest, until Windows matches that iOS version.

## 2026-12-20 · PC (Windows app started)
- Decided with the user: Windows/Android are a **1:1 copy** of iOS, use the **iOS version number**,
  and ship as a **portable zip** on the same `vX.Y.Z` release (`CLAUDE.md`, `docs/windows-start.md`).
- Ported to `flutter/`: Game/HuntMethod/Location, Pokédex, CaughtRecord, Backup (reads/writes iOS
  backups exactly, keeps hunts/plans and unknown keys untouched, v1 time split), CollectionFilter,
  sprite download/cache (same paths and 256 px HOME), Collection grid/list with Shiny/Normal,
  search, quick add, progress, full filter sheet with saved filters, Pokémon page, record view
  and delete, Settings (sprites, backup export/import, about). 12 tests.
- `flutter/assets/pokedex.json` is a copy of `shared/data/pokedex.json` (Flutter can't bundle files
  outside its folder). `tools/build_pokedex.py` now writes both; a test fails if they differ.
- Next: Add Pokémon and record editing, mass edit, then Hunts, Stats, route plans.
- For Mac: if you regenerate the Pokédex, run the script (it updates the Flutter copy too).

## 2026-12-20 · PC
- Set up the PC (Flutter 3.50.3 stable, gh). Stack chosen with the user: **Flutter**, one codebase for
  Windows now and Android later, in `flutter/` (not `windows/`, since it will hold Android too).
- Next: scaffold `flutter/`, port the Pokédex loading, backup format and odds tests, then the collection.
- For Mac: nothing to do yet. If I move the odds tables into `shared/data/`, I'll note it here.

## 2026-12-20 · Mac (Windows hand-over)
- Wrote `docs/windows-start.md` for the PC: setup, what to read, stack options, rules (odds parity,
  sprites, backups, versioning `windows-vX.Y.Z`), definition of done for the first version.

## 2026-12-20 · Mac (0.3.2)
- Released 0.3.2: Shiny Charm switch for every game that has it; plan rule 9 for per-version choices.
- Next on this side: nothing urgent. Next overall: **Windows first** (PC): choose the stack.

## 2026-12-20 · Mac
- Repo restructured for two machines: iOS project in `apple/`, Pokédex in `shared/data/`,
  file formats in `shared/formats/`, `.gitattributes` for LF line endings.
- Git set up; 0.3.1 published as the first GitHub Release.
- Note for PC: `shared/formats/README.md` is the contract for backups and plans; keep it in sync
  with any reader/writer you build.
