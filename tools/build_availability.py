#!/usr/bin/env python3
"""Build shared/data/availability.json: which Pokémon each game can get on its own.

Run from the repo root after build_encounters.py or build_pokedex.py:
    python3 -I tools/build_availability.py

A Pokémon counts as available in a game when it, or an earlier stage of its evolution line,
appears in that game's encounter data (wild, static, gift, in-game trade, raids), or when it can be
bred from one that does (Gen 2+, except Let's Go and Colosseum/XD). Evolutions of available Pokémon
count too. Games without encounter data (BDSP, Legends: Arceus, Scarlet/Violet, Legends: Z-A) are
left out: the apps show no exclusive hints for them.

The apps use it for version exclusive hints: a Pokémon your game can't get that a counterpart can.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NO_BREEDING = {"letsGoPikachu", "letsGoEevee", "colosseum", "xd"}
# A regional form reached by evolving a normal-form Pokémon only in its own region's games.
REGIONAL = {"sun": "Alolan", "moon": "Alolan", "ultraSun": "Alolan", "ultraMoon": "Alolan",
            "sword": "Galarian", "shield": "Galarian"}


def main():
    dex = json.load(open(os.path.join(ROOT, "shared/data/pokedex.json")))
    by_id = {p["id"]: p for p in dex}
    children = {}
    for p in dex:
        if p.get("from"):
            children.setdefault(p["from"], []).append(p["id"])

    def root(i):
        seen = set()
        while by_id.get(i, {}).get("from") and i not in seen:
            seen.add(i)
            i = by_id[i]["from"]
        return i

    def allowed(child, parent, game, generation):
        c = by_id[child]
        if c["generation"] > generation:
            return False
        if c.get("form") and not by_id[parent].get("form"):
            return REGIONAL.get(game, "-") in c["form"]
        return True

    def descendants(ids, game, generation):
        result, stack = set(ids), list(ids)
        while stack:
            parent = stack.pop()
            for c in children.get(parent, []):
                if c not in result and allowed(c, parent, game, generation):
                    result.add(c)
                    stack.append(c)
        return result

    generation_of = {g["id"]: g["generation"] for g in json.load(open(os.path.join(ROOT, "shared/data/odds.json")))["games"]}
    folder = os.path.join(ROOT, "shared/data/encounters")
    games = {}
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".json"):
            continue
        game = name[:-5]
        data = json.load(open(os.path.join(folder, name)))
        wild = {e["p"] for loc in data["locations"] for area in loc["areas"]
                for table in area["tables"] for e in table["entries"]}
        wild &= by_id.keys()
        gen = generation_of[game]
        have = descendants(wild, game, gen)
        if game not in NO_BREEDING:
            bred = {root(i) for i in have if by_id[root(i)].get("eggs", True) and by_id[root(i)]["generation"] <= gen}
            have = descendants(have | bred, game, gen)
        games[game] = sorted(have)

    out = {
        "about": "Pokémon each game can get on its own (wild, static, gift, in-game trade, raids, "
                 "evolving and breeding). Built by tools/build_availability.py from the encounter data. "
                 "Games without encounter data are missing.",
        "games": games,
    }
    path = os.path.join(ROOT, "shared/data/availability.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(f"{len(games)} games → {os.path.relpath(path, ROOT)} ({os.path.getsize(path) // 1024} KB)")


if __name__ == "__main__":
    sys.exit(main())
