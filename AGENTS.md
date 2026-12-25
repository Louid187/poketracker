# PokeTracker: instructions for coding agents

Read this first, whichever AI or person you are. It holds the project facts, the user's decisions and
preferences, and the roadmap. They apply on every platform.

- **How to work** (versions, releases, tests, changelog, docs, git): `docs/workflow.md`. Follow it.
- **What happened last and what's open**: `WORKLOG.md`. Read it after every `git pull`; before every
  push add an entry headed `## YYYY-MM-DD · <machine> · <your agent name and model>`, so the user
  can tell the agents apart.
- **This machine's paths and devices**: `CLAUDE.local.md` (git-ignored) if it exists. Read it too;
  Claude Code loads it automatically, other agents must open it themselves. Never put those values here.

PokeTracker is an app to track Pokémon collections (shiny and normal) and shiny hunts: iOS (SwiftUI,
`apple/`) first, Windows and Android (Flutter, `flutter/`) after it.
Was "ShinyTracker" (`app.louid.shinytracker`) up to 0.0.1; renamed and generalized in 0.1.0.

- **App name:** PokeTracker
- **Bundle ID:** `app.louid.poketracker` (never change: iOS would treat it as a new app with no data)
- **Devices:** iPhone (portrait) and, since 0.8.4, Mac. Machine-specific notes (simulator, build folders) are in
  `CLAUDE.local.md`, which is git-ignored.
- **Git:** https://github.com/Louid187/poketracker, branch `main`. Set up at 0.3.1.
  Repo is **public** (since 0.3.1). `ipas/` is **not** in git: every version gets a GitHub Release
  (tag `vX.Y.Z`) with the IPA attached and **that version's CHANGELOG section as the release notes**
  (always). `plans/` (personal route plans) is git-ignored too. `README.md` (top level) has the feature list: keep it current when features change.

## Two machines, one repo (since 0.3.1)
- **iOS comes first** (user's rule, 2026-12-20). New features are built and released on iOS.
  **Windows and Android only get a release once a major feature is implemented** (e.g. sync, the
  Pokédex): the PC then ports everything up to the current iOS version and attaches its zip/APK to
  that version's release. iOS patch releases (like 0.3.3) stay iOS-only; the PC folds them into the
  next major-feature release instead of releasing them on their own.
- **Mac** builds the Apple apps (`apple/`: iOS and macOS, two targets sharing the SwiftUI code). **Windows PC** builds Windows and Android, and later the sync server (`server/`,
  hosted with Docker). **Windows and Android: Flutter (Dart)**, one codebase in `flutter/`
  (chosen 2026-12-20). **Windows and Android are a 1:1 copy of the iOS app**: same screens, tabs,
  features, names and behaviour; the Swift code in `apple/` is the reference. A Windows build only
  gets an iOS version number once it has everything that iOS version has. The server's stack is not decided yet: pick it when that work starts.
- Each machine only edits its own platform folder. `shared/` (data + file formats), `tools/`,
  `docs/`, `README.md`, `CHANGELOG.md` and this file are shared: `git pull` before starting,
  commit and push when done, small commits.
- Machine-specific values (simulator, paths, SDK locations) go in each machine's git-ignored
  `CLAUDE.local.md`, never here.
- Builds never go in git: each machine attaches its own build to the version's GitHub Release.
  **One version line for all apps** (decided 2026-12-20): the Windows app uses the iOS app's version
  number, and its build goes on the same `vX.Y.Z` Release as the IPA. Windows ships as a **portable
  zip** (`PokeTracker-Windows-X.Y.Z.zip`: unzip, run `poketracker.exe`), not an installer.
  Android ships as `PokeTracker-Android-X.Y.Z.apk` on the same Release, always signed with the one
  release key that lives only on the PC (see `flutter/README.md`; never in git).
  **Windows previews** (decided 2026-12-20): until Windows matches an iOS version, builds go out as a
  separate **pre-release** (never Latest), tag `vX.Y.Z-windows-preview.N` (X.Y.Z = the iOS version it
  works towards, N counts up), title "PokeTracker for Windows – Preview N", asset
  `PokeTracker-Windows-Preview-N.zip`, notes = what works and what's missing. The `vX.Y.Z` release
  stays iOS-only until parity.
- Any new app must read and write the formats in `shared/formats/` exactly (backups must move
  between platforms). **Odds, games and methods live in `shared/data/odds.json`** (since 2026-12-20);
  every app computes odds from it and must pass `shared/data/odds-vectors.json`. Change odds only
  there, then `python3 -I tools/odds_vectors.py --write`, and note it in `WORKLOG.md` for the other side.
- Line endings are LF everywhere (`.gitattributes`).
- **`WORKLOG.md`** is how the machines talk: read it after every `git pull`; before every
  `git push`, add a dated entry (`## YYYY-MM-DD · Mac|PC · <agent name and model>`: what was done,
  what's next, notes for the other machine). **Every AI writes its own name** in the heading.
  Then update the "Open for PC" / "Open for Mac" lists; tick items when done.

## User preferences
- For this 0.9.0 port use the released Swift code and port notes in place of the private screen notes (user approved).
- **All four versions look like one app, each at home on its system** (user, 2026-12-24: "all 4 versions look like they are one app, while Mac looks like a Mac app, iOS like an
  iOS app, android like an android app and windows like a windows app"): same pages, colors and layouts, but the system's own controls, icons, menus and windows.
- Publish verified Windows and Android release builds to the matching GitHub Release as part of the build task by default. Update the notes and verify uploads. Skip publication only when explicitly requested. Skipping simulators does not skip publication.
- Windows and Android 0.8.6 include all applicable changes since 0.7.9 in What's New. Offline tests and builds only.
- Windows and Android 0.7.9 follow the unified iOS layout. The 0.7.1 layout exception ended with that version. What's New covers all skipped releases.
- Windows and Android 0.7.1 include all changes since 0.6.0 in What's New. Include isolated Test Mode and leave Test Layout on iOS. Use offline tests and builds only for this port.
- Windows and Android 0.6.0 must show all changes since 0.4.0 in the bundled What's New. No simulator or emulator checks for this port.
- **Mac app** (user, 2026-12-22): sidebar, list and side page; floating counter and menu bar counter. Its build (`PokeTracker-macOS-X.Y.Z.zip`)
  goes on every release and into the docs. No past versions in Spotlight. Every release also
  installs the newest version in `/Applications` (`tools/install_mac.sh`). **No tests on the Mac app** (2026-12-23), only build and install;
  if it ever has to be run, only the debug build in Test Mode. See `docs/workflow.md`.
- **Device linking tests** (2026-12-20): the user tests linking on their own devices. Do not link
  devices in the simulator. Keep automated sync checks offline.
- Sprites come from https://github.com/PokeAPI/sprites and are **not bundled**: the app downloads
  them (Settings → Sprites). Styles offered: **Pokémon HOME**, **Pixel** and, since 0.8.13, **Black/White** still and moving (user's choice).
  No official artwork for now (user, 2026-12-23).
- **Dex entries** (user, 2026-12-23: "also the Dex entries in all languages"): downloaded from PokeAPI by the app, **never put the texts in this public repo**.
- **PokeTracker is a collector's app too, not only for shiny hunting** (user, 2026-12-23): never leave a Pokémon out because it's shiny locked. Mark it instead.
- Every shiny hunting method must be present with **accurate odds**. ShinyHunt.com is the
  inspiration for the method list; odds checked against Serebii (Bulbapedia blocks automated
  access). Sources and disagreements are listed in `docs/technical.md`.
- **Game names are always shown in their game's color** (2026-12-22), on every screen: `Game.nameText` (iOS), `color` in
  `shared/data/odds.json`. Versions that share a row are written "X · Y", each in its color.
- Collection has Shiny and Normal modes. "Needs Evolution" is a **reminder on a caught Pokémon**
  (it still counts as caught), not a placeholder.
- Both Shiny and Normal modes have a list view with quick add and multi-select mass edit.
- Toggles that switch a value off ("No Date", "No Duration", Random Shiny for encounters) **hide
  the field they replace**. Toggles that add something (Phase → Phase Of) show their extra field only when on.
- **Currently In** locations: games and Pokémon HOME only (no Pokémon Bank).
- **Found By: Hunt / Chance** (0.2.0, replaced Random Shiny). Chance = found without a hunt (method
  optional, no encounters/time). A hunt with 0 encounters = hunted without counting: excluded from
  encounter averages. Random encounters in open-world games are named "Overworld".
- Shiny time = time since the previous shiny in the same hunt (never the whole hunt time).
- **Area Hunt**: several Pokémon, targets, manual encounter rates for now, one timer; creation lets
  you carry over encounters and time from other counter apps.
- Hunts screen sections: Active · Plans · Completed · **On Hold** (greyed, bottom; 0.3.0).
- Settings is not a tab: gear button at the top left of Hunts (0.2.1). Rarely needed.
- App icon is chosen in Settings from bundled alternate icons (iOS can't use downloaded images as icons).

## Roadmap
- **Long-term goal (user, 2026-12-22): PokeTracker becomes the only source and companion needed for playing Pokémon in any way.**
  The gaps, in five steps, are on the page https://claude.ai/artifact/EvhJQKGT9xB3Dwrk61Xf4c (read it with the artifacts tools,
  collection `goals`: the user's priority and notes per goal). Proposals until the user sets them to Now or Next.
- **0.4.1 live sync (approved option A, 2026-12-20)**. Sync all saved hunts, timer starts
  and stops, catches, plans, saved filters, per-game Shiny Charm, hunt preferences and Stats
  game choices. Each device keeps its own navigation, collection view, active filters, sprites,
  icon, update and discovery settings. See `shared/formats/sync.md` for the rollout plan.
  Implement iOS first, then Flutter. Coordinate all three builds for this protocol change.
  Offline checks only. The user handles device linking.
- **Releases only ever happen through GitHub Releases** (user's rule, 2026-12-20). No stores.
- **0.3.3: update notice + What's New** (all platforms), decided:
  - On launch, ask the GitHub API for the latest (non-pre-)release; if it's newer than the app **and
    has this platform's file** (IPA / Windows zip / APK), show a pop-up with **Open Release**
    (release page) and **Later**.
  - First launch after an update: pop-up with that version's changelog section, **bundled** in the app.
  - Settings switch **Check for Updates** (default on; off = no network call).
- **0.4.0: local sync** (all platforms), decided so far:
  - Devices announce/find each other with Bonjour/mDNS (`_poketracker._tcp`). **Find Devices is a
    switch in Settings**: only needed to link a new device, once per device. Linked devices keep
    syncing with it off. Also a **Connect by IP address** fallback.
  - Linking: tap a device, same 6-digit code on both, confirm on the other one. Devices form one
    **sync group** (shared group key, encrypted traffic); a joining device gets the member list, so
    every linked device syncs with every other, and changes travel through the chain.
  - Merge: per-item version counters per device + delete markers. One-sided changes apply; items
    changed on both sides open a **choose what to keep** screen (This Device / Other / Both).
    Encounter counts: keep the higher automatically. Sprites and per-device settings don't sync.
  - The future Docker server joins as a member **marked as Sync Server** (always on, reached by
    address, not by discovery).
  - Agreed 2026-12-20: **live** sync while both apps are open (changes within ~1 s); linking a device
    that's already in another group is refused until it unlinks; **removing a device revokes it**
    (per-device identity keys, signed membership); counters: hunting happens on one device at a time,
    so the higher count wins automatically. Protocol: `shared/formats/sync.md`.
  - Protocol, pairing and merge rules get written in `shared/formats/` first; iOS and Flutter build
    against it; tested Mac ↔ PC on the home network.
- **Windows and Android apps: ported through iOS 0.9.8 with Customize, automatic Windows backups and Android home screen widgets** (Flutter, `flutter/`; zip and APK on `v0.9.8`). Next on the PC: porting each new iOS version. Hand-over notes: `docs/windows-start.md`.
- **Route plans: shipped in 0.3.0.** Design kept for reference:
  - The app exports a **plan request**: game + the missing Pokémon (ids, names) only. **No encounter
    data in it**: locations, methods, times, items are the agent's own research (with sources).
  - The user gives it to an AI chat (e.g. Claude), with the instructions inside the request; it returns a
    **plan JSON** (steps → stops → Pokémon items with action catch/breed/evolve/trade/gift/fossil/legendary,
    plain tasks, `role: helper` for Day Care Ditto etc., sources per stop). Opened in the app via Files/share.
  - Plan screen = checklist. Ticking a Pokémon adds it to the **Normal** collection (plan's game, today);
    unticking asks to remove it. Ticks are derived from the collection (caught elsewhere = ticked).
    Helpers never count. Progress per plan/step, "Next stop". Export as Obsidian Markdown.
  - **Allowed games** (0.3.1): the request lists other games the route may use (default: the game's
    counterparts, e.g. AS → OR, FR → LG). Nothing outside them gets planned; it's listed as Not available.
  - In-app generation with an API key: maybe later.
- **0.5.0: Pokédex** (moved back from 0.4.0), decided layout:
  - Tabs: Hunts · Collection · **Dex** · Stats (4 tabs). Settings already lives behind the gear on
    Hunts (since 0.2.1).
  - One shared Pokémon page everywhere: sprite (normal/shiny toggle), dex no., types, your catches,
    evolution chain, where to find (per game, routes/methods/rates/levels/conditions), forms, Start Hunt.
  - Dex tab: Pokémon | Places. Places = game → location → encounter tables per method (with
    season/time/weather choice) → "Start Area Hunt" prefilled. New Hunt → Area gets "From a Place".
  - Data: PokeAPI encounter CSVs, downloaded like sprites. Covered: Gen 1–8 incl. SwSh DLC (ORAS thin,
    Colosseum/XD minimal). BDSP, Legends: Arceus, Scarlet/Violet, Legends: Z-A: since 0.6.1 from other
    sources, no wild rates for the open-world ones. Spot-check against Serebii like the odds (e.g. Black Route 3 Super Rod differs).
  - **Also in 0.5.0: everything rated Next** (user's call, 2026-12-20):
    - **Shiny-lock warning** when a hunt is started for a Pokémon that can't be shiny in that game
      (needs a hand-kept, sourced `shared/data/shiny-locks.json`; PokeAPI doesn't have it).
    - **Best method for a target**, as the user put it: on the Pokémon page, list **every game and
      hunting method** it can be hunted with, with the odds (from `odds.json`), best first.
    - **Ball and gender** per catch, with filters. Adds optional fields to the backup/sync payload:
      update `shared/formats/` first, Flutter ports it.
    - **Luck rating** per hunt and overall; **Year in Shinies** recap; **Odds curve** per hunt (chance
      of having found it by each encounter count, where you are now, chance within the next 500 / 1,000).
    - **Game profiles with regional Dex** (planned 2026-12-20, replaces the earlier Regional Dex idea):
      - **Collection global view** stays: Shiny collection and the Normal living Dex overview, as today.
      - **Profile** = one save file of one game, created by the user, named (default: the game's name).
        **Several profiles per game** allowed. It shows that game's regional Dex in regional order with
        sections and progress. Separate from the global view but **counts towards it, never the other
        way**: global catches never appear in a profile.
      - A profile entry is a **real catch** (Caught In = the profile's game, today, linked to the
        profile; details optional), quick to tick. It shows in the global Shiny/Normal collection,
        filters and stats.
      - **Two states per Dex entry: Owned and Registered.** Owned = the Pokémon is physically in that
        save (a catch in the profile, by its current form). Registered = in the Dex but not owned,
        e.g. the earlier stages when a catch is marked Evolved To (Charmander → Charizard: Charizard
        owned, Charmander and Charmeleon registered). Progress shows both (Dex complete vs owned).
      - **Creating a profile** offers to import existing catches with Caught In = that game ("Add your
        37 catches from Violet to this profile?"). After that, only what's added inside or assigned.
      - **Assign to Profile**: catches not linked to a profile get it in their options menu (and in
        mass edit); only profiles of that catch's game are offered.
      - **Hunts** get an optional Profile choice (preselected when the game has exactly one profile);
        a shiny found in that hunt is added to the profile.
      - Data: `shared/data/regional-dexes.json`, generated by `tools/build_regional_dexes.py` from PokeAPI
        (`pokedexes`, `pokemon_dex_numbers`, `pokedex_version_groups`): per game its Dex with
        **sections** (X/Y Central·Coastal·Mountain, SwSh Galar·Isle of Armor·Crown Tundra,
        SV Paldea·Kitakami·Blueberry, Z-A Lumiose·Hyperspace; Sun/Moon and USUM the full Alola Dex).
        Colosseum/XD have none. Species level: any form counts. Bundled (new games need an app update
        for their odds anyway).
      - **Format change**: profiles (id, game, name, created) and a catch's optional `profile` link, plus
        registered entries, go into the backup and sync payload: write `shared/formats/` first; profiles
        sync like catches. Deleting a profile keeps its catches in the global collection (unlinked).
      - Hunts screen: a card for a profile (chosen on the card, per device) with its progress, opening it.
      - **Route plans stay by generation** (national living Dex). A plan links to one save file per game since 0.7.9.
    - **Game pictures** (decided 2026-12-20): every game is shown with its **box-art Pokémon** (e.g.
      Koraidon for Scarlet, Ho-Oh for HeartGold, Zygarde for Legends: Z-A), from the downloaded sprites.
      Store the Pokémon id per game as `mascot` in `shared/data/odds.json` games. **Ball images** come
      from the sprites repo (`sprite` in `shared/data/balls.json`).
- **Game logos** (0.6.2): 11 games have a public-domain logo on Wikimedia Commons (`shared/data/game-logos.json`,
  downloaded at run time); the others keep their box-art Pokémon. Add more only from a source that's fine in a public repo.
- **0.6.0: shipped on iOS (2026-12-21)**: shiny bingo, wishlist (bingo card beside the list), odds
  calculator, version exclusive hints, tags, hunt screen themes (only the hunt screen; the rest of
  the app later). Sync protocol 4. Windows/Android port it together with 0.5.0 (`docs/port-0.5.0.md`).
- **0.6.1: shipped on iOS (2026-12-21)**: achievements (medals, confetti, haptics), hunt milestones,
  Done Today (day log, per device, not synced), encounter data for BDSP, Legends: Arceus, SV and Z-A.
  Sync protocol unchanged (4). Windows/Android port it with the next major feature
  (`docs/port-0.5.0.md` section 3.8).
- **0.6.2: shipped on iOS (2026-12-21)**: time left at your pace, phase timeline, hunting calendar, trash with undo,
  share card, Pokémon names in eight languages, Scarlet/Violet outbreaks and weather, sandwich helper, game logos (11
  games). Sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.9.
- **0.6.3: shipped on iOS (2026-12-21)**: Living Dex boxes, themes for the whole app. Sync protocol unchanged (4).
  Port notes: `docs/port-0.5.0.md` section 3.10.
- **0.6.4: shipped on iOS (2026-12-21)**: boxes in game profiles, in the game's own Dex order (the user's main use for boxes:
  one save file). New collection views should work in profiles too.
- **0.6.5: shipped on iOS (2026-12-21)**: fill boxes by tapping, box order options (optional, off by default).
- **0.6.6: shipped on iOS (2026-12-21)**: boxes show shiny and normal together like the in-game Dex, shinies with a golden border.
- **0.6.7: shipped on iOS (2026-12-21)**: Egg Helper; Test Mode (Settings) with its own data and sync channel, so the user can
  test features and sync on real devices without touching the real collection. **New features must respect Test Mode**: no
  direct `UserDefaults.standard` or real database access.
- **0.6.8: shipped on iOS (2026-12-21)**: All / Shiny / Normal works in game profiles, in Grid and Boxes.
- **0.6.9: shipped on iOS (2026-12-22)**: fixes from a three-tester report on 0.6.8 (Conflicts freeze, lock warnings, number
  fields, regional forms, visible conflicts). Sync protocol unchanged (4).
- **0.7.0: one way to do each thing, shipped on iOS (2026-12-22)** (approved 2026-12-22, from the same report). The app is for the user, **not for
  first-time users**: no onboarding or explanations. The goal is **less clutter** and no action that works differently by screen.
  - One Pokémon page that opens from everywhere, with the same four actions: Add Catch, Add Shiny, Start Hunt, Wishlist.
  - **Add Catch and Add Shiny always open the form** (2026-12-22), from the Pokémon page and the long-press menu, with
    Pokémon, game and Shiny filled in. Fill Boxes is the one-tap way. Adding and editing show the same fields. No option
    of a current form may go missing (catch, Found a Shiny, New Hunt, Edit Hunt); Found Shiny keeps opening its form.
  - Every add shows the same "Added · Undo" message. Same button words for finishing a form, same place for Delete.
  - The layout from before 0.7.0 was behind a switch until 0.7.4 and is **gone since 0.7.5** (approved by the user).
  - Odds stored per stretch of encounters, so "Chance by now" stays right when bonuses change; with it, the sandwich timer
    switches Sparkling Power on and off. Optional hunt field `oddsSoFar`; sync protocol unchanged (4).
  - Not wanted: adding up counts from two devices (hunting is on one device at a time), syncing the day log.
- **0.7.1: shipped on iOS (2026-12-22)**: Where to Find folded by game, one Best Odds row for versions like
  X · Y, colored types and game names, Dex pages start in normal colors, **Only Generation N** per save file (just the
  Pokémon new in the game's generation, in its Dex order; `newOnly`). Sync protocol unchanged (4).

- **0.7.2: shipped on iOS (2026-12-22)**: fixes from the 0.7.1 test report. The **new layout is on by default**. Catches gained the
  optional `oddsSoFar`; sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.12.

- **0.7.3: shipped on iOS (2026-12-22)**: Mythicals count in save files (user's decision), so Johto's new Pokémon go to 100. Totals
  per game are pinned in `DexCountTests`. Sync protocol unchanged (4).

- **0.7.4: shipped on iOS (2026-12-22)**: goal per save file (Regional Dex, Shiny Charm, one part, Only Generation N, National Dex),
  What's Missing (Places, Evolve), Dex filters. Optional Profile field `goal`; sync protocol unchanged (4). Port notes:
  `docs/port-0.5.0.md` section 3.14.

- **0.7.5: shipped on iOS (2026-12-22)**: stats, weaknesses and abilities on the Pokémon page, moves per game, items, TM checklist per
  save file, Type Check; old layout removed. Facts go on the Pokémon page, playthrough things in the save file, no new tabs.
  Optional Profile field `machines`; sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.15.
- **0.7.6: shipped on iOS (2026-12-22)**: fix for moves, items and TMs staying on "Downloading…". Check new downloads in the app with nothing
  downloaded yet, after the data is on `main`.
- **0.7.8: shipped on iOS (2026-12-22)**, with everything planned for 0.7.7 (skipped at the user's request): game data without an app update
  (`shared/data/versions.json`: **run `python3 -I tools/build_versions.py` after every data change, before pushing**), What's Missing → Other, better
  ORAS places, Battle Details per catch, Where Can It Go?. New games still need an app update. Six optional Record fields; sync protocol
  unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.16.
- **0.7.9: shipped on iOS (2026-12-22)**: route plans link to save files, show rates and conditions, and take an earlier stage as caught
  (Needs Evolution). Optional Plan field `profileIDs`; sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.17.
- **0.8.0: shipped on iOS (2026-12-22)**: catches waiting to evolve with one target each and an Evolve button, Collection filters in save files, evolution steps,
  details, held items, natures, egg group and ability filters, places for every TM. Optional Record field `evolvesTo`; sync protocol unchanged (4). Port notes:
  `docs/port-0.5.0.md` section 3.18. Ported with daily Windows backups in 0.8.6.
- **0.8.1: shipped on iOS (2026-12-22)**: fixes for Needs Evolution on fully evolved catches and for search spelling. Port notes:
  `docs/port-0.5.0.md` section 3.19.
- **0.8.2: shipped on iOS (2026-12-22)**: ticked rows of a route plan go grey for 10 seconds (tap again to undo), then move to a folded Completed section
  at the end (user's idea). Port notes: `docs/port-0.5.0.md` section 3.20.
- **0.8.3: shipped on iOS (2026-12-22)**: tapping a plan's Pokémon shows its place in the boxes with a yellow outline (user's idea; only the checkbox
  ticks), odds forecasts along a growing chain, never-shiny Pokémon out of shiny totals, area hunt Undo that survives leaving, stricter search. Sync
  protocol unchanged (4). The PC ports it with 0.8.4 (the update notice only looks at the latest release).
  Port notes: `docs/port-0.5.0.md` section 3.21.
- **0.8.4: shipped on iOS (2026-12-22)**: six of the ideas rated Now: Best Odds under the four buttons and in New Hunt, tappable places, what you own on
  place pages, tappable stats (the Collection with a filter that leaves the user's own alone), hold menu and swipes on hunts, more filters. New optional
  keys in saved filters; sync protocol unchanged (4). Port notes:
  `docs/port-0.5.0.md` section 3.22.
- **0.8.5: shipped on iOS and Mac (2026-12-22)**: three ideas rated Now: collector details on a catch (advanced ones under More), ball on the share card, ball on
  a wish. Battle details now arrive in live sync (they never did between Apple devices). Optional fields `collector`, `cleared` (Record), `trainer` (Profile),
  `ball` (Wish); sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.23.
- **0.8.6: shipped on iOS and Mac (2026-12-22)**: on the Mac, the current route plan stands beside the Collection and its save file (user's idea); clicking a
  Pokémon in it shows its box in the middle. Mac layout only, no format or protocol change. The PC ports 0.8.0 to 0.8.6 together and attaches its builds
  to `v0.8.6`.
- **0.8.7: shipped on iOS and Mac (2026-12-23)**: catch chance per ball, event list with an event switch on catches, stat and IV check, where to get Herba Mystica,
  and the plan click fix for save files. Wild rates for Scarlet/Violet were looked for and left out: no trustworthy source. Optional Record field `event`; sync protocol
  unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.25.
- **0.8.8: shipped on iOS and Mac (2026-12-23)**: Home Screen and Lock Screen widgets (iPhone; the hunt for the Home Screen one is chosen in the app), hunt presets
  (game, method and bonuses, **never a Pokémon**, editable), large sprites with a normal and shiny comparison, possible parents of egg moves, timer sign in the Hunts
  list. No Live Activity: with the user's certificate it stops updating after about 20 seconds. No format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.26.
- **0.8.9: shipped on iOS and Mac (2026-12-23)**: the four ideas rated Now, decided by the user: forms and genders on every catch ("Do for all Pokemon all forms and
  variations, except for spinda for now"), with own slots that are **off at first** and an option to show them **after the main Dex**, genders only where they look different;
  What's Missing for shinies; goals **under Stats**, pinned ones on the Stats screen and not on Hunts; events running now in the Dex tools, one dismissible row on Hunts, optional
  reminder. Also move icons in the games' colors and the enlarge icon. Optional Record field `form`; sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.27.
- **0.8.10: shipped on iOS and Mac (2026-12-23)**: Spinda's spots (user, 2026-12-23: "plan spinda for the next update"), drawn from one number per catch instead
  of downloaded, entered by dragging; one slot in the Collection and boxes, no own slots. Reading a pattern from a screenshot: maybe later. Also the comparison for never-shiny
  Pokémon. Optional Record field `spots`; sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.28.
- **0.8.11: shipped on iOS and Mac (2026-12-23)**: more Dex tools (user, 2026-12-23: "Put in whatever you think makes sense and doesn't clutter it"): EV Training, Abilities,
  Stat Check became the IV Calculator (several levels, characteristic, the game's rating, Hidden Power), Catch Chance, Egg Helper and Sandwich from the menu, natures in color.
  Left out for now: comparing two Pokémon, breeding partners. No format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.29.
- **0.8.12: shipped on iOS and Mac (2026-12-23)**: Hide Dynamax Adventures in What's Missing → Hunts instead of on the Pokémon page (user: "Here it's useless. It was
  meant because i could see all 200 or so Pokemon at a 1/100 chance"). No format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.30.
- **0.8.13: shipped on iOS and Mac (2026-12-23)**: Dex entries in 11 languages (downloaded from PokeAPI, never in the repo), category, generation, hatch time, leveling rate,
  base experience and names on the Pokémon page, its type color across the full screen (user: "make the Color Full screen"), Black/White sprites, still and moving.
  No sync or backup change. Port notes: `docs/port-0.5.0.md` section 3.31.
- **0.8.14: shipped on iOS and Mac (2026-12-23)**: the large sprite view switches between normal and shiny, male and female, and compares either pair with **one** Compare button
  (user: "Single Compare"), tags name both sides, Moving can be turned off there. No format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.32.
- **0.8.15: shipped on iOS and Mac (2026-12-23)**: every form in the Dex, grouped under one entry per Pokémon (user, 2026-12-23, after GitHub issue 3: "let's add all forms. Forms get grouped under
  each Pokémon's dex entry"). Battle forms (`dex-forms.json`) are only shown there, never collected. "Even if a Pokemon can not be shiny, I want to see the shiny form": always
  offer Normal and Shiny. Sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.33.
- **0.9.0: the big redesign, shipped on iOS and Mac (2026-12-24)** (user, 2026-12-23: "0.9 will be the big redesign"). Every screen was designed with the user, one at a time.
  Each screen's decisions and the user's words are on the private progress page https://claude.ai/artifact/2y6FcCVWMp8bF5d7UuzbxE (collection `screens`): read it before changing a screen.
  **Color / No Color** (user, 2026-12-24: "No Color is the same layouts as Color but in native look"): one switch, no themes. Every new screen must work in both
  and use the colors in `AppLook.swift`. Gone: Type Check, Where Can It Go?, the 10 seconds of grey after a tick in a route plan (0.8.2). New optional fields `evs` (Record), `asRegion` and
  `cover` (Profile), `lists` (Wish); sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.34.
- **0.9.1: shipped on iOS and Mac (2026-12-24)**: Version Exclusives in the Dex tools (user: "Add version exclusives", then "Like you recommended": side by side, with Missing / All). New key `exclusives` in
  `availability.json`, checked against Serebii; no format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.35.
- **0.9.2: shipped on iOS and Mac (2026-12-24)** (user, 2026-12-24: "0.9.2 will be the fixes, global search, and the wild rates for scarlett and violett", then "share from collection" and a toggle for the hunt
  stats on the share card). Rates: `tools/build_sv_rates.py`. The search is **not a tab**: pulling down opens a small bar at the bottom, on every page **except where pulling down closes it** (user). The Dex's tools
  have their own screen, a list with a button for tiles (user: "3 with toggle to show tiles like in 1"). No format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.36.
- **0.9.3: shipped on iOS (2026-12-24)**: Customize Stats (user, 2026-12-24: "Let's only do customize stats for this update. I want 7, but with each tile resizable as well"): edited right on the page, saved per
  device. No Mac build for this version (user: "skip mac"); the next release has one again. No format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.37.
- **0.9.4: shipped on iOS and Mac (2026-12-25)** (user, 2026-12-25: "do all of them for 0.9.4"): Luckiest by odds (it took the fewest encounters before) with Unluckiest and Luck Ranking tiles, What's New in Settings, self-made plans
  (New Plan by tapping the route, with Fill for Me; the pencil edits any plan, also one from an AI), and everything from the games except the UI in eight more languages (`terms.json`), with Global Search in all of them.
  **No Pokémon per Reset field** for Legends: Arceus outbreaks: the user can't say how many there were, and outbreaks worked differently with the day one patch. Never guess a number; the app shows "≥" / "≤".
  Sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.38.
- **0.9.5: shipped on iOS and Mac (2026-12-25)** (user, 2026-12-25: "Start doing nuzlocke and soullink while also searching for all data needed for the safari helper"): Nuzlocke and Soul Link as a run per save file, team first,
  with places, a graveyard and rules that only mark. Soul Link v1 is **without sync** (user): the partner's side is typed in. Safari data gathered in `safari.json` (the tool came in 0.9.6). Optional Profile field `run`; sync
  protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.39.
- **0.9.6: shipped on iOS and Mac (2026-12-25)** (user, 2026-12-25: "3 as start and when I tap a Pokemon a merge of 1 and 2 opens. I want to track how many balls I have and so on from 1"): the Safari Zone tool: the zone's list first, then one
  page per Pokémon with the best throw every turn, the balls of the visit and the Johto blocks. The visit is per device. Not for BDSP (no source). No format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.40.
- **0.9.7: shipped on iOS and Mac (2026-12-25)** (user, 2026-12-25: "How about a new tool: team builder. You could link a team to a playthrough. With showdown import and export", then "also add a way to add a team from the
  collection screen"): moves in rows with a type table below, any number of teams, one current team per save file, New Team also in the Collection and save files. Planned Pokémon never count as caught. New sync kind `team`,
  only sent to devices that announce it; sync protocol unchanged (4). Port notes: `docs/port-0.5.0.md` section 3.41.
- **0.9.8: Customize, shipped on iOS and Mac (2026-12-25; Customize is iPhone only)** (user, 2026-12-25: "I really like the idea of customizing the app as much as possible", "Make it easily accessible and understandable for end users", "The task is finished when a normal user
  will be able to understand the menu"): Settings → Customize, with the user's own mix as the default. "all of them. when tapping customize there will be sub-menu tiles": tab bar, tab and app icon shortcuts, start page, page colors, Hunts page, hunt screen, counting, swipes and Pokémon page. Plain words and pictures for every option there. Only Apple's own bar. No format or protocol change. Port notes: `docs/port-0.5.0.md` section 3.42.
- **0.9.9: Maps, shipped on iOS and Mac (2026-12-25)** (user, 2026-12-25: "Add the maps as a tool under Dex-> tools", "order the maps per game"): FireRed/LeafGreen, 411 maps, 2D and 3D, with doors, levels and the Pokémon of each place.
  Downloaded from the public repo `Louid187/poketracker-maps`, not bundled. The look (user: "I like the art style little world but with trees from facets"): Little World with angular trees and rocks, slopes where one can walk ("Can we show the ground
  that we can walk on while it changes height as a slope?"), "The 2d view should be a power efficient view". Made from the map data alone, so every new map gets it. Also a switch for pulling down for Global Search, with a question when Search becomes the extra
  button, and a link to the newest release in Settings. No format or sync change. Port notes: `docs/port-0.5.0.md` section 3.43.
- **Plan of the next updates** (agreed with the user, 2026-12-22; public at `website/content/reference/roadmap.md`: update that page with
  every release and every change of plan, without dates for what's coming):
  - **0.8.0: Finish the Pokédex** (user, 2026-12-22; replaces "Stay up to date"). Windows and Android include this in 0.8.6.
    iOS came out first; the PC adds its builds and the backup part to `v0.8.6`.
    - **Pokédex**: how each Pokémon evolves on its page (`evolutions.json`, already used in What's Missing); catch rate, gender ratio, egg groups, height
      and weight, EV yield, items held in the wild; Dex filters for egg group and ability; a list of natures; places for Colosseum and XD
      items and the TMs without one, as far as a source has them. Not included: wild rates for Scarlet/Violet and the Legends games (no source), Dex entry
      texts (Nintendo's own writing, public repo), Red, Blue and Yellow (not in the app).
    - **Automatic backups on the linked PC**: a dated backup each day it syncs.
    - **Collection filters in save files** (user, 2026-12-22): a save file only has search and All / Shiny / Normal today. Give it the Collection's
      filters, Needs Evolution above all, in Grid and Boxes.
    - **Waiting to evolve** (decided by the user, 2026-12-22): a catch marked Needs Evolution lights up what it will become, in color with a notice.
      - Works with a single catch too, not only a spare. The catch itself stays as it is today (owned); no "last one" mark.
      - **Target**: Sunkern has one result and never asks. With several, the user picks: a branch (Eevee) or a later stage. **One target per
        catch**: of three Charmander, one can be marked for Charizard, one for Charmeleon, and the third stays a Charmander. Nothing lights up until picked.
        Catches marked before 0.8.0 with one result light up by themselves.
      - **Evolve button** on the page of the lit-up Pokémon: with one waiting catch it evolves that one; with several the user chooses, and each shows
        what tells them apart (nickname, shiny, game, save file, level, nature, gender, ball, date). Undo as everywhere.
      - **Progress**: doesn't count as owned; shown separately ("3 to evolve").
      - **Where**: save files and Collection (Grid, List, Boxes); What's Missing moves it from Places to the top of Evolve; route plans show catches marked
        anywhere, not only in the plan. Shiny catches light up the shiny evolution.
      - Data: optional Record field with the target (one Pokémon id); write `shared/formats/` first. It replaces `RoutePlan.evolvingKey`, whose
        existing keys must still be read.
  - **Mac app: shipped with 0.8.4** (2026-12-22, no version of its own; the iPhone build stayed as it was). Every later iOS version ships for the Mac too.
  - **Events running now** (`shared/data/running.json`): **updated only when the user asks an agent to** (decided 2026-12-22: not needed that often). No schedule, no
    automation. Each event with its source, two where possible. Take out what's over. The apps download the new list with the data updates.
  - **Future, no version** (user: planned, but not the nearer future): story features (team, story checklist, Next Battle, Nuzlocke), game
    collection, battling and training, Winds and Waves, GO, cards, Watch, sync server.
  - **Soul Link between two devices** (later; the runs themselves shipped in 0.9.5): only the run is shared, with a code, never through device linking (that merges whole collections); each player writes only their own side.
    Connection: direct at home or over Tailscale, later the sync server with encrypted runs. Proposed, not decided. Still missing: story order of places and level caps (no source).
  - **Zygarde as an app icon: shipped in 0.9.8 on iOS, Mac and Android** (Windows has one fixed icon) (user, 2026-12-25: "Add to the notes for the next patch and also on android and windows to add zygarde as app icon"): on iOS, Windows and Android, shiny
    and drawn like the others (`docs/technical.md`, App icons). "Do all forms": four icons, 50% (718), 10% (10181), Complete (10120) and Mega (10301).
  - **Custom Page** (user, 2026-12-25: "note for later: Custom Page: Pin a page of choosing to the fifth button, or any button in that way"): any page pinned to the
    tab bar's fifth button, or to another button, so it opens as its own page there. The extra button's shortcuts (see Customize) are the start of it. No version yet.
  - **The UI in other languages** (user, 2026-12-25: "Translating UI will come later"): no version yet. Everything from the games is translated since 0.9.4.
  - **Ten ideas for new Dex tools** (2026-12-25, the last two from the user): Color Finder, Time Machine, Safari, Life Size, Shiny Eye, 1,000 Hunters, Pokémon Detective, Connections, Safari Zone Helper (shipped in 0.9.6), Interactive Maps
    (user: "big feature"). On the private page https://claude.ai/artifact/YB9MbaBijuEAeGMfwb97YA (collection `ideas`: the user's rating, priority and notes). Not decided; don't build before the user picks.
  - **Interactive Maps** (user, 2026-12-25: "One standardised format for a map, then you can do the rough sketch, I perfect it manually"): first version shipped in 0.9.9. Our own drawn maps in one JSON format, no game pictures.
    The agent sketches, the user perfects each map by hand: never write over their maps. Next: HeartGold/SoulSilver, then Gold/Silver/Crystal, then Let's Go. New maps need no app update, only a new version in `Louid187/poketracker-maps`.
  - **1.0 is the "feature complete for now" release, not the final one** (user, 2026-12-22): updates go on after it. Never call it final.
    Don't plan the way there yet. After 0.9 comes 0.10.

### Ideas board (round 2, rated by the user 2026-12-20, after 0.5.0)
Ratings, priorities and feedback live in the user's page
https://claude.ai/artifact/Swkj6N9wf1gouPAvPxMjfS (read it with the artifacts tools, collection `ideas`;
`before` holds the round-1 choice). Shipped in 0.5.0: Pokédex, shiny-lock warning, best method,
ball and gender, luck, Year in Shinies, odds curve, game profiles.
- **Round 3** (rated by the user 2026-12-22, from the testers' feature list for 0.8.2; user notes in quotes). Shipped in 0.8.4: Best Odds higher,
  tappable places, what you own on place pages, hold menu and swipe on a hunt, more collection filters, tappable stats. Shipped in 0.8.5: collector details,
  ball on the share card, ball on a wish. Shipped in 0.8.7: Herba Mystica, catch chance, event switch, stat and IV check. The rest has no version yet:
  - **Next**: nothing left: wild rates for Scarlet/Violet are in 0.9.2.
  - **Later**: egg move parents; Unown letters, Vivillon patterns, genders; What's Missing for shinies; a running timer in the hunt list.
  - **No**: ball goals, which box a catch is in, duplicates and a trade list.
- **Round 4** (rated by the user 2026-12-23; replaces earlier ratings where they differ). Shipped in 0.8.8: timer sign, egg move parents, presets, normal vs shiny
  viewer, widgets (in place of the Lock Screen counter). Shipped in 0.8.9: forms and genders, What's Missing for shinies, completion goals, event and gift tracker. **Next**: sync
  server, wild rates for Scarlet/Violet (only with a source). **Later**: Watch, Siri and Shortcuts, Windows hotkey and mini overlay, several hunts on one screen, compare with
  a friend, automatic backups on iOS, Pokémon GO, collection to Obsidian. **No**: CSV and Excel export.
- **Back on the list** (user, 2026-12-23; was No), rated **Now** the same day, shipped in 0.9.2: **global search**, one search over Pokémon, hunts, places, moves and items. GitHub issue 2
  also asks for finding Pokémon by their name in another language while the app is in English; the search does that.
- Rounds 1 and 2: everything rated Now or Next shipped by 0.6.7, and four from Later in 0.7.4.
- **Later**, in no fixed order (user notes in quotes): Apple Watch app (discussed 2026-12-21, parked: the
  user's own signing certificate has no Apple Watch support, a FlareStore certificate does; switching the
  real app to another certificate may force a reinstall, so back up first and test with a separate test app;
  counter-first design, iPhone relays sync); sync server ("low priority"); Lock Screen counter
  ("maybe later"); Windows hotkey and mini overlay; Siri/Shortcuts/Action button ("low prio"); several hunts
  on one screen; hunt presets; completion goals; normal vs shiny viewer; HOME transfer paths; marks and
  ribbons; Pokémon GO collection; event and gift tracker; compare with a friend; automatic
  backups (2026-12-22: later, where to save them on iOS is unclear); collection to Obsidian; CSV/Excel export.
- **No** (don't build or suggest again unless the user asks): accessibility pass, auto-counter,
  GitHub Actions CI, Discord webhook, keyboard keys ("maybe sometime"), photo of the shiny, Report a
  Problem, spares and trades, collection web page, **CSV import**
  (was Later in round 1), daily goal and streak, syncing Done Today,
  timer that pauses itself, what to hunt next, correcting a past day, shiny progress by type and generation,
  **Where Can It Go?** (taken out in 0.9.0, user, 2026-12-23: "I don't need that").
- **Design rule** (user's feedback on "Hunt the missing from a profile", 2026-12-20): **hunts are only
  for shinies.** Missing normal Pokémon are handled by route plans, which already exist; don't add
  ways to hunt normal Pokémon.

## Data
- Encounters: `shared/data/encounters/<game>.json` (downloaded by the apps, built by
  `tools/build_encounters.py`; BDSP, Legends, SV: `tools/build_encounters_new.py`, sources in `docs/technical.md`). Shiny locks: `shared/data/shiny-locks.json`, edited by hand, with a source for every change.
  The user also corrects `shared/data` directly; those commits start with "Data: ". Pull before changing data, and after rebuilding encounter files
  check that the corrections in `encounters/` are still there.
  Box-art Pokémon: `mascot` per game in `odds.json`. What each game can get (version exclusive
  hints, bingo pools): `shared/data/availability.json` (`tools/build_availability.py`, re-run after the encounters).
- `shared/data/pokedex.json` is generated by `tools/build_pokedex.py` (PokeAPI CSVs +
  the sprites repo file list). Battle forms: `shared/data/dex-forms.json` (`tools/build_dex_forms.py`).
- Alternate icons: `apple/PokeTracker/Resources/Assets.xcassets/AppIcon-<pokemon id>.appiconset`, listed in
  `AppIcon.pokemon` (`SettingsPages.swift`); drawn by `tools/draw_icon.swift`.
- Odds tables: `shared/data/odds.json` (games, methods, bonuses, rules, radar curves); expected results in
  `shared/data/odds-vectors.json`, checked by `tools/odds_vectors.py` and `apple/PokeTrackerTests/SharedOddsTests.swift`.
  `apple/PokeTracker/Models/Odds.swift` only evaluates the table; `OddsTests.swift` still checks the source numbers.
