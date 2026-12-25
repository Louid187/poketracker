# Porting 0.5.0 and 0.6.0 to Windows and Android (on the PC)

Up to date as of 0.9.9. For the coding agent on the Windows PC, and for you.

iOS 0.5.0 is released (`v0.5.0`, IPA attached). 0.5.0 is a major feature release, so Windows and
Android get it too: port everything to the Flutter app in `flutter/`, then attach the Windows zip
and the Android APK to the **same** `v0.5.0` release. The Swift code in `apple/` is the reference:
same screens, names, behaviour and numbers (`AGENTS.md` → Two machines).

**Why it's urgent:** 0.5.0 moved sync to **protocol 3**. Until the Flutter app speaks it, Windows
and Android 0.4.1 can't sync with an iPhone on 0.5.0 (they get the update prompt and exchange nothing).

## 1. Read first
1. `AGENTS.md`, `docs/workflow.md`, `WORKLOG.md` (the 2026-12-20 Mac entries list everything that changed).
2. `CHANGELOG.md` → 0.5.0 and `docs/user-guide.md` → Dex, Game profiles, Stats, Settings: what the
   user sees.
3. `shared/formats/README.md`: Backup (0.5.0 fields), Regional Dexes, Game profiles, Balls,
   Encounters, Shiny locks, Pokédex, Odds table (`mascot`). These are the contract: read and write
   them exactly.
4. `shared/formats/sync.md` → Protocol 3.
5. `docs/technical.md` → Pokédex data (Best Odds rules, data quirks).
6. The Swift diff: `git diff v0.4.1..v0.5.0 -- apple` (about 2,000 lines, listed per feature below).

## 2. Shared data and assets
Flutter can't bundle files outside `flutter/`, so it keeps copies (like `assets/pokedex.json`).

| File | Bundle? | Notes |
|---|---|---|
| `shared/data/pokedex.json` | copy (already) | new fields `gender`, `eggs`; `tools/build_pokedex.py` already refreshed `flutter/assets/pokedex.json` |
| `shared/data/odds.json` | copy (already) | new `mascot` per game: copy it again |
| `shared/data/regional-dexes.json` | **new copy** | game profiles |
| `shared/data/balls.json` | **new copy** | ball list; images come from the sprites repo |
| `shared/data/shiny-locks.json` | **new copy** | lock warning, Best Odds lock icon |
| `shared/data/encounters/<game>.json` | **never bundle** | downloaded at runtime, see Dex below |
| `CHANGELOG.md` | copy (already) | What's New |

Extend `test/pokedex_copy_test.dart` (or add a test next to it) so every copied file must equal its
`shared/` original, like the Pokédex copy check.

## 3. Features to port (Swift reference → what to build)

### 3.1 Sync protocol 3 and backup (do this first)
- Swift: `Sync/SyncItem.swift`, `SyncFields.swift`, `SyncStore.swift`, `SyncPayload.swift`,
  `SyncPairing.swift`, `SyncPeer.swift`, `SyncService.swift`; `Models/Backup.swift`, `GameProfile.swift`.
- Protocol 3 everywhere (TXT `v=3`, `d=3`, hello and pair-hello, dataVersion 3). Protocol-2 peers get
  the update prompt.
- New kind `profile` (payload = backup Profile; `registered` sorted, one field; no Keep Both).
- Record fields `profileID`, `ball`, `gender`; hunt field `profileID`; saved-filter keys `balls`, `genders`.
- Deleting a profile: tombstone plus the records and hunts it unlinks, in one batch.
- Backup: `profiles` array and the new optional fields, read and written exactly as iOS does. Test a
  backup round trip containing profiles, ball and gender (Swift: `testBackupKeepsProfilesBallAndGender`).

### 3.2 Game profiles
- Swift: `Models/GameProfile.swift`, `Models/RegionalDex.swift` (`RegionalDexes`, `ProfileProgress`),
  `Features/Profiles/ProfileViews.swift`, `Collection/CollectionView.swift`, `Hunts/HuntsView.swift`,
  `Hunts/NewHuntView.swift`, `Hunts/HuntEditView.swift`, `Collection/RecordViews.swift`.
- Collection: game controller button (top left, next to the filter) to switch between **Global** and
  each profile, plus **New Profile** (game picker limited to games with a Dex, name field, then
  "Add your N catches from X to this profile?" with Add / Not Now).
- Profile screen: header (name, done / total, Owned, Registered), sections with counts, Missing Only
  and search; tap a Pokémon → Add Catch / Add Shiny, Mark or Unmark as Registered, Show Catches.
  ⋯ menu: Missing Only, Rename, Delete (catches stay, unlinked).
- Owned / Registered / missing rules exactly as in the format doc (earlier evolution stages count as
  registered; Mythicals count since 0.7.3).
- Profile picker in catch details, Add Pokémon, mass edit (only catches of that game; changing the
  game clears a mismatched profile), New Hunt (preselected when the game has exactly one profile) and
  Edit Hunt. A shiny found in a hunt gets the hunt's profile.
- Hunts screen: a **Playing** section with one profile card (progress); its header menu picks the
  profile or Hide (per device, not synced).

### 3.3 Ball and gender
- Swift: `Models/Ball.swift` (`Gender`, `Ball`, `BallImages`, `BallPicker`, `GenderPicker`),
  `CollectionFilter.swift`, `RecordViews.swift`, `FoundShinyView.swift`, `SpriteView.swift`.
- Ball picker with images (from the sprites repo path in `balls.json`, downloaded and cached like
  sprites, and included in the Download All of sprites). Gender picker offers only the genders the
  Pokémon can have; a single possible gender is shown fixed.
- In catch details, Add Pokémon, both Found Shiny screens and mass edit (mass edit skips catches that
  can't have the chosen gender). Rows show ♂/♀ and a small ball icon.
- Filters **Ball** and **Gender**, each with a "not set" choice (`none`).

### 3.4 Luck, odds curve, Year in Shinies
- Swift: `Models/Luck.swift`, `Features/Stats/LuckViews.swift`, `StatsView.swift`, `HuntCounterView.swift`.
- Luck = 1 − chance of having found it by that many encounters at the catch's stored odds label
  (`Odds(label:)` parses "1/4096", "≈1/100"). Chance finds and 0-encounter hunts have none. Label:
  "Luckier than 72.0 %" / "Unluckier than 64.0 %". Shown on the catch and as an average in Stats.
- Odds curve sheet from the counter screen: line chart 0 → 99 % encounters (or 1.15 × current),
  "Now" marker, Chance by Now, Within Next 500, Within Next 1,000, 50 % At, 90 % At, Luck.
- Year in Shinies sheet from Stats: year picker (years with dated shinies), sprite grid, unique,
  phases, encounters, time, luck, favourite method, top game, best month, luckiest, longest, first, latest.

### 3.5 Box-art Pokémon
- `mascot` in `odds.json` → `GameImage` (normal-colour sprite, gamepad icon fallback). Used on the
  profile card, Stats → By Game, Places and Best Odds.

### 3.6 Dex tab (4 tabs: Hunts · Collection · Dex · Stats)
- Swift: `Features/Dex/DexView.swift`, `Models/Encounters.swift`, `Settings/SettingsView.swift`
  (`EncounterDataSection`), `Hunts/NewHuntView.swift` (`HuntPrefill`).
- **Encounter data** (`EncounterStore`): games listed in `EncounterStore.games`; download
  `https://raw.githubusercontent.com/Louid187/poketracker/main/shared/data/encounters/<game>.json`
  on first use, keep it in the app's support folder, Download All / Delete in Settings → Encounter Data.
- **Table evaluation** must match the format doc exactly (choices, "None" for a lone non-default
  condition, rates per slot, levels). Port the Swift `EncounterTests` sample as a Dart test.
- **Pokémon page**: sprite with Normal / Shiny, dex number, types, Never Shiny label, Your Catches
  (Shiny / Normal counts → records), Evolutions and Forms strips, Where to Find (game picker, places
  with rate, method, levels, conditions; Download buttons when data is missing; shiny-locked line),
  Best Odds, Start Hunt.
- **Best Odds**: rules in `docs/technical.md` → Pokédex data (best settings via `bestOdds`, place-bound
  methods need the data, Ultra Wormhole and Poké Pelago never claimed, no breeding/Masuda when
  `eggs` is false). Top 8 with Show All, lock icon per game, **Hide Dynamax Adventures** switch
  (per device, default off, shown only when a row is a Dynamax Adventure).
- **Places**: games with data grouped by generation (box art, check mark when downloaded) →
  locations (natural order, search) → location: area picker, a section per method with condition
  pickers, rows (sprite, name, levels, rate), **Start Area Hunt** for random tables with 2+ Pokémon
  (prefills game, method via `HuntMethod.from(encounterMethod:)`, area name and slots with rates),
  Shiny Locked section.
- **Shiny-lock warning** in New Hunt on Start: target(s) locked in that game, or never shiny →
  alert "Shiny Locked" with the message, **Start Anyway** / **Cancel**.

### 3.7 iOS 0.6.0 (port it in the same go, then ship as 0.6.0)
iOS 0.6.0 came out before the PC finished 0.5.0. Port it too and attach the builds to `v0.6.0`
instead (one release with everything; `v0.5.0` then stays iOS-only).
- **Sync protocol 4** (`shared/formats/sync.md` → Protocol 4): kinds `wish` and `bingo`, record field
  `tags`, saved-filter key `tags`. Do this together with protocol 3 (go straight to 4).
- Swift: `Models/Wishlist.swift` (Tags, Wish, BingoCard, BingoProgress, BingoPool, BingoMaker,
  Availability), `Features/Wishlist/WishlistView.swift`, `Features/Calculator/OddsCalculatorView.swift`,
  `Features/Hunts/HuntTheme.swift`, tag editing in `Collection/RecordViews.swift` and the filter.
- **Wishlist & Bingo**: Hunts + menu and a Wishlist card on Hunts; List | Bingo. Rules in
  `shared/formats/README.md` → Wishlist and bingo.
- **Odds calculator**: Dex tab, top left.
- **Version exclusive hints** in profiles: new bundled copy `flutter/assets/availability.json`
  (from `shared/data/availability.json`, add it to the copy test).
- **Tags**: catch details, mass edit Add Tag / Remove Tag, Tags filter.
- **Hunt screen theme**: Settings → Hunt Screen → Theme (per device; type colours as in `HuntTheme.swift`).
- Tests to mirror: `apple/PokeTrackerTests/WishlistTests.swift` and `testWishesCardsAndTagsSync`.

### 3.8 iOS 0.6.1 (goes out with the next major feature, not on its own)
- **Encounter data**: add `brilliantDiamond, shiningPearl, legendsArceus, scarlet, violet, legendsZA` to the
  games with data. Port the changes in `Encounters.swift`: `supports` (Tera Raids, Grand Underground, Hyperspace,
  outbreaks; `nil` where the file has no outbreak table) and `HuntMethod.from`. Tables without
  `s`/`r` show no rates. `availability.json` has new content: bundle it again.
- **Milestones**: `Models/Milestone.swift`, `MilestoneBanner` in `HuntCounterView.swift`, setting (default on).
- **Done Today** (part of the Hunting Calendar since 0.9.0): `Models/HuntDay.swift`, opened by a
  button beside the + on Hunts and from Stats. Local log, never synced; backup
  key `huntDays` (`shared/formats/README.md`).
- **Achievements**: `Models/Achievements.swift` (ids, goals and rules must stay the same),
  `Features/Achievements/AchievementViews.swift`. Celebrated tiers are stored per device; stay quiet
  on the first run and after a backup import.
- Expected results: `Release061Tests.swift`.

### 3.9 iOS 0.6.2 (goes out with the next major feature, not on its own)
No change to sync or the backup.
- **Time left, phases, calendar**: `Models/HuntPace.swift`, `Features/Hunts/PaceAndPhases.swift`,
  `Features/Stats/HuntingCalendarView.swift`.
- **Trash**: `Models/Trash.swift`, `Features/Trash/TrashView.swift`, and the `Trash.keep` calls in `SyncStore.swift`.
  Per device. A restore keeps the item's id.
- **Share card**: `Features/Share/ShareCard.swift`.
- **Names**: `names.json`, `Models/PokemonNames.swift`; search matches the chosen language and English, plan requests stay English.
- **Scarlet/Violet**: `revision`, `weather`, `mass-outbreak`, level 0 = unknown (`shared/formats/README.md`).
- **Sandwich helper**: `sandwiches.json`, `Models/Sandwich.swift`, `Features/Sandwich/SandwichView.swift`.
- **Logos**: `game-logos.json`, `Models/GameLogos.swift`.
- **Links** from Stats → Records and the Year in Shinies highlights to the catch.
- Expected results: `Release062Tests.swift`.

### 3.10 iOS 0.6.3 to 0.6.9 (go out with the next major feature, not on its own)
No change to sync or the backup.
- **Boxes**: third Collection layout, `Features/Collection/BoxView.swift`, `CollectionFilter.pool` and `isFilled`.
- **App theme**: `Features/Themes/AppTheme.swift`; Settings → Theme → App and Hunt Screen (`HuntTheme.screenColor`).
- **Boxes in game profiles** (0.6.4): `Features/Profiles/ProfileBoxes.swift`. A box counts owned only.
- **Fill Boxes and box order options** (0.6.5): `Features/Collection/BoxFill.swift`, `DexBox.boxes`. Both options off by default.
- **All in the boxes, golden border** (0.6.6): `combined` in `CollectionView.swift`, `shinyBorder` in `BoxView.swift`; also in
  profile boxes. On by default.
- **Egg Helper** (0.6.7): `Models/EggData.swift`, `Features/Eggs/EggHelperView.swift`, `shared/data/eggs.json`, `cycles` in
  `pokedex.json`.
- **Test Mode** (0.6.7): `App/TestMode.swift`; separate data, settings, sync identity, service `_poketest._tcp`, port 47653
  (`shared/formats/sync.md`). Needed before the user can test sync between iPhone and Windows/Android in Test Mode.
- **Fixes from the 0.6.8 test report** (0.6.9), check each in Flutter: shiny-lock warnings only for Random Encounters, Soft
  Resets, Run Away and Hyperspace (`ShinyLocks.applies`); a warning for Pokémon not in the game, eggs excepted
  (`Availability.huntWarning`); `forms` in `regional-dexes.json` (`RegionalDex.pokemonID`); conflict badge and the hunt's
  Sync Conflict button; Resume Hunt asks, Mark as Completed; count fields empty instead of 0; Select starts empty; stats count
  shinies of deleted hunts; backup named after the local day.
- **All / Shiny / Normal in game profiles** (0.6.8), Grid and Boxes: `ProfileProgress(… only:)`, `BoxModePicker`. The choice is
  shared with the collection's boxes. Shiny leaves out registered marks; test in `Release065Tests.swift`.
- **0.7.0, in both layouts**: `Models/OddsStretches.swift`. `oddsSoFar` per hunt (`shared/formats/README.md`, `sync.md`), used for
  Chance by now, milestones, pace and the odds curve; the sandwich timer switches Sparkling Power (`SandwichTimer`).
- **0.7.0 layout**: `Features/Layout/` and every `testLayout` check. On by default on iOS since 0.7.2, see 3.12.
- Expected results: `Release070Tests.swift` (odds, sync, sandwich), `Release067Tests.swift`, `Release063Tests.swift`, `Release064Tests.swift`, `Release065Tests.swift`.

### 3.11 iOS 0.7.1 (goes out with the next major feature, not on its own)
- Game names in their game's color on every screen (`color` in `odds.json`, contrast-adjusted, see `GameNames.swift`); type badges.
- Where to Find: one folded row per game with its number of places. Best Odds: versions with the same method, odds and lock in one row.
- Only Generation N per save file: Profile field `newOnly?`, `dexGeneration?` in `odds.json` (rules in `shared/formats/README.md`).
- Pokémon opened from the Dex start in normal colors; from the wishlist in shiny.

### 3.12 iOS 0.7.2 (goes out with the next major feature, not on its own)
- The new layout is the default on iOS (the only one since 0.7.5, see 3.15).
- Catches: optional `oddsSoFar` in backup and sync (rules in `shared/formats/`); luck, the odds text and the Over Odds medal use it.
- − and Undo stop at the start of the phase; a logged shiny clears the area hunt's Undo.
- Add Catch: `Availability.catchGame`, `GameProfile.only`, warning when the game doesn't have the Pokémon.
- Best Odds: `bestOddsNeed` under each row, "Which game?" on shared rows. What's New covers every skipped version.
- Forms ask before discarding (`CancelButton`).

### 3.13 iOS 0.7.3 (goes out with the next major feature, not on its own)
- Mythicals count in a save file's total, its parts and boxes; Mark Box still skips them. Expected totals for every game:
  `apple/PokeTrackerTests/DexCountTests.swift`.

### 3.14 iOS 0.7.4 (goes out with the next major feature, not on its own)
- **Goal per save file**: Profile field `goal?` next to `newOnly?`; rules in `shared/formats/README.md` → Game profiles. New data
  `dex-goals.json`. Counts per game: `Release074Tests.swift`.
- **What's Missing** (Places and Evolve): new data `evolutions.json`, `Models/Evolutions.swift`, `Features/Profiles/MissingViews.swift`.
- **Dex filters**: `Features/Dex/DexFilter.swift`. Bundle the two new data files.

### 3.15 iOS 0.7.5 (goes out with the next major feature, not on its own)
- **The old layout is gone on iOS**, so the layout of 0.7.0 is now the reference for Windows and Android too: one Pokémon page with four
  actions, forms for Add Catch and Add Shiny, "Added · Undo" (`Features/Layout/QuickActions.swift`).
- **Battle, Moves, Items, Type Check, TMs**: `Models/Facts.swift`, `Models/GameData.swift`, `Features/Dex/FactViews.swift`. Bundle `facts.json` and
  `items.json`; download `learnsets/` and `items/` like the encounters. Formats: `shared/formats/README.md` → Facts, Learnsets, Items.
- **Profile field `machines?`** (TM checklist) in backup and sync. Expected values: `Release075Tests.swift`.

### 3.16 iOS 0.7.8 (goes out with the next major feature, not on its own; there is no 0.7.7)
- **Fresh data**: `Models/DataFiles.swift`, format in `shared/formats/README.md` → Versions. Bundle `versions.json`, `natures.json`, `transfers.json`.
  "Data From" and Check Now in Settings → Game Data.
- **What's Missing → Other**: `Models/MissingOther.swift`.
- **Battle Details**: six optional Record fields in backup and sync (protocol stays 4). Missing in a payload = keep the local value.
- **Where Can It Go?**: `Models/Transfers.swift`.
- Tables of random methods can have entries without `r` (hordes, DexNav): show no rate. Expected values: `Release078Tests.swift`.

### 3.17 iOS 0.7.9 (goes out with the next major feature, not on its own)
- **Plans and save files**: optional Plan field `profileIDs` in backup and sync (protocol stays 4; missing = keep the local value), a picker per game,
  the offer to add earlier catches, and the only save file preselected on import.
- **Places in plans**: `Models/PlanPlaces.swift`; `EncounterFile.places` with conditions, rate and `best`; the Safari Zone block fix in `rows`.
- **Earlier stages**: `PlanCatch` in `Features/Plans/PlanView.swift` and the `e<pokemon>.<record id>` tick keys. Expected values: `Release079Tests.swift`.

### 3.18 iOS 0.8.0 (Windows and Android join with 0.8.6)
- **Waiting to evolve**: `Models/EvolutionTargets.swift` (which targets a catch has, by game and gender; regional forms; `WaitingToEvolve`; `PlanTargets.adopt`
  moves old plan keys to the catch) and `Features/Collection/WaitingViews.swift`. Optional Record field `evolvesTo`; protocol stays 4 (missing = keep the local value).
- **Where it shows**: Collection (Grid, List, Boxes), save files, What's Missing (out of Places, on top of Evolve), route plans (catches marked anywhere).
- **Evolve**: `CatchActions.evolve` with Undo. One waiting catch: directly. Several: a choice with `WaitingRow.details`.
- **Filters in save files**: `CollectionFilter.matches(species:state:records:)`; one filter for all save files, kept on the device.
- **Facts**: new optional keys in `facts.json` (formats → Facts), `DetailsSection`, `NaturesView`, two more Dex filters, evolution steps, holders on the item page.
- **Only on the PC**: automatic backups, a dated backup each day it syncs (`AGENTS.md` → 0.8.0).
- Expected values: `Release080Tests.swift`.

### 3.19 iOS 0.8.1 (port together with 0.8.0 to 0.8.6)
- **Needs Evolution** only counts while the Pokémon can still evolve: `CaughtRecord.isWaitingToEvolve`, `Evolutions.canEvolve`. The switch is hidden at a last
  stage, Evolved To clears it there, and mass edit skips those catches. The stored mark isn't rewritten.
- **Search**: `Models/SearchText.swift`, used by every search field.
- Expected values: `testNothingLeftToEvolve` and `testSearchForgivesSpelling` in `Release080Tests.swift`.

### 3.20 iOS 0.8.2 (port together with 0.8.0 to 0.8.6)
- **Replaced in 0.9.0, see section 3.34: don't port.** Ticked rows go grey, then to a folded Completed section after 10 seconds: `PlanTicks`, `PlanView`.
  A second tap on a grey Pokémon undoes its catch or evolution without asking (`TrashUndo.Added`). What is done when the plan opens is in Completed
  at once. Nothing is saved or synced.

### 3.21 iOS 0.8.3 (port together with 0.8.0 to 0.8.6)
- **Plan → box**: a tap on a Pokémon's row opens its box (`Features/Plans/BoxPlace.swift`); only the checkbox ticks. Save file of the item's game if
  the plan links one and its Dex has the species, else the Collection's boxes. Yellow outline, opens scrolled to the box. Expected values: `BoxPlaceTests.swift`.
- **Chains**: `OddsCalculator.ahead` gives the odds of the next encounters while the chain grows; `OddsHistory` (`chance(next:)`, `expected`,
  `encounters(forChance:)`) uses it in the odds curve, pace and calculator. "Chance by now" is unchanged.
- **Never shiny**: `CollectionFilter.pool(shiny:byPokemon:)`, `RegionalDex.shinyOnly`, Dex filter No Shiny; `ShinyLocks.catchWarning` in Add Shiny,
  `WishCheck` for the wishlist.
- **Area hunt Undo**: `Models/AreaTaps.swift`, kept per device (not synced), with the step of each tap.
- **Search**: `SearchText.contains`, a match may only run into the next word from the start of a word.
- Expected values: `Release083Tests.swift`.

### 3.22 iOS 0.8.4 (port together with 0.8.0 to 0.8.6)
- **Best Odds** directly under the four buttons, three rows and Show All; the same list from New Hunt under Method (`Features/Dex/BestOdds.swift`).
- **Places**: rows in Where to Find open the place at its area, outbreaks first. Marks on place pages: `Features/Dex/PlaceOwned.swift`.
- **Stats rows** open the shiny Collection with a filter kept in memory only (`AppRouter.Visit`); the user's own filter, view and save file must not change.
- **Hunt list**: hold menu (`HuntsView.huntMenu`, `Models/HuntCounting.swift`), Hold / Resume on swipes to both sides.
- **Filters**: new optional keys in saved filters, see `shared/formats/sync.md` ("Added in 0.8.4"). Leave them out when not set.
- Expected values: `Release084Tests.swift`.

### 3.23 iOS 0.8.5 (port together with 0.8.0 to 0.8.6)
- **Collector Details** (`Models/CollectorDetails.swift`, `Features/Collection/CollectorViews.swift`): row under Battle Details in every catch form; what each
  game offers is in `CollectorScope`. Ribbons, OT, ID No. and language sit behind More until filled.
- **Trainer** section in New Profile and Edit Profile; a catch shows the save file's values as placeholders, never as its own.
- **Wish ball**: `Wish.fulfilment` needs the ball, `Wish.ball(for:)` fills it in in Found Shiny. **Share card**: the ball right of the name.
- **Battle details in sync**: check that the app takes them over from a payload, and handles `cleared` (`shared/formats/README.md`, "Added in 0.8.5").
- **Filters**: marks, ribbons, Tera type, size, alpha. New bundled data file `ribbons.json`.
- Expected values: `Release085Tests.swift`.

### 3.24 iOS and Mac 0.8.6 (builds go on `v0.8.6`)
Mac layout only: nothing to port. The Windows and Android What's New leaves it out.

### 3.25 iOS and Mac 0.8.7
- **Catch Chance** (`Models/Catching.swift`, `Features/Dex/CatchChanceView.swift`): port the formulas with their rounding; the 112 cases in `Release087Tests.swift` must match.
  Generation 8 and 9 round the power to a 32-bit float.
- **Stat Check** (`Models/StatCheck.swift`, `Features/Dex/StatCheckView.swift`): Dex tools, Pokémon page (under Stats), Battle Details with **Use These IVs**.
- **Events** (`Models/Events.swift`, `Features/Events/EventViews.swift`): list, page with Add Catch, row on the Pokémon page, **Event** switch in every catch form with
  its picker, filter `isEvent`. `CatchDraft.change(event:)` says what gets filled in. New Record field `event` (`shared/formats/README.md`, "Added in 0.8.7").
- **Herba Mystica** (`Features/Sandwich/HerbaView.swift`): row in the Sandwich helper.
- New bundled data files: `catching.json`, `events.json`, `herba.json`. The two fixes in the changelog are for the Mac and the iPhone only.

### 3.26 iOS and Mac 0.8.8
- **Presets** (`Models/HuntPreset.swift`, `Features/Hunts/PresetViews.swift`): + → Presets with Edit Presets, a row in New Hunt, Save as Preset in New Hunt and
  Edit Hunt. Game, method and bonuses, never a Pokémon. Per device; not in backups or sync.
- **Large sprites** (`Features/Dex/SpriteViewer.swift`): Normal, Compare with a line to drag, Shiny.
- **Possible Parents** (`Models/EggParents.swift`, `FactViews.swift`): on an egg move opened from a Pokémon's moves.
- **Green clock** on hunts with a running timer in the list.
- **Widgets** are for the iPhone. An Android widget isn't decided: ask the user.
- No format, data or protocol change. Expected values: `Release088Tests.swift`.

### 3.27 iOS and Mac 0.8.9
- **Format first**: optional Record field `form` (`shared/formats/README.md`, "Added in 0.8.9"). Protocol stays 4. New data files `forms.json` and `running.json`,
  changed `pokedex.json` (gender of Frillish, Jellicent, Pyroar): copy them and `versions.json` into the Flutter assets.
- **Forms and genders** (`Models/FormList.swift`): form picker on every catch form, form strip on the Pokémon page, Own Slots menu (Forms, Genders, After the
  Main Dex; off at first) in Grid, List, Boxes, save files, Fill Boxes and mass edit. Slot ids never leave the screen. Expected values: `FormTests.swift`.
- **What's Missing for shinies** (`Features/Profiles/MissingViews.swift`): new Hunts tab, Start Hunt on the rows, without always-locked Pokémon.
- **Goals** (`Models/CompletionGoal.swift`, `Features/Stats/GoalsView.swift`): under Stats, pins on the Stats screen. `GoalTests.swift`.
- **Running events** (`Models/RunningEvents.swift`, `Features/Events/RunningEventViews.swift`): top of Events, a row on Hunts with an X, reminder switch.
  `RunningEventTests.swift`. Local notifications on Windows and Android need a plugin; ask the user before leaving the reminder out.
- **Move icons** in the games' colors (`MoveKindBadge` in `FactViews.swift`), and an enlarge icon beside the sprite.

### 3.28 iOS and Mac 0.8.10
- **Format first**: optional Record field `spots` (`shared/formats/README.md`, "Added in 0.8.10"). Protocol stays 4. Keep it when a payload has none.
- Spinda's spots: rule, tables and colors in `docs/technical.md`, reference `SpindaSpots.swift` and `SpindaViews.swift`. Take over the cases of `SpindaTests.swift`.
  The row is in Add Catch, Add Shiny, the catch page and both Found a Shiny forms. **Your Patterns** on Spinda's page, and the share card uses the pattern.
- The large sprite view compares normal and shiny for never-shiny Pokémon too.

### 3.29 iOS and Mac 0.8.11
- No format or protocol change. Data: `natures.json` gained `characteristics`; copy it and `versions.json` (revision 10).
- **IV Calculator** (Stat Check renamed): `IVCheck` in `Models/StatCheck.swift`, `StatCheckView.swift`. Several readings, characteristic (Generation 4 and later), rating
  (Generation 7 and later), Hidden Power type (Generations 2 to 7).
- **EV Training**: `Models/Training.swift`, `TrainingView`. **Abilities** list and the Pokémon choice for Catch Chance and Egg Helper: `Features/Dex/ToolViews.swift`.
- Dex tools menu in three groups without titles, so it fits without scrolling.
- **Natures in color**: `Features/Collection/NatureViews.swift`. The nature of a catch and of the IV Calculator is chosen from a full list.
- Take over the cases of `ToolTests.swift`.

### 3.30 iOS and Mac 0.8.12
- No format or protocol change.
- **Hide Dynamax Adventures** is gone from Best Odds (Pokémon page and New Hunt) and now the first row of What's Missing → Hunts, only when some Pokémon there has
  Dynamax Adventures as its best method (`MissingViews.swift`). On: the next best method and its odds; Pokémon without another one are left out. The hunt button
  in Places and Other follows it too. Same setting key (`bestOddsHideDynamax`), per device. Take over the new case of `GoalTests.swift`.
- `shared/data/shiny-locks.json` is edited by hand now; its build script is gone.

### 3.31 iOS and Mac 0.8.13
- No sync or backup change. Optional new keys in `facts.json` (`x`, `r`, `k`, `growthRates`) and `names.json` (`categories`), see `shared/formats/README.md`.
- **Dex entries**: downloaded per Pokémon from PokeAPI, never bundled (`DexEntries.swift`, `DexEntryViews.swift`, `DexEntryTests.swift`).
- **Details**: Category, Generation, Hatch Time, Leveling Rate, Base Experience, feet and pounds; folded **Names**.
- **Sprite styles** `blackWhite` and `blackWhiteMoving` (`SpriteView.swift`, `AnimatedSprite.swift`, `MovingSpriteTests.swift`), exceptions in `docs/technical.md`.
- **Type color** behind the whole Pokémon page (`TypeBackground`); the four buttons are solid cards.

### 3.32 iOS and Mac 0.8.14
- No format or protocol change.
- **Large sprite view** (`SpriteViewer.swift`): the switches Male/Female (only where they look different, Meowstic, Indeedee, Basculegion and Oinkologne
  included) and Normal/Shiny side by side, below them one **Compare** button: a menu (Off, Normal and Shiny, Male and Female), or a plain on/off button without two
  genders. The compared pair's switch is hidden meanwhile and keeps its last side. `SpriteChoice` has the rules, `SpriteChoiceTests` the
  expected results. Tags over both sides name them. **Moving** (only with the moving style) shows the still
  Black/White sprites instead. Device settings `spriteCompare`, `spriteCompareGenders` and `spriteViewerMoving`.

### 3.33 iOS and Mac 0.8.15
- **New data file** `dex-forms.json`, and new optional keys: `evolves` in `pokedex.json`. Formats: `shared/formats/README.md`. Sync protocol unchanged (4).
- `pokedex.json` has 14 more forms, so totals rise: 1,158 entries. `flutter/assets` still has the old files: copy all changed ones.
- **`evolves: false`**: no evolutions, no earlier stages, never a target or a plan request's missing Pokémon, no Evolutions section.
- **Dex list** (`DexRow`): one row per species with "N Forms" (genders not counted). It shows the usual form, or the first one that fits the search and filter, and opens it.
  Battle forms fit search, type, generation and ability filters, but never Caught, Not Caught, No Shiny or a game.
- **Pokémon page**: one strip with every form and gender (`Pokedex.looks`), battle forms last. Choosing one switches sprite, types, colors, title, stats, abilities, size and EV yield.
  For a form with a Pokémon id, also catches, Best Odds, places and buttons. For a battle form those stay with `of`. The Forms section is gone. Evolutions show the same regional form.
- Abilities list the battle forms too (from `gen` on). Sprites: `FormList.usesPixel` and `FormList.stillShinies`. Normal and Shiny are offered for every form, also never-shiny ones
  (user, 2026-12-23). Tests: `DexFormTests`.

### 3.34 iOS and Mac 0.9.0 (the redesign)
Almost every screen is new. The 0.9.0 section of `CHANGELOG.md` is the full list; this section says how things work. Port from the Swift views, side by side with the app, and in
this order: data and formats, look and page parts, then tab by tab. Sync protocol unchanged (4).

**Data and formats** (`shared/formats/README.md`, `sync.md`)
- New optional fields: Record `evs` (also in `cleared`), Profile `asRegion` and `cover`, Wish `lists`. Missing = keep the local value; one that only one side has is never a conflict.
- New bundled files: `prices.json`, `ability-kinds.json`, `donuts.json`. Copy every changed file of `shared/data` into `flutter/assets` as well.
- `transfers.json` isn't used any more: **Where Can It Go?** and **Type Check** are gone. Keep the file in the repo for older versions.
- Data check: a build made before its data is on `main` compares only files with the same hash in `versions.json` (`DataUpdater.check`).
- Update notice and What's New: beside `lastSeenVersion` there is `lastSeenRelease`, written only by finished builds, so a device that ran a debug build of the same version still gets
  both (`hasNews`, `announce` in `Updates.swift`; `testWhatsNewAfterDebugBuilds`).

**Look**
- **Color / No Color** (`AppLook.swift`, per device, key `colorLook`, default on). It replaces both kinds of themes: ignore and drop `appTheme` and `huntTheme`. Color: type or game colors in facets
  at the top, near black below, also in light mode. No Color: the same layouts in system colors, light or dark. Draw only with `ink`, `box`, `track`, `dim`, `chosen`, `mark`, `gold`,
  `page`, `card`, `wash`.
- Text on type colors is dark, except on Fighting, Poison, Ghost, Dragon and Dark (`TypeShade`). Stats: HP green, Attack yellow, Defense orange, Sp. Atk turquoise, Sp. Def blue, Speed purple,
  everywhere (`StatColor`). Natures: red up, blue down. Effectiveness: 2× and 4× red, ½× and ¼× green, 0× white.
- One frame for nearly every page: `OpenPage` (colored top, content, buttons) with `DexHeading`, `OpenSegments`, `OpenChoice`, `OpenChip`, `OpenSearch`. Lists to choose from: `ChoicePage`.
- Tiles, list and folding are remembered per device, never synced.
- **Back inside a sheet** goes back one page; only the first page closes the sheet. Typed input asks before it's thrown away.

**Hunts**
- `HuntsView`, `HuntCards`: the current hunt is the running one, else the last counted. +1, timer and area buttons work right there. Undo and On Hold are in the hold menu, no swipes.
- `HuntCounterView`: a tap anywhere counts; in an area hunt only the Pokémon do. A setting turns its colors off (`HuntingSettings`).
- `NewHuntView`, `HuntEditView`, `HuntFormParts`: all methods with their odds, best first. A chosen preset folds the settings into its card. Presets as cards or tiles.
- `FoundShinyView`: Share makes a card of the catch as it would be saved, without saving. `PaceAndPhases`: phases on a line; the odds curve starts at 0.
- Phone widgets (`HuntWidgets.swift`): Hunt, Big Number, Chance, wide Hunt and Three Hunts, in the hunt's colors. Android follows with its own; a tap closes open pages first.

**Collection and save files**
- `CollectionView`, `CollectionTiles`: numbers on top, grid by region (`DexRegion`), list, scrolling boxes and **One Box at a Time**, all of them in save files too.
- `SaveFileView`, `DexPart`: grid in the game's sections. **Show As** (`asRegion`) changes only name and picture, never Dex, goal or catches (`Region.mythical`). `cover` 0 = the usual one.
- `ProfileForm`, `MissingViews` (by place or by Pokémon), `MachinesView` (TMs by place, with prices).
- `CatchTimeline` (only the last catch is open at first), `CatchPage`, `CatchFormView` (one form to add and edit), EVs in Battle Details, `StatHexagon`.
- `FilterSheet`, `MassEditView` (each field kept or set, all catches at once; a new game also clears a save file that doesn't fit), `PokemonPickerView`, `CollectorViews`, `BallAndFormPages`.
- Share card, saving right in the boxes, Spinda's arrows as a D-pad.
- `WishlistView`: several lists (`lists`), the most wanted first, bingo in colors.

**Route plans**
- `PlanView`, `PlanRows`: two looks (key `planLine`). A tick counts right away; the 10 seconds of grey and `PlanTicks` from 0.8.2 are gone. Finished stops share a Completed row where they stand.
- `PlanRequestView`: Plan Request and Paste Plan.

**Dex**
- `DexView`, `DexPage`: four tabs with their own colors. Places by region: versions with the same places are one list (`Region.sets`, `VersionPlaces`). Location page: one way at a time, each row
  with what it needs (`PlaceNeed`), shiny locks per row, those needing something else below.
- Items by kind and the page of an item (`ItemPages`), prices, moves as a table (`MoveTable`), the page of a move with effectiveness (`MovePage`), abilities by kind (`AbilityPages`), Dex entries
  on their games' colors, the filter on one page (`DexFilter`).
- The Pokémon page: big name, no cards, stats as bars or hexagon, suggested natures (`Nature.suggested`). Large sprite view: one row of buttons, the line through the whole screen.
- The moving Silicobra sprite shows Sandaconda: `FormList` keeps it still.

**Dex tools**: Effectiveness (new), IV Calculator with hexagon, EV Training with the number of battles, Natures as a chart, Catch Chance with warnings for risky moves (`Catching.swift`), Egg
Helper as a box, Odds Calculator with all methods of a game, Sandwich and Herba Mystica, Events by game, Donuts (new, `Models/Donuts.swift` is the reference for the chances).

**Stats, Settings and Sync**
- `StatsView`, `StatsParts`, `GoalsView`, `AchievementViews`, `HuntingCalendarView` (month, year and Done Today in one), `YearRecapView` with a poster.
- `SettingsView`, `SettingsPages`: six tiles. Downloads has every sprite style with its own button; styles wait for each other. `SyncSettings`: this device in the middle. `TrashView`: tiles.

**Windows** follows the Mac's arrangement where it's wide: the sidebar and an empty side page take the tab's colors, the big name stands on the page and moves into the title bar when scrolled,
sheets have their buttons on the page itself (`SheetBar.swift`), and the floating counter is in the hunt's colors.

Tests: `CatchPageTests`, `CollectionRegionTests`, `EntryLookTests`, `FilterAndMassEditTests`, `PlanRowsTests`, `RegionTests`, `SaveFileTests`, plus the changed `WishlistTests`, `CollectionTests` and
`ToolTests`. `PlanTicksTests` is gone.

### 3.35 iOS and Mac 0.9.1 (Version Exclusives)
- **Data**: `availability.json` has a new key `exclusives` (`shared/formats/README.md`), and corrected `games` lists. Data revision 21. Bundle the new file.
- `Models/Exclusives.swift`: `VersionPair.all` (from the version groups, oldest first), `start` (the pair of the last used game, else the newest), `lines` (evolution lines within the list; by the
  exact form where `evolutions.json` names it, so Galarian Farfetch'd → Sirfetch'd).
- `Features/Dex/ExclusivesView.swift`, opened from the Dex tools above Catch Chance. Colors: the first type of each box-art Pokémon. A tap on a side shows only that version in two columns.
  `VersionPair.rows` puts counterparts in one row (`counterparts` in the data); the row stays under Missing until both sides are complete.
  "Missing" = no catch whose current Pokémon is exactly this id, as in the Dex list. Completed lines are dimmed under All.
- Tests: `ExclusivesTests`. No format, backup or sync change.

### 3.36 iOS and Mac 0.9.2 (Global Search, Tools, Scarlet/Violet rates)
- **Data**: `scarlet.json` and `violet.json` (revision 3) have rates per habitat: conditions of the group `Habitat`, all with `default: false`. An app without the change below still reads them.
- `Models/Encounters.swift`: `Habitat` starts with the habitat most Pokémon are in; `need` names the habitats joined with "or" and takes the one with the best rate. `Models/Region.swift`: the rows of the
  chosen habitat don't repeat it. `Models/Training.swift`: EV Training compares habitats too.
- **Place list**: with a rate per version, the game's name stands beside its rate.
- **Poké Radar**: `EncounterFile.noGrass` and `someGrass`.
- **Share** in the hold menu (`quickMenu(… catches:)`): one catch opens its card, several open a submenu, shinies first. **Hunt Stats** switch on the card, stored per device (`shareHuntStats`), shown only if there are stats.
- **Global Search**: `Models/GlobalSearch.swift` (what is found and in which order), `Features/Search/`. Opens by pulling down on **every** page and on the counter, but **not where pulling down closes the page**
  (sheets; user's rule). No tab and no button. It is a small bar at the bottom over the dimmed page; the results panel appears above it only once something is typed. On Windows give it a menu entry and
  Ctrl+Shift+F as well. `PokemonRoute.profileID` is optional now.
- **Tools screen** (`Features/Dex/ToolsView.swift`) in place of the tools menu: a list in three groups with the running event on top; a button switches to tiles (`toolTiles`, per device).
- Moving sprites: one sheet per sprite (`SpriteAnimation`). Tests: `Release092Tests`, `MovingSpriteTests`. No format, backup or sync change.

### 3.37 iOS 0.9.3 (Customize Stats)
Reference: `Models/StatsLayout.swift`, `Features/Stats/StatsTiles.swift`, `StatsView.swift`, tests in `StatsLayoutTests.swift`. No format or protocol change.
- Setting `statsLayout`, per device, not synced, Test Mode has its own: `1;<tile>=<size>,…` with sizes `s h w l` (2, 3, 6 and 6 of six columns). Empty = the usual page. Unknown tiles are left out.
- Tiles: the kinds in `StatsLayout.Kind`, plus `goal/<goal id>` for each pinned goal after the first (for all of them without the Goals tile). `balls` and `types` are new and not on the usual page. Number tiles have no large size.
- `statsTopNumber` and `statsTopPokemon`: the big number and the Pokémon at the top.
- Editing: pencil / checkmark, hold and drag to move (the page scrolls at its edges), corner to resize by dragging or tapping, minus, Add, Change, Reset. Pulling down doesn't open the search while editing.

### 3.38 iOS 0.9.4 (own plans, names in every language, luck)
Sync protocol unchanged (4), no new backup fields. New data file `shared/data/terms.json` (revision 23, format in `shared/formats/README.md`).
- **New Plan**: reference `Models/PlanMaker.swift` (`PlanSpot`, `PlanRoute`), `Features/Plans/NewPlanView.swift`, tests in `PlanMakerTests.swift`. In the + menu of Hunts. Places come from the encounter files with what's missing in the Normal
  collection; each Pokémon goes to the first chosen stop that has it. Raids, outbreaks, swarms, the Poké Radar, in-game trades and Safari Zones are only used for what no other place has. The result is a normal plan file with one step "Route".
- **Edit Plan**: `PlanDraft` and `Features/Plans/PlanEditor.swift`, for every plan. Ticks of tasks and helpers are stored by position (`step.stop.tN`), so saving has to move them with their rows. More than six stops start folded.
- **Names**: `Models/Terms.swift`. The setting for Pokémon names now covers everything from the games; its stored key is unchanged. Lists sort by the shown name. Descriptions of moves, abilities and items download from PokeAPI when a page opens
  (`GameTexts`) and never go into the repo. Plan files and requests stay English; stop titles are only shown translated.
- **Global Search** finds moves, items, abilities and places in all languages, whatever is chosen.
- **Luck**: `Luck.ranking`, `oneIn`, `chance`, `isAtLeast`. Luckiest used the fewest encounters before. Outbreaks in Legends: Arceus show "≥" / "≤": a reset has several Pokémon, and their number isn't known. Never guess it.
- **Stats tiles** `unluckiest` and `ranking`, not on the usual page.
- **What's New** as a row in Settings, with **Older Versions** (every section of the bundled changelog).

### 3.39 iOS 0.9.5 (Nuzlocke and Soul Link)
Sync protocol unchanged (4). Optional Profile field `run`: read `shared/formats/README.md` → Runs and the paragraph in `sync.md` first, and keep it even before the screens are ported.
- Reference `Models/Run.swift`, `Features/Runs/RunView.swift`, `Features/Runs/RunForms.swift`; mirror `RunTests.swift`.
- **Start**: ⋯ → New Run in a save file, only while it has none. Then a tile above What's Missing and TMs. A deleted run stays as one without `kind`.
- **Team page**: numbers at the top, team, Next Place, the tiles Places, Graveyard and Rules, box. Hold a Pokémon for the menu. Every change offers Undo; undoing a new encounter also takes back the catch it made.
- **Encounter form**: Lives Here comes first for a new one and last when editing. Lost opened from there saves what was changed first.
- **Soul Link**: pair cards with both halves, the partner's typed in. No connection between players yet.
- Lost Pokémon stay in the collection. Rules only mark things, they never refuse anything.
- New data file `safari.json`, used by the tool in 0.9.6.

### 3.40 iOS 0.9.6 (Safari Zone)
No format, backup or sync change. Reference `Models/Safari.swift`, `Features/Dex/SafariView.swift`; mirror `SafariTests.swift`. Rules: `docs/technical.md` → Safari Zone tool, data: `shared/data/safari.json`.
- Dex → Tools → Catching → **Safari Zone**. First the zone: missing count, game, balls with − and +, caught, fled, New Visit (with Undo), Missing / All, sort (hardest, easiest, Dex order), search for more than 40 Pokémon. Each row has the chance and the best first throw.
- A Pokémon: chance to catch, Per Ball, Flees, Balls Left, Turn, one button per throw with its chance and BEST on the best, what the Pokémon does after it, Caught (opens the catch form with game and Safari Ball) and Fled (Undo), Best Pattern / Next, Turns, Compared, Where.
- HeartGold and SoulSilver: Blocks with − and + and Days Since Placed.
- The visit is saved per game and device (`safariVisits`), Test Mode has its own. Work out the chances in the background: HeartGold has about 150 Pokémon.

### 3.41 iOS 0.9.7 (Team Builder)
Backup `teams`, sync kind `team` with `kinds` in the summary (`shared/formats/README.md` → Teams, `sync.md` → Announced kinds); protocol stays 4. Reference `Models/Team.swift`, `Models/Showdown.swift`,
`Features/Teams/`; mirror `TeamTests.swift`.
- Dex → Tools → Pokémon → **Team Builder**: list with New Team and Import, team page (rows with four moves in type colors, types hit hard, Defense / Attack table with always six columns), form for one Pokémon, Showdown import and export.
- **New Team from the Collection** (`Features/Teams/TeamPick.swift`): in the view menu (grid, list, boxes) and always in a save file's menu. Pick up to six (a seventh is ignored), six places and New Team
  at the bottom; layout, All / Shiny / Normal and Fill Boxes are off meanwhile, search and filter work. The form shows the six. Catch taken: with moves, then with a level, then the first; the shown
  kind (shiny or normal) first, otherwise the other. Game: the one most catches are from. Nothing picked = an empty team.
- Save file: tile above What's Missing; its page with Still to Get and Still to Learn. Nuzlocke: Export Team in the menu.
- Global Search: Teams, by name, Pokémon and nickname. Trash with Undo; deleting a save file unlinks its teams.

### 3.42 iOS 0.9.8 (Customize)
No format, backup or sync change; saved per device (`tabBar`). Reference `Models/TabBarLayout.swift`, `Shared/TabSymbols.swift`, `Features/TabBar/`, `Features/Settings/TabBarPage.swift` and `CustomizePage.swift`, `Models/Customizing.swift`; mirror `TabBarTests.swift` and `CustomizingTests.swift`.
- Settings → **Customize**, a full-width tile at the top. Same options, words and default as iOS, with the live preview at the bottom. The user's measure: a normal user understands the menu without help.
- Codes (`TB1-…`) have to be the same on every platform, so a bar can be shared between them.
- The strip above the tabs: the active hunt counted last, gone without an active hunt and on pages without tabs. The extra button never opens a page of its own.
- Customize opens on tiles; the tab bar is the first. The others: tab shortcuts (`shortcuts`), app icon shortcuts, start page (`startPage`), page colors (`pageColors`, Color look only), Hunts page (`huntsParts`), hunt screen (`huntBoxes`), counting (vibration, sound, `newHuntStep`), hunt swipes, Pokémon page (`pokemonParts`). Same defaults as iOS; nobody who changes nothing sees a difference, except the two swipes.
- Android: app icon shortcuts are its own launcher shortcuts. Windows: the taskbar jump list; no vibration, no swipes with the mouse.
- Android: its own navigation bar with the same options. Windows has a sidebar: order, icons and colors only.

**How far each tile goes on Android** (compared with the Flutter code at 0.9.0 on 2026-12-25; read only, nothing built or tried):

| Tile | How far | On Android |
|---|---|---|
| Tab Bar | Mostly | See the list below |
| Tab Shortcuts | Fully | `NavigationBar` has no hold menu: build one. Tap Again is in `onDestinationSelected` with the open tab |
| App Icon Shortcuts | Mostly | Launcher shortcuts. Some launchers may show fewer than four. The app icon is switched with `activity-alias`, so check that the shortcuts survive a change of icon |
| Start Page | Fully | A tab, or the current hunt |
| Page Colors | Fully | Color look only, as on iOS |
| Hunts Page | Fully | Order and hidden parts of `hunts_screen.dart`; active hunts always show |
| Hunt Screen | Fully | The boxes under the number, up to seven |
| Counting | Mostly | Off, light and strong vibration feel different per phone; click sound; steps |
| Hunt Swipes | Fully | With gesture navigation a swipe from the very edge is Android's back, so start inside the row |
| Pokémon Page | Fully | Order and hidden parts of `PokemonPage` in `dex.dart` |

Tab Bar in detail:
- **The same:** ready-made bars, order, names, colors, the dot or number for active hunts, `TB1-…` codes shared with iPhones.
- **Redraw:** our own icons (Poké Balls, Pokédex, Gym Badge and the rest of `TabSymbols.swift`) with a `CustomPainter`, in line, fill and color. Apple's
  symbols get the closest Material Symbols; keep the same code numbers.
- **Build ourselves:** the strip above the tabs, the extra button and the shrinking bar. The strip needs no minimum Android version.
- **Not possible:** Apple's Liquid Glass. Android keeps its own bar with the colored pill behind the open tab. Full Color When Open works, without the sliding glass.

**Order:** port 0.9.1 to 0.9.7 first, Customize last. The Teams tab needs the Team Builder (0.9.7), and shortcuts to newer Dex tools need those tools.

### 3.43 iOS 0.9.9 (Maps)
No backup or sync change. Reference `Models/GameMaps.swift` and `Features/Maps/`; mirror `GameMapTests.swift` and the new cases in `TabBarTests.swift`. How it works: `docs/technical.md` → Pokédex data → Maps.
- **Maps** in the Dex tools, group Games. One entry per pair of games, then a page with the region (Kanto | Sevii Islands), a search over the whole game, and Towns and Cities, Routes, Places.
- **Data**: `versions.json` and one file per pair of games from `https://raw.githubusercontent.com/Louid187/poketracker-maps/main/`. Downloaded when Maps is first opened, checked against its SHA-256, newer ones with the daily
  data check. Write `versions.json` last, take only plain file names, and leave out single maps that can't be read. Also a line in the downloads in Settings, and part of Delete.
- **Pokémon**: `MapWild` joins `encounters/<game>.json` to the map: `place` and `area` say where, the ground or the thing says how. Rates are never in the maps.
- **One map**: drag, zoom, Whole Map, 2D and 3D, Levels, a door card with Go, cards for people, trainers and items, the ways to find Pokémon with their rates, tap one to light up its spots. In 3D turn with two fingers or the round button.
- **The look** is made from the data by `MapLand`: port its rules one to one, so a map looks the same everywhere. `MapScene` is Metal and has to be written anew. 2D has to save power: one picture that moves, drawn again only when needed.
- **Pull Down for Global Search** in Settings (`pullForSearch`, on by default, per device). When Search becomes the extra button, ask "Keep Pulling Down for Global Search?" with Keep and Turn Off (`TabBarLayout.addsSearch`).
- **Newest Release on GitHub** at the bottom of Settings: https://github.com/Louid187/poketracker/releases/latest.

## 4. Tests (offline only)
Mirror the Swift tests in `apple/PokeTrackerTests/ProfileTests.swift` and the updated
`CollectionTests.swift`, `LiveSyncTests.swift`, `SyncSessionTests.swift`: profile progress, import,
delete; ball list and gender rules; filter coding; luck and year recap; encounter choices and rates;
method support; shiny locks; `bestOdds` (Masuda + charm in Scarlet = 1/512); every game has a mascot;
unbreedable families (Lugia, Ditto false; Pichu, Nidoqueen breedable); protocol 3 round trips. Keep
`shared_test.dart` passing (odds vectors). No device linking in tests; the user tests linking.

## 5. Release
1. `pubspec.yaml` version 0.5.0. Copy `CHANGELOG.md` into `flutter/assets/`.
2. Add a `### Windows and Android` part to the 0.5.0 section of `CHANGELOG.md` (like 0.4.1), and
   remove the line "Windows and Android builds for 0.5.0 will be added to this release later." from
   the release notes when you attach the builds.
3. `flutter test`, then build: `tools/package_windows.ps1` → `PokeTracker-Windows-0.5.0.zip`;
   `flutter build apk --release` with the release key → `PokeTracker-Android-0.5.0.apk`.
4. Attach both to the existing release:
   `gh release upload v0.5.0 PokeTracker-Windows-0.5.0.zip PokeTracker-Android-0.5.0.apk --repo Louid187/poketracker`,
   then update its notes with the new CHANGELOG section (`gh release edit v0.5.0 --notes-file …`).
   Don't create a new tag or move `v0.5.0`.
5. `WORKLOG.md` entry (PC, your agent name and model), tick the 0.5.0 item in Open for PC, commit, push.

## 6. Prompt to paste on the PC
```
Port PokeTracker iOS 0.5.0 and 0.6.0 to the Flutter app. git pull, then read docs/port-0.5.0.md and
everything it lists under "Read first". Start with sync protocol 3 and the backup fields, then the
features in the order of section 3. The Swift code in apple/ is the reference: same screens,
names and behaviour. Offline tests only. When it's done, follow section 5 to attach the Windows
zip and Android APK to the existing v0.6.0 release (section 3.7).
```
