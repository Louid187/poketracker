#!/usr/bin/env python3
"""Build shared/data/regional-dexes.json: each game's regional Pokédex, in regional order.

Usage:
    python3 -I tools/build_regional_dexes.py <pokeapi-csv-dir> shared/data

<pokeapi-csv-dir> needs pokedexes.csv, pokedex_prose.csv, pokedex_version_groups.csv,
version_groups.csv, pokemon_dex_numbers.csv and pokemon_species.csv (github.com/PokeAPI/pokeapi, data/v2/csv).
Format: shared/formats/README.md → Regional Dexes.
"""
import csv
import json
import os
import sys

ENGLISH = "9"

# Version group → games (ids from shared/data/odds.json).
GROUP_GAMES = {
    "gold-silver": ["gold", "silver"], "crystal": ["crystal"],
    "ruby-sapphire": ["ruby", "sapphire"], "emerald": ["emerald"],
    "firered-leafgreen": ["fireRed", "leafGreen"],
    "diamond-pearl": ["diamond", "pearl"], "platinum": ["platinum"],
    "heartgold-soulsilver": ["heartGold", "soulSilver"],
    "black-white": ["black", "white"], "black-2-white-2": ["black2", "white2"],
    "x-y": ["x", "y"], "omega-ruby-alpha-sapphire": ["omegaRuby", "alphaSapphire"],
    "sun-moon": ["sun", "moon"], "ultra-sun-ultra-moon": ["ultraSun", "ultraMoon"],
    "lets-go-pikachu-lets-go-eevee": ["letsGoPikachu", "letsGoEevee"],
    "sword-shield": ["sword", "shield"],
    "brilliant-diamond-shining-pearl": ["brilliantDiamond", "shiningPearl"],
    "legends-arceus": ["legendsArceus"], "scarlet-violet": ["scarlet", "violet"],
    "legends-za": ["legendsZA"],
}
# Dexes left out: island Dexes (the full Alola Dex covers them).
SKIP_DEX = {"original-melemele", "original-akala", "original-ulaula", "original-poni",
            "updated-melemele", "updated-akala", "updated-ulaula", "updated-poni"}
# Names where PokeAPI's English name isn't what the game shows.
DEX_NAMES = {"original-johto": "Johto", "updated-johto": "Johto", "hoenn": "Hoenn",
             "updated-hoenn": "Hoenn", "original-sinnoh": "Sinnoh", "extended-sinnoh": "Sinnoh",
             "original-unova": "Unova", "updated-unova": "Unova", "kanto": "Kanto",
             "letsgo-kanto": "Kanto", "original-alola": "Alola", "updated-alola": "Alola",
             "kalos-central": "Central Kalos", "kalos-coastal": "Coastal Kalos",
             "kalos-mountain": "Mountain Kalos", "galar": "Galar", "isle-of-armor": "Isle of Armor",
             "crown-tundra": "Crown Tundra", "hisui": "Hisui", "paldea": "Paldea",
             "kitakami": "Kitakami", "blueberry": "Blueberry", "lumiose-city": "Lumiose City",
             "hyperspace": "Hyperspace Lumiose"}


def read(d, name):
    with open(os.path.join(d, name), newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def main(csv_dir, out_dir):
    dex_ident = {r["id"]: r["identifier"] for r in read(csv_dir, "pokedexes.csv")}
    groups = {r["id"]: r["identifier"] for r in read(csv_dir, "version_groups.csv")}
    numbers = {}
    for r in read(csv_dir, "pokemon_dex_numbers.csv"):
        numbers.setdefault(r["pokedex_id"], []).append((int(r["pokedex_number"]), int(r["species_id"])))
    out = {}
    for r in read(csv_dir, "pokedex_version_groups.csv"):
        group, ident = groups[r["version_group_id"]], dex_ident[r["pokedex_id"]]
        if group not in GROUP_GAMES or ident in SKIP_DEX:
            continue
        species = [s for _, s in sorted(numbers.get(r["pokedex_id"], []))]
        section = {"id": ident, "name": DEX_NAMES.get(ident, ident.replace("-", " ").title()),
                   "species": species}
        for game in GROUP_GAMES[group]:
            entry = out.setdefault(game, {"sections": []})
            if all(s["id"] != ident for s in entry["sections"]):
                entry["sections"].append(section)
    for game, entry in out.items():
        entry["name"] = " · ".join(s["name"] for s in entry["sections"])
    missing = [g for gs in GROUP_GAMES.values() for g in gs if g not in out]
    if missing:
        sys.exit(f"no Dex for {missing}")
    with open(os.path.join(out_dir, "regional-dexes.json"), "w", encoding="utf-8") as f:
        mythical = sorted(int(r["id"]) for r in read(csv_dir, "pokemon_species.csv") if r["is_mythical"] == "1")
        json.dump({"version": 1, "games": out, "mythical": mythical}, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
        f.write("\n")
    for game, entry in out.items():
        print(game, [(s["name"], len(s["species"])) for s in entry["sections"]])


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
