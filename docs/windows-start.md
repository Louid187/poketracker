# Starting the Windows app (on the PC)

Up to date as of 0.8.13. For the coding agent on the Windows PC (Claude Code, Codex, Cursor, …), and for you.

## 1. Set up the PC (once)

Install Git, the GitHub CLI (`gh auth login`), Python 3 and your coding agent. Then:

```powershell
git clone https://github.com/Louid187/poketracker.git
cd poketracker
git config core.autocrlf false
```

Open your coding agent in that folder (not a new empty folder: the Windows app lives in this repo) and
paste the prompt in section 6.

## 2. Read first
1. `AGENTS.md`: the app, its rules and the user's preferences. They apply to every platform.
2. `WORKLOG.md`: what the Mac did last and what's open for the PC.
3. `docs/dev-setup.md`: repo layout and who edits what.
4. `docs/user-guide.md`: what every screen does. That's the feature spec.
5. `shared/formats/README.md`: backup and plan formats the Windows app must read and write exactly.

The general workflow (versions, releases, tests, changelog, git) is in `docs/workflow.md`; the Windows-specific rules are below.

## 3. Choose the stack with the user
Not decided yet. Present the options with a recommendation and let the user choose. Android comes
later on the same PC, so a stack that covers both counts for a lot.

| stack | Windows | Android later | notes |
|---|---|---|---|
| Kotlin + Compose Multiplatform | desktop (JVM), .msi/.exe | same code | one codebase for both; JVM app on Windows |
| .NET MAUI (C#) | WinUI, native look | same code | best Windows integration; Android less polished |
| Flutter (Dart) | desktop | same code | fast UI work; could cover macOS too |
| WinUI 3 / WPF (C#) | most native | separate app | Windows only |

Write the choice into `AGENTS.md` (two-machine section) and `WORKLOG.md`.

## 4. Rules for the Windows app
- **Folder:** `windows/` (or one folder for Windows + Android if the stack shares code, e.g. `pc/`).
  Its own `README.md`. Don't edit `apple/`.
- **1:1 copy of the iOS app:** same screens, tabs, features, names and behaviour. Port each Swift
  view faithfully; desktop controls only where iOS ones don't exist. No Windows-only features.
- **Feature parity, in this order:** collection (Shiny/Normal, grid and list, filters, mass edit) →
  hunts (counter, timer, odds, Area Hunts, on hold) → stats → route plans → backup import/export.
  Read the iOS code in `apple/PokeTracker/` for exact behaviour.
- **Odds must match iOS exactly.** Use `shared/data/odds.json` and check every vector in
  `shared/data/odds-vectors.json`.
- **0.4.1** requires protocol 2. Use `shared/formats/sync-v2.json` and the Swift
  `LiveSyncTests` as acceptance examples. Keep backup v2 unchanged. Coordinate publication
  with the iOS build so users can upgrade every linked device together.
- **0.4.0** includes the 0.3.3 update prompts and local sync. Follow `shared/formats/sync.md`
  and the iOS reference in `apple/PokeTracker/Sync/`. Test interoperability before attaching builds.
- **Pokédex:** use `shared/data/pokedex.json` (id, dex, name, form, generation, types, `from` = pre-evolution).
- **Sprites are downloaded, never shipped:**
  `https://raw.githubusercontent.com/PokeAPI/sprites/master/<folder>/<id>.png` with folder
  `sprites/pokemon/other/home[/shiny]` (HOME, store at 256 px) or `sprites/pokemon[/shiny]` (Pixel,
  falls back to HOME when missing). Cache them locally; offer "download all" in Settings.
- **Backups must round-trip** between iPhone and Windows (`shared/formats/`). Data stays local;
  the sync server comes later.
- **UI:** no grey explanation text under settings or fields; labels speak for themselves,
  explanations go in the docs. Toggles that switch a value off hide the field they replace.
- **Versions:** same version number as the iOS app (`flutter/pubspec.yaml`), one shared `CHANGELOG.md`
  (Windows-only changes under a **Windows** heading in that version's section).
- **iOS comes first.** Windows and Android only get a release once a major feature is implemented
  (e.g. sync, the Pokédex). Port iOS patch versions as they come, but don't release them on their
  own: the next major-feature release carries them.
- **Releases:** build on the PC with `tools/package_windows.ps1` and attach
  `PokeTracker-Windows-X.Y.Z.zip` (portable, no installer) to the same GitHub Release `vX.Y.Z` as
  the IPA. Notes stay that version's changelog section. Builds never go in git.
- **Previews** (before parity with an iOS version): a separate GitHub **pre-release**, not marked
  Latest. Tag `vX.Y.Z-windows-preview.N` on the pushed commit (X.Y.Z = the iOS version it works
  towards, N = 1, 2, …), title "PokeTracker for Windows – Preview N", asset
  `PokeTracker-Windows-Preview-N.zip` (the zip from `tools/package_windows.ps1`, renamed). Notes:
  how to install, what works, what's missing. First one: `v0.3.2-windows-preview.1`.
- **Tests always**, with small inline samples, no network.
- **Git:** pull first, read `WORKLOG.md`; before every push add a `## YYYY-MM-DD · PC` entry and
  update the open lists. Before every commit this must print nothing:
  `git diff --cached --name-only | grep -iE "cert|p12|password|provision|\.env$"`.
  Never force-push.
- **Machine notes** (SDK paths, emulator names) go in the PC's own git-ignored `CLAUDE.local.md`.

## 5. Done for the first Windows version
Collection works with the real Pokédex and downloaded sprites, a backup exported from the iPhone
imports with every record, tests pass, the zip is on the version's release, and `WORKLOG.md` says what
came next.

## 6. First prompt to paste on the PC
```
We're starting the Windows version of PokeTracker in this repo. Read docs/windows-start.md and
everything it lists under "Read first", then give me the stack options with your recommendation.
Don't create any project before I choose.
```
