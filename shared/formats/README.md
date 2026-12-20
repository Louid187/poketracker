# File formats

Up to date as of 0.3.2. The Swift code in `apple/PokeTracker/Models/` is the reference
implementation; any other app must stay compatible with it. All JSON is UTF-8, dates are ISO 8601,
games and methods are the raw names used in the Swift enums (`alphaSapphire`, `masuda`, …).

## Backup (`PokeTracker-Backup-*.json`)
Written and read by Settings → Backup. Source: `Backup.swift`.

| field | type | notes |
|---|---|---|
| `version` | int | currently 2 |
| `exportedAt` | date | |
| `hunts` | [Hunt] | id, pokemonID, game, method, settings, encounters, phaseStartEncounters, chain, increment, startedAt, lastEncounterAt?, elapsedSeconds, completedAt?, notes, lastShinyElapsed?, areaName?, slots?, onHoldSince? |
| `shinies` | [Record] | every caught Pokémon, shiny or not (`isShiny`); id, pokemonID, game, method?, encounters, totalHuntEncounters, oddsLabel, date, elapsedSeconds, huntID?, isPhase, nickname, notes, needsEvolution?, dateUnknown?, durationUnknown?, phaseOfPokemonID?, shinyCharm?, evolvedToPokemonID?, currentlyIn?, foundByChance?, speciesEncounters? |
| `plans` | [Plan]? | id, file (a plan file, below), importedAt, checked (tick keys) |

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

- `games[]`: `id` (the raw game name), `name`, `generation`, `baseOdds` (8192 or 4096), `charmRolls`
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

