# Workflow

Up to date as of 0.8.7. How work on PokeTracker is done, for any coding agent or person.
Project facts, decisions and preferences are in `AGENTS.md`; the platform split is in
`docs/dev-setup.md`. If something here and `AGENTS.md` disagree, `AGENTS.md` wins.

## Working with the user
- Plain, direct English. Give a recommendation, then let the user decide.
- Real design choices: offer 2–4 concrete options with a recommendation **before** building.
- Multi-part work: a short plan first, then build.
- Ask before anything on the user's devices or accounts (installs, sign-ins, real servers, backups).
- Never echo keys or passwords; keys live in git-ignored files (`.env`, next to a `.env.example`).
- Every preference or decision the user states goes into `AGENTS.md` right away, so the next agent
  follows it.

## Session routine
1. `git pull`, read `WORKLOG.md` (open items for your machine, latest entries).
2. Work only in your platform folder (`apple/` on the Mac, `flutter/` on the PC) plus shared files
   when needed (`shared/`, `tools/`, `docs/`, `README.md`, `CHANGELOG.md`, `AGENTS.md`).
3. Before pushing: add a `WORKLOG.md` entry `## YYYY-MM-DD · <machine> · <agent name and model>`
   (what was done, what's next, notes for the other machine) and update the open lists.

## Versions
- `major.minor.patch`, **one version line for all platforms** (the iOS version).
- Bump the **patch** for every build handed over, without asking. **Ask** before a new minor or major.
- iOS: the version lives only in `apple/project.yml` (`MARKETING_VERSION`); Info.plist uses
  `$(MARKETING_VERSION)`. Flutter: `flutter/pubspec.yaml`.
- Every build that leaves the machine has its own number. Rebuild over a number only if that build
  was never handed over.
- Never change the bundle ID / application ID: the OS would treat it as a new app without data.

## One release, not many
Each release means the user reinstalls. Before building, fold in **every** pending request;
requests that arrive mid-task go into the same release when they fit. iOS comes first; Windows and
Android only release with major features (see `AGENTS.md`).

## Checks
- **Unit tests always**, with small inline samples, no network.
  - iOS (from `apple/`): build first, then run with a time limit (plain `xcodebuild test` can hang):
    ```bash
    xcodegen generate
    xcodebuild build-for-testing -project PokeTracker.xcodeproj -scheme PokeTracker -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
    perl -e 'alarm 300; exec @ARGV' xcodebuild test-without-building -project PokeTracker.xcodeproj -scheme PokeTracker -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
    ```
  - Mac app: the same two steps with `-scheme PokeTrackerMac -destination 'platform=macOS'` and a derived data folder that ends in `.noindex`.
    Trying the app on the Mac: only the debug build and only in **Test Mode**, never the user's real data (user's rule, 2026-12-22).
    Not needed for every release (user, 2026-12-22: "dont always test mac, just install"): run the Mac tests, build it and install it.
  - Flutter (from `flutter/`): `flutter test`.
  - Odds: `python3 -I tools/odds_vectors.py` (every app must also pass `shared/data/odds-vectors.json`).
- **Simulator/emulator only when it makes sense** (new screens, layout changes) **and the user hasn't
  said no**: the user often asks for no simulator checks; then tests and a build are enough.
- Report honestly: what you saw working, what only tests cover, what wasn't checked.

## Code rules
- **XcodeGen**: never edit `PokeTracker.xcodeproj` by hand; change `apple/project.yml` and run
  `xcodegen generate` after adding or removing files.
- Build products and caches go **outside iCloud Drive** (e.g. `-derivedDataPath ~/Library/Caches/PokeTracker/…`).
- SwiftUI: screen models `@MainActor @Observable`; navigate with route values; never write state
  during `body`.
- **No grey explanation text in the UI**: no section footers or small captions explaining what a
  control does. Labels speak for themselves; explanations go in `docs/user-guide.md`. Status values
  (counts, progress, "Updated 5 min ago") and empty states are fine.
- Shared data and formats (`shared/`) are the contract between platforms: change them on purpose,
  update the format doc, and note it in `WORKLOG.md`. Odds change only in `shared/data/odds.json`.
- After any change in `shared/data/`: `python3 -I tools/build_versions.py`, before pushing. Installed apps (0.7.8 and later) download
  what changed from `main` within a day, so push only data that is checked and that older apps can read.

## Changelog and docs
- `CHANGELOG.md`, newest first: `## [x.y.z] – YYYY-MM-DD` with `Added` / `Changed` / `Fixed`. Write
  what changed **for the user**, not which files moved. Unreleased work under `## [Unreleased]`.
  The iOS app bundles it for What's New, so keep each section short and readable.
- **Bug fixes** (user's rule, 2026-12-22): list every bug fix under `Fixed`, one line each. When a release is a single feature with
  only minor fixes beside it, write "Fixed small bugs" instead. Never write it when nothing was fixed. The GitHub Release and the
  docs site's changelog page use the same text.
- Docs: `docs/README.md` (index), `docs/user-guide.md` (every screen and setting),
  `docs/technical.md` (architecture, data, testing, release). Every page has an "Up to date as of
  x.y.z" line: bump it on every release. Keep the feature list in `README.md` current.

- **Docs site** (`website/`, MkDocs Material, https://louid187.github.io/poketracker/): how to use the app, for its users. Not a
  Pokémon reference (user's rule, 2026-12-22): no odds tables, recipes or game facts. When a release changes
  something it covers, update the page and run `zsh tools/publish_docs.sh`; run it on every release anyway, since the version and
  changelog are filled in from the project. `reference/roadmap.md` is by hand: move what shipped to Released. It publishes to the `gh-pages` branch, without GitHub Actions.

## Release (iOS, on the Mac)
1. Fold in all pending requests; run the tests.
2. Bump the version in `apple/project.yml`, `xcodegen generate`.
3. `CHANGELOG.md` section, docs' "Up to date" lines, `README.md` features if they changed.
4. Unsigned IPA (the user sideloads; the installer signs it):
   ```bash
   xcodebuild archive -project PokeTracker.xcodeproj -scheme PokeTracker -configuration Release \
     -destination 'generic/platform=iOS' -archivePath ~/Library/Caches/PokeTracker/release/PokeTracker.xcarchive \
     -derivedDataPath ~/Library/Caches/PokeTracker/dd-release CODE_SIGNING_ALLOWED=NO
   ```
   Copy `Products/Applications/PokeTracker.app` into `Payload/`, zip as
   `ipas/<version>/PokeTracker-<version>.ipa` (don't use `-exportArchive`). Move the previous
   `ipas/<version>` folder to `ipas/archive/`. Check bundle ID and version with `/usr/libexec/PlistBuddy`.
   **Mac app** (user's rule, 2026-12-22: its build goes on every release and into the docs): `zsh tools/package_mac.sh` makes
   `ipas/<version>/PokeTracker-macOS-<version>.zip`. **Only the current version may show up in Spotlight**: build only in `.noindex` folders, leave no
   loose `.app` behind, and delete the previous version's Mac zip instead of archiving it (it stays on its GitHub Release).
5. Git: one commit `Release x.y.z: <summary>`, tag `vx.y.z`, push with the tag.
6. GitHub Release `vx.y.z` with the IPA and the Mac zip attached and that version's CHANGELOG section as notes
   (plus a short install line). Releases only ever happen on GitHub.
7. Install the new Mac version on the user's Mac: `zsh tools/install_mac.sh` replaces the one in `/Applications` (user's request, 2026-12-22). It
   never starts the app, and stops if PokeTracker is open: then ask the user to quit it, don't quit it yourself.
8. Don't send the build in chat: give a short summary (path, what changed, what was checked, what
   wasn't, anything the user must do).

Windows/Android releases follow `docs/windows-start.md`.

## Git
- Never force-push or rewrite history. Small commits; pull before starting.
- `.gitignore` keeps out signing files, keys and builds. Before **every** commit this must print nothing:
  `git diff --cached --name-only | grep -iE "cert|p12|password|provision|jks|keystore|\.env$"`
- End commit messages with your tool's attribution line if it has one.
- Not in git: `ipas/`, `plans/` (personal route plans), `CLAUDE.local.md`, signing keys.
