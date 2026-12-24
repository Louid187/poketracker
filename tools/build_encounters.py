#!/usr/bin/env python3
"""Build shared/data/encounters/<game>.json: where each Pokémon appears, per game, from PokeAPI.

Usage:
    python3 -I tools/build_encounters.py <pokeapi-csv-dir>

<pokeapi-csv-dir> needs encounters.csv, encounter_slots.csv, encounter_methods.csv,
encounter_method_prose.csv, encounter_condition_values.csv, encounter_condition_value_prose.csv,
encounter_condition_value_map.csv, locations.csv, location_names.csv, location_areas.csv,
location_area_prose.csv and versions.csv (github.com/PokeAPI/pokeapi, data/v2/csv).
The apps download these files (they are not bundled). Format: shared/formats/README.md → Encounters.
"""
import csv
import json
import os
import re
import sys
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENGLISH = "9"

# PokeAPI version → our game id (shared/data/odds.json). DLC versions fold into their game.
VERSIONS = {
    "gold": "gold", "silver": "silver", "crystal": "crystal", "ruby": "ruby", "sapphire": "sapphire",
    "emerald": "emerald", "firered": "fireRed", "leafgreen": "leafGreen", "colosseum": "colosseum", "xd": "xd",
    "diamond": "diamond", "pearl": "pearl", "platinum": "platinum", "heartgold": "heartGold",
    "soulsilver": "soulSilver", "black": "black", "white": "white", "black-2": "black2", "white-2": "white2",
    "x": "x", "y": "y", "omega-ruby": "omegaRuby", "alpha-sapphire": "alphaSapphire", "sun": "sun",
    "moon": "moon", "ultra-sun": "ultraSun", "ultra-moon": "ultraMoon", "lets-go-pikachu": "letsGoPikachu",
    "lets-go-eevee": "letsGoEevee", "sword": "sword", "shield": "shield",
    "the-isle-of-armor-sword": "sword", "the-isle-of-armor-shield": "shield",
    "the-crown-tundra-sword": "sword", "the-crown-tundra-shield": "shield",
}
# PokeAPI rows that are wrong (game, location identifier): checked 2026-12-20.
# Tornadus/Thundurus roam Unova (not Kalos' Team Flare HQ); Sun has no New Mauville.
EXCLUDE = {("black", "team-flare-secret-hq"), ("white", "team-flare-secret-hq"), ("sun", "new-mauville")}
# Encounter methods with a random pick from a table: these get rates. Others (gift, static…) only levels.
RANDOM = {"walk", "old-rod", "good-rod", "super-rod", "surf", "rock-smash", "headbutt", "dark-grass",
          "grass-spots", "cave-spots", "bridge-spots", "super-rod-spots", "surf-spots", "yellow-flowers",
          "purple-flowers", "red-flowers", "rough-terrain", "headbutt-low", "headbutt-normal", "headbutt-high",
          "seaweed", "sos", "bubbling-spots", "berry-trees", "sos-from-bubbling-spot", "overworld",
          "overworld-water", "overworld-flying", "overworld-special", "overworld-flying-special",
          "overworld-water-special", "horde", "hidden-grotto", "honey-tree", "overworld-dirt", "wanderer",
          "wanderer-water", "chase-water", "trash-can-ambush", "rustling-bush-ambush", "ceiling-ambush",
          "ground-ambush", "sky-ambush", "island-scan", "pokespot", "feebas-tile-fishing"}
# Conditions PokeAPI has no English name for.
NAMELESS = {"other-caught-" + n.lower(): "Caught %s before" % n for n in ("Articuno", "Zapdos", "Moltres")}
# Condition group names, by PokeAPI encounter_condition id (28 holds two groups: split by prefix).
GROUPS = {"1": "Swarm", "2": "Time", "3": "Poké Radar", "4": "Slot 2", "5": "Radio", "6": "Season",
          "7": "Starter", "8": "TV", "9": "Story", "10": "Other", "11": "Item", "12": "Weekday",
          "13": "Friendship", "14": "Special", "15": "Trade", "16": "Coins", "17": "Friend Safari",
          "18": "Great Marsh", "19": "Honey Tree", "20": "Headbutt Tree", "21": "Backlot",
          "22": "Bug-Catching Contest", "23": "Save Data", "24": "Diglett", "26": "Safari Zone",
          "27": "Max Raid Den", "28": "Weather", "29": "Berry Tree", "30": "Trash Can"}


def read(d, name):
    with open(os.path.join(d, name), newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def english(rows, key, field="name"):
    return {r[key]: r[field] for r in rows if r["local_language_id"] == ENGLISH}


def natural(text):
    """"Route 3" before "Route 10"."""
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", text)]


def clean_area(name, loc):
    """"Chargestone Cave (B1F)" → "B1F"; "Game Freak HQ 1F (Castelia City)" → "Game Freak HQ 1F"."""
    if name == loc:
        return ""
    m = re.match(r"^(.*?)\s*\((.*)\)$", name)
    if m:
        before, inner = m.group(1), m.group(2)
        name = before if inner == loc else inner
    elif name.startswith(loc + " "):
        name = name[len(loc) + 1:]
    return name[:1].upper() + name[1:]


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    d = sys.argv[1]
    dex_ids = {e["id"] for e in json.load(open(os.path.join(ROOT, "shared/data/pokedex.json")))}
    versions = {r["id"]: VERSIONS.get(r["identifier"]) for r in read(d, "versions.csv")}
    slots = {r["id"]: r for r in read(d, "encounter_slots.csv")}
    methods = {r["id"]: r["identifier"] for r in read(d, "encounter_methods.csv")}
    method_names = english(read(d, "encounter_method_prose.csv"), "encounter_method_id")
    cond_values = {r["id"]: r for r in read(d, "encounter_condition_values.csv")}
    cond_names = english(read(d, "encounter_condition_value_prose.csv"), "encounter_condition_value_id")
    cond_map = defaultdict(list)
    for r in read(d, "encounter_condition_value_map.csv"):
        cond_map[r["encounter_id"]].append(r["encounter_condition_value_id"])
    loc_names = english(read(d, "location_names.csv"), "location_id")
    areas = {r["id"]: r for r in read(d, "location_areas.csv")}
    loc_ids = {r["id"]: r["identifier"] for r in read(d, "locations.csv")}
    area_names = english(read(d, "location_area_prose.csv"), "location_area_id")

    def group_of(cid):
        v = cond_values[cid]
        g = v["encounter_condition_id"]
        if g == "28" and v["identifier"].startswith("max-den"):
            return "Max Raid Rating"
        return GROUPS.get(g, "Other")

    # game → location → area → method → entries
    games = defaultdict(lambda: defaultdict(lambda: defaultdict(lambda: defaultdict(list))))
    for e in read(d, "encounters.csv"):
        game = versions.get(e["version_id"])
        pid = int(e["pokemon_id"])
        if not game or pid not in dex_ids:
            continue
        area = areas[e["location_area_id"]]
        if (game, loc_ids[area["location_id"]]) in EXCLUDE:
            continue
        loc = loc_names.get(area["location_id"])
        if not loc:
            continue
        # Areas without an identifier are the whole location (their prose is often an old name).
        area_name = area_names.get(area["id"], "") if area["identifier"] else ""
        area_name = clean_area(area_name, loc)
        slot = slots[e["encounter_slot_id"]]
        method = methods[slot["encounter_method_id"]]
        entry = {"p": pid, "min": int(e["min_level"]), "max": int(e["max_level"])}
        if method in RANDOM:
            entry["s"] = int(slot["slot"] or 0)
            entry["r"] = int(slot["rarity"] or 0)
        conds = sorted(cond_map.get(e["id"], []), key=int)
        if conds:
            entry["c"] = [cond_values[c]["identifier"] for c in conds]
        table = games[game][loc][area_name][method]
        if entry not in table:
            table.append(entry)

    out_dir = os.path.join(ROOT, "shared/data/encounters")
    os.makedirs(out_dir, exist_ok=True)
    total = 0
    for game, locs in sorted(games.items()):
        used = set()
        locations = []
        for loc in sorted(locs, key=natural):
            area_list = []
            for area in sorted(locs[loc], key=natural):
                tables = []
                for method in sorted(locs[loc][area], key=lambda m: next(int(k) for k, v in methods.items() if v == m)):
                    entries = sorted(locs[loc][area][method], key=lambda x: (x.get("s", 0), x["p"], x.get("c", [])))
                    for x in entries:
                        used.update(x.get("c", []))
                    tables.append({"method": method, "entries": entries})
                area_list.append({"name": area, "tables": tables})
            locations.append({"name": loc, "areas": area_list})
        by_ident = {v["identifier"]: (k, v) for k, v in cond_values.items()}
        conditions = {}
        for ident in sorted(used, key=lambda i: int(by_ident[i][0])):
            cid, v = by_ident[ident]
            conditions[ident] = {"name": cond_names.get(cid) or NAMELESS.get(ident, ident), "group": group_of(cid),
                                 "default": v["is_default"] == "1"}
        used_methods = sorted({t["method"] for l in locations for a in l["areas"] for t in a["tables"]})
        out = {
            "game": game,
            "source": "PokeAPI (github.com/PokeAPI/pokeapi, data/v2/csv)",
            "methods": {m: {"name": method_names.get(next(k for k, v in methods.items() if v == m), m),
                            "random": m in RANDOM} for m in used_methods},
            "conditions": conditions,
            "locations": locations,
        }
        path = os.path.join(out_dir, f"{game}.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
            f.write("\n")
        total += os.path.getsize(path)
        print(f"{game}: {len(locations)} locations, {os.path.getsize(path) // 1024} KB")
    print(f"total {total // 1024} KB")


if __name__ == "__main__":
    main()
