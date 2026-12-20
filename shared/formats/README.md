# File formats

Up to date as of 0.5.0. The Swift code in `apple/PokeTracker/Models/` is the reference
implementation; any other app must stay compatible with it. All JSON is UTF-8, dates are ISO 8601,
games and methods are the raw names used in the Swift enums (`alphaSapphire`, `masuda`, …).

## Backup (`PokeTracker-Backup-*.json`)
Written and read by Settings → Backup. Source: `Backup.swift`.

| field | type | notes |
|---|---|---|
| `version` | int | currently 2 |
| `exportedAt` | date | |
| `hunts` | [Hunt] | id, pokemonID, game, method, settings, encounters, phaseStartEncounters, chain, increment, startedAt, lastEncounterAt?, elapsedSeconds, completedAt?, notes, lastShinyElapsed?, areaName?, slots?, onHoldSince?, profileID? |
| `shinies` | [Record] | every caught Pokémon, shiny or not (`isShiny`); id, pokemonID, game, method?, encounters, totalHuntEncounters, oddsLabel, date, elapsedSeconds, huntID?, isPhase, nickname, notes, needsEvolution?, dateUnknown?, durationUnknown?, phaseOfPokemonID?, shinyCharm?, evolvedToPokemonID?, currentlyIn?, foundByChance?, speciesEncounters?, profileID?, ball?, gender? |
| `plans` | [Plan]? | id, file (a plan file, below), importedAt, checked (tick keys) |
| `profiles` | [Profile]? | game profiles (0.5.0): id, game, name, createdAt, registered ([Int], species ids) |

Added in 0.5.0 (all optional, absent = not set):
- Record `profileID`: the game profile it belongs to (its `game` must equal the profile's game).
  Hunt `profileID`: a shiny found in that hunt gets this profile.
- Record `ball`: an id from `shared/data/balls.json`. `gender`: `male`, `female` or `genderless`.
- Profile `registered`: species marked by hand as registered in that save's Dex but not owned
  (e.g. traded away). Evolution registrations are derived, never stored (see Game profiles below).

Optional fields were added in later versions: readers must treat a missing field as its default.
Restore only adds items whose `id` isn't there yet; it never overwrites.

## Plan request (`kind: "poketracker.plan-request"`, version 1)
Made by Hunts → + → Plan Request and given to Claude. Fields: `game`, `gameName`, `scope`,
`allowedGames` (names), `missing` and `owned` (`[{id, name}]`), `instructions` (text), `planFormat`
(an example plan file). Contains no encounter data: the agent researches the route itself.

## Plan file
Returned by the agent and imported by the app. Source: `RoutePlan.swift` (`PlanFile`).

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
  the game's picture), `generation`, `baseOdds` (8192 or 4096), `charmRolls`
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
first one is its place. Games without a regional Dex (Colosseum, XD) are absent.
`mythical`: species ids of Mythical Pokémon. They're listed in a Dex but left out of its total
(the games' Dex completion doesn't need them); once owned or registered they show as a bonus.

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
  - Otherwise missing. Progress = (owned + registered) / Dex size without Mythicals; owned is shown
    on its own too.
- Deleting a profile keeps its records and clears their `profileID`.

## Balls (`shared/data/balls.json`)
`balls[]`: `id`, `name`, `sprite` (path in github.com/PokeAPI/sprites, downloaded with the sprites), in picker order. Ids are stored on records; unknown ids show as the raw id.

## Encounters (`shared/data/encounters/<game>.json`, 0.5.0)
Where each Pokémon appears, per game. Built by `tools/build_encounters.py` from PokeAPI's CSVs
(Gen 2–8 incl. Sword/Shield DLC; ORAS thin; Colosseum/XD minimal). **No file** for Brilliant Diamond/
Shining Pearl, Legends: Arceus, Scarlet/Violet, Legends: Z-A. Not bundled: apps download a game's file
from `https://raw.githubusercontent.com/Louid187/poketracker/main/shared/data/encounters/<game>.json`
when it is first needed (or all at once from Settings → Encounter Data) and keep it.

- `game`, `source`.
- `methods`: PokeAPI method id → `{name, random}`. `random` = a random pick from a table (grass,
  fishing, SOS…): these tables get rates. Others (gift, static, trade…) only list Pokémon and levels.
- `conditions`: condition id → `{name, group, default}` (only the ones the file uses).
- `locations[]`: `{name, areas[]}`; area `{name, tables[]}` (`name` "" = the whole location);
  table `{method, entries[]}`; entry `{p, min, max, s?, r?, c?}`: Pokémon id, levels, slot and its
  rarity (random tables only), conditions that must all hold.

Evaluating a table:
1. **Choices**: a condition group is a choice when one of its used conditions has `default: false`.
   Options are the group's used conditions; a group with a single, non-default condition also gets
   "None". Start value: the default condition, else "None" if offered, else the first.
2. An entry applies when each of its conditions is in a non-choice group or is the chosen value.
3. Rates (random tables): group the applying entries by slot; each slot adds its rarity to the total
   and splits it evenly between its entries. Rate = Pokémon's share / total × 100.
4. Levels: min and max over the applying entries.

## Shiny locks (`shared/data/shiny-locks.json`, 0.5.0)
Built by `tools/build_shiny_locks.py` from its hand-kept list (source: Serebii's shiny page; date in
`checked`). `always`: Pokémon ids that can never be shiny. `games`: game id → `[{id, where}]`, the
shiny-locked encounters of that game. Apps warn when a hunt starts for a locked Pokémon (target) in
that game, or for one in `always`; the user may start anyway (another encounter may not be locked).

## Pokédex (`shared/data/pokedex.json`)
Built by `tools/build_pokedex.py`. One entry per huntable Pokémon or form: `id` (PokeAPI id, also the
sprite file name), `dex`, `name`, `form`, `generation`, `types`, optional `from` (species it evolves
from), `gender` ("m"/"f"/"n"; absent = both) and, since 0.5.0, `eggs: false` for families that can't
be bred (no species outside the No Eggs group, plus Ditto and Manaphy): Best Odds leaves out breeding
and Masuda for them.
