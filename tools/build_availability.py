#!/usr/bin/env python3
"""Build shared/data/availability.json: which Pokémon each game can get on its own.

Run from the repo root after build_encounters.py, build_encounters_new.py or build_pokedex.py:
    python3 -I tools/build_availability.py

A Pokémon counts as available in a game when it, or an earlier stage of its evolution line,
appears in that game's encounter data (wild, static, gift, in-game trade, raids), or when it can be
bred from one that does (Gen 2+, except Let's Go and Colosseum/XD). Evolutions of available Pokémon
count too. Games without encounter data are left out: the apps show no exclusive hints for them.

The apps use it for version exclusive hints: a Pokémon your game can't get that a counterpart can.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NO_BREEDING = {"letsGoPikachu", "letsGoEevee", "colosseum", "xd", "legendsArceus", "legendsZA"}
# Remakes that only have the originals' Pokémon.
NEWEST = {"brilliantDiamond": 4, "shiningPearl": 4}
# Evolutions only within the game's own Dex.
DEX_ONLY = {"legendsArceus", "legendsZA", "letsGoPikachu", "letsGoEevee"}
# Evolutions the game doesn't have: the item is only in the other version, or Cosmoem becomes the game's own legendary.
BLOCKED = {"violet": {936}, "scarlet": {937}, "sword": {842, 792}, "shield": {841, 791},
           "sun": {792}, "ultraSun": {792}, "moon": {791}, "ultraMoon": {791}}
# In the encounter data of both versions, but only one has it: the fossil is found in the other game, or the stripes differ.
# This and the next table: Serebii's exclusives page of each pair, checked 2026-12-24 (docs/technical.md).
NOT_HERE = {
    "diamond": {410}, "pearl": {408}, "x": {138, 140}, "y": {345, 347},
    "omegaRuby": {138, 408, 564}, "alphaSapphire": {140, 410, 566},
    "sun": {410, 566}, "moon": {408, 564},
    "ultraSun": {140, 345, 410, 566, 698}, "ultraMoon": {138, 347, 408, 564, 696, 550},
}
# Swarms, Hidden Grottoes and forms the encounter data doesn't have.
ALSO_HERE = {
    "black": {228, 285, 311, 313}, "white": {46, 261, 312, 314},
    "black2": {167, 185, 311, 313, 434}, "white2": {122, 165, 312, 314, 431},
    "ultraMoon": {10016},
}
# Versions compared with each other for `exclusives`. The third version of a generation isn't: it mostly has both sides.
PAIRS = [("gold", "silver"), ("ruby", "sapphire"), ("fireRed", "leafGreen"), ("diamond", "pearl"),
         ("heartGold", "soulSilver"), ("black", "white"), ("black2", "white2"), ("x", "y"),
         ("omegaRuby", "alphaSapphire"), ("sun", "moon"), ("ultraSun", "ultraMoon"),
         ("letsGoPikachu", "letsGoEevee"), ("sword", "shield"), ("brilliantDiamond", "shiningPearl"),
         ("scarlet", "violet")]
# Lines that face each other in Version Exclusives, by their first stage (user, 2026-12-24: "like zangoose and its counterpart").
# Chosen by hand. The first pair that fits wins, so Bagon faces Gible in Sword and Shield but Larvitar elsewhere.
COUNTERPARTS = [
    (335, 336), (273, 270), (303, 302), (338, 337), (383, 382), (381, 380), (250, 249), (483, 484),
    (56, 52), (58, 37), (167, 165), (231, 216), (207, 225), (207, 216), (207, 190), (226, 227), (458, 227), (343, 316),
    (23, 27), (43, 69), (88, 109), (54, 79), (86, 79), (120, 90), (123, 127), (127, 214), (239, 240), (198, 200), (425, 200),
    (194, 298), (211, 223), (225, 215), (13, 10), (228, 261), (228, 309), (261, 509), (285, 46), (311, 312), (313, 314),
    (325, 322), (379, 378), (427, 300), (434, 431), (438, 439), (352, 234),
    (371, 443), (633, 246), (633, 885), (782, 704), (246, 371), (304, 363), (304, 246),
    (408, 410), (138, 140), (138, 345), (140, 347), (347, 345), (564, 566), (696, 698),
    (574, 577), (627, 629), (559, 453), (641, 642), (643, 644), (546, 548), (538, 539), (684, 682), (692, 690), (716, 717),
    (243, 145), (244, 146), (245, 144), (243, 244), (485, 486), (550, 10016), (622, 343),
    (10103, 10101), (10112, 10107), (10166, 10173), (83, 222), (10176, 10162), (554, 77), (10251, 10252),
    (766, 765), (776, 780), (791, 792), (794, 795), (798, 797), (806, 805), (841, 842), (874, 875), (845, 877), (888, 889),
    (936, 937), (984, 990), (985, 991), (986, 992), (987, 993), (988, 994), (989, 995), (1005, 1006), (1007, 1008),
    (1020, 1022), (1021, 1023),
]
# Only with the other version's key (Unova Link).
NEEDS_OTHER = {"black2": {378}, "white2": {379}}
# Forms that come out by chance when evolving: three-segment Dudunsparce, family of three Maushold.
RARE = {10255, 10257}
# A regional form reached by evolving a normal-form Pokémon only in its own region's games.
REGIONAL = {"sun": "Alolan", "moon": "Alolan", "ultraSun": "Alolan", "ultraMoon": "Alolan",
            "sword": "Galarian", "shield": "Galarian",
            "legendsArceus": "Hisuian"}


def main():
    dex = json.load(open(os.path.join(ROOT, "shared/data/pokedex.json")))
    by_id = {p["id"]: p for p in dex}
    children = {}
    for p in dex:
        if p.get("from"):
            children.setdefault(p["from"], []).append(p["id"])

    def root(i):
        form = by_id[i].get("form")
        seen = set()
        while by_id.get(i, {}).get("from") and i not in seen:
            seen.add(i)
            i = by_id[i]["from"]
        # Eggs of a regional form hatch into that form, where the first stage has it.
        return next((p["id"] for p in dex if form and p["dex"] == by_id[i]["dex"] and p.get("form") == form), i)

    regional = json.load(open(os.path.join(ROOT, "shared/data/regional-dexes.json")))["games"]
    in_dex = {g: {i for s in regional[g]["sections"] for i in s["species"]} for g in DEX_ONLY}

    def allowed(child, parent, game, generation):
        c = by_id[child]
        if child in BLOCKED.get(game, ()) or (game in in_dex and c["dex"] not in in_dex[game]):
            return False
        if not c.get("form") and any(REGIONAL.get(game, "-") in (by_id[x].get("form") or "") and
                                     by_id[x]["dex"] == c["dex"] for x in children.get(parent, [])) \
                and game == "legendsArceus":
            return False  # evolves into its Hisuian form there
        if c["generation"] > generation:
            return False
        if child in RARE:
            return True
        if c.get("form") and not by_id[parent].get("form"):
            return REGIONAL.get(game, "-") in c["form"]
        return True

    def descendants(ids, game, generation):
        result, stack = set(ids), list(ids)
        while stack:
            parent = stack.pop()
            # A regional form's evolution is listed under the species: Alolan Sandshrew → Alolan Sandslash.
            form = by_id[parent].get("form")
            same = [c for c in children.get(by_id[parent]["dex"], []) if by_id[c].get("form") == form] if form else []
            for c in children.get(parent, []) + same:
                if c not in result and allowed(c, parent, game, generation):
                    result.add(c)
                    stack.append(c)
        return result

    generation_of = {g["id"]: g["generation"] for g in json.load(open(os.path.join(ROOT, "shared/data/odds.json")))["games"]}
    folder = os.path.join(ROOT, "shared/data/encounters")
    games, alone = {}, {}

    def reach(wild, game, gen):
        have = descendants(wild, game, gen)
        if game not in NO_BREEDING:
            bred = {root(i) for i in have if by_id[root(i)].get("eggs", True) and by_id[root(i)]["generation"] <= gen}
            have = descendants(have | bred, game, gen)
        # A gender that looks different comes from the earlier stage too, even where only one of the two is found.
        dexes = {by_id[i]["dex"] for i in have}
        return have | {p["id"] for p in dex if p.get("form") == "Female" and p["dex"] in dexes
                       and p["generation"] <= gen and by_id[p["dex"]].get("from")}

    for name in sorted(os.listdir(folder)):
        if not name.endswith(".json"):
            continue
        game = name[:-5]
        data = json.load(open(os.path.join(folder, name)))
        found = {(e["p"], any(str(c).startswith("friend-safari") for c in e.get("c", [])))
                 for loc in data["locations"] for area in loc["areas"]
                 for table in area["tables"] for e in table["entries"]}
        wild = ({p for p, _ in found} & by_id.keys() | ALSO_HERE.get(game, set())) - NOT_HERE.get(game, set())
        gen = NEWEST.get(game, generation_of[game])
        games[game] = sorted(reach(wild, game, gen))
        # The Friend Safari has the other version's Pokémon too, but only through friends.
        alone[game] = reach(wild & {p for p, safari in found if not safari} | ALSO_HERE.get(game, set()), game, gen) \
            - NEEDS_OTHER.get(game, set())

    out = {
        "about": "Pokémon each game can get on its own (wild, static, gift, in-game trade, raids, "
                 "evolving and breeding). Built by tools/build_availability.py from the encounter data. "
                 "Games without encounter data are missing.",
        "games": games,
        "exclusives": {g: sorted(alone[g] - alone[other]) for a, b in PAIRS for g, other in ((a, b), (b, a))},
        "counterparts": COUNTERPARTS,
    }
    path = os.path.join(ROOT, "shared/data/availability.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(f"{len(games)} games → {os.path.relpath(path, ROOT)} ({os.path.getsize(path) // 1024} KB)")


if __name__ == "__main__":
    sys.exit(main())
