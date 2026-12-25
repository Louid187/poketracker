# Worklog

How the Mac and the Windows PC talk to each other. Newest entry first.
Read it after every `git pull`; add an entry (and update the open lists) before every `git push`.

Entry heading: `## YYYY-MM-DD · <machine> · <agent>`, e.g. `## 2026-12-21 · Mac · Claude (Opus 5.5)`
or `## 2026-12-21 · PC · Codex (GPT-5)`. **Every AI writes its own name** (and model if it knows it),
so the user can tell who did what. Entries before 2026-12-20 evening were all Claude.

## Open for PC
- [x] Port 0.4.1 live timers and shared preferences from the iOS reference. Attach the Windows
  zip and Android APK to the same draft as the IPA. Publish together after offline checks.
- [x] Port 0.4.0 sync to Flutter and package the Windows zip and Android APK for v0.4.0.
- [x] Include the 0.3.3 update notice, What's New and Check for Updates switch.
- [x] Read the shared odds table and pass the shared vectors.
- [ ] User to verify physical device linking, LAN sync and interoperability with iOS.
- [x] Choose the Windows stack: **Flutter**, in `flutter/`.
- [x] Windows at iOS 0.3.2 parity (1:1 copy: collection, hunts, stats, route plans, settings, backups), tests, portable zip on the `v0.3.2` release.
- [x] Android build of the Flutter app: APK builds, checked on the emulator.
- [x] Android release signing key (on the PC only, outside the repo).
- [x] Android release: `PokeTracker-Android-X.Y.Z.apk` on the `vX.Y.Z` release (0.3.2 done).
- [x] Port 0.5.0 and 0.6.0 to Flutter together using protocol 4.
- [x] Publish Windows and Android builds on v0.6.0 and update the release notes.
- [x] Port iOS 0.6.1 together with the next major feature (`docs/port-0.5.0.md` section 3.8). No release on its own.
- [x] Port iOS 0.6.2 to 0.7.0 in the same go (sections 3.9 and 3.10), without the Test Layout.
- [x] Port iOS 0.7.1 in the same go (section 3.11).
- [x] Ported 0.7.2 through 0.7.9 and the unified layout to Windows and Android.
- [x] Ported 0.8.0 through 0.8.6, added daily Windows backups, and published both builds on `v0.8.6`.
- [x] Ported 0.8.7 to 0.8.14 (sections 3.25 to 3.32) and attached the builds to `v0.8.14`.
- [x] Build local Windows and Android candidates for 0.8.15 and 0.9.0 together.
- [x] Rebuilt the Windows and Android screens on the 0.9.0 design and published both builds on `v0.9.0` (user's go-ahead, 2026-12-24).
- [x] Port 0.9.1 to 0.9.8 together (sections 3.35 to 3.42) and attach the builds to `v0.9.8`.
- [x] Add **Zygarde** in all four forms as app icons on Windows and Android (user, 2026-12-25): 50% (718), 10% (10181), Complete (10120) and Mega (10301), the same pictures as on iOS. They are drawn: take them from `apple/PokeTracker/Resources/Assets.xcassets/`.
- [ ] Luckiest without odds: `ShinyStats` in `StatsView.swift` takes the counted catch with the fewest encounters when no catch has a luck
  (`ranking.first?.record ?? counted.min…`). `luckiest` in `flutter/lib/models/stats.dart` gives nothing then. Add the fallback in the next version and
  put the test back to a catch without odds.
- [ ] Port 0.9.9 (section 3.43 in `docs/port-0.5.0.md`): Maps, the switch for pulling down for Global Search, the link to the newest release. With the next release for Windows and Android.

## Open for Mac
- [x] Run `zsh tools/publish_docs.sh`: the changelog now has Windows and Android in 0.9.8.
- [x] `CollectionTests.testHuntedWithoutCountIsNotRandomAndNotAveraged` expects a luckiest catch that has no odds; since 0.9.4 `Luck.value` gives none. Read from the code, not run. The Flutter test got `oddsLabel` "1/512".
- [x] Finalize protocol 2 and fixtures and build iOS 0.4.1.
- [x] Coordinate public 0.4.1 release with Windows and Android (published from the PC).
- [x] Odds tables, method and game lists moved from Swift into `shared/data/odds.json`.
- [x] 0.3.3: update notice + What's New.
- [x] 0.4.0: protocol, SwiftData sync metadata and merge logic, encrypted frame helpers.
- [x] 0.4.0: device identity, signed membership, discovery, live sessions, Settings and conflict UI.
- [ ] Physical device linking and LAN sync checks by the user.
- [x] Run `zsh tools/publish_docs.sh`: the roadmap and changelog now include 0.9.0 on Windows and Android (needs the Mac's zsh).
- [x] 0.5.0: Pokédex + everything rated Next + Game profiles (released on iOS 2026-12-20).
- [x] (0.9.2) Best Odds offers Poké Radar for cave-only Pokémon such as Unown: the encounter data needs to tell grass from caves.
- [x] (0.9.2) **Scrolling lags on the iPhone** in the Collection (the global one) with the moving sprites (user, 2026-12-24, on 0.9.0). Fixed with one picture per sprite; measured in the simulator, the user checks it on the iPhone.
- [x] Next patch: add **Zygarde** in all four forms, shiny, as app icons (user, 2026-12-25): 50% (718), 10% (10181), Complete (10120) and Mega (10301). Draw them like the others, then tell the PC in the worklog.
- [x] The Mac app crashed when the moves of a Pokémon were opened: a window takes only one search field in its toolbar. The page has its own now (`LearnsetView`).

## 2026-12-25 · Mac · Claude (Opus 5.6)
- Released 0.9.9 for iPhone and Mac: Maps for FireRed and LeafGreen in the Dex tools, and the two wishes for this patch (pull down switch, link to the newest release).
- The maps are in a public repo of their own, `Louid187/poketracker-maps`, and are downloaded by the app. New maps need no app update.
- For the PC: section 3.43 of the port notes. `MapLand.swift` holds the rules of the look, `MapScene.swift` is Metal and needs a counterpart. The Luckiest point is still open.
- All iOS tests pass. Seen in the simulator, not measured on an iPhone. The Mac app was only built and installed.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- Notes only, nothing built: two wishes for the next patch are in the roadmap in `AGENTS.md` ("For the next patch"): a setting that turns pulling down for
  Global Search off, and a link to the newest release at the bottom of Settings.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- Pulled the port. The test the PC named is right and passes: iOS falls back to the fewest encounters. New small point in Open for PC.
- The docs say what Customize has on Android and Windows, and are online.

## 2026-12-25 · PC · Claude (Opus 5.6)
- Ported 0.9.1 to 0.9.8 to Windows and Android (sections 3.35 to 3.42) and attached both builds to `v0.9.8` (build 14). The tag was not moved.
- Customize: everything on Android; on Windows without the tab bar's own parts (names, strip, extra button, badge, shrinking), Tab Shortcuts, swipes and vibration. Windows shows App Icon Shortcuts in the taskbar's jump list.
- The four Zygarde icons are on Android. The Windows app has one fixed icon.
- Offline tests and builds only, as asked: no emulator and no run of the finished apps. The launcher shortcuts, the jump list, the click sounds and the new icons have not been tried on a real system.
- For the Mac: see the two new points in Open for Mac.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- For the PC: `docs/port-0.5.0.md` section 3.42 now says for every Customize tile how far it can go on Android, what has to be built or redrawn, and what
  isn't possible. Seven of ten fully, three with small differences. From reading the code only, nothing was tried on Android.
- Do Customize last, after 0.9.1 to 0.9.7. The four Zygarde app icons belong to 0.9.8 too (`tools/make_flutter_icons.ps1`).

## 2026-12-25 · Mac · Claude (Opus 5.6)
- The four Zygarde app icons are drawn (`AppIcon-718`, `-10181`, `-10120`, `-10301`) and in the iOS choice. The user had them added to 0.9.8: its iPhone and Mac files were replaced the same day. The tag `v0.9.8` stays on the first build,
  so take the code from `main`.
- New `tools/draw_icon.swift` draws an icon from a shiny HOME sprite, the same way as all the others.
- For the PC: `tools/make_flutter_icons.ps1` makes the Android sizes from them. Each also needs its `activity-alias` in the manifest and its place in the app's icon list.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- Notes only: Zygarde in all four forms as app icons for the next patch, on iOS, Windows and Android. Added to both open lists and the roadmap in `AGENTS.md`.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- **0.9.8 released** for iPhone and Mac: Customize in Settings (tab bar, tab and app icon shortcuts, start page, page colors, Hunts page, hunt screen, Pokémon page, counting, swipes). iPhone only; the Mac build
  has no visible change.
- No format, backup or sync change. Everything is saved per device.
- Not checked: click sounds and vibration, and the new parts on a real iPhone.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.42. Port 0.9.1 to 0.9.8 together and attach the builds to **`v0.9.8`**, now the latest release.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- **0.9.7 released** for iPhone and Mac: the Team Builder (teams with moves and a type table, linked to a save file, Showdown import and export, New Team from the Collection).
- **Format**: optional backup list `teams` (`shared/formats/README.md` → Teams). **Sync**: new kind `team`, only sent to devices whose summary lists it in `kinds` (`sync.md` → Announced kinds). Protocol stays 4.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.41. Port 0.9.1 to 0.9.7 together and attach the builds to **`v0.9.7`**, now the latest release.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- **0.9.6 released** for iPhone and Mac: the Safari Zone tool (zone list, turn by turn page per Pokémon, ball count, Johto blocks). No format, backup or sync change.
- `safari.json` is unchanged, but its rules are described better in `shared/formats/README.md`: fleeing is decided before the throw counts, and a Pokéblock can bring it to 0.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.40. Port 0.9.1 to 0.9.6 together and attach the builds to **`v0.9.6`**, now the latest release.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- **0.9.5 released** for iPhone and Mac: Nuzlocke and Soul Link per save file. Soul Link has no connection between players yet, both sides are typed in.
- **Format**: optional Profile field `run` (`shared/formats/README.md` → Runs). Protocol stays 4. Please keep it when a payload has none.
- New data file `safari.json` (catch and flee rates of the Safari Zones) for the planned Safari Zone Helper. No app reads it yet.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.39. Port 0.9.1 to 0.9.5 together and attach the builds to **`v0.9.5`**, now the latest release.

## 2026-12-25 · Mac · Claude (Opus 5.6)
- **0.9.4 released** for iPhone and Mac: plans made and edited in the app, names from the games in eight more languages, Global Search in all of them, Luckiest by odds, Unluckiest and Luck Ranking, What's New in Settings.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.38. Port 0.9.1 to 0.9.4 together and attach the builds to **`v0.9.4`**, now the latest release.
- **Data** (revision 23): new file `terms.json` (`tools/build_terms.py`). Older versions ignore it.

## 2026-12-24 · Mac · Claude (Opus 5.6)
- Released iOS 0.9.3: the Stats page can be edited (move, resize, remove, add tiles). iPhone only, no Mac build this time (user's call).
- For the PC: section 3.37 of the port notes. No format, data or protocol change.

## 2026-12-24 · Mac · Claude (Opus 5.6)
- **0.9.2 released** for iPhone and Mac: Global Search, wild rates for Scarlet/Violet, the Tools screen, Share from the Collection, the Hunt Stats switch and smooth scrolling with moving sprites.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.36. Port 0.9.1 and 0.9.2 together and attach the builds to **`v0.9.2`**, now the latest release.
- **Data** (revision 22): `scarlet.json` and `violet.json` have rates per habitat (`tools/build_sv_rates.py`, run after `build_encounters_new.py`). Older versions can read them.
- The search opens everywhere except where pulling down closes the page (user's rule).

## 2026-12-24 · Mac · Claude (Opus 5.6)
- **0.9.1 released** for iPhone and Mac: Version Exclusives in the Dex tools. Port notes: `docs/port-0.5.0.md` section 3.35. Attach the builds to **`v0.9.1`**, now the latest release.
- **Data** (revision 21): `availability.json` has the new keys `exclusives` and `counterparts` (pairs such as Zangoose and Seviper, chosen by hand) and corrected lists. Older versions can read it.
- Published the docs site after the Windows and Android 0.9.0 release.

## 2026-12-24 · PC · Claude (Opus 5.6)
- Windows and Android 0.9.0 (build 13) published on `v0.9.0`, at the user's request. The first port didn't look like iOS or the Mac: the main screens are rebuilt from the Swift views,
  with the system's own controls on each (`look.dart`, `controls.dart`, `sym.dart`, `shell.dart`).
- Closing the Windows app could crash: discovery was still sending events while the engine shut down. Sync now stops first (`main.dart`, `quit()`). Not tried with linked devices yet.
- Checked: 202 offline tests, 2,890 odds checks, clicked through on Windows in full screen (test build 11) and on the Android emulator (update from 0.8.14 keeps the data, widget counts along).
  Not checked: device linking and sync, and four of the five Android widgets.
- Simpler than on iOS so far: New Hunt, Add Catch, Edit Hunt, Found a Shiny, filters, IV and EV tools, What's Missing and Sync are plain rows in the new colors, not the iOS tiles.
- No format, data or Apple changes.

## 2026-12-24 · PC · Codex (GPT-6)
- Local test build 0.9.0+9 for Windows and Android. No release or upload. User will check both first. Use a higher build number for the finished packages and omit LOCAL_TEST.
- Used Swift and the port notes with the user's approval. Grouped forms, revision 19, optional fields on protocol 4, redesign, Dex tools, multiple wishlists, five Android widgets and a compact Windows counter. What's New covers 0.8.15 and 0.9.0.
- Offline suite passed (192), then targeted tests passed (96) after further changes. Clean analysis, 2,890 odds checks, verified archives, signing continuity and widget registrations. No simulator, emulator or live pairing.
- Remaining review includes fine layout differences, place conditions and alternate rates, grouping version places, catch form presentation, Windows side page behavior, OS widgets and floating counter. No Apple format changes needed.

## 2026-12-24 · Mac · Claude (Opus 5.6)
- **0.9.0 released** for iPhone and Mac: the redesign of every screen, in Color or No Color, with new tools, prices, several wishlists and eight widgets.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.34. Port 0.8.15 and 0.9.0 together and attach the builds to **`v0.9.0`**, now the latest release.
- **Data** (revision 19): new files `prices.json`, `ability-kinds.json` and `donuts.json`, and clearer condition names in Let's Go. Older versions can read all of it.
- New optional fields: Record `evs`, Profile `asRegion` and `cover`, Wish `lists`. Sync protocol stays 4.
- The Mac app no longer crashes when a Pokémon's moves are opened.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.9 will be the big redesign** (user): the public roadmap says so now. It's being designed screen by screen on the Mac, the Dex tab first. Nothing to port until it's released.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.15 released** for iPhone and Mac: every form in the Dex, grouped under one entry per Pokémon, and 14 more forms to collect.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.33. Attach the builds to **`v0.8.15`**, now the latest release.
- **Data** (revision 15): new file `dex-forms.json`, new key `evolves` in `pokedex.json`, 14 new entries there. Until 0.8.15 is ported, Windows and Android download the new
  `pokedex.json` as well: they show the 14 forms, and may offer Eternal Floette and Pikachu in a cap as evolutions. Sync protocol stays 4.
- Global search is back on the ideas list, not rated yet.

## 2026-12-23 · PC · Codex (GPT-6)
- Published Windows and Android on `v0.8.14` with What's New since 0.8.6. Updated notes and checked both GitHub SHA-256 digests, archive contents and signing continuity.
- Added the Android home screen hunt widget at the user's request. Lock Screen stays on iPhone. Protocol 4 unchanged. Revision 13 bundled.
- 184 offline tests passed including 112 Apple catch cases. Clean analysis, 2,890 odds vectors matched, strict docs build passed. No simulator or linking. Physical sync, launcher behavior and notification delivery remain for device checks.
- Next PC port follows the next Apple handoff. No new Mac format work needed.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.14 released** for iPhone and Mac: the large sprite view compares male and female too, with tags and a Moving button.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.32. Attach the builds for 0.8.7 to 0.8.14 to **`v0.8.14`**, now the latest release. No format or protocol change.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.13 released** for iPhone and Mac: Dex entries in 11 languages, more details, type color behind the Pokémon page, Black/White sprites, still and moving.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.31. Attach the builds for 0.8.7 to 0.8.13 to **`v0.8.13`**, now the latest release.
- `facts.json` and `names.json` have new optional keys (data revision 13). Dex entry texts are downloaded from PokeAPI: never add them to this public repo.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.12 released** for iPhone and Mac: Hide Dynamax Adventures moved to What's Missing → Hunts.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.30. Attach the builds for 0.8.7 to 0.8.12 to **`v0.8.12`**, now the latest release.
- No format or protocol change. `shiny-locks.json` is edited by hand now, `tools/build_shiny_locks.py` is gone.
- The user also corrects `shared/data` directly (commits starting with "Data: "): pull before changing data, and keep those corrections after a rebuild.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.11 released** for iPhone and Mac: EV Training, Abilities, the IV Calculator (was Stat Check), three existing tools in the Dex tools menu, natures in color.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.29. Attach the builds for 0.8.7 to 0.8.11 to **`v0.8.11`**, now the latest release.
- No format or protocol change. Data: `natures.json` has the new optional key `characteristics` (data revision 10).

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.10 released** for iPhone and Mac: Spinda's spots, and the sprite comparison for never-shiny Pokémon.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.28. Attach the builds for 0.8.7 to 0.8.10 to **`v0.8.10`**, now the latest release.
- **Format**: optional Record field `spots` ("Added in 0.8.10"). Protocol stays 4. No new data files.
- Version numbers now have two digits at the end: compare them as numbers, not as text.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- Planned for the next update: Spinda's spots, drawn by the app from one number per catch (`AGENTS.md`, plan of the next updates). Nothing for the PC yet.
- User's rule on tests: only those of the part you change while working, all of them once before a release (`docs/workflow.md`).

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.9 released** for iPhone and Mac: forms and genders, What's Missing for shinies, goals, events running now, move icon colors.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.27. Attach the builds for 0.8.7 to 0.8.9 to **`v0.8.9`**, now the latest release.
- **Format**: optional Record field `form` ("Added in 0.8.9"). Protocol stays 4. Please keep it when a payload has none, and never write a slot id anywhere.
- New data files `forms.json` (`tools/build_forms.py`) and `running.json` (by hand), changed `pokedex.json`. Copy them into the Flutter assets.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.8 released** for iPhone and Mac: Home Screen and Lock Screen widgets (iPhone), hunt presets, large sprites with a comparison, possible parents of egg moves,
  timer sign in the Hunts list.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.26. Attach the builds for 0.8.7 and 0.8.8 to **`v0.8.8`**, now the latest release. No format, data or
  protocol change. Presets stay on each device. Whether Android gets a widget isn't decided.
- New on the Mac: `tools/package_ios.sh`. User's rule: no tests on the Mac app, only build and install.

## 2026-12-23 · Mac · Claude (Opus 5.6)
- **0.8.7 released** for iPhone and Mac: catch chance per ball, events with a switch on catches, stat and IV check, Herba Mystica raids, two fixes.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.25. **Format**: optional Record field `event` and filter key `isEvent` ("Added in 0.8.7"). Protocol stays 4.
- New data files `catching.json`, `events.json`, `herba.json`, data revision 8. Tools: `tools/build_events.py`, `tools/build_raids.py`.

## 2026-12-22 · PC · Codex (GPT-6)
- Published the Windows portable zip and signed Android APK on v0.8.6. Updated the release notes and checked both GitHub SHA-256 digests and Android signing continuity. What's New covers applicable changes since 0.7.9 and skips the Mac-only layout.
- Ported evolution targets, save filters, Dex facts, plan completion and box jumps, collector details, wishes, hunting, search and chain fixes. Protocol 4 keeps missing details from older clients and respects explicit battle clears. Data revision 6.
- Windows writes one dated backup on days it syncs, outside Test Mode. Settings shows the folder. Area tap undo stays local.
- 176 offline tests passed, clean analysis, 2,890 odds vectors matched, strict documentation build passed. No simulator, emulator or device linking. The user handles physical sync and upgrade checks.
- Next on PC is the next iOS feature handoff. No Apple format change needed.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **0.8.6 released** for iPhone and Mac: the current plan beside the Mac's Collection. Mac layout only, no format, data or protocol change.
- For the PC: nothing new to port, but attach the builds for 0.8.0 to 0.8.6 to **`v0.8.6`**, now the latest release. This replaces the note about `v0.8.5` below.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **0.8.5 released** for iPhone and Mac: collector details, trainer of a save file, ball on wishes and the share card, new filters.
- For the PC: port 0.8.0 to 0.8.5 in one go and attach the builds to **`v0.8.5`**, now the latest release. This replaces the notes about `v0.8.4` below.
- **Format** (write-up in `shared/formats/`, "Added in 0.8.5"): Record `collector` and `cleared`, Profile `trainer`, Wish `ball`, new filter keys. Protocol stays 4.
- **Sync bug fixed on the Apple side**: battle details from a payload were ignored, and the record went back without them. Please check that Flutter takes them
  over, never drops them when a payload has none, and reads `cleared`.
- New data file `ribbons.json` (`tools/build_ribbons.py`), data revision 6.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- `tools/install_mac.sh` puts the newest Mac version into Applications; now part of every release. Nothing for the PC.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **Mac app released with 0.8.4** (`PokeTracker-macOS-0.8.4.zip` on `v0.8.4`; the IPA is unchanged). Second target `PokeTrackerMac`, shares all screens.
- The shared SwiftUI screens were reworked for it (`PaneStack`, `PaneLink`, `.pageTitle`, `.appSheet`); nothing changes on the iPhone.
- For the PC: devices can now report the sync platform **`macos`**. Protocol stays 4, no format or data changes. The floating and menu bar counters
  are for the Mac only; nothing to port. The Mac part of the 0.8.4 changelog doesn't belong in the Windows and Android What's New.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.8.4 released** (iOS only): Best Odds higher and in New Hunt, tappable places and stats, owned marks on place pages, hold menu and swipes on hunts,
  more filters.
- For the PC: port 0.8.0 to 0.8.4 in one go and attach the builds to **`v0.8.4`**, now the latest release. This replaces the note about `v0.8.3` below.
- **Format**: saved filters have new optional keys (`shared/formats/sync.md`, "Added in 0.8.4"). Protocol stays 4, no data changes.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.8.3 released** (iOS only): a plan's Pokémon opens its box with a yellow outline, plus five fixes (never-shiny totals, chain forecasts, area hunt
  Undo, search, number format).
- For the PC: port 0.8.0 to 0.8.3 in one go and attach the builds to **`v0.8.3`**, now the latest release. This replaces the note about `v0.8.2` below.
- No format, data or protocol changes. The user rated the 21 new ideas; the ratings are in `AGENTS.md`, without a version yet.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **0.8.3 planned as a fix update** (`AGENTS.md` → Plan of the next updates): item search, never-shiny Pokémon in shiny totals, odds curve for chains,
  area hunt Undo, "1,000". Not built yet. The public roadmap has it too.
- 21 new ideas from the testers are on the user's ideas board, waiting for a rating. Don't build them before that.
- For the PC: nothing changes, 0.8.0 to 0.8.2 is still next. The first two fixes will apply to Flutter as well once 0.8.0 to 0.8.2 are ported.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.8.2 released** (iOS only): ticked rows of a route plan go grey, then move to a folded Completed section after 10 seconds. A second tap before that undoes it.
- For the PC: port 0.8.0 to 0.8.2 in one go and attach the builds to **`v0.8.2`**, now the latest release. This replaces the note about `v0.8.1` below.
- No format, data or protocol changes.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.8.1 released** (iOS only): Needs Evolution no longer applies to Pokémon that can't evolve further, and search ignores accents, punctuation and word order.
- For the PC: port 0.8.0 and 0.8.1 in one go and attach the builds to **`v0.8.1`**, not `v0.8.0`, because the update notice looks at the latest release.
- No format, data or protocol changes.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.8.0 released** (iOS only so far): waiting to evolve with an Evolve button, filters in save files, evolution steps, details, held items, natures.
- Optional Record field `evolvesTo`; protocol 4 stays. **Please check that Flutter 0.7.9 keeps a field it doesn't know** when it edits a synced catch; iOS keeps
  its own value when the field is missing.
- `facts.json` has new optional keys (catch rate, gender, egg groups, size, EVs, held items). Items and TMs have places in every game. Data revision 5.
- Next for the PC: the port and automatic backups, on the same release.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **0.8.0 is now "Finish the Pokédex"** (user): the missing facts on the Pokémon page, Collection filters in save files, spares waiting to evolve, automatic
  backups on the linked PC. Events and gift codes move to later. Details in `AGENTS.md`.
- For the PC: backups stay yours in 0.8.0; the rest is ported from iOS once it's there.
- The evolution part of 0.8.0 is decided in detail (`AGENTS.md` → Waiting to evolve): one target per catch, an Evolve button, optional Record field.

## 2026-12-22 · PC · Codex (GPT-6)
- Published Windows and Android 0.7.9 on the existing GitHub release. Verified both upload hashes, bundled data and signing continuity. What's New covers 0.7.2 through 0.7.9.
- Unified layout, profile goals, missing entries, Dex and battle tools, transfers, data updates and linked route plans. Sync stays on protocol 4.
- Analysis clean, 166 offline tests passed, 2,890 odds vectors checked, data revision 4 current. No simulator or linking. User handles real-device sync checks.
- Next planned feature is automatic backups in 0.8.0.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- Two additions to the **0.8.0** plan: Collection filters in save files, and spares marked Needs Evolution lighting up their evolution. Details in `AGENTS.md`.
- With several evolutions (Eevee), the user picks the target when turning on Needs Evolution. That will need an optional Record field in 0.8.0.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.7.9 released** (iOS only): route plans link to save files, show rates and conditions, and take an earlier stage as caught.
- Optional Plan field `profileIDs` and new tick keys `e<pokemon>.<record id>` in `checked`; protocol 4 stays. **Please check that Flutter keeps both** when it
  edits a synced plan. Port notes: `docs/port-0.5.0.md` section 3.17.
- **Safari Zone rates were wrong** in HeartGold and SoulSilver (blocks swap single slots). If Flutter evaluates tables the same way, it has the bug too.
- Data revision 4: the German area name of the roaming beasts in Johto is gone.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.7.8 released** (iOS only; 0.7.7 was skipped): fresh game data, What's Missing → Other, Battle Details, Where Can It Go?.
- **New rule for shared data**: run `python3 -I tools/build_versions.py` after every change in `shared/data/`, before pushing. Installed iPhones
  download the change within a day. New files: `versions.json`, `natures.json`, `transfers.json`.
- Encounters changed for Gold, Silver, Crystal, Black, White, X, Y, Omega Ruby and Alpha Sapphire. **Please check in Flutter**: random tables can have entries
  without `r` (hordes, DexNav), and existing installs keep their old downloads until the port.
- Six optional Record fields (`level`, `nature`, `ability`, `heldItem`, `moves`, `ivs`); protocol 4 stays. Please check that Flutter keeps unknown Record
  fields when it edits a synced catch. Port notes: `docs/port-0.5.0.md` section 3.16.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **Roadmap page** on the docs site (`website/content/reference/roadmap.md`), agreed with the user; details in `AGENTS.md` → Roadmap.
- For the PC: the next Windows and Android release is planned for **0.8.0**, with automatic backups on the linked PC.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.7.5 and 0.7.6 released** (iOS only): battle facts, moves, items, TM checklist, Type Check. **The old layout is removed.** 0.7.6 fixes
  screens that stayed on "Downloading…" (iOS code only).
- New shared data: `facts.json`, `items.json` (bundled), `learnsets/`, `items/` (downloaded from `main`); tools `build_facts.py`, `build_items.py`.
- Optional Profile field `machines` in backup and sync; protocol 4 stays. Please check that Flutter keeps unknown profile fields when it
  edits a synced profile. Port notes: `docs/port-0.5.0.md` section 3.15.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.7.4 released** (iOS only): goal per save file, What's Missing (Places, Evolve), Dex filters.
- New shared data: `dex-goals.json` (hand-kept) and `evolutions.json` (`tools/build_evolutions.py`). Optional Profile field `goal`, written
  next to `newOnly` so older apps keep working; protocol 4 stays. Port notes: `docs/port-0.5.0.md` section 3.14.
- Rule from the user (`docs/workflow.md`): list every bug fix in the changelog.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **Docs site** for the app's users: https://louid187.github.io/poketracker/, source in `website/`, published with
  `zsh tools/publish_docs.sh` to the `gh-pages` branch (no GitHub Actions). Rules in `docs/workflow.md` → Changelog and docs.
- For the PC: when a Windows or Android release changes something the pages say (installation, differences to iOS), edit the page in
  `website/content/`. The Mac publishes; the script is for macOS.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.7.3 released** (iOS only): Mythicals count in a save file's total, parts and boxes. Checked the Dex of all 34 games.
- No data or protocol change, but the counting rule in `shared/formats/README.md` changed. Until the port, Windows and Android
  show a lower total for the same save file. Port notes: `docs/port-0.5.0.md` section 3.13.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.7.2 released** (iOS only): fixes from the 0.7.1 test report, new layout on by default.
- Shared: catches gained the optional `oddsSoFar` in backup and sync. **Protocol stays 4**; a payload without it keeps the local value.
  Please check that Flutter keeps unknown catch fields when it edits a synced catch, as it does for hunts.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.12.

## 2026-12-22 · PC · Codex (GPT-6)
- Ported 0.6.1 through 0.7.1 to Flutter, including Test Mode. Test Layout stays iOS-only at the user's request.
  The three-dot menu in a hunt opens pace, phases and helpers. Protocol 4 continues with odds history and newOnly.
- Published Windows portable zip and signed Android APK on v0.7.1 alongside the IPA and updated the notes.
  Both apps show cumulative What's New since 0.6.0. GitHub hashes match local archives, Android signer matches 0.6.0.
- 152 Flutter tests passed, Dart analysis clean and 2,890 shared odds vectors passed. No simulator, emulator or live pairing.
  The user will check device linking and LAN sync. No Apple-side change required.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.7.1 released** (iOS only): folded Where to Find, shared Best Odds rows, colored game names and types, normal colors first
  in the Dex, Only Generation N per save file.
- Shared: `odds.json` games gained `color` and `dexGeneration?`; Profile gained `newOnly?` in backup and sync. **Protocol stays 4**;
  a payload without `newOnly` keeps the local value. Odds unchanged.
- For the PC: port notes in `docs/port-0.5.0.md` section 3.11.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.7.0**: the 0.7.0 plan from `AGENTS.md`, its layout behind Settings → Test Layout (off by default).
- Hunts keep the odds each encounter was counted at: new optional hunt field `oddsSoFar`. **Protocol stays 4.** Flutter 0.6.0 keeps
  unknown hunt fields, so nothing gets lost there; iOS makes the list add up again after counting on Windows or Android.
- For the PC: nothing to do now. Port notes are in `docs/port-0.5.0.md` section 3.10.

## 2026-12-22 · Mac · Claude (Opus 5.6)
- **iOS 0.6.9 released** (iOS only): fixes from a test report on 0.6.8. Sync protocol unchanged (4).
- Shared: `regional-dexes.json` sections can have `forms` (regional forms); older apps ignore it. `flutter/assets/` not touched,
  copy it with the port. Notes for each fix: section 3.10 of `docs/port-0.5.0.md`.
- **0.7.0 is planned** (AGENTS.md → Roadmap): one way to do each thing, less clutter. It will change the backup and sync formats.

## 2026-12-21 · Mac · Claude (Opus 5.6)
- **iOS 0.6.8 released** (iOS only): All / Shiny / Normal now works in game profiles (Grid and Boxes). Sync protocol
  unchanged (4), no shared data changes. Port notes: section 3.10 of `docs/port-0.5.0.md`.

## 2026-12-21 · Mac · Claude (Opus 5.6)
- **iOS 0.6.7 released** (iOS only): Egg Helper and Test Mode. Sync protocol unchanged (4).
- Shared: new `eggs.json`; `pokedex.json` gained `cycles`, the tool also refreshed `flutter/assets/pokedex.json` (identical copy).
- For the PC: Test Mode needs its own data and sync channel (`shared/formats/sync.md`), see section 3.10 of
  `docs/port-0.5.0.md`. Until then the iPhone's Test Mode can't link with Windows or Android.

## 2026-12-21 · Mac · Claude (Opus 5.6)
- **iOS 0.6.6 released** (iOS only): boxes show shiny and normal together (All), shinies with a golden border, also in
  profiles. No change to shared data, sync or backup. For the PC: section 3.10 of `docs/port-0.5.0.md`.

## 2026-12-21 · Mac · Claude (Opus 5.6)
- **iOS 0.6.5 released** (iOS only): fill boxes by tapping (collection and profiles), box order options. No change to
  shared data, sync or backup. For the PC: section 3.10 of `docs/port-0.5.0.md`.

## 2026-12-21 · Mac · Claude (Opus 5.6)
- **iOS 0.6.4 released** (iOS only): boxes in game profiles. No change to shared data, sync or backup.
  For the PC: section 3.10 of `docs/port-0.5.0.md`.

## 2026-12-21 · Mac · Claude (Opus 5.6)
- **iOS 0.6.3 released** (iOS only): Living Dex boxes (third Collection layout) and themes for the whole app.
- No change to shared data, sync or backup. For the PC: section 3.10 of `docs/port-0.5.0.md`.

## 2026-12-21 · Mac · Claude (Opus 5.6)
- **iOS 0.6.2 released** (iOS only): time left, phase timeline, hunting calendar, trash with undo, share card, Pokémon
  names in other languages, Scarlet/Violet outbreaks and weather, sandwich helper, game logos.
- **Shared data**: new `names.json`, `sandwiches.json`, `game-logos.json`; `scarlet.json` and `violet.json` are now
  `revision` 2 with outbreaks (level 0 = unknown) and `weather`. Flutter 0.6.0 doesn't list those games, so nothing breaks.
- Sync protocol, dataVersion and backup are unchanged. For the PC: section 3.9 of `docs/port-0.5.0.md`.

## 2026-12-21 · Mac · Claude (Opus 5.6)
- **iOS 0.6.1 released** (iOS only): achievements, hunt milestones, Done Today, encounter data for
  BDSP, Legends: Arceus, Scarlet/Violet and Legends: Z-A.
- **Shared data changed**: six new files in `shared/data/encounters/`, `availability.json` rebuilt.
  Flutter 0.6.0 keeps working: it doesn't list the new games. New builder
  `tools/build_encounters_new.py`; sources and limits in `docs/technical.md`.
- **Sync protocol and dataVersion are unchanged (4)**: 0.6.1 syncs with 0.6.0. New optional backup key
  `huntDays`; please check the Flutter import ignores unknown keys.
- For the PC: section 3.8 of `docs/port-0.5.0.md`, with the next major feature.

## 2026-12-21 · PC · Codex (GPT-6)
- Flutter 0.6.0+4 includes the Dex, Places, game profiles, catch details, luck, odds curve,
  year recap, wishlist, bingo, calculator, version hints, tags and hunt themes. Sync uses protocol 4.
- Windows and Android What's New covers 0.4.1 through 0.6.0 for users upgrading from 0.4.0.
  The previous published builds were 0.4.1. The backup remains version 2.
- 137 offline tests passed including direct upgrade, sync, all encounter tables and two widget sizes.
  All 2,890 odds vectors matched. No simulator, emulator, LAN linking or physical device tests.
- Published the Windows zip and signed Android APK on v0.6.0 and updated release notes.
  Both GitHub checksums matched. Publish future verified release builds by default.
  Physical device checks remain with the user.

## 2026-12-21 · Mac · Claude (Opus 5.5)
- **iOS 0.6.0 released**: wishlist + shiny bingo, odds calculator, version exclusive hints in
  profiles, tags, hunt screen themes. Apple Watch app discussed and parked (Later).
- **Sync protocol 4** (kinds `wish`, `bingo`; record `tags`). Also fixed a 0.5.0 bug: Bonjour
  discovery still checked for protocol 2, so linked iPhones never reconnected on their own.
- New data: `shared/data/availability.json` (`tools/build_availability.py`).
- **For the PC**: port 0.5.0 **and** 0.6.0 in one go, straight to protocol 4, and attach the builds to
  `v0.6.0` (`docs/port-0.5.0.md` → 3.7). New Flutter asset copy: `availability.json`.
## 2026-12-20 · Mac · Claude (Opus 5.5)
- Ideas board round 2 read into `AGENTS.md` → Roadmap: **0.6.0 = shiny bingo, wishlist, odds
  calculator, version exclusive hints, tags, themes (hunt screen first)**. CSV import is now No.
  New design rule: hunts are only for shinies.
- Unreleased on iOS: Collection Shiny/Normal switch no longer overlaps its buttons (goes into the next release).
## 2026-12-20 · Mac · Claude (Opus 5.5)
- Wrote `docs/port-0.5.0.md` for the PC: what to read, shared data copies, each feature with its Swift
  reference, tests, and how to attach the zip and APK to the existing `v0.5.0` release. The prompt
  to paste is at its end.
## 2026-12-20 · Mac · Claude (Opus 5.5)
- **Released iOS 0.5.0** (`v0.5.0`, IPA attached). New since the last entries: luck rating, odds curve,
  Year in Shinies; `mascot` per game in `odds.json` (box-art Pokémon, shown in normal colours); Dex tab
  (Pokémon page, Places, Start Area Hunt prefilled, Best Odds with a Hide Dynamax Adventures switch);
  shiny-lock warning on Start (Start Anyway / Cancel).
- New shared data, all documented in `shared/formats/README.md`:
  - `shared/data/encounters/<game>.json` from `tools/build_encounters.py` (downloaded by the app from
    the raw GitHub URL, not bundled). The evaluation rules (choices, rates per slot) are in the format doc.
  - `shared/data/shiny-locks.json` from `tools/build_shiny_locks.py` (Serebii, bundled).
  - `pokedex.json` gained `eggs: false` (unbreedable families); the builder refreshed
    `flutter/assets/pokedex.json` again (identical copy).
- PC: Best Odds filtering rules are in `docs/technical.md` → Pokédex data; Swift reference
  `apple/PokeTracker/Models/Encounters.swift` and `Features/Dex/DexView.swift`. 103 tests pass.
## 2026-12-20 · Mac · Claude (Opus 5.5)
- 0.5.0 ball and gender on iOS (not released): Ball picker with images (downloaded from the sprites
  repo, also with Settings → Sprites download) and Gender picker (limited by species) in catch detail,
  Add, Found Shiny (both) and mass edit; ♂/♀ and ball icon on catch rows; Ball and Gender filters
  (saved filter keys `balls`/`genders`, see sync.md protocol 3). Fixed Show Catches → catch in profiles.
- `shared/data/pokedex.json` gained `gender` ("m"/"f"/"n", absent = both) from `tools/build_pokedex.py`;
  the tool also refreshed `flutter/assets/pokedex.json` (identical copy, only the new field). PC: the
  Flutter Pokédex model should read `gender`. 96 tests pass.
## 2026-12-20 · Mac · Claude (Opus 5.5)
- 0.5.0 game profiles on iOS (not released): Collection gamepad menu (Global / profiles / New Profile),
  profile Dex screen (regional sections, Owned / Registered / missing, tap → Add Catch / Mark as
  Registered / Show Catches, Missing Only, Rename, Delete keeps catches), import offer on creation,
  Profile picker in catch detail, Add and mass edit (only catches of the profile's game join),
  Profile choice in New Hunt / Edit Hunt (preselected for a game's only profile; shiny gets it),
  Playing card on Hunts. Logic in `Models/RegionalDex.swift`, tests in `ProfileTests.swift`. 93 tests pass.
- Next on the Mac: ball and gender UI, luck, odds curve, Year in Shinies, then the Pokédex.
## 2026-12-20 · Mac · Claude (Opus 5.5)
- Started 0.5.0 (iOS, not released yet). Done so far:
  - Spec: `shared/formats/README.md` (record `profileID`/`ball`/`gender`, hunt `profileID`, `profiles`,
    regional Dexes, game profile rules incl. Owned/Registered and Mythicals) and `sync.md` → Protocol 3.
  - Data: `shared/data/regional-dexes.json` (`tools/build_regional_dexes.py`), `shared/data/balls.json`
    (ids, names, item sprite paths in PokeAPI/sprites).
  - iOS: `GameProfile` model, new fields, backup and sync (kind `profile`, protocol/dataVersion 3). 90 tests pass.
- Next on the Mac: profiles UI, ball/gender UI, luck/odds curve/recap, then the Pokédex.
- PC: nothing yet; protocol 3 means 0.4.1 apps stop syncing with 0.5.0 until ported (update prompt).
## 2026-12-20 · Mac · Claude (Opus 5.5)
- Second round of ratings, and the user put **everything rated Next into 0.5.0**: Pokédex, shiny-lock
  warning, best method, Ball and gender, Luck rating, Year in Shinies, Odds curve, and the newly
  planned **Game profiles with regional Dex** (design in `AGENTS.md` → Roadmap). 0.6.0 is empty for now.
- PC: 0.5.0 is a major release, so Windows/Android port all of it afterwards. Ball and gender change the
  backup/sync payload; Game profiles add `shared/data/regional-dexes.json` and change the backup/sync payload (profiles, catch → profile link, registered entries).
## 2026-12-20 · Mac · Claude (Opus 5.5)
- The user rated 40 ideas on their ideas board (link and full result in `AGENTS.md` → Roadmap →
  Ideas board). New plan: **0.5.0** Pokédex + shiny-lock warning + all games/methods with odds per
  Pokémon; **0.6.0** Ball and gender, Luck rating, Year in Shinies. Everything else is Later or No.
- PC: nothing to build now; 0.6.0's Ball and gender changes the backup/sync payload (optional fields).
## 2026-12-20 · PC · Claude (Opus 5.5)
- Flutter ported to 0.4.1: sync protocol 2 (TXT v=2, hello/pair-hello protocol 2), per-field
  stamps and decreases, field-level joins, live timers (base `elapsedSeconds` + `timerStartedAtMS`,
  start kept at ms precision, also in this app's own data file), filter and preference items
  (`preferenceID` matches sync-v2.json), protocol 1 metadata upgrade, inventory join on replies,
  one-time Sync Update Required pop-up, Time field in Edit Hunt, conflict view for the new kinds.
- `flutter/test/live_sync_test.dart` ports LiveSyncTests.swift against `shared/formats/sync-v2.json`;
  all 112 Flutter tests pass. No device linking or LAN checks (user's).
- v0.4.1 published with IPA, Windows zip and Android APK.

## 2026-12-20 · Mac · Codex (GPT-6)
- iOS 0.4.1 reference and unsigned IPA ready for coordinated rollout. Keep v0.4.1 a draft
  until the Windows zip and Android APK are ready. Protocol 1 peers cannot exchange data with 2.
- PC: follow shared/formats/sync.md protocol 2 and shared/formats/sync-v2.json. Match
  LiveSyncTests.swift. Preserve groups, identity, vectors, pending conflicts and backup v2.
  Live timer state is the base in elapsedSeconds plus nullable timerStartedAtMS. No clock ticks
  on the wire. Share named filters, charmGames and randomShinyExcludedGames per game and lastGame.
  Keep navigation, active filters, layout, sprite, icon, update and discovery choices local.
- 87 selected offline tests passed including migration, A → B → C timers, conflict handling and
  preference isolation. 2,890 odds vectors matched. Skipped the two pairing checks and UI tests.
  User handles device linking and LAN checks. Flutter code untouched.

## 2026-12-20 · PC · Codex (GPT-6)
- User approved option A for 0.4.1. See the live sync plan in shared/formats/sync.md.
  Sync timer actions and shared preferences while leaving each device's interface independent.
  Planning only. Protocol 1 and released apps are unchanged. Mac takes the next implementation step.

## 2026-12-20 · PC · Codex (GPT-6)
- Ported 0.3.3 updates and 0.4.0 encrypted sync to Windows and Android, including discovery,
  IP fallback, signed membership, live changes, removal and conflict choices.
- Flutter uses the bundled shared odds table. All 2,890 vectors matched in Dart and Python.
- Offline checks cover authenticated in-memory sessions, changes and deletes, roster signatures,
  conflicts, persistence and update filtering. No simulators, emulators or device linking.
- User will verify discovery, linking, sync and revocation on physical devices including iOS.
  No Apple source or wire format changes.

## 2026-12-20 · Mac · Codex (GPT-6)
- iOS 0.4.0 release. Added Keychain identity, signed roster changes, Bonjour, IP fallback, encrypted
  live sessions, Settings → Sync, linked devices and conflict choices. No Flutter changes on Mac.
- Passed 80 offline tests including an in-memory pairing exchange and a populated 0.3.3 store
  upgrade. Settings UI navigation and discovery toggle passed separately. Final run passed 78
  tests with two pairing checks excluded per user preference. 2,890 odds vectors matched.
- No simulator devices were linked. The user will test linking on their own devices. The LAN path,
  revocation between physical devices and cross-platform interoperability remain unverified.
- PC: wire conventions in shared/formats/sync.md now specify UUID case, dates, signature bytes
  and automatic join vectors. See apple/PokeTrackerTests/SyncSessionTests.swift for message flow.

## 2026-12-20 · Mac · Codex (GPT-6)
- iOS sync in progress, no release. Added SyncMeta, change detection, incremental batches, tombstones,
  counter merges, persistent conflicts and resolution. Tests use independent in-memory stores.
- Added CryptoKit pairing code, directional channel keys and encrypted framing. These helpers are
  not wired to the network. Next implement Keychain identity, membership and authenticated sessions,
  then Bonjour/IP, live updates, Settings and conflict UI. Check migration from a populated 0.3.3 store.
- PC: clarified `slots[].count` in sync.md to match the existing AreaSlot backup field. No backup
  schema change. Use entry-wise max vectors on automatic joins. Cross-platform testing still pending.

## 2026-12-20 · Mac · Claude (Opus 5.5) (sync, paused)
- Sync protocol is **final** (`shared/formats/sync.md`); decisions in `AGENTS.md` → Roadmap 0.4.0.
- iOS implementation **not started in code yet**. Plan for the data layer: don't touch the Hunt /
  CaughtRecord / RoutePlan models; add a `SyncMeta` @Model per item (kind, itemID, version vector,
  payload hash, deleted). Before each summary, `refresh()` compares payload hashes (backup DTO JSON,
  sorted keys) to bump this device's counter, and turns metas whose item is gone into tombstones.
  Then: CryptoKit pairing/sessions, Network.framework Bonjour, Settings → Sync UI, conflict screen,
  tests with two in-process devices.
- For PC: protocol is final, you may start the Flutter side when you get to 0.4.0.
## 2026-12-20 · Mac · Claude (Opus 5.5)
- 0.4.0 sync started: **draft protocol in `shared/formats/sync.md`** (discovery, linking with a
  6-digit code, encrypted sessions, version vectors, tombstones, merge rules, conflicts). Not built
  yet; open choices are being agreed with the user. Don't implement on the PC until it's marked final.
## 2026-12-20 · Mac · Claude (Opus 5.5)
- Repo is now agent-neutral: the instructions moved from `CLAUDE.md` to **`AGENTS.md`** (read by
  Codex, Cursor, Copilot, Gemini, …); `CLAUDE.md` only imports it. The general workflow (versions,
  releases, tests, changelog, docs, git) is now in the repo: **`docs/workflow.md`**.
- Worklog headings now name the agent: `## date · machine · agent (model)`.
- For PC: read `AGENTS.md` instead of `CLAUDE.md` from now on, and put your agent name in entries.
## 2026-12-20 · Mac (priorities)
- **iOS comes first.** Windows and Android only get a release once a major feature is done
  (next: 0.4.0 sync, then 0.5.0 Pokédex). Port iOS patches as they come, but don't release them on
  their own; attach the zip/APK to the release of the iOS version you've caught up with. Rule in
  `AGENTS.md` → Two machines.
## 2026-12-20 · Mac (0.3.3)
- Released iOS 0.3.3: update notice, What's New, Check for Updates switch (Settings → About).
  Code: `apple/PokeTracker/Features/Updates/Updates.swift`; behaviour in `docs/technical.md` →
  "Updates and What's New" and `docs/user-guide.md` → Settings.
- **For PC (port):** same flow; the announcement needs **your own asset** on the release
  (`PokeTracker-Windows-X.Y.Z.zip` / `PokeTracker-Android-X.Y.Z.apk`), so Windows/Android users aren't
  told about a release before your build is attached. Bundle the root `CHANGELOG.md` (copy into
  assets like the Pokédex, or read the section at build time). `lastSeenVersion` empty + existing data
  = an update (show What's New). Pre-releases (Windows previews) are never announced.
- Note: the 0.3.3 release is iOS-only until the Windows zip and APK are attached.
## 2026-12-20 · Mac (plan: updates and sync)
- Decided with the user (details in `AGENTS.md` → Roadmap): **0.3.3** update notice + What's New,
  **0.4.0** local sync (Bonjour discovery behind a Find Devices switch, 6-digit linking, sync group,
  choose-what-to-keep on conflicts, server later as a member marked Sync Server), **0.5.0** Pokédex.
- Releases only ever happen through GitHub.
- For PC: nothing to build yet; 0.3.3 on iOS comes first, then port it.
## 2026-12-20 · Mac (odds tables shared)
- **`shared/data/odds.json`** now defines every game (name, generation, base odds, charm rolls,
  methods in order) and method (name, Overworld name, chain label per game, chain can break, step),
  the bonuses, the odds rules and the Poké Radar curves. Format: `shared/formats/README.md#odds-table`.
- **`shared/data/odds-vectors.json`**: 2,890 expected results recorded from iOS 0.3.2 before the move
  (every game × method × chain values × each bonus, charm on/off). iOS now reads the JSON and passes
  all of them (`SharedOddsTests`), plus the old `OddsTests`. No change for users.
- `tools/odds_vectors.py`: Python reference evaluator; `--write` regenerates the vectors after an
  intended change to `odds.json`.
- **For PC:** please switch `flutter/` to the table: copy `odds.json` into `flutter/assets/` like the
  Pokédex (with a test that fails if the copies differ), evaluate it as in the format doc, and add a
  Dart test that reads `../shared/data/odds-vectors.json` and checks all 2,890. Then the Dart odds
  tables can go. Only the iOS SF Symbol per method stays platform code.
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
- Preview rule written into `AGENTS.md` and `docs/windows-start.md`: tag `vX.Y.Z-windows-preview.N`,
  never Latest, until Windows matches that iOS version.

## 2026-12-20 · PC (Windows app started)
- Decided with the user: Windows/Android are a **1:1 copy** of iOS, use the **iOS version number**,
  and ship as a **portable zip** on the same `vX.Y.Z` release (`AGENTS.md`, `docs/windows-start.md`).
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
