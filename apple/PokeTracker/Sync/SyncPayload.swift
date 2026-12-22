import Foundation

extension Backup.HuntDTO {
    func apply(to hunt: Hunt) {
        // An app before 0.7.0 leaves `oddsSoFar` out: keep what this device knows.
        if game != hunt.gameRaw || method != hunt.methodRaw || settings != hunt.settings { hunt.settleOdds() }
        let known = oddsSoFar ?? hunt.savedStretches
        hunt.id = id
        hunt.gameRaw = game
        hunt.methodRaw = method
        hunt.settings = settings
        hunt.encounters = encounters
        hunt.phaseStartEncounters = phaseStartEncounters
        hunt.chain = chain
        hunt.increment = increment
        hunt.startedAt = startedAt
        hunt.lastEncounterAt = lastEncounterAt
        hunt.elapsedSeconds = elapsedSeconds
        hunt.timerStartedAt = timerStartedAtMS.map { Date(timeIntervalSince1970: Double($0) / 1000) }
        hunt.completedAt = completedAt
        hunt.notes = notes
        hunt.lastShinyElapsed = lastShinyElapsed ?? 0
        hunt.areaName = areaName ?? ""
        hunt.slots = slots ?? []
        hunt.onHoldSince = onHoldSince
        hunt.profileID = profileID
        if completedAt != nil || onHoldSince != nil { hunt.timerStartedAt = nil }
        hunt.pokemonID = pokemonID
        hunt.savedStretches = known
    }
}

extension Backup.ShinyDTO {
    func apply(to r: CaughtRecord) {
        r.id = id
        r.pokemonID = pokemonID
        r.gameRaw = game
        r.methodRaw = method
        r.encounters = encounters
        r.totalHuntEncounters = totalHuntEncounters
        r.oddsLabel = oddsLabel
        r.date = date
        r.elapsedSeconds = elapsedSeconds
        r.huntID = huntID
        r.isPhase = isPhase
        r.nickname = nickname
        r.notes = notes
        r.isShiny = isShiny ?? true
        r.needsEvolution = needsEvolution ?? false
        r.evolutionTargetID = evolvesTo
        r.dateUnknown = dateUnknown ?? false
        r.durationUnknown = durationUnknown ?? false
        r.phaseOfPokemonID = phaseOfPokemonID
        r.shinyCharm = shinyCharm ?? false
        r.evolvedToPokemonID = evolvedToPokemonID
        r.currentlyInRaw = currentlyIn
        r.foundByChance = foundByChance ?? (r.isShiny && huntID == nil && method == nil)
        r.speciesEncounters = speciesEncounters ?? 0
        r.profileID = profileID
        r.ballRaw = ball
        r.genderRaw = gender
        r.tags = Tags.normalize(tags ?? [])
        // An app before 0.7.2 leaves it out: keep what this device knows.
        if let oddsSoFar { r.oddsSoFar = oddsSoFar }
    }
}
