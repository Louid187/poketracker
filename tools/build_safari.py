#!/usr/bin/env python3
"""Build shared/data/safari.json: how catching works in the Safari Zones and the Great Marsh, for the Safari Zone Helper.

Usage:
    python3 -I tools/build_safari.py <folder> [--fetch]

<folder>  where the source files are kept, one folder per project of github.com/pret (the games' code, reconstructed by fans).
          --fetch downloads them first.
Catch and flee rates and the formulas come from that code, who lives where from our own encounter files (run it after them).
The days of the Johto blocks are from Serebii (heartgoldsoulsilver/safarizone.shtml). Red, Blue and Yellow aren't in the app;
Brilliant Diamond and Shining Pearl are left out, because nobody has published their code.
"""
import json
import os
import re
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "shared", "data")
RAW = "https://raw.githubusercontent.com/pret/"
BRANCH = {"pokeplatinum": "main"}
# Our games -> (project, rules).
GAMES = {
    "ruby": ("pokeruby", "hoenn"), "sapphire": ("pokeruby", "hoenn"), "emerald": ("pokeemerald", "hoenn"),
    "fireRed": ("pokefirered", "kanto"), "leafGreen": ("pokefirered", "kanto"),
    "diamond": ("pokediamond", "sinnoh"), "pearl": ("pokediamond", "sinnoh"), "platinum": ("pokeplatinum", "sinnoh"),
    "heartGold": ("pokeheartgold", "johto"), "soulSilver": ("pokeheartgold", "johto"),
}
ZONES = {"Safari Zone", "Great Marsh", "Johto Safari Zone"}
FILES = {
    "pokeemerald": "src/data/pokemon/species_info.h", "pokefirered": "src/data/pokemon/species_info.h",
    "pokeruby": "src/data/pokemon/base_stats.h", "pokediamond": "files/poketool/personal/personal.json",
    "pokeheartgold": "files/poketool/personal/personal.json",
}
RULES = {
    # A ball: odds = catch * 1.5 / 3, then four checks, as with every ball in that generation.
    "hoenn": {
        # Factors: catch = rate * 100 / 1275, flee starts at 3. A turn's flee chance is flee * 5 %. The ball uses catch * 1275 / 100.
        "balls": 30, "scale": [100, 1275], "startFlee": 3, "fleePercent": 5, "max": 20,
        # Going near, the 1st, 2nd, 3rd and every later time.
        "nearCatch": [4, 3, 2, 1], "nearFlee": [4, 4, 4, 4],
        # What a Pokéblock takes off flee (exactly 0 stays 0 and it never flees, below 0 becomes 1), the 1st, 2nd and every later time, by how it is taken.
        "pokeblock": {"curious": [3, 2, 1], "enthralled": [5, 3, 2], "ignored": [0, 0, 0]},
    },
    "kanto": {
        # Factors: catch and flee = rate * 100 / 1275, flee at least 2.
        "balls": 30, "scale": [100, 1275], "minFlee": 2, "fleePercent": 5, "max": 20,
        # Rock: catch doubled, up to max. Bait: halved, at least 3. Each lasts 2 to 6 turns, more throws add up to 6; one ends the other.
        # When the anger ends, catch goes back to its start. Eating leaves it as it is.
        "turns": [2, 6], "baitMinCatch": 3,
        # Flee while angry: doubled, up to max. While eating: a quarter, at least 1.
        "rockFlee": 2, "baitFlee": 4,
    },
    "sinnoh": {
        # Catch and flee stages from -6 to 6. A turn's flee chance is (flee * stage + 1) / 255.
        "balls": 30, "stages": [[10, 40], [10, 35], [10, 30], [10, 25], [10, 20], [10, 15], [10, 10], [15, 10], [20, 10], [25, 10],
                                [30, 10], [35, 10], [40, 10]],
        # The stage a throw always moves by one, and the one it moves 9 times in 10.
        "oftenPercent": 90, "bait": {"always": {"catch": 1}, "often": {"flee": 1}}, "mud": {"always": {"flee": -1}, "often": {"catch": -1}},
    },
}
# Johto: the same, with bait and mud swapped.
RULES["johto"] = RULES["sinnoh"] | {"bait": RULES["sinnoh"]["mud"], "mud": RULES["sinnoh"]["bait"]}
# Johto: which kind each block is (constants/safari.h), and from which day it counts how often (Serebii).
BLOCKS = {"plains": ["Shrubbery", "Red Flower", "White Flower"], "forest": ["Tree", "Stump", "Branches"],
          "peak": ["Small Rock", "Big Rock", "Mossy Rock"], "waterside": ["Puddle", "Fountain", "Water Hole"]}
DAYS = {"plains": [0, 10, 50, 100, 140, 200, 250], "forest": [0, 20, 60, 110, 150, 210, 250],
        "peak": [0, 30, 70, 120, 160, 220, 250], "waterside": [0, 40, 80, 130, 170, 230, 250]}


def squash(name):
    return re.sub(r"[^a-z0-9]", "", name.lower().replace("♀", "f").replace("♂", "m").replace("é", "e"))


def main(folder, fetch):
    def load(name):
        with open(os.path.join(DATA, name), encoding="utf-8") as f:
            return json.load(f)

    def source(project, path):
        local = os.path.join(folder, project, path)
        if not os.path.exists(local):
            if not fetch:
                sys.exit(f"missing {local}; use --fetch")
            os.makedirs(os.path.dirname(local), exist_ok=True)
            with urllib.request.urlopen(f"{RAW}{project}/{BRANCH.get(project, 'master')}/{path}") as r, open(local, "wb") as out:
                out.write(r.read())
        with open(local, encoding="utf-8", errors="replace") as f:
            return f.read()

    dex = {p["id"]: p for p in load("pokedex.json")}
    names = {i: squash(p["name"]) for i, p in dex.items() if i < 494}
    rates = {}

    def table(project):
        """squashed name -> (catch, flee)"""
        if project in rates:
            return rates[project]
        out = {}
        text = source(project, FILES[project])
        if project in ("pokediamond", "pokeheartgold"):
            for p in json.loads(text)["baseStats"]:
                out[squash(p["species"].replace("SPECIES_", ""))] = (p["catchRate"], p["greatMarshRate"])
        else:
            for m in re.finditer(r"\[SPECIES_(\w+)\]\s*=\s*\{(.*?)\n\s*\},", text, re.S):
                c = re.search(r"\.catchRate\s*=\s*(\d+)", m[2])
                f = re.search(r"\.safariZoneFleeRate\s*=\s*(\d+)", m[2])
                if c:
                    out[squash(m[1])] = (int(c[1]), int(f[1]) if f else 0)
        rates[project] = out
        return out

    games = {}
    for game, (project, rules) in GAMES.items():
        found = set()
        for loc in load(f"encounters/{game}.json")["locations"]:
            if loc["name"] in ZONES:
                found |= {e["p"] for a in loc["areas"] for t in a["tables"] for e in t["entries"]}
        pokemon = {}
        for i in sorted(found):
            if project == "pokeplatinum":
                slug = dex[i]["name"].lower().replace(" ", "_").replace(".", "").replace("♀", "_f").replace("♂", "_m")
                d = json.loads(source(project, f"res/pokemon/{slug}/data.json"))
                catch, flee = d["catch_rate"], d["safari_flee_rate"]
            else:
                catch, flee = table(project)[names[i]]
            pokemon[str(i)] = [catch] if rules == "hoenn" else [catch, flee]
        assert pokemon, game
        games[game] = {"rules": rules, "pokemon": pokemon}
    sets = re.findall(r"\{ (SAFARI_ZONE_AREA_[^}]*)\}", source("pokeheartgold", "src/safari_zone.c"))
    default = [[a.strip().replace("SAFARI_ZONE_AREA_", "").replace("_", " ").title() for a in s.split(",") if a.strip()] for s in sets]
    assert len(default) == 10 and all(len(s) == 6 for s in default)
    out = {"source": "pret (games' code), Serebii (days of the blocks)", "rules": RULES, "games": games,
           "johto": {"maxBlocks": 30, "blocks": BLOCKS, "days": DAYS, "areaSets": default}}
    with open(os.path.join(DATA, "safari.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"), sort_keys=False)
        f.write("\n")
    for g, v in games.items():
        print(g, v["rules"], len(v["pokemon"]), "Pokémon")


if __name__ == "__main__":
    main(sys.argv[1], "--fetch" in sys.argv)
