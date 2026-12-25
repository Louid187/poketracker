# Technical notes

Up to date as of 0.9.9

## Architecture
- SwiftUI, iOS 18+ (iPhone only, portrait) and macOS 15+. Project defined in `apple/project.yml` (XcodeGen). Repo layout and the two-machine setup: `docs/dev-setup.md`.
- Storage: SwiftData on each device with optional local network sync:
  - `Hunt`: target, game, method, `HuntSettings` (stored as JSON data), encounters, phase start,
    chain, step, timer (`elapsedSeconds` + `timerStartedAt`), completion date, notes,
    `lastShinyElapsed` (timer at the previous shiny; each shiny stores the time since then), and for
    an Area Hunt `areaName` + `slotsData` (JSON `[AreaSlot]`: Pokémon, target, rate %, count, found,
    carried-over time). `pokemonID` is then the first target (or the first Pokémon when there's none; targets are
    optional, `targetOdds` is nil without one, and shinies then aren't phases). Target odds = odds × the open targets'
    share of encounters (`Hunt.shares`: rates scaled to 100 %, unknown rates share the rest).
  - `CaughtRecord`: a Pokémon in the collection: `isShiny`, game, optional method, `foundByChance`
    (`isChance` also covers old hand-added shinies without a method), `speciesEncounters` (Area Hunt), `needsEvolution`, `dateUnknown` (date kept only for sorting), `elapsedSeconds`
    (hunt time, also for shinies added by hand), `durationUnknown`, `phaseOfPokemonID` (optional
    target of a phase), `shinyCharm`, `evolvedToPokemonID` (the collection groups by
    `currentPokemonID` = evolved form, else caught form), `currentlyInRaw` (`Location`: a game's raw
    value or "home"; nil = still in the caught game), linked to its hunt by `huntID` (or none if added by hand).
  - `RoutePlan` stores the imported file, import time and checked tasks.
  - `SyncMeta` keeps each item’s version vector, digest, deletion state and pending conflicts.
- `Models/OddsTable.swift`: loads `shared/data/odds.json` (bundled by `project.yml`).
- `Models/Game.swift`, `Models/HuntMethod.swift`: the enums; names, generation, base odds, Shiny Charm
  rolls, methods per game, chain labels and default step all come from the table. Only the SF Symbol
  per method stays in Swift.
- `Models/Odds.swift`: `OddsCalculator` evaluates the table's rules (pure functions) and `Odds`.
- `Models/Backup.swift`: JSON export/import (merge by id, never overwrites).
- `Models/DataMigration.swift`: one-time 0.2.0 fix on first launch (flag `migration.0.2.0`): old
  hand-added shinies without a method become chance finds; each hunt's shiny times, stored as the
  whole hunt time up to 0.1.6, become time since the previous shiny (sorted by date).
- `Features/Collection/CollectionFilter.swift`: `CollectionFilter` (Codable, stored per collection
  as JSON in `filter.shiny` / `filter.normal`), saved filters (`savedFilters`). The page is `FilterSheet.swift`; `CollectionFilter.chips` lists what is chosen.
- `Features/Collection/MassEditView.swift` (0.9.0): `MassChange` holds what to change, each field either kept or set, and applies it to all catches at once.
- `Features/Layout/ChoicePage.swift` (0.9.0): the page behind every list to choose from (moves, held items, tags, events, marks), with one or several choices.
- `HuntMethod.name(in:)`: random encounters are "Overworld" in open-world games (`Game.isOpenWorld`).
- `Features/`: Hunts, Collection (grid, list, boxes, mass edit, record views), Stats, Settings (sprites,
  app icon, backup). `Shared/SpriteView.swift`: sprite styles, `SpriteStore`, `SpriteDownloader`.
- Was ShinyTracker (`app.louid.shinytracker`) in 0.0.1; the 0.1.0 rename is a separate app. The
  backup format is unchanged except optional fields (`isShiny`, `needsEvolution` in 0.1.0, `dateUnknown` in 0.1.1, `durationUnknown` and `phaseOfPokemonID` in 0.1.2, `shinyCharm` in 0.1.3, `evolvedToPokemonID` in 0.1.4, `currentlyIn` in 0.1.6, `foundByChance`, `speciesEncounters` and hunt `lastShinyElapsed` / `areaName` /
  `slots` in 0.2.0). Backup `version` 2 (0.2.0); importing a version 1 backup splits its hunts' shiny
  times like the migration below. So 0.0.1
  backups import (as shiny).

## Mac app (0.8.4)
- Target `PokeTrackerMac` (macOS 15, universal, ad-hoc signed, not sandboxed) compiles all of `PokeTracker/` plus `PokeTrackerMac/`.
- `Shared/PaneStack.swift`: every tab's frame. iPhone: `NavigationStack`. Mac: `NavigationSplitView` with sidebar, list and side page. Screens use
  `PaneLink` instead of `NavigationLink(value:)`, `.pageTitle` instead of `.navigationTitle`, and keep their `navigationDestination`s in a
  `…Destinations` modifier, since on the Mac they belong to the side page.
- `PaneStack.home`: what the side page shows while nothing is opened from the list. The Collection puts the current plan there (`CurrentPlan`,
  `CollectionView.planBeside`); `PlanView` then sends a clicked Pokémon to `AppRouter.place`, and the list shows its box (`BoxPlaceView`).
- `Shared/Platform.swift`: `.appSheet` instead of `.sheet` (the Mac needs a size), `.segmented()`, `.rowButton()`, and stand-ins for iOS-only modifiers.
- Rows need IDs that are unique in the whole list: with repeated ones (indices per section), the Mac's `List` shows rows twice.
- Data: `~/Library/Application Support/PokeTracker/`. Debug builds and tests are `app.louid.poketracker.debug` with `PokeTracker Debug/`, so they
  never open the real collection. Never use SwiftData's default store on the Mac: it is one file shared by all apps that aren't sandboxed.
- Look (0.9.0): `PaneStack` colors the empty side page (`EmptySide`); a page tells the toolbar through `\.pageBar` whether its title shows and whether its buttons are black. A sheet's native
  toolbar would be a gray bar, so `Shared/SheetBar.swift` draws it on the page: `sheetButton { }` for closing (on the iPhone a toolbar item), `sheetBar(...)` for title and actions. Row switches
  need `.rowSwitch()`. Only one `.searchable` per window: a second one crashes, so pages on the side use `OpenSearch`.
- Sync platform name: `macos`. Without a paid certificate every build has a new signature, so macOS asks for the login password once per update
  before the app may read its sync key in the keychain.
- `CounterHunt.pick`: the hunt of the floating window (`NSPanel`) and the menu bar.

## Data build
`tools/build_pokedex.py` builds `shared/data/pokedex.json` (the only bundled data; `apple/project.yml` adds it to the app):

1. Blobless-clone https://github.com/PokeAPI/sprites (`git clone --filter=blob:none --sparse`);
   only its file list is read.
2. Download `pokemon`, `pokemon_species`, `pokemon_species_names`, `pokemon_forms`,
   `pokemon_form_names`, `pokemon_types`, `types` CSVs from https://github.com/PokeAPI/pokeapi `data/v2/csv`.
3. `python3 -I tools/build_pokedex.py <csv dir> <sprites clone> shared/data`

It keeps every default species plus every form that can be owned and has normal and shiny sprites in both HOME and pixel
folders (HOME has no shiny Pikachu in a cap, so that one is excused). Left out because they look exactly like the usual form: totem Pokémon, Own Tempo
Rockruff, Battle Bond Greninja, Power Construct Zygarde, Minior's meteors, the Let's Go partners. `evolves: false` marks forms that are only given away. Each entry also gets `from` (the species it evolves from, `evolves_from_species_id`);
`Pokedex.evolutions(of:)` walks these links for the Evolved To picker, so every form of a later
species is offered (Pikachu → Raichu and Alolan Raichu). Each entry has its current `types`
(for the type filter). Result: 1,158 entries (133 forms).

Forms for a while (0.8.15): `python3 -I tools/build_dex_forms.py <csv dir>` builds `shared/data/dex-forms.json` (162: 97 Mega, 2 Primal, 33 Gigantamax, 24 other, 6 Cosplay
Pikachu) with ids of their own; their stats are in `facts.json`, their full names in `names.json`. Order: `build_pokedex`, `build_dex_forms`, `build_forms`, `build_facts`, `build_names`,
`build_evolutions`, `build_availability`, `build_versions`. `Models/DexForms.swift` reads them; they never reach the Collection, hunts or totals. Koraidon's and Miraidon's
riding forms have no sprites anywhere and are left out. PokeAPI has no abilities yet for Mega Zygarde, Darkrai, Magearna (both) and Zeraora: the row is hidden.
HOME has no picture of Cosplay Pikachu, and no real shiny one of Pikachu in a cap and Stellar Terapagos: `FormList.usesPixel` takes the pixel sprite.
`FormList.stillShinies`: seven moving shinies that are a copy of the normal file.

## Sprites
- Not bundled. `SpriteStore` downloads `https://raw.githubusercontent.com/PokeAPI/sprites/master/<folder>/<id>.png`
  on first use and keeps it in `Application Support/Sprites/<style>/<normal|shiny>/<id>.png`,
  with an in-memory cache; concurrent requests for one file are merged.
- Styles: HOME (`sprites/pokemon/other/home[/shiny]`, 512 px, stored resized to 256 px) and Pixel
  (`sprites/pokemon[/shiny]`, 96 px, drawn without smoothing).
- Item pictures (0.9.0): `sprites/items/<name>.png`, kept in `Sprites/items/`. The file name comes from the English name; the exceptions (the Legends: Arceus
  balls, feathers, Upgrade, Leek, Leaf Letter, Z-Crystals with `--held`) are in `Models/ItemImages.swift`. All 690 had a picture on 2026-12-23.
- Black/White and Black/White (Moving), since 0.8.13: `sprites/pokemon/versions/generation-v/black-white[/animated][/shiny][/female]`, PNG and GIF. They cover every
  Pokémon and form; Generation 6 and later are fan-made. Exceptions in `FormList`: no second forms of 1012 and 1013, Xerneas moves under `716-active`, and the moving
  female Eevee is missing and the moving Silicobra (843) is Sandaconda's file (`hasSprite`; the still one shows; all of 650 to 1025 compared on 2026-12-24). `AnimatedSprite.swift` plays the frames with a Core Animation keyframe animation on one shared
  clock, so the app itself does no work per frame. `SpriteStyle.still` is used for grey Pokémon, share cards, widgets and Reduce Motion.
- `SpriteDownloader` fetches all 2,288 files of a style, 8 at a time, skipping files already on disk.
  It runs only while the app is open.

## App icons
- Primary `AppIcon` (shiny Gyarados) plus `AppIcon-<id>` alternates, all included via
  `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS`. Switched with `setAlternateIconName`.
- Icons are 1024 px: the shiny HOME render (from the sprites clone) at 820 px on a radial purple
  gradient with three gold sparkles, drawn by `tools/draw_icon.swift` (sprite in, icon out). The choice is `AppIcon.pokemon`. About 15 MB in total.

## Odds

### Sources
- **ShinyHunt.com**: method list and its odds engine (read from the site's JavaScript bundle; the site needs a sign-in for its pages).
- **Serebii** shiny pages for SV, Legends: Arceus, SwSh, BDSP (incl. Poké Radar table), Let's Go,
  Legends: Z-A and the general shiny page.
- Bulbapedia blocks automated access, so it was not used.

### Model
The tables are data in `shared/data/odds.json`, shared with the Windows/Android app; the format is in
`shared/formats/README.md`. The table below describes what that file encodes.

Most odds are "rolls": the game checks *n* times at 1/base, so p = 1 − (1 − 1/base)ⁿ. Base is 8192
up to Gen 5 and 4096 from Gen 6. Labels round 1/p (e.g. 3 rolls at 4096 → 1/1366).

| Game / method | Rolls / odds |
|---|---|
| Shiny Charm | +2 (B2W2, Gen 6–9), +3 (Legends: Arceus, Legends: Z-A) |
| Charm doesn't apply | BDSP except eggs; SV soft resets (fixed encounters); Max Raids; Tera Raids |
| Masuda | Gen 4: 5 rolls of 8192 (1/1638). Gen 5+: 6 rolls (+charm → 1/512 in Gen 6+) |
| Gen 2 breeding with a shiny parent | 1/64 |
| Poké Radar DPPt | table out of 65536, 1/8192 at 0 → ≈1/200 at chain 40+ |
| Poké Radar BDSP | Serebii table out of 65536, 1/4096 → 1/99 at 40+; no charm |
| Poké Radar XY | ≈ DPPt curve ×2 (≈1/100 at 40) + charm; approximate |
| Chain Fishing (XY/ORAS) | +2 per chain, max chain 20 (≈1/100) |
| Friend Safari | +4 rolls (1/819, charm 1/585) |
| Horde | per Pokémon; step is 5 |
| DexNav | base + charm only, marked ≈ (search level not tracked) |
| SOS (SM/USUM) | chain 11–20 +4, 21–30 +8, 31+ +12 |
| Ultra Wormhole | base + charm, marked ≈ (depends on distance and rarity) |
| Island Scan, Poké Pelago | base + charm |
| Let's Go Catch Combo | 11–20 +3, 21–30 +7, 31+ +11; Lure +1; charm +2 (max 1/273) |
| SwSh Number Battled | 50 +1, 100 +2, 200 +3, 300 +4, 500 +5 (max with charm 1/512) |
| Dynamax Adventures | 1/300, charm 1/100 |
| BDSP Grand Underground | Diglett bonus +1 |
| Legends: Arceus | Research Lv 10 +1, Perfect +3, charm +3, Mass Outbreak +25, Massive +12 |
| Scarlet/Violet | outbreak cleared 30+ +1, 60+ +2; Sparkling Power +1/+2/+3; charm +2 |
| Legends: Z-A | charm +3; Hyperspace Sparkling Power +1/+2/+3 |

### Where sources disagree
- **Gen 4 Masuda**: Serebii's general page says 1/2048; ShinyHunt and the commonly cited research
  give 5/8192 ≈ 1/1638. The app uses 1/1638.
- **SwSh Number Battled**: Serebii lists one extra roll from the first battle (1/2048 at 1–49,
  up to 1/455 with charm at 500+). ShinyHunt and the datamined table give +0 below 50 and max 1/512
  with charm. The app uses the datamined table. Brilliant Pokémon aura chances aren't modelled.
- **Friend Safari**: ShinyHunt uses 8 rolls (1/512); the app uses 5 rolls (1/819), the value
  most research gives.
- **Legends: Z-A charm**: Serebii's text says one extra roll, its table shows +3 (1/1024). The app uses +3.
- **XY Poké Radar**: no exact table found; approximation marked ≈.

### Not covered
Pokémon GO, Pokémon Quest, event/gift Pokémon, shiny locks (no warning when a target is shiny-locked).

## Testing
```bash
cd apple
xcodegen generate
xcodebuild build-for-testing -project PokeTracker.xcodeproj -scheme PokeTracker -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
perl -e 'alarm 240; exec @ARGV' xcodebuild test-without-building -project PokeTracker.xcodeproj -scheme PokeTracker -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'
```
`OddsTests` checks every table above against the source numbers; `HuntTests` covers the counter,
chain, phases, settings and backup round trip; `CollectionTests` covers 0.0.1 backup import, normal
records, Random Shiny and sprite URLs.

## Updates and What's New (0.3.3)
- `Features/Updates/Updates.swift`. Releases only ever happen on GitHub Releases.
- On launch (`UpdatePrompts`, attached to the root view): if the version is newer than
  `lastSeenVersion` (or `lastSeenVersion` is empty and there is data, i.e. an update from before
  0.3.3), show that version's section of the **bundled `CHANGELOG.md`** (`project.yml` adds the root
  changelog as a resource). Then, if **Check for Updates** (`checkForUpdates`, default on) is on, GET
  `api.github.com/repos/Louid187/poketracker/releases/latest` (no token; 60 requests/hour/IP) once.
  It's announced only if it's not a draft or pre-release, its version is newer, and it has an `.ipa`
  asset (a release can be iOS-only or not have the IPA yet). Versions compare numerically; anything
  after "-" is ignored.
- Other platforms do the same with their own file (`PokeTracker-Windows-*.zip`, `*.apk`).
- `lastSeenRelease` (0.9.0) is written only by finished builds: debug builds carry the number of the version they lead to, so `lastSeenVersion` alone would hide the notice and What's New.

## Pokédex data (0.5.0)
- **Maps** (0.9.9): in the public repo `Louid187/poketracker-maps`, one JSON file per pair of games (format 1, `folders` and `maps`) and `versions.json` with their SHA-256, like the one in `shared/data`.
  `MapStore` downloads them the first time Maps is opened (Application Support/Maps) and looks for newer ones with the daily data check; newer maps are used the next time Maps is opened.
  `MapLand` turns any map into triangles (nothing is drawn by hand, so new maps get the same look): trees two by two, houses cut into rectangles with one per door, their roof from the map behind the door,
  steps and waterfalls as slopes between the ground at both ends, open ground in line with a row of ledges as a ramp, every other edge steep. `MapScene` draws it with Metal; the shader is a string, because
  .metal files need an extra Xcode download. It only draws when something moves. From above the map is drawn once as a picture and only that picture moves, to save power; very close up the landscape itself is drawn.
- **Encounters**: `tools/build_encounters.py <pokeapi-csv-dir>` writes `shared/data/encounters/<game>.json`
  (format in `shared/formats/README.md`). The app downloads them from the repo's raw GitHub URL on
  first use (`EncounterStore`, Application Support/Encounters) and keeps them. PokeAPI covers Gen 2–8;
  ORAS is thin, Colosseum/XD minimal; the newer games come from another builder (next section). Two wrong
  PokeAPI rows are excluded in the builder (Tornadus/Thundurus at Team Flare HQ in B/W, New
  Mauville in Sun). Spot-checked: Black Route 3 (grass 40/20/20/10/10).
- **ORAS** (0.7.8): `python3 -I tools/build_oras.py` with Serebii's Hoenn pages, after `build_encounters.py`. Every table with rates adds up to 100.
  Serebii has no rates for hordes and DexNav Pokémon. DexNav Pokémon appear after the National Pokédex.
- **Corrections** (0.7.8): `python3 -I tools/patch_encounters.py` adds the Bug-Catching Contest (Gen 2), Tornadus and Thundurus roaming in Black and
  White, and revived fossils in X/Y and ORAS; Serebii pages in its header.
- **Order**: `build_encounters.py`, `build_oras.py`, `patch_encounters.py`, `build_availability.py`, `build_versions.py`.
- **Shiny locks**: hand-kept in `shared/data/shiny-locks.json`, first from https://www.serebii.net/games/shiny.shtml
  (read 2026-12-20). Serebii lists none for Gen 2–4 games. Its X/Y note says no legendary can be
  shiny there, which conflicts with its own X/Y list: the list is used.
- **Best Odds** uses the best settings (charm and every bonus on, longest chain). With a game's
  data downloaded, place-bound methods (SOS, hordes, raids, Dynamax Adventures, fishing, Poké Radar,
  soft resets, Friend Safari, fossils) need the data to show the Pokémon there; Ultra Wormholes and
  Poké Pelago are never claimed (no data). Breeding and Masuda are left out for families with
  `eggs: false` in `pokedex.json` (PokeAPI egg groups; Ditto and Manaphy too).
- **Box-art Pokémon**: `mascot` per game in `odds.json` (base Groudon/Kyogre for ORAS: the Primal
  forms aren't in the Pokédex).

## Wishlist, bingo, exclusives (0.6.0)
- Models `Wish` and `BingoCard` (SwiftData) in `Models/Wishlist.swift`; formats in
  `shared/formats/README.md` → Wishlist and bingo. Caught / filled states are derived, never stored.
- `WishlistView` (0.9.0): the first open wish by priority, then date, is the top of the page and left out of the list below. `WishlistView.odds` takes `BestOdds.best` in the
  wish's game, else the first unlocked row of `BestOdds.rows`; Start Hunt fills in that game and method. List or tiles: `wishTiles`.
- **Collector details** (0.8.5): stored as JSON in one property each (`CaughtRecord.collectorData`, `GameProfile.trainerData`); empty data = never used, `{}` =
  cleared, which is how clearing reaches other devices. `CollectorScope` decides what a game offers. Sizes: Serebii (Scarlet/Violet nine steps, Legends: Z-A five).
- `shared/data/ribbons.json` (bundled) by `tools/build_ribbons.py`: 53 marks and 109 ribbons, compared with Serebii's lists.
- Catches (0.9.0): `CatchTimeline` (the foldable line, in a List or an open page), `CatchPageView` (only shows; `CatchStory.steps` makes the story) and `CatchFormView` for adding and
  editing. `CatchDraft` holds the form's values; `apply(to:since:)` writes only what changed since it was opened, so sync's changes meanwhile stay.
  `CatchDetails.stats(of:in:)` gives a catch's own stats, or nil when level, nature (from Generation 3) or an IV is missing.
- `CaughtRecord.clearedDetails` (0.8.5) remembers battle details that were taken out, see `cleared` in the format.
- Sync protocol 4 adds kinds `wish` and `bingo` and the record field `tags`
  (`shared/formats/sync.md`). `SyncVersion` holds the protocol and data version in one place (0.5.0
  had a stale protocol-2 check in Bonjour discovery, so linked devices never reconnected on their own).
- `shared/data/availability.json` (bundled) by `tools/build_availability.py`: per game the Pokémon it
  can get (encounters, evolutions within the game's generation, breeding from Gen 2). Spot-checked
  against the known Gold/Silver, HeartGold/SoulSilver, Black/White, Sun/Moon and Sword/Shield
  exclusives. X/Y and ORAS are thin in PokeAPI (Friend Safari, hordes), so their hints are incomplete.
  Re-run after `build_encounters.py`. **Version exclusives** (0.9.1, key `exclusives`): all 15 pairs compared with Serebii's exclusives pages on 2026-12-24
  (`serebii.net/<game>/exclusives.shtml`). The script's tables `NOT_HERE`, `ALSO_HERE`, `BLOCKED` and `NEEDS_OTHER` hold what the encounter data gets wrong or lacks: fossils of the other
  version, swarms, evolutions tied to a version. Different from Serebii on purpose: Pokémon both versions get by in-game trade, Hidden Grotto or Dynamax Adventure aren't exclusive;
  Gigantamax and Totem forms, Shellos' seas and event raids (Walking Wake, Iron Leaves) are left out; Latias (HeartGold) and Latios (SoulSilver) are in, which Serebii doesn't list.
- Color and No Color (0.9.0): `AppLook.shared.colored` (`Features/Themes/AppLook.swift`, per device, `colorLook`, not synced; it replaced `AppTheme` and
  `HuntTheme`). Screens never use plain white, black or fixed dark boxes, but what is defined there: `Color.ink` (text on tiles), `box`, `track`, `dim`,
  `chosen`, `mark`, `gold`, `page`, `card`, `wash`, `CornerFill`, and `.look(.dark)` in place of a fixed color scheme. Check new screens in both looks, No Color in light mode too.
- Sheets (0.9.0): `appSheet` adds `SheetSwipe`, which stands before SwiftUI's presentation delegate: with a page open inside the sheet, a swipe down pops it.
  Always open sheets with `appSheet`. `tabBarHidden` adds `TabBarReturn`, which shows the tab bar with the pop instead of after it.
- Data check in a build before its release: its revision is above the repo's, so only files with the same hash there are compared (`DataUpdater.check`).
- Test mode (0.6.7): `App/TestMode.swift`. `AppData` picks the database (`TestMode/test.store`, the real one stays
  `default.store`), the UserDefaults suite (through `defaultAppStorage`), and `SyncService(test:)` its identity and channel.
  Switching rebuilds `RootView`. New code must take its defaults from `@AppStorage` or `AppData.defaults`, not `.standard`.
- Egg helper (0.6.7): `Models/EggData.swift`, `Features/Eggs/`. `cycles` in `pokedex.json` (PokeAPI `hatch_counter` of the first
  stage) times `stepsPerCycle` in `shared/data/eggs.json`. Steps per cycle 256 (Gen 2/3), 255 (Gen 4, BDSP), 257 (Gen 5 to 7), 128
  (Sword/Shield, Scarlet/Violet) from Bulbapedia, matching Serebii's rounded steps per game. Flame Body/Magma Armor halve the
  cycles from Emerald on (Bulbapedia, Veekun). Oval Charm left out: rates only confirmed for Black 2/White 2.
- Shiny and normal together (0.6.6): `boxesCombined` in UserDefaults (default on, boxes layout only). `mode` is then `.normal`
  with all records passed in; `shinyBorder` draws the border. `PokemonRecordsView(mode: nil)` lists both kinds.
- Filling boxes (0.6.5): `BoxFill.swift`. `marked` holds Pokémon ids in the collection, dex numbers in a profile. Box order
  options: `boxesByGeneration`, `boxesFormsApart` in UserDefaults, applied in `DexBox.boxes`.
- Boxes in profiles (0.6.4): `ProfileBoxes.swift`, regional order.
- Collection (0.9.0): `CollectionView.globalScreen` is one `OpenPage`; its tiles, cards, `DexRegion` (the grid's regions) and `OpenBoxes` are in
  `CollectionTiles.swift`. `OpenBoxes` is `BoxScroll` or `BoxPager` (`boxesPaged` in UserDefaults), also in save files. A plan's place is `BoxPlacePage` (`BoxPlace.swift`), a `BoxScroll` with `looking`. Unfolded regions: `collectionRegions`.
- Save files (0.9.0): `SaveFileView.swift`. `DexPart` cuts the grid into sections, regions (National Dex) or 50 numbers; `profileParts` holds what isn't folded as at the start.
  `GameProfile.asRegionRaw` shows it as its `Region` (`displayName`, `usualCover` = `Region.mythical`). `coverRaw` is a Pokémon the user chose (0 = back to the usual one).
  `ProfileForm.swift` is New Profile and Edit Profile; it works on `ProfileValues` and writes only what changed.
- Boxes (0.6.3): `BoxView.swift`. `CollectionFilter.pool` (Pokémon sections only) decides the places, `isFilled` the catches.
- Counter background: `HuntBackground(types:)`; type colours in `PokemonType.color`.

## Game colors and new-only Dex (0.7.1)
- `color` per game in `odds.json`; `Features/Games/GameNames.swift` adjusts it to at least 4.5:1 contrast on cards, light and
  dark. Use `Game.nameText` for every game name. Menus, dialogs and navigation titles can't show colors on iOS.
- `GameProfile.dex` is the Dex a save file shows: with the goal Only Generation N, `RegionalDex.only(generation:)`, which keeps the regional
  numbers. `Game.dexGeneration` is the region's generation (2 for SoulSilver). Achievements use the full Dex.
- `OddsRow.merged` joins versions of one group in Best Odds.

## Search (0.8.1)
- Every search field uses `String.matchesSearch` (`Models/SearchText.swift`): all words, in any order, without accents, spaces or punctuation (♀ and ♂ stay).

## Waiting to evolve, details (0.8.0)
- `CaughtRecord.evolutionTargetID` is what the user chose, `evolvesTo` what counts: the choice if it's still possible, or the only target there is.
  `Evolutions.targets` takes the later stages the game and gender allow, regional forms by their own line.
- `WaitingToEvolve` groups the marked catches by target; every screen draws it with `.waitingBorder`. They never count as owned.
- `CaughtRecord.isWaitingToEvolve` = marked and still able to evolve. Use it, not the stored `needsEvolution`: older catches can carry a stale mark (0.8.1).
- `PlanTargets.adopt` runs when the app becomes active and gives catches marked in a plan before 0.8.0 their target.
- Catch rate, gender, egg groups, size, EVs: PokeAPI. Items held in the wild: PokeAPI for Generation 3 to 7, `tools/held_items.json` for Generation 2, 8 and 9
  (Serebii's Pokémon pages, read 2026-12-22). Old berries are listed under today's names. Let's Go and the Legends games have none.
- Item and TM places in Colosseum and XD: `tools/orre_places.json`, from Serebii.

## Route plans: places and save files (0.7.9)
- `Models/PlanPlaces.swift` matches stop titles to location names (whole words, route lists and ranges, Safari Zone areas) and takes the ways to find
  each Pokémon from the encounter files. Evolve, breed and trade items are skipped.
- `EncounterFile.places` starts from the usual conditions and changes as few as possible; `best` is the highest rate. Safari Zone blocks swap single
  slots, the others keep their usual Pokémon.
- `Models/PlanRows.swift` (0.9.0, was `PlanTicks.swift`): a tick counts right away. `PlanRows` says which stops are finished, which is next and which share the Completed row. View state only, not saved.
- `RoutePlan.profileIDsRaw`: linked save files. `RoutePlan.evolvingKey`: an earlier stage caught for a Pokémon.

## Fresh data, details per catch, transfers (0.7.8)
- `Models/DataFiles.swift`: `DataFiles.url(name)` returns the downloaded copy of a bundled JSON file or the bundled one; every loader uses it.
  Copies are in Application Support/Data as `<name>-<hash>.json`, and `versions.json` there is written last, so a broken download never
  counts. `DataUpdater` checks once a day and once after an app update. Rules: `shared/formats/README.md` → Versions.
- Test Mode shares the downloaded data; the day of the last check is per mode.
- `Models/MissingOther.swift`: What's Missing → Other. Only Once = every place is a one-time way (gift, static, roaming, in-game trade…);
  fossils and Game Corner prizes count as repeatable. It says nothing about legendaries that come back after beating the Champion again.
- `Models/CatchDetails.swift`, `Features/Collection/CatchDetailViews.swift`: the details and their page.
- `transfers.json` (the Apple app dropped it in 0.9.0; Windows, Android and older versions still read it). Sources, read 2026-12-22: [Serebii](https://www.serebii.net/pokemonhome/transfer.shtml),
  [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Transfer), and news on
  [Legends: Z-A](https://screenrant.com/pokemon-legends-za-home-transfers-new-games-problem/),
  [FireRed and LeafGreen on Switch](https://godisageek.com/2026/10/pokemon-home-4-1-0-firered-leafgreen-support/) and
  [the end of Pokémon Bank](https://kotaku.com/pokemon-bank-shut-down-pokemon-home-transfer-2000724123).

## IV Calculator and EV Training (0.8.11)
- `IVCheck` starts with every IV and removes what doesn't fit: each reading (stat formula of `StatCheck`), the rating, then the characteristic. The characteristic
  names the highest IV and that IV modulo 5; no other IV may be higher. Ties are allowed, since the games pick one of the highest.
- Sources: characteristics from the [PokeAPI CSVs](https://github.com/PokeAPI/pokeapi) (`characteristics.csv`, `characteristic_text.csv`), the rule also on
  [Bulbapedia](https://bulbapedia.bulbagarden.net/wiki/Characteristic). Ratings (31, 30, 26–29, 16–25, 1–15, 0): [Game8](https://game8.co/games/Pokemon-Brilliant-Diamond-Shining-Pearl/archives/342351)
  and others; one [guide](https://playerassist.com/pokemon-sword-shield-unlock-iv-checker/) gives different limits and stands alone.
- `Training` uses the EV yield in `facts.json`, which is today's value for every game, and the encounter tables at their usual conditions, with the best time and season. Points per
  battle = rate × points, times 5 for hordes. Each place appears once. Only repeatable ways count (grass, surfing, fishing, hordes, overworld), not swarms or gifts.

## Share card, balls and forms (0.9.0)
`ShareCard.swift` draws the card. `UIImage.withoutMargins` cuts the empty space around a sprite, so small Pokémon aren't tiny. `BallGrid` and `FormGrid` are in
`BallAndFormPages.swift`; `BallGrid.groups` puts the balls of the game first. `BoxFillControls` (`BoxFill.swift`) is the bar while filling boxes.

## Spinda's spots (0.8.10)
`Models/SpindaSpots.swift` holds the pattern and paints it, `Features/Collection/SpindaViews.swift` shows and edits it. Nothing is downloaded for it except the
one pixel sprite (`327.png`, normal and shiny), also with the Pokémon HOME style.
- **Rule**: four spots, one byte each, x and y 0–15, minus 8, added to the spot's start point. Only fur is painted: light `E6D5A4` and shadow `CDA473` become
  `EE524A` and `BD4A31`, shiny `A4CD10` and `7B9C00`. A pixel is painted once, so spots that overlap don't get darker.
- **Shapes and start points** are the tables of Platinum, identical in HeartGold and SoulSilver, from the decompilations pret/pokeplatinum
  (`src/pokemon_sprite.c`) and pret/pokeheartgold (`src/pokepic.c`). They are made for a sprite of 80 × 80. PokeAPI's sprite of 96 × 96 is the same
  drawing, 6 pixels to the right and 8 down (checked pixel by pixel).
- **Other games**: Generation 3 has the same byte order (pret/pokeemerald, `src/pokemon.c`) but a smaller drawing and slightly different spots, so an edge can be a
  pixel off. For Generation 5 and later there is no source for the exact shapes; the number means the same. Brilliant Diamond and Shining Pearl read the bytes in reverse
  (Bulbapedia, and PKHeX blocks the transfer for that reason).
- The file is read with ImageIO in its own color space. Going through `UIImage` drawing could shift the colors, and the fur would no longer be found.

## Forms, goals, running events (0.8.9)
- `Models/FormList.swift`: forms and genders, and the **slots** for Own Slots. A slot id is `Pokémon id + 1,000,000 × index` and only exists on screen;
  `FormList.pick` turns it back before anything is saved. Collections and boxes go through `FormSlots.expand`. The Dex total of a save file stays per species.
- `tools/build_forms.py <csv-dir> <sprites-repo>` builds `forms.json` from the [PokeAPI CSVs](https://github.com/PokeAPI/pokeapi) and the sprite file list.
- What's Missing for shinies: `MissingRoute.only`, `BestOdds.best(_:in:)`, `ShinyLocks.onlyLocked`: a species is left out only if nothing but locked encounters gives it.
- `Models/CompletionGoal.swift`, `Features/Stats/GoalsView.swift`: worked out from the catches; only the pins are stored (`pinnedGoals`, per device).
- `Models/RunningEvents.swift`, `Features/Events/RunningEventViews.swift`: `running.json`, dismissed ids in `dismissedEvents` (per device). `EventReminder` plans
  local notifications each time the open events or the switch change. Codes were compared across at least two pages on 2026-12-23 (`sources` per item).
- **Poké Radar** needs grass, but the encounter data calls walking in caves the same: `EncounterFile.noGrass` lists the places without grass (0.9.2), by hand. Mt. Coronet and Stark Mountain count only where the data has Pokémon for the radar.

## Widgets, presets, egg move parents (0.8.8)
- **Widgets**: target `PokeTrackerWidget` (iPhone only). It never opens the database: `App/WidgetUpdater.swift` writes `WidgetShared/WidgetFile.swift`
  (sprite and outline as PNG, encounters, game, odds, chance and colors, for up to three hunts) into the app group whenever the app changes between
  foreground and background. Fields added in 0.9.0 are optional, so a file from an older version still loads. `colors` is empty with No Color.
- Every look is a widget kind of its own, because a widget can't have settings (see the limits below). **Never rename a kind**: placed widgets would go blank.
- A tap opens the hunt through `OpenSheets` (`Shared/SheetSwipe.swift`): it closes what lies over the tabs first, except a form that holds input.
- **App group**: a sideloading certificate may replace our group with its own, so `WidgetFile` also looks up the groups in `embedded.mobileprovision` at
  run time. Never write a certificate's group names into the repo.
- **Limits of that kind of signing**, tried with a test app on 2026-12-23: configurable widgets (`AppIntentConfiguration`) never load, so the hunt is chosen in the
  app; Live Activities stop updating about 20 seconds after leaving the app, so there are none.
- `Models/WidgetChoice.swift`: chosen hunt (`widgetHunt`, per device) and the current hunt. Links: `poketracker://hunt/<id>`.
- `Models/HuntPreset.swift`: JSON in the settings (`huntPresets`), per device, not in backups or sync. Never holds a Pokémon (user's rule, 2026-12-23).
- `Models/EggParents.swift`: shares an egg group with the mother's line and learns the move in that game's learnset; males, and from Generation 6 the
  own line's females; lines without females only through their own; Smeargle by Sketch; parents that only have it as an egg move come last.
- `Features/Dex/SpriteViewer.swift`: full-size sprites, the comparison line.

## Catch chance, stat check, events, Herba Mystica (0.8.7)
- `Models/Catching.swift`: one formula per era, written after [The Cave of Dragonflies](https://www.dragonflycave.com/mechanics/), including the games' rounding to 1/4096.
  Catch rates that changed between games are in `catching.json`. `Release087Tests` compares 112 random situations with values worked out separately.
  Known game bugs are kept (Generation 2: Moon Ball never works, Love Ball wants the same gender, Fast Ball knows three Pokémon).
- `Models/StatCheck.swift`: the stat formulas of Generation 2 and of 3 and later.
- `Models/Events.swift`, `Features/Events/EventViews.swift`; `tools/build_events.py <checkout>` reads the card files and file names of
  [Project Pokémon's Events Gallery](https://github.com/projectpokemon/EventsGallery). The cards have no dates. Only updated when the user asks.
- `Models/Herba.swift`; `tools/build_raids.py` reads Serebii's lists of [five](https://www.serebii.net/scarletviolet/teraraidbattles/5star.shtml) and
  [six star raids](https://www.serebii.net/scarletviolet/teraraidbattles/6star.shtml).
- **Wild rates for Scarlet/Violet (0.9.2)**: `python3 -I tools/build_sv_rates.py <dump-dir>` rewrites the `overworld` tables of `scarlet.json` and `violet.json`. Run it after
  `build_encounters_new.py`, then `build_availability.py` and `build_versions.py`.
  - **Source**: the games' own spawn table and spawn points as JSON in [Xzonn/PokemonSV-pkNX](https://github.com/Xzonn/PokemonSV-pkNX), read the way [pkNX](https://github.com/kwsch/pkNX) does. Two other
    copies of the table ([1](https://github.com/ZadenOwer/randomizer-tool), [2](https://github.com/XLuma/SV-Randomizer)) are the same. Only facts are taken.
  - **Method**: at a spawn point (area, habitat, level range, time) a Pokémon's rate is its weight / the sum of all weights that fit. A habitat's rate is the average over its points.
  - **Checked** against [Rotom Labs](https://rotomlabs.net/locations/scarlet-violet/south-province/area-one) for South Province (Area One), prairie and riverside: the same numbers.
    [Wild Zone](https://wildzone.com/zone/paldea-south-area-one/) uses another model and differs.
  - **Without rates**: Pokémon tied to a named spot ("Some Spots"), Kitakami, the Terarium, Area Zero and small places inside other areas: the borders of those spots aren't public.
- **Moving sprites (0.9.2)**: all frames of a sprite are on one picture, and the animation moves the visible part (`contentsRect`). With a picture per frame, each new sprite cost the main thread
  about 4 ms; now 0.2 ms. Sprites that fly past aren't loaded.

- **Global Search (0.9.2)**: `GlobalSearch` makes one list of entries (names, notes, names in other languages) and ranks them: whole name, start, start of a word, inside, then notes. Between equally good ones
  the order of `Kind` decides. Names in other languages count only when whole, or when no Pokémon fits otherwise. Both steps run off the main thread; `Facts.moves` and `abilityNames` are lazy, so they are
  made before. `SearchPull` opens it when a pull of 72 points is let go,
  on every `OpenPage` unless `inSheet` is set (all sheets go through `appSheet`, where pulling down closes the sheet). A `List` never reports its scroll phases, so a Pokémon's page watches the finger itself
  (`LetGo`), and the counter, which doesn't scroll, uses `SearchDrag`. On the iPhone the search is a clear full-screen cover: the page stays visible, dimmed. When a pull inside the search returns to it, the
  keyboard waits 0.6 s, otherwise it covers the bar.

## Stats, moves, items (0.7.5)
- **Build**: `python3 -I tools/build_facts.py <pokeapi-csv-dir>` writes `facts.json` (bundled) and `learnsets/<group>.json`; then
  `python3 -I tools/build_items.py <pokeapi-csv-dir> <item-pages-dir> <tm-lists-dir>` writes `items.json` (bundled) and `items/<game>.json`.
  Learnsets and item places are downloaded from `main` like the encounters, so they work only once pushed.
- **Sources**: PokeAPI for stats, abilities, moves, learnsets, item names and effects. 89 newer moves and some items have no text there:
  `tools/move_texts.json`, `tools/item_texts.json` (written by hand). Item and TM places are facts read from Serebii's item pages and TM lists
  (`tools/item_places.py`), gaps in `tools/tm_places.json`. The move of every TM is checked against PokeAPI while building.
- **Prices** (0.9.0): `python3 -I tools/build_prices.py <location-pages-dir> <pret-dir>` writes `prices.json` (bundled). From Generation 5 on, and for HeartGold and SoulSilver,
  the shop tables of Serebii's location pages; before that the games' own item tables and shop lists from github.com/pret. 160 of the 163 prices that PokeAPI has too are the
  same; the others are two price ranges and the Premier Ball in Legends: Z-A. Left out there: Poké Ball and Premier Ball (sources say 10 or 100, 20 or 200).
  Missing: X and Y's Lumiose City (the page is gone), the Battle Points prices of Diamond and Pearl, Join Avenue's changing stock.
- **Donuts** (0.9.0): `donuts.json` (bundled), `Models/Donuts.swift`, `Features/Donuts/DonutViews.swift`. Berry values from [Serebii](https://www.serebii.net/legendsz-a/anshasdonuts.shtml).
  The game's own steps for the powers come from [Lusamine's write-up](https://gist.github.com/Lusamine/1bf62b88ff63d705b22394a20f87ddca) and
  [Rotom Labs](https://rotomlabs.net/guide/legends-z-a-donut-mechanics); `DonutPower.chances` works them out exactly, without simulating, and `testDonuts` checks it against Rotom
  Labs' published results. The third star starts at 360 ([PsyPokes](https://www.psypokes.com/plza/mddonuts.php)). `recipes` were found by trying every mix of up to three of the seven Hyper Berries
  strongest in the goal's flavor, weighing Lv. 1 to 3 as 1 to 3. Not included: the special donuts for legendary Pokémon.
- **Known gaps**: every TM has a place since 0.8.0. The Mega Stones of the Mega Dimension DLC have no places.
- `Models/Facts.swift` (values per generation or game group), `Models/GameData.swift` (`GameDataStore` downloads to Application Support/GameData and keeps the content, which updates
  waiting screens),
  `Features/Dex/FactViews.swift` (all screens; `FactRoute` and `.factDestinations()` on each stack). Physical or special goes by type before Generation 4.

## Dex entries and more details (0.8.13)
- **Dex entries are Nintendo's own writing, so they are not in this repo.** `DexEntryStore` (`Models/DexEntries.swift`) gets them from
  `https://pokeapi.co/api/v2/pokemon-species/<dex>` when a page is opened and keeps them in `Application Support/DexEntries/<dex>.json`. Tests use made-up texts.
  Entries that differ only in spaces share a row.
- Category, growth rate and base experience (value of the newest games) are in `facts.json`, categories in other languages in `names.json`
  (`tools/build_facts.py`, `tools/build_names.py`).
- `TypeBackground` (`Features/Dex/DexEntryViews.swift`) is the type color behind the page.

## Goals, What's Missing, Dex filters (0.7.4)
- `DexGoal` / `DexGoals` (`Models/DexGoal.swift`) build and keep the Dex behind each goal; `GameProfile.dex` is the one the save
  file shows. `shared/data/dex-goals.json` is hand-kept. **Shiny Charm sources**: [Serebii's item page](https://www.serebii.net/itemdex/shinycharm.shtml)
  and game pages (Sun/Moon: 300 without Magearna and Marshadow; Legends: Arceus: research level 10 for the 237 non-Mythical
  Pokémon), and several guides for Scarlet/Violet (the 400 of Paldea, no DLC) and Legends: Z-A (Mable's research level 50, not a Dex).
  Let's Go: Serebii only says "completing the Pokédex"; the app leaves out Mew, Meltan and Melmetal as Mythicals.
- `shared/data/evolutions.json`: `python3 -I tools/build_evolutions.py <pokeapi-csv-dir> shared/data`. PokeAPI's `is_default` rows hold
  from their version on, the others only in their own version. The tool fixes gaps in the source (Wurmple, Feebas, Nosepass in
  Legends: Arceus). `Release074Tests` lists the evolutions that really don't exist in a game.
- `Features/Profiles/MissingViews.swift`: What's Missing. Best Place is `EncounterFile.bestPlace` (usual conditions, no Safari Zones), the best rate of a Pokémon `commonest`.
  The list by Pokémon (`missingByPokemon`) joins places and `MissingOther`.
- `Features/Profiles/MachinesView.swift` (0.9.0): the TMs; `MachinePlace` cuts a place into location and detail and groups by location. Per device: `machinesShown`,
  `machinesTiles`, `machinesByPlace`.
- **Place links** (0.8.4): `PlaceRoute` carries the area and save file; its destination is part of `factDestinations()`. `PlaceOwned` works out the marks.
- **Stats → Collection** (0.8.4): `AppRouter.visit` holds a title and a filter in memory. While it is set, `CollectionView` shows the shiny collection with
  it and writes none of the user's own settings. `ShinyStats.filter(…)` builds the filter so that it finds exactly the counted catches.
- `Features/Dex/BestOdds.swift` (0.8.4): the rows and the section, used by the Pokémon page and New Hunt.
- `Features/Dex/DexFilter.swift`: the Dex tab's filter, kept per device (`dexFilter`).

## Odds so far and the layout (0.7.0)
- **On a catch** (0.7.2): `CaughtRecord.oddsSoFar`, set by `recordShiny` when the phase had several odds. `countedOdds` ignores it once
  the encounters are edited. `OddsCalculator.bestOddsNeed` works out what Best Odds assumes by switching each bonus off.
- `OddsCalculator.ahead` (0.8.3): the odds of the encounters to come, as the chain grows by one each. `OddsHistory` uses it for every forecast.
- `Models/OddsStretches.swift`: a hunt saves how many encounters of the current phase were counted at which odds
  (`stretchesData`, `oddsSoFar` in backups and sync). Chance = 1 − ∏(1 − pᵢ)^nᵢ. The hunt settles the list **before** anything
  changes its odds; everything that shows a chance goes through `Hunt.history`.
- A found shiny keeps only the odds at the moment of the find, so its luck uses those for all encounters.
- `HuntCounting.add` (0.8.4) is the one way to count a tap, from the hunt screen and the hold menu of the list. Milestone banners only show in the hunt.
- `SandwichTimer` remembers the hunt and its old Sparkling Power in the defaults and restores it when the time is over, also
  after a restart of the app.
- **Layout**: `Features/Layout/QuickActions.swift` has the shared actions and menus; `CatchDraft` and `CatchFields` are the one form for adding and
  editing. The layout from before 0.7.0 was removed in 0.7.5.
- `TrashUndo` also offers Undo for added items; it waits while medals are on screen.

## Encounters of the newer games (0.6.1)
`python3 -I tools/build_encounters_new.py <source-dir>` writes BDSP, Legends: Arceus, Scarlet/Violet and
Z-A; its header lists the source files. Then run `tools/build_availability.py`.
- **Sources** (read 2026-12-21; both GPL-3.0 projects, only facts are taken, no code):
  [altissimo1.github.io](https://github.com/altissimo1/altissimo1.github.io) commit `85ab988` for BDSP grass,
  surfing, fishing and honey trees with slot rates;
  [PKHeX](https://github.com/kwsch/PKHeX) commit `64cacb5` for everything else. PKHeX lists what is
  legal where, so the wild tables of the open-world games have no rates (Scarlet/Violet get theirs from `build_sv_rates.py`).
- **Checks**: the builder compares both sources for BDSP (they agree on every location; it adds the
  daily Pokémon of the Great Marsh and Trophy Garden and Feebas from PKHeX). Version exclusives match
  [Serebii's BDSP list](https://www.serebii.net/brilliantdiamondshiningpearl/exclusives.shtml) and
  [SV list](https://www.serebii.net/scarletviolet/exclusives.shtml); the SV raid data must agree with it
  or the build stops. Every regional Dex species of the four is available in the data except
  Manaphy, Walking Wake and Iron Leaves (events). Places spot-checked: Z-A Wild Zone 1 matches Serebii; in
  Scarlet's areas Serebii lists fewer Pokémon in most, because PKHeX includes every legal spawn.
- **Limits**: Forms without their own Pokédex entry
  (Unown letters, Minior's shell) count as the base form. PKHeX entries that crossed from a
  neighbouring SV area are listed under "Near the Border" only if the area doesn't have them itself.

### Scarlet/Violet outbreaks and weather (0.6.2)
- Outbreaks: [Serebii's list](https://www.serebii.net/scarletviolet/massoutbreaks.shtml) (read 2026-12-21), as method
  `mass-outbreak` in "Mass Outbreaks (<region>)", one area per biome, version exclusives removed. It has no levels
  (0 = unknown). PKHeX's outbreak file only covers event outbreaks, so it isn't used.
- Weather: PKHeX's weather flags. They are the same for nearly every Pokémon of an area, so they describe
  the place, not the spawn: stored as `weather` on the location and never used as a condition.
- Both files have `revision` 2. Raise it in `REVISIONS` (build tool) and `EncounterStore.revisions` (app) whenever a
  file changes: the apps download newer files again, once per start.

## Sandwiches (0.6.2)
`shared/data/sandwiches.json`: recipes per type, taken as facts from the results of
[pokemon-sandwich-simulator](https://github.com/cecilbowen/pokemon-sandwich-simulator), one-filling recipes compared with
[VGC's list](https://www.videogameschronicle.com/guide/shiny-sandwich-pokemon-scarlet-and-violet-all-shiny-sandwich-recipes/).
None were cooked in the game. Outbreak rolls match
[Serebii](https://www.serebii.net/scarletviolet/massoutbreaks.shtml) (60+, Lv. 3, charm = 1 in 512.44).

## Pokémon names (0.6.2)
`python3 -I tools/build_names.py <pokeapi-csv-dir>` writes `shared/data/names.json` from PokeAPI. `PokemonEntry.displayName`
uses `PokemonNames.shared`; `englishName` is for plan requests. All 1,025 species have a name in every
language; German lacks 10 form names, Spanish, Italian and Korean 31 each (the English one is shown).

## Names from the games (0.9.4)
`python3 -I tools/build_terms.py <pokeapi-csv-dir>` writes `shared/data/terms.json` (eight languages) from PokeAPI's name tables; run it after the facts, items and encounter tools. `Terms` looks names up in the language of
`PokemonNames.shared`, and `name` on moves, items, balls, natures, games and so on goes through it; the `english…` properties are for data, plan files and matching. `SortedNames` keeps one sorted list per language.
- Without a source, so still English: ribbons and marks, leveling rates, encounter methods and conditions, weather, and many places (Legends: Arceus and Z-A above all; Chinese has the fewest).
- `GameTexts` downloads what a move, ability or item does from PokeAPI into Application Support/GameTexts. These texts are Nintendo's and never go into the repo.

## Game logos (0.6.2)
`shared/data/game-logos.json`: 11 files from Wikimedia Commons marked public domain there (simple text logos, still
trademarks), checked 2026-12-21, downloaded at run time through `Special:FilePath`. Left out: combined logos (Black/White,
BDSP), the French Diamond/Pearl logo and X/Y (its CC BY-SA licence looks wrong). No free file was found for the rest.

## Trash (0.6.2)
`TrashItem` holds a one-item `Backup`; `Trash.restore` uses the normal restore with the same id. The next sync scan
sees a changed digest and advances the version past the delete marker, so the restore travels. `SyncStore`
keeps a copy before applying a remote delete. Purged after 30 days on launch. Saved filters aren't covered.

## Achievements, milestones, Done Today (0.6.1)
- `Achievements.all` derives every value; only the highest celebrated tier per id is stored
  (UserDefaults `achievementTiers`). Ids missing there are filled in silently, so a first run, a new
  achievement in an update and a backup import don't celebrate old progress.
- `HuntMilestone` (50 %, 1×, 2×, 90 %, 3×; in order of encounters) uses `targetOdds ?? odds` over
  `phaseEncounters`. The hunt screen announces the highest new one, once per phase while it's open.
- `HuntDay` (SwiftData) is written by `Hunt.addEncounters` and `Hunt.pauseTimer`; per device, not
  synced, in the backup as `huntDays`. A running timer is added when showing the day.
- **Stats look (0.9.0)**: parts in `Features/Stats/StatsParts.swift`. `HuntingCalendarView(today:)` is month, year and Done Today in one; `HuntingYear` does the counting.
  `YearPoster` (`YearRecapView.swift`) is drawn with `ImageRenderer` at 3×, so it uses plain stacks and gets its sprites beforehand; `ShareCard.file` writes the PNG.

## Release
Every version: a GitHub Release `vX.Y.Z` with the IPA (and the Mac zip, Windows zip and APK) and that
version's CHANGELOG section as the notes. The app's update notice depends on the asset being there.
IPA: `zsh tools/package_ios.sh` (no certificate, Flarestore signs it); previous IPAs go to `ipas/archive/`.
Mac: `zsh tools/package_mac.sh`, see `docs/workflow.md`.

## Nuzlocke and Soul Link (0.9.5)
- `Models/Run.swift`: the run is JSON in `GameProfile.runData` (format: `shared/formats/README.md` → Runs), so it is one field for sync and backups. Catches are normal Records; an encounter only links to
  one by id, and works on without it. `GameProfile.run` is nil for a deleted run, `savedRun` still has it so the deletion syncs.
- `EncounterFile.ways(at:)` groups what lives at a place by way, with the best rate under any condition; so rates of one way can add up to more than 100 %.
- `Features/Runs/`: `RunView` (team, places, graveyard) and `RunForms` (encounter, lost, rules). All changes go through `RunActions`, which offers Undo.
- No data for the order of the story or level caps: no source. `nextPlace` only counts route numbers.

## Safari data (0.9.5)
`python3 -I tools/build_safari.py <folder> --fetch` writes `shared/data/safari.json`; run it after rebuilding encounters. Rates and formulas come from the games' reconstructed code:
[pokeruby](https://github.com/pret/pokeruby), [pokeemerald](https://github.com/pret/pokeemerald), [pokefirered](https://github.com/pret/pokefirered), [pokediamond](https://github.com/pret/pokediamond),
[pokeplatinum](https://github.com/pret/pokeplatinum), [pokeheartgold](https://github.com/pret/pokeheartgold). Days of the Johto blocks: [Serebii](https://www.serebii.net/heartgoldsoulsilver/safarizone.shtml).
Bait and mud do the opposite in Sinnoh and Johto; that is in the code, not a mistake. Missing: BDSP (no published code).

## Safari Zone tool (0.9.6)
- `Models/Safari.swift`: `SafariOdds` has the rules of one Pokémon in one game, `SafariSolver` (an actor) works out the best throw for every state and number of balls, with at most three throws without a ball in a row (more never helps).
  `SafariVisit` is the current visit per game (balls, caught, fled, turns, blocks), stored per device in `safariVisits`; not in backups or sync.
- **The Pokémon decides whether it flees before the throw counts**, in every generation. So bait, mud, rocks and Pokéblocks only help from the next turn on.
- Hoenn: a first Pokéblock it is curious about takes all 3 off the flee factor, and with 0 it never flees. One it likes more leaves 1. That is how the games' code works.
- Kanto: bait and rocks last 2 to 6 turns and add up to 6. The catch factor goes back to normal after being angry, but not after eating.
- Shown chances assume the best throw every turn; Compared shows every first throw followed by the best play, and throwing only balls. Tests: `SafariTests`.

## Tab bar (0.9.8)
`TabBarLayout` (saved as `tabBar`, empty = the default) drives `BarTabs`, a native `TabView`; iPhone only. What SwiftUI can't do goes through `TabMenus`, which finds the `UITabBarController`:
- Both `UITab.image` and `selectedImage` are set there. After a change they're set a few times with new pictures, since a moved tab otherwise keeps the icon of its old place.
- The color of the chosen tab's name is set on the bar, not with `.tint`: that would go on to every page and its buttons. SwiftUI puts the app's color back whenever it likes, so `TintWatch`, an empty view in the bar, hears of it and sets it again.
- The extra button is a tab that must never open: `TabGate` sits in front of SwiftUI's delegate, says no and runs the action.
- Hold menus are own context menus. Tabs are found by their place, since their names are empty on a real iPhone.
- `TabBarState.hiding` switches the strip off on pages that hide the tab bar; iOS would keep showing it.
- Codes: `TB1-`, ten digits, five symbols, the order, then own colors. The order of `TabSymbol` is part of them: only add at the end.

## Customize (0.9.8)
`Models/Customizing.swift` holds every choice with its key; all per device and read through `AppData.defaults`, so Test Mode has its own.
- `PartList` is an order saved as `tiles,active,-plans`: a minus hides, unknown parts are dropped, parts of a newer version come in after the one they usually follow. Empty = the default. Change it in one assignment: it's saved with every change.
- A page's own color stands where a type name would (`#rrggbb`), so `TypeShade` and the facets work out its shades.
- `AxisPan` is a pan that only begins along one axis, for dragging rows and swiping hunts inside a scrolling page.
- App icon shortcuts arrive in `SceneDelegate`, also when they start the app; `AppRouter` keeps the shortcut until the tabs are there.

## Teams (0.9.7)
- `Models/Team.swift`: `Team` keeps its members as JSON, one field for sync. `TeamTypes` works out the table (only abilities that stop a type completely count, such as Levitate, not ones that halve it, such as Thick Fat; Hidden Power, set damage and status moves don't hit
  hard). `TeamProgress` pairs members with catches, finds the way to a missing one and the moves still to learn. The place with the lowest level is taken as the earliest, because there is no
  order of the story; places under 5 % only when there is nothing else.
- `Models/Showdown.swift` reads and writes Showdown text in English. No level means 100. Mega forms become their base Pokémon. Generation 1 and 2 have no EVs, and their IVs count double in Showdown.
  The type of a Hidden Power isn't kept.
- Sync: `team` is the first **announced kind** (`shared/formats/sync.md`), so older versions can go on syncing everything else.
- `Features/Teams/`: `TeamViews` (list, team, save file), `TeamForms` (team, Pokémon, import, export) and `TeamPick` (picking in the Collection and save files; `pickingTeam` in the environment hides Fill Boxes). Rows of different `ForEach`es with the same number ids get mixed up in the lazy page: put each block in a
  `VStack`. Tests: `TeamTests`.

## Plans made in the app (0.9.4)
- `Models/PlanMaker.swift`: `EncounterFile.spots` lists what is missing at each place with the best way to get it. `PlanRoute` keeps the order and gives every Pokémon to the first stop that has it; `filled` picks the place with the most new Pokémon again
  and again (Fewest Places) or the one with the best rate per Pokémon (Best Rates). Special ways and Safari Zones are only used for what is left.
- `PlanDraft` is the plan while it's edited, with ids of its own. Ticks of tasks and helpers are stored by position, so `checked` writes them anew.

## Route plans (0.3.0)
- `Models/RoutePlan.swift`: `PlanFile` (steps → stops → `items` / `tasks` / `sources` / `unverified`),
  tolerant decoding (missing keys default; sources may be strings), `Game.parse` (raw value, name or
  squashed name), the `RoutePlan` model (file JSON + ticked task/helper keys `step.stop.tN` / `.hN`),
  `PlanProgress` (Dex ticks derived from Normal records by `currentPokemonID`; helpers excluded; each
  Pokémon counted once), `PlanRequest` (missing/owned + `PlanInstructions` + example), `PlanMarkdown`.
- `allowedGames` (request and plan, by name): the agent may only use these besides `game`; items
  set `game` to an allowed name, `"other"` for sources outside them. `PlanItem.target` resolves
  planGame / game / unknown (unknown → the app asks). `Game.counterparts` gives the defaults.
- The request contains **no encounter data**: the agent researches it and must cite sources and mark
  `unverified`. The app doesn't validate locations.
- `PlanImport` strips code fences / surrounding text before decoding. Paste uses `PasteButton` (a silent
  `UIPasteboard` read is blocked by iOS's paste prompt).
- `CFBundleDocumentTypes` (public.json, Alternate) + `onOpenURL` import plans opened from Files.
- `tools/md_plan_to_json.py` converts an Obsidian plan note with nested checkboxes into a plan JSON
  (used for `plans/Gen 1-2 SoulSilver Plan.json`).
- Hunts on hold: `Hunt.onHoldSince`; `setOnHold` pauses the timer. In backups since 0.3.0.

## Local sync (0.4.0)

The [wire protocol](../shared/formats/sync.md) covers discovery, membership, pairing, encrypted
frames and merge rules. The app starts Network.framework only while active and either linked or
discoverable. A manually supplied IP stays on the initiating device for reconnects. A device UUID
identifies the installation. The Ed25519 private key lives in the device-only Keychain. Unlinking
rotates the key and clears the group. The roster and discovery preference live in UserDefaults.

`SyncService` owns the listener, browser and foreground tick. `SyncPeer` reads length-prefixed
frames. `SyncPairing` and `SyncSession` drive handshake state and verify membership before
exchanging summaries. `SyncStore` compares canonical backup DTOs to saved digests and applies
batches in one SwiftData save. A missing payload digest marks a deletion. Sync metadata stays
out of exported backups. `SyncSessionTests` checks the previous schema and uses in-memory frames.
The optional `SyncSettingsUI` scheme checks Settings navigation. Device linking is tested manually.

## Live sync (0.4.1)

Protocol 2 keeps the existing Keychain identity, roster, item vectors and backup v2 format.
`SyncFields` compares canonical payloads and stores per-field versions and decrease history
on `SyncMeta`. The timer is one value consisting of accumulated seconds and an optional UTC
millisecond start. Only actions change its version. The foreground tick checks for local saves
and changes to the allowlisted defaults even when all other devices are offline.
`SyncPreferences` stages defaults until the SwiftData save succeeds. Saved filters use their
own UUIDs. Active filters never enter the sync payload. See [protocol 2](../shared/formats/sync.md#protocol-2-041)
and [shared fixtures](../shared/formats/sync-v2.json). `LiveSyncTests` uses isolated stores
and injected times without opening network connections.
