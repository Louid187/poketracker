# File formats

Up to date as of 0.8.2. The Swift code in `apple/PokeTracker/Models/` is the reference
implementation; any other app must stay compatible with it. All JSON is UTF-8, dates are ISO 8601,
games and methods are the raw names used in the Swift enums (`alphaSapphire`, `masuda`, …).

## Backup (`PokeTracker-Backup-*.json`)
Written and read by Settings → Backup. Source: `Backup.swift`.

| field | type | notes |
|---|---|---|
| `version` | int | currently 2 |
| `exportedAt` | date | |
| `hunts` | [Hunt] | id, pokemonID, game, method, settings, encounters, phaseStartEncounters, chain, increment, startedAt, lastEncounterAt?, elapsedSeconds, completedAt?, notes, lastShinyElapsed?, areaName?, slots?, onHoldSince?, profileID? |
| `shinies` | [Record] | every caught Pokémon, shiny or not (`isShiny`); id, pokemonID, game, method?, encounters, totalHuntEncounters, oddsLabel, date, elapsedSeconds, huntID?, isPhase, nickname, notes, needsEvolution?, dateUnknown?, durationUnknown?, phaseOfPokemonID?, shinyCharm?, evolvedToPokemonID?, currentlyIn?, foundByChance?, speciesEncounters?, profileID?, ball?, gender?, tags?, oddsSoFar?, level?, nature?, ability?, heldItem?, moves?, ivs?, evs?, evolvesTo? |
| `plans` | [Plan]? | id, file (a plan file, below), importedAt, checked (tick keys), profileIDs? ([UUID], 0.7.9) |
| `profiles` | [Profile]? | game profiles (0.5.0): id, game, name, createdAt, registered ([Int], species ids), newOnly?, goal?, machines? ([String]), trainer?, asRegion?, cover?, run? |
| `wishes` | [Wish]? | wishlist (0.6.0): id, pokemonID, game?, priority, notes, createdAt, ball?, lists? |
| `bingoCards` | [BingoCard]? | bingo cards (0.6.0): id, name, size, cells, game?, countFrom?, createdAt |
| `teams` | [Team]? | teams (0.9.7), see Teams |
| `huntDays` | [HuntDay]? | day log for Done Today (0.6.1): `day` ("YYYY-MM-DD", device calendar), `huntID`, `pokemonID`, `encounters`, `seconds`; at most one per day and hunt |

Added in 0.5.0 (all optional, absent = not set):
- Record `profileID`: the game profile it belongs to (its `game` must equal the profile's game).
  Hunt `profileID`: a shiny found in that hunt gets this profile.
- Record `ball`: an id from `shared/data/balls.json`. `gender`: `male`, `female` or `genderless`.
- Profile `registered`: species marked by hand as registered in that save's Dex but not owned
  (e.g. traded away). Evolution registrations are derived, never stored (see Game profiles below).

Added in 0.6.0 (optional, absent = not set; see Wishlist and bingo below):
- Record `tags`: the user's labels, trimmed, without duplicates (compared ignoring case), sorted
  case-insensitively; omitted when empty.
- `wishes` and `bingoCards`: omitted when empty.

Added in 0.6.1 (optional): `huntDays`. Per device, **not synced** (protocol unchanged). Counts +N, area
taps and Undo (never below 0 for a day) and timer runs split at midnight; not carried-over totals or
corrections in Edit. Restore keeps an existing row for the same day and hunt. Rows whose hunt is gone stay.

Added in 0.7.0 (optional): Hunt `oddsSoFar`, the **current phase** by odds: `[{odds, encounters, approximate?}]`, `odds` = chance
per encounter (0…1), `approximate` only when true, omitted when empty. Readers make it add up to `encounters` −
`phaseStartEncounters`: extra encounters get the current odds, missing ones come off the entry with the current odds, then off
the last. Write it before the odds change (settings, method, chain); empty it when a phase ends. Missing = current odds for all.

Added in 0.7.2 (optional): Shiny `oddsSoFar`, same shape as the hunt's: the found phase by odds, written only when the odds
changed during it. Use it for luck only while its encounters add up to the shiny's `encounters`; otherwise use `oddsLabel`.

Added in 0.7.1 (optional): Profile `newOnly`: true = the save file shows, and counts in its progress, only the species whose
generation is the game's `dexGeneration`, in Dex order with their regional numbers. Omitted until the user chooses; then true or
false. Missing in a payload = keep the local value. The Dex medal still needs the whole Dex.

Added in 0.7.4 (optional): Profile `goal`: what the save file shows and counts (see Game profiles). Omitted until the user
chooses. Missing in a payload = keep the local value.

Added in 0.7.5 (optional): Profile `machines`: the TMs, TRs and HMs ticked in this save file, sorted, named as in the game's `machines` (`TM01`, `TM001`
in Scarlet/Violet and Legends: Z-A). Omitted until the first tick; `[]` once all are unticked. Missing in a payload = keep the local value.

Added in 0.9.0 (optional): Record `evs`: six numbers in the order of `ivs`, −1 = not known, omitted when none is known (0–252 each, 0–255 in Generation 3 to 5; stat experience 0–65535 in
Generation 1 and 2). Never for Let's Go and Legends: Arceus. Missing in a payload = keep the local value; `cleared` can hold `evs`.

Added in 0.9.0 (optional): Profile `asRegion`: true = the save file is shown as its game's region (Johto with Celebi) instead of the game (SoulSilver with
Lugia). Only its name while `name` is empty, and its picture; Dex, goal and catches stay. Omitted until chosen. Missing in a payload = keep the local value.
`cover`: the Pokédex id shown at the top of the save file, chosen by the user; 0 = back to the usual one (the game's box art or the region's Mythical). Omitted until
chosen. Missing in a payload = keep the local value.

Added in 0.7.9: a Plan's `profileIDs`, the save files its catches go into, at most one per game. Omitted until chosen, `[]` when unlinked; an id without a
profile counts as none. `checked` can hold `e<pokemon>.<record id>`: that catch is an earlier stage meant to become this Pokémon of the plan. It counts only
while the catch has `needsEvolution`. Keep keys you don't know.

Added in 0.7.8 (optional, omitted when not known): battle details of a Record. `level` 1–100; `nature` an id from `natures.json`; `ability`,
`heldItem` and `moves` (up to 4, in order) ids from `facts.json` and `items.json`; `ivs` six numbers in the order HP, Attack, Defense,
Sp. Atk, Sp. Def, Speed (0–31, 0–15 in Generation 1 and 2), −1 = not known, omitted when none is known. Missing in a synced payload
from an older app = keep the local value.

Added in 0.8.10 (optional, omitted until used):
- Record `spots`: the spots of a Spinda (`pokemonID` 327) as eight upper-case hex digits, `""` once taken out. The pattern **as drawn**: the lowest byte is
  spot 1, in each byte the low half is x and the high half y. It equals the personality value or encryption constant, except in Brilliant Diamond and Shining
  Pearl, which read the four bytes in reverse: swap them when showing or typing the number there. A normal field in sync; missing in a payload = keep the
  local value. Anything that isn't eight hex digits is kept and not drawn.

Added in 0.8.9 (optional, omitted until used):
- Record `form`: a form id from `forms.json` (`b` for Unown B), `""` once taken out. It belongs to what the catch is **now**, so to `evolvedToPokemonID` when
  that is set. A normal field in sync; missing in a payload = keep the local value. Unknown ids are kept. No value: the form isn't known, and the catch
  counts at the Pokémon's first form. The gender stays in `gender`.

Added in 0.8.7 (optional, omitted until used):
- Record `event`: an event id from `events.json`, `other` = from an event that isn't in the list, `""` once taken out. A normal field in sync; missing in a
  payload = keep the local value. Unknown ids are kept and shown as they are. Event ids never change, since catches point to them.

Added in 0.8.5 (optional, omitted until used; each one a single field in sync, missing in a payload = keep the local value):
- Record `collector`: an object, `{}` once everything was taken out again. Its keys, all optional: `marks` and `ribbons` (sorted ids from `ribbons.json`),
  `size` (`XXXS`, `XXS`, `XS`, `S`, `M`, `L`, `XL`, `XXL`, `XXXL`), `teraType` (a type or `stellar`), `alpha` (only `true`), `place` (text), and
  `trainer`, `trainerID`, `language` where they differ from the save file's. IDs are digits as text (up to 6), because they can start with 0.
- Record `cleared`: battle details that were taken out again, as sorted payload keys (`level`, `nature`, `ability`, `heldItem`, `moves`, `ivs`, `evs`).
  Reading a payload: a value it has wins; without a value, a key in `cleared` empties the field; otherwise keep the local value. Take a key out of
  the list when the field gets a value.
- Profile `trainer`: `{name?, id?, language?}`, `{}` once cleared. Its catches show these; they are never copied onto a catch.
- Wish `ball`: a ball id, `""` once taken out. Only shinies in that ball grant the wish.
- Languages: `en`, `ja`, `fr`, `it`, `de`, `es`, `es-419`, `ko`, `zh-Hans`, `zh-Hant`.

Added in 0.8.0 (optional): Record `evolvesTo`, the Pokémon id a catch with `needsEvolution` is meant to become. Omitted until chosen; ignore it when
`needsEvolution` is off or it isn't a later stage. A Pokémon with only one possible result needs no value: readers work it out (see Evolutions). Missing in a
synced payload from an older app = keep the local value. It replaces the plan keys `e<pokemon>.<record id>`: read those for catches without a
target, and keep writing them for apps before 0.8.0.

Optional fields were added in later versions: readers must treat a missing field as its default.
Restore only adds items whose `id` isn't there yet; it never overwrites.

## Plan request (`kind: "poketracker.plan-request"`, version 1)
Made by Hunts → + → Plan Request and given to Claude. Fields: `game`, `gameName`, `scope`,
`allowedGames` (names), `missing` and `owned` (`[{id, name}]`), `instructions` (text), `planFormat`
(an example plan file). Contains no encounter data: the agent researches the route itself.

## Plan file
Returned by the agent and imported by the app, or made in the app (New Plan, Edit Plan; 0.9.4). Always in English. Source: `RoutePlan.swift` (`PlanFile`).

```
{ title, game, scope?, allowedGames?: [String], note?,
  steps: [ { title, note?,
    stops: [ { title, note?, unverified?, tasks?: [String], sources?: [String | {title?, url}],
      items: [ { pokemon, action?, role?: "helper", note?, game?, unverified? } ] } ] } ] }
```

- `action`: catch, breed, evolve, trade, gift, fossil, legendary (free text is allowed).
- `game` on an item: absent = the plan's game; an allowed game's name = caught there;
  `"other"` (or anything unknown) = the app asks which game when it's ticked.
- `role: "helper"` items (a Day Care Ditto) never count toward the collection.
- Importers take the text between the first `{` and the last `}`, so a chat reply around the JSON is fine.

## Odds table (`shared/data/odds.json`, version 1)
The only definition of games, methods and shiny odds. Apps evaluate it; they don't hard-code odds.

- `games[]`: `id` (the raw game name), `name`, `mascot` (Pokédex id of the box-art Pokémon, shown as
  the game's picture), `color` ("#RRGGBB" for the game's name; apps lighten or darken it until it's readable),
  `generation`, `dexGeneration?` (the generation new in its Dex where that differs, e.g. 2 for SoulSilver), `baseOdds` (8192 or 4096), `charmRolls`
  (0 = no Shiny Charm), `openWorld?`, and `methods[]` in display order. Each method entry:
  `method`, `charm` (does the charm change the odds here), `bonuses?` (ids below), `chainLabel?`
  (shown counter name; absent = no chain), `rule`.
- `methods[]`: `id`, `name`, `overworldName?` (used in open-world games), `chainCanBreak?`,
  `defaultIncrement?` (default 1).
- `bonuses`: `lure`, `diglettBonus` (toggle, + `rolls`), `sparklingPower` (level 0…`max`,
  `rollsPerLevel`), `researchLevel` (choice: `options[]` with `id`, `name`, `rolls`), `shinyParent`
  (toggle; when on the odds are exactly 1/`fixedOneIn`).
- `radarCurves.gen4` / `.bdsp`: odds out of 65536 for chain 0…40; higher chains use the last value.

Evaluating a hunt (`chain` below 0 counts as 0; `charm` = `charmRolls` if the entry's `charm` is true
and the hunt has the charm on, else 0; `extra` starts with the bonus rolls):

| `rule.type` | result |
|---|---|
| `rolls` | extra += `extra` (default 0) |
| `chainLinear` | extra += `perChain` × min(chain, `cap`) |
| `chainSteps` | extra += the value of the highest `[threshold, rolls]` step with chain ≥ threshold, else 0 |
| `fixed` | p = 1/`charmOneIn` if charm > 0, else 1/`oneIn` |
| `radar` | p = curve[min(chain, 40)] / 65536 × `multiplier` (default 1), + charm/4096 if `charmAddsRolls`; max 1 |

For `rolls`, `chainLinear` and `chainSteps`: p = 1 − (1 − 1/`baseOdds`)^(1 + charm + extra).
`approximate` comes from the rule (default false) and is shown as "≈". `odds-vectors.json` lists the
expected p and `approximate` for 2,890 combinations; settings keys there are `shinyCharm`, `lure`,
`diglettBonus`, `shinyParent` (bool), `sparklingPower` (int) and `researchLevel` (option id).


## Regional Dexes (`shared/data/regional-dexes.json`, version 1)
Generated by `tools/build_regional_dexes.py` from PokeAPI (`pokedexes`, `pokemon_dex_numbers`,
`pokedex_version_groups`). `games` maps a game id (odds.json) to its Dex: `{name, sections: [{id, name,
species: [national dex numbers in regional order]}]}`. A species may be in several sections; the
first one is its place. A section may have `forms`: national dex number → Pokémon id, for species where the game
means a regional form (0.6.9); show and add that form, any form still counts. Games without a regional Dex (Colosseum, XD) are absent.
`mythical`: species ids of Mythical Pokémon. They count like any other species (since iOS 0.7.3; before
that they were left out of the total). Apps only mark them, and leave them out of Mark Box.

## Game profiles (0.5.0)
A profile is one save file of one game. Rules every app follows:
- A record with `profileID` is a normal catch: it counts in the global collection like any other.
  Global records without `profileID` never count in a profile.
- For each species of the profile's regional Dex:
  - **Owned**: a record in the profile whose current form (`evolvedToPokemonID ?? pokemonID`) is that
    species (any form) and whose `currentlyIn` is absent (still in that game).
  - **Registered**: not owned, but a profile record's caught form, current form or a form between
    them in the evolution chain is that species, or a profile record was moved out (`currentlyIn`
    set), or the species is in the profile's `registered` list.
  - Otherwise missing. Progress = (owned + registered) / Dex size, Mythicals included; owned is shown
    on its own too.
- Deleting a profile keeps its records and clears their `profileID`.
- **Goal** (0.7.4) replaces the regional Dex above with another list of species. `goal` is one of:
  - `regional`: the whole regional Dex (the default).
  - `charm`: the Dex named in `dex-goals.json` → `charm`, without Mythicals. Not offered for games without an entry.
  - `part:<section id>`: one section of the regional Dex. Offered when there are several; not for the one `charm` already is.
  - `new`: only the game's `dexGeneration`, as with `newOnly`.
  - `national`: species 1 to `dex-goals.json` → `national`, numbered by National Dex; a species of the regional Dex keeps the form it
    has there. Offered when it's more than the regional Dex.
- Apps before 0.7.4 only know `newOnly`, so write both: `goal: "new"` with `newOnly: true`; any other goal with `newOnly: false` if
  it was true. Reading: `newOnly: true` wins over `goal`; `goal: "new"` without it, or a goal the game doesn't have, means `regional`.

### Runs (0.9.5)
A profile's optional `run` is its Nuzlocke or Soul Link. Omitted until one was started; a deleted one stays as a run without `kind`
(`{"encounters": [], "rules": [], "team": []}`), so other devices delete it too. Missing in a payload = keep the local value. One run per profile.
- `kind`: `nuzlocke` or `soulLink`.
- `rules`: ids of the rules that are on, sorted: `first`, `faint`, `nicknames`, `duplicates`, `shinies`, `levelCap`, `noItems`, `setMode`, `types` (only
  offered in a Soul Link). A new run starts with the first five. `cap`: the level, only used while `levelCap` is on.
- `encounters`, oldest first: `{id, place, result, pokemon?, record?, lost?, partner?}`. `place` is the English name from the encounter file, or typed.
  `result`: `caught`, `missed` or `none` (nothing was met). `pokemon`: the id it was met as. `record`: the id of its normal catch in the profile; nickname, level,
  gender and what it is now come from there. Without the record the encounter stays, with `pokemon`.
  - `lost`: `{to: trainer | wild | other, name?, level?, place?, note?}`. Dying only marks it here: the catch stays in the collection.
  - `partner` (Soul Link): `{result, pokemon?, nickname?, level?}`, the partner's half of the pair, typed in by the user. Missing = not typed in yet.
- `team`: ids of up to six encounters.
- `partner`: `{name, game}`, kept when the kind is changed to `nuzlocke`.
- **Alive** = caught, not lost, and in a Soul Link the partner's half isn't `missed` or `none`. Losing one half loses the pair. Only the living are in the team.
- **No Duplicates** counts the whole evolution family of every caught Pokémon, lost ones too.
- **Next place**: the route numbered one higher than the last route met, if the game has it and it is free. There is no list of the story's order.

## Teams (0.9.7)
`{id, name, game, profile?, currentSince?, members, createdAt}`. `name` may be empty (shown as "Team"). `profile`: the save file it belongs to; its `game` is then the
profile's. `currentSince`: when it became the save file's team. The current team of a save file is the one with the latest `currentSince`, without any the newest one.
- `members`, up to six in order: `{id, pokemon, nickname?, shiny?, gender?, level?, nature?, ability?, item?, moves?, ivs?, evs?, tera?, record?}`. Values and ids are those of a Record's
  battle details; `tera` is a type or `stellar`; `record` the catch it was filled in from.
- A member is **not** a catch and never counts as one. It is in the team once the collection (in the save file, if there is one) has a catch that is this Pokémon now and hasn't moved
  to another game or HOME, shiny if the member is; every catch counts for one member.
- A deleted save file leaves its teams behind without `profile`.

## Safari Zones (`shared/data/safari.json`, 0.9.5)
Built by `tools/build_safari.py`; read by the Safari Zone tool (0.9.6). The Pokémon decides whether it flees **before** a throw counts, so a throw only changes the next turn. `games`: game id → `{rules, pokemon}`, `pokemon`: Pokémon id → `[catch rate, flee rate]`
(only `[catch rate]` in Hoenn, where everyone starts the same). `rules` says how a throw works per set of games:
- `balls`: how many you get. `scale` `[a, b]` (Hoenn, Kanto): the game's catch factor = rate × a / b, rounded down.
- `hoenn`: flee factor `startFlee`, chance per turn = factor × `fleePercent` %, at most `max`. Going near adds `nearCatch` and `nearFlee` (first, second, … time). A Pokéblock lowers the flee factor
  (`pokeblock`: by how much it likes it; first, second, third block). At 0 it never flees; only a drop past 0 leaves 1.
- `kanto`: flee factor from the flee rate, at least `minFlee`, chance = factor × `fleePercent` %. A rock multiplies it by `rockFlee` (at most `max`), bait divides it by `baitFlee`, for `turns` turns.
- `sinnoh`, `johto`: catch and flee rate each have a stage from −6 to +6; `stages` are the multipliers `[numerator, denominator]`. `bait` and `mud`: what `always` changes and what
  changes in `oftenPercent` % of throws. The two are swapped between Sinnoh and Johto. Flee chance per turn = (flee rate × stage + 1) / 255.
- `johto` (top level): the Safari Zone's `blocks` per type, the most you can place, the `days` after which blocks of a type count more, and the area sets.
- Brilliant Diamond and Shining Pearl are missing: there is no source for how theirs works.

## Dex goals (`shared/data/dex-goals.json`, version 1, 0.7.4)
Hand-kept. `national`: game id → last National Dex number. `charm`: game id → `national`, `regional` or a section id.

## Evolutions (`shared/data/evolutions.json`, version 1, 0.7.4)
`evolutions`: `[{to, from, how, gender?, games?}]`. `to` is a species, `from` the Pokémon ids (forms) that evolve this way, `how` the text to
show, `gender` "m" or "f" if only that one does, `games` the game ids it holds in (absent = every game that has the Pokémon).
Several entries for the same `to` and `from` are alternatives.

## Facts (`shared/data/facts.json`, version 1, 0.7.5)
Built by `tools/build_facts.py`; bundled. "Group" is a set of games with the same moves (`groups`: `[{id, games}]`, oldest first).
- `groups`: also `generation`. `types`: type → the generation it came in. `chart`: attacker → defender → damage in percent, only what isn't 100.
  `chartPast`: `[attacker, defender, percent, last generation]` for values that were different before.
- `pokemon`: Pokémon id → `s` (HP, Attack, Defense, Sp. Atk, Sp. Def, Speed), `a` (slot → ability id; slot 3 is the hidden one), `l` (indexes of the
  groups that have a learnset for it), `past`: older values, each with `g`, the **last generation** it applied to; `s` in there goes by index, ability 0 = none.
  Since 0.8.0 also `c` catch rate, `f` females in eighths (-1 = genderless), `e` egg group ids (`eggGroups`: id → name), `h` height in decimetres, `w` weight in
  hectograms, `y` EVs it gives (stat index → points), `i` items held in the wild: `[item id, percent, [indexes into games]]`. All of today's games; optional for readers.
  Since 0.8.13 also `x` base experience, `r` growth rate id (`growthRates`: id → name), `k` category in English. Optional for readers.
- `abilities`: id → `n` name, `g` generation, `d` text. `moves`: id → `n` name, `t` type, `c` physical/special/status, `g` generation, `p` power, `a` accuracy, `pp`,
  `o` priority, `e` effect chance, `d` text, `l` indexes of the groups that have it, `past`: older values, each with `u`; groups with an index **below** `u` use them.
- Before Generation 4, physical or special depends on the move's type. Abilities start in Generation 3; Let's Go, Legends: Arceus and Legends: Z-A have none.
- `Models/Facts.swift` is the reference reader, `Release075Tests.swift` has expected values.

## Learnsets (`shared/data/learnsets/<group>.json`, 0.7.5)
Downloaded. `pokemon`: id → `l` (`[level, move]`), `m` machine, `e` egg, `t` tutor, `r` reminder, `f` form change, `s` shadow (move ids). `machines`: name → move id.
Egg moves belong to the first stage of a line.

## Items (`shared/data/items.json` and `shared/data/items/<game>.json`, 0.7.5)
`items.json` (bundled): `games` and `items`: `[{id, n name, k kind, d text, g}]`, `g` = indexes into `games` that have places for it.
The file per game (downloaded): `items`: item id → `{l, s}`, `machines`: name → `{m move id, l, s}`; `l` = places, `s` = shops or crafting cost, both lists of text and optional.

## Prices (`shared/data/prices.json`, 0.9.0)
Bundled. Game group (the id in `facts.json`) → item id or machine name → list of prices: a number is money, a text has its currency (`"48 BP"`, `"7,500 Coins"`,
`"10,000–20,000 ₽"` where shops differ and none is the usual one). No entry = not sold, or not known. Colosseum and XD have theirs in the places of `items/<game>.json`.

## Ability kinds (`shared/data/ability-kinds.json`, 0.9.0)
Bundled, edited by hand. Kind (`weather`, `damage`, `stats`, `protection`, `status`, `healing`, `items`, `forms`, `switching`, `other`) → ability ids of `facts.json`.
Every ability is in one kind, by its main effect; one that needs weather or terrain is in `weather`. An id in none counts as `other`: add new abilities here.

## Donuts (`shared/data/donuts.json`, 0.9.0)
Bundled. `flavors` in the order used everywhere, `stars`: flavor score for each star. `berries[]`: `n` name, `f` the five flavors, `l` levels, `c` calories. `recipes`: power → number of
berries → berry name → count; a missing number of berries can't give that power. `Models/Donuts.swift` is the reference for the chances.

## Balls (`shared/data/balls.json`)
`balls[]`: `id`, `name`, `sprite` (path in github.com/PokeAPI/sprites, downloaded with the sprites), in picker order. Ids are stored on records; unknown ids show as the raw id.

## Marks and ribbons (`shared/data/ribbons.json`, 0.8.5)
`marks[]`: `{id, name, games}`, `games` = the games that give it. `ribbons[]`: `{id, name, generation}`, `generation` = the one it came with. Built by
`tools/build_ribbons.py`. A catch is offered the marks of the game it was caught in and the one it is in now (all in Pokémon HOME), and the ribbons up to the
newest generation it has been in; none in Generation 2 and Let's Go. Unknown ids show as they are.

## Events (`shared/data/events.json`, 0.8.7)
`games` = game ids; `events[]`: `id`, `p` Pokémon id, `g` indexes into `games`, `n` name ("" = none), and optional: `s` 1 = shiny, `e` 1 = egg, `o` trainer by language
(`all` = the same everywhere), `i` ID numbers, `v` levels, `b` ball id, `l` languages (left out = all). Without `o` it gets your own name (Generation 2 and 3: not
known). Sorted by generation, newest first, then Dex number. Built by `tools/build_events.py`.

## Catch rates (`shared/data/catching.json`, 0.8.7)
`eras` = groups of games, oldest first. `rates`: species → `[[last era, rate], …]`: the first entry whose era is the game's or later counts. Species or eras without an
entry use the catch rate in `facts.json`.

## Herba Mystica (`shared/data/herba.json`, 0.8.7)
`kinds`; `chance` = percent per kind by stars; `raids[]`: `p` Pokémon id, `s` stars, `a` area (`paldea`, `kitakami`, `terarium`), `k` indexes into `kinds`, `g` only in this game.
Built by `tools/build_raids.py`.

## Encounters (`shared/data/encounters/<game>.json`, 0.5.0)
Where each Pokémon appears, per game. Built by `tools/build_encounters.py` from PokeAPI's CSVs
(Gen 2–8 incl. Sword/Shield DLC; ORAS thin; Colosseum/XD minimal) and, since 0.6.1, by
`tools/build_encounters_new.py` for Brilliant Diamond/Shining Pearl, Legends: Arceus, Scarlet/Violet and
Legends: Z-A (method ids of our own, e.g. `overworld`, `alpha`, `mass-outbreak`, `tera-raid`,
`grand-underground`, `hyperspace`). A random table without `s`/`r` has **no known rates**: show no rate,
Start Area Hunt still works. Not bundled: apps download a game's file
from `https://raw.githubusercontent.com/Louid187/poketracker/main/shared/data/encounters/<game>.json`
when it is first needed (or all at once from Settings → Encounter Data) and keep it.

- `game`, `source`, `revision?` (missing = 1; goes up when the file changes: download it again).
Since 0.7.8 Omega Ruby and Alpha Sapphire come from `tools/build_oras.py` (methods `dexnav` and `soaring` are our own), and
`tools/patch_encounters.py` adds what PokeAPI leaves out (method `bug-contest`). Horde and DexNav tables there have no `s`/`r`.

- `methods`: PokeAPI method id → `{name, random}`. `random` = a random pick from a table (grass,
  fishing, SOS…): these tables get rates. Others (gift, static, trade…) only list Pokémon and levels.
- `conditions`: condition id → `{name, group, default}` (only the ones the file uses).
- `locations[]`: `{name, areas[], weather?}` (`weather`: what the place can have, Scarlet/Violet only, not a condition); area `{name, tables[]}` (`name` "" = the whole location);
  table `{method, entries[]}`; entry `{p, min, max, s?, r?, c?}`: Pokémon id, levels, slot and its
  rarity (random tables only), conditions that must all hold. `min` and `max` 0 = level unknown: show none.

Evaluating a table:
1. **Choices**: a condition group is a choice when one of its used conditions has `default: false`.
   Options are the group's used conditions; a group with a single, non-default condition also gets
   "None". Start value: the default condition, else "None" if offered, else the first. The group `Habitat` (Scarlet/Violet, since 0.9.2) starts with
   the habitat that has the most Pokémon.
2. An entry applies when each of its conditions is in a non-choice group or is the chosen value.
3. Rates (random tables): group the applying entries by slot; each slot adds its rarity to the total
   and splits it evenly between its entries. Rate = Pokémon's share / total × 100.
4. Levels: min and max over the applying entries.

## Versions (`shared/data/versions.json`, version 1, 0.7.8)
What the files on `main` are, so apps fetch only what changed. Built by `python3 -I tools/build_versions.py` (`--check` only checks): **run it after every
change in `shared/data/` and before pushing**. `format`, `revision` (goes up with every change), `date` (`YYYY-MM-DD`), `files`: path below
`shared/data/` → SHA-256 of the file. Apps bundle the list of their own build and check
`https://raw.githubusercontent.com/Louid187/poketracker/main/shared/data/versions.json` at most once a day, only with Check for Updates on.
- A bundled file whose hash differs is downloaded, must match its hash and be readable, and is used from the next start. If one fails, nothing changes.
- A per-game file (encounters, learnsets, items) that's already downloaded and differs is downloaded again and used right away.
- An app whose bundled `revision` is higher than the downloaded one uses its bundled files.
- Never change a file's format in a way older apps can't read: they would download it too.

## Natures (`shared/data/natures.json`, 0.7.8)
`natures[]`: `{id, name, up?, down?}`, `up`/`down` = index of the stat that is 10 % higher or lower (0 HP … 5 Speed), missing for neutral ones.
Since 0.8.11 also `characteristics`: per stat (same order) five lines, by the highest IV modulo 5. Optional: apps must work without it.

## Forms for a while (`shared/data/dex-forms.json`, 0.8.15)
Built by `tools/build_dex_forms.py`. Mega, Primal, Gigantamax and other battle forms, and Cosplay Pikachu. Only for the Pokémon page: never a catch, slot, hunt or part of a total,
and never written to backups or sync. `forms`: list with the fields of `pokedex.json` plus `kind` (`mega`, `primal`, `gmax`, `battle`, `costume`), `title` (full English name),
`form` (short name), `of` (the Pokémon id it belongs to), `gen` (generation that brought it) and, where the sprite file isn't named after the id, `sprite`. Those have made-up
ids from 100000 on, and use the facts of `of`. Stats and abilities are in `facts.json` by id; moves are those of `of`. `names.json` has their full names under `forms`.

## Forms (`shared/data/forms.json`, 0.8.9)
Built by `tools/build_forms.py` from the PokeAPI CSVs and the sprites repo. Forms that only look different; regional forms and the like have Pokémon ids of
their own in `pokedex.json`. `forms`: Pokémon id → list of `{id, name, gen?, home?, pixel?}`, the first one being what the Pokémon's own sprite shows. `gen` =
first generation it exists in, `home`/`pixel` = sprite file name where it isn't the usual one. `genders`: Pokémon ids whose female looks different (sprites in
the `female` folder, Generation 4 and later). `homeOnly`, `pixelOnly`: sprites that exist in one style only. Spinda is left out on purpose; its
spots are the Record field `spots`.
**Slots**: with Own Slots on, an app may give each form a place. The place's id (`Pokémon id + 1,000,000 × form index`, female = index 1) is only for the
screen and must never be saved, exported or synced.

## Running events (`shared/data/running.json`, 0.8.9)
Written by hand, only when the user asks for it. `checked`: day of the last look. `items[]`: `{id, title, games, how, start, end, sources}` and optionally
`pokemon`, `shiny`, `event` (id in `events.json`) and `code`. `start` and `end` are UTC; show the end as a UTC day. No `pokemon` = a gift of items. Remove
items once they are over, and never reuse an `id`: devices remember the ones that were dismissed.

## Transfers (`shared/data/transfers.json`, 0.7.8)
Hand-kept. Which games a Pokémon can move between. `places[]`: `{id, name?, games}`: games that trade with each other, or an app (`name`).
`moves[]`: `{from, to, via, until?, note?, start?, without?}`: one direction only; `until` = last day; `start` = only for Pokémon caught in the
`from` games; `without` = species that can't take it. The app takes the shortest way, offers only games that have the Pokémon, and says "there
and back" when a way back exists. Pokémon HOME is three places, because Pokémon from Let's Go and Legends: Z-A follow other rules there.

## Wishlist and bingo (0.6.0)
- **Wish**: `id`, `pokemonID` (Pokédex id, forms allowed), `game` (optional game id: only shinies
  from that game count), `priority` (`high`, `medium`, `low`), `notes`, `createdAt`.
  It shows as **Caught** once a shiny record exists with `pokemonID` or `evolvedToPokemonID` equal to
  the wish's Pokémon, `date` later than `createdAt`, not `dateUnknown`, and (if set) the same game.
  Nothing about it is stored: it's derived every time.
- Wish `lists` (0.9.0, optional): names of the user's lists it is on, cleaned up like `tags` (trimmed, no duplicates ignoring case, sorted). Omitted
  until it was on one, `[]` once off all of them; missing in a payload = keep the local value. A wish exists once, whichever lists show it, and
  "All" shows every wish. The lists themselves aren't stored anywhere else: a list without a wish is kept on the device only. Renaming or
  deleting a list changes its wishes; deleting it keeps them.
- **BingoCard**: `id`, `name`, `size` (3, 4 or 5), `cells` (size × size Pokédex ids, row by row;
  `0` = free cell), `game` (optional: only shinies from that game count), `countFrom` (optional date:
  only shinies dated on or after it count, `dateUnknown` ones never; absent = all shinies), `createdAt`.
  A cell is filled when a counting shiny record has `pokemonID` or `evolvedToPokemonID` equal to the
  cell; a free cell is always filled. Lines = full rows, columns and both diagonals; the card is
  complete when every cell is filled.
- Random cards are made by the app (pool: wishlist, all Pokémon, a generation, or what a game can
  get from `availability.json`; optionally only Pokémon without a shiny yet; never-shiny Pokémon and
  forms left out). The odd sizes may keep the centre free.

## Availability (`shared/data/availability.json`, 0.6.0)
Built by `tools/build_availability.py` from the encounter data and the Pokédex. `games`: game id →
sorted Pokédex ids that game can get on its own (wild, static, gift, in-game trade, raids, then
evolving, and breeding from Gen 2 except Let's Go, Colosseum/XD and the Legends games; evolutions limited to the game's
generation, regional forms by evolution only in their region). Games without encounter data are
missing. **Version exclusive hints**: in a game profile, a missing species whose forms are all absent
from the profile's game but present in a counterpart game (the generation's other versions) shows
that counterpart.

`exclusives` (0.9.1): game id → ids that game has and the other version of its pair doesn't, for the 15 pairs in the script. It isn't just the difference of two `games` lists: X and Y are
compared without the Friend Safari, and Black 2/White 2 without the Pokémon behind the other version's key. The third version of a generation has no entry.
`counterparts` (0.9.1): pairs of first-stage ids that face each other in Version Exclusives, either way round. Go through them in order; the first pair whose two lines are still free wins.

## Pokémon names (`shared/data/names.json`, 0.6.2)
`languages[]`: `{code, name, species, forms}`. `species`: national dex number → name (complete). `forms`: Pokémon id →
form name; missing = the English form. Shown as "Name (Form)". English stays in `pokedex.json`.
`categories` (0.8.13, optional): national dex number → category in that language; English is `k` in `facts.json`.

## Names from the games (`shared/data/terms.json`, 0.9.4)
Built by `tools/build_terms.py`. `languages[]`: `{code, name, moves, abilities, items, balls, natures, types, eggGroups, games, regions, places, stats, characteristics?}`. Each table goes from our id (as text) to the name;
`regions` and `places` go from the English name. `stats` is a list in the order of `facts.json`, `characteristics` has the five texts per stat. A missing entry = show the English name. English isn't in the file.

## Sandwiches (`shared/data/sandwiches.json`, 0.6.2)
`minutes`; `recipes`: type → list, easiest first, of `{fillings: [{name, servings, pieces}], seasonings: [name]}`. `pieces` is
per serving.

## Game logos (`shared/data/game-logos.json`, 0.6.2)
`width`; `logos`: game → `{file, license}`. URL: `https://commons.wikimedia.org/wiki/Special:FilePath/<file>?width=<width>`.
A game without an entry shows its `mascot`.

## Shiny locks (`shared/data/shiny-locks.json`, 0.5.0)
Hand-kept (first source: Serebii's shiny page; date of the last full check in `checked`), each list sorted by id. `always`: Pokémon ids that can never be shiny. `games`: game id → `[{id, where}]`, the
shiny-locked encounters of that game. Apps warn when a hunt starts for a locked Pokémon (target) in
that game, or for one in `always`; the user may start anyway (another encounter may not be locked).

## Pokédex (`shared/data/pokedex.json`)
`evolves: false` (optional, 0.8.15): only given away, neither evolves nor is evolved into.
Built by `tools/build_pokedex.py`. One entry per huntable Pokémon or form: `id` (PokeAPI id, also the
sprite file name), `dex`, `name`, `form`, `generation`, `types`, optional `from` (species it evolves
from), `gender` ("m"/"f"/"n"; absent = both) and, since 0.5.0, `eggs: false` for families that can't
be bred (no species outside the No Eggs group, plus Ditto and Manaphy): Best Odds leaves out breeding
and Masuda for them. Since 0.6.7 every other entry has `cycles`: egg cycles of the species that hatches (first stage).

## Eggs (`shared/data/eggs.json`)
Since 0.6.7. `games.<id>`: `stepsPerCycle` and `hatchAbility` (Flame Body or Magma Armor in the party halves the cycles, rounded
up). Only games with breeding are listed. Steps per egg = cycles × `stepsPerCycle`.
