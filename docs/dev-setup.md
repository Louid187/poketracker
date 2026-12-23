# Development setup: two machines

Up to date as of 0.8.12.

## Repo layout

```
apple/          iOS and macOS apps, two targets                Mac only
  project.yml     XcodeGen definition; run xcodegen/xcodebuild from apple/
  PokeTracker/    app sources, shared by both
  PokeTrackerMac/ what only the Mac app has (sidebar, counters)
  PokeTrackerTests/, PokeTrackerMacTests/
shared/         data and file formats every app uses           both machines
  data/           pokedex.json (bundled by the iOS app)
  formats/        backup, plan request and plan file formats
tools/          Python scripts (Pokédex build, plan converter)   both machines
docs/           user guide, technical notes, this page          both machines
flutter/        Windows app (Android later), Flutter/Dart         PC only
server/         sync server, not created yet                    PC
```

Not in git: `ipas/` (builds go on GitHub Releases), `plans/` (personal route plans) and
`CLAUDE.local.md` (machine-specific notes for coding agents; Claude Code loads it automatically, other agents read it because `AGENTS.md` says so).

## Who builds what

| machine | builds | needs |
|---|---|---|
| Mac | iOS, macOS | Xcode, XcodeGen (`brew install xcodegen`), gh |
| Windows PC | Windows, Android, later the sync server (Docker) | Git, gh, Python 3, Flutter SDK, Visual Studio C++ build tools (Android SDK later) |

## Working on either machine
1. `git pull` before starting, then read `WORKLOG.md`.
2. Change only your own platform folder, plus shared files when needed (`shared/`, `tools/`, `docs/`,
   `README.md`, `CHANGELOG.md`, `AGENTS.md`). Commit shared changes on their own.
3. Add an entry to `WORKLOG.md` and update its open lists, then commit and push, so the other
   machine starts from the latest state.
4. Put machine-specific values (simulator ID, SDK paths, build folders) in `CLAUDE.local.md`.

## First setup on the Windows PC
```
git clone https://github.com/Louid187/poketracker.git
cd poketracker
git config core.autocrlf false
```
Then create `CLAUDE.local.md` with that machine's paths. `.gitattributes` keeps line endings LF.

## Releases
Each machine builds its own app and attaches the file to the version's GitHub Release, with that
version's CHANGELOG section as the notes. Builds never go in git.
