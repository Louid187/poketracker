# File formats

Up to date as of 0.3.1. The Swift code in `apple/PokeTracker/Models/` is the reference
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
