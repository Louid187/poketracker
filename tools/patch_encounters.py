#!/usr/bin/env python3
"""Add what PokeAPI's encounter data leaves out, checked on Serebii (2026-12-22).

Run from the repo root after build_encounters.py and build_oras.py (running it twice changes nothing):
    python3 -I tools/patch_encounters.py
Then: python3 -I tools/build_availability.py && python3 -I tools/build_versions.py

- Gold, Silver, Crystal: the Bug-Catching Contest (pokearth/johto/2nd/nationalpark), where Scyther and Pinsir are.
- Black, White: Tornadus and Thundurus roam (pokedex-bw/641, 642).
- X, Y (pokearth/kalos/ambrettetown), Omega Ruby, Alpha Sapphire (pokearth/hoenn/rustborocity): revived fossils.
"""
import json
import os

FOLDER = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "shared/data/encounters")
CONTEST = [(10, 7, 18, 20), (13, 7, 18, 20), (11, 9, 18, 10), (14, 9, 18, 10), (48, 10, 16, 10), (46, 10, 17, 10),
           (12, 12, 15, 5), (15, 12, 15, 5), (123, 13, 14, 5), (127, 13, 14, 5)]
FOSSILS = [(138, "Helix Fossil"), (140, "Dome Fossil"), (142, "Old Amber"), (345, "Root Fossil"), (347, "Claw Fossil"),
           (408, "Skull Fossil"), (410, "Armor Fossil"), (564, "Cover Fossil"), (566, "Plume Fossil")]


def item(name):
    return "item-" + name.lower().replace(" ", "-")


def contest():
    return "National Park", "bug-contest", {"name": "Bug-Catching Contest", "random": True}, \
        [{"p": p, "min": a, "max": b, "s": i, "r": r} for i, (p, a, b, r) in enumerate(CONTEST, 1)], {}


def roaming(pokemon):
    return "Roaming Unova", "roaming-grass", {"name": "On any overworld patch of grass", "random": False}, \
        [{"p": pokemon, "min": 40, "max": 40}], {}


def fossils(place):
    return place, "gift", {"name": "Receive as a gift", "random": False}, \
        [{"p": p, "min": 20, "max": 20, "c": [item(n)]} for p, n in FOSSILS], \
        {item(n): {"name": f"Have {n} in bag", "group": "Item", "default": False} for _, n in FOSSILS}


PATCHES = {"gold": contest(), "silver": contest(), "crystal": contest(), "black": roaming(641), "white": roaming(642),
           "x": fossils("Ambrette Town"), "y": fossils("Ambrette Town"),
           "omegaRuby": fossils("Rustboro City"), "alphaSapphire": fossils("Rustboro City")}


def clean():
    """PokeAPI has a German area name for the roaming beasts in Johto."""
    for game in ["gold", "silver", "crystal", "heartGold", "soulSilver"]:
        path = os.path.join(FOLDER, game + ".json")
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        for location in data["locations"]:
            for area in location["areas"]:
                if area["name"] == "Wandert durch Johto":
                    area["name"] = ""
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
            f.write("\n")


def main():
    clean()
    for game, (place, method, info, entries, conditions) in PATCHES.items():
        path = os.path.join(FOLDER, game + ".json")
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        data["methods"].setdefault(method, info)
        data["conditions"].update(conditions)
        location = next((l for l in data["locations"] if l["name"] == place), None)
        if not location:
            location = {"name": place, "areas": []}
            data["locations"].append(location)
            data["locations"].sort(key=lambda l: l["name"].lower())
        area = next((a for a in location["areas"] if a["name"] == ""), None)
        if not area:
            area = {"name": "", "tables": []}
            location["areas"].insert(0, area)
        table = next((t for t in area["tables"] if t["method"] == method), None)
        if not table:
            table = {"method": method, "entries": []}
            area["tables"].append(table)
        new = [e for e in entries if e not in table["entries"]]
        table["entries"] += new
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
            f.write("\n")
        print(game, place, len(new), "added")


if __name__ == "__main__":
    main()
