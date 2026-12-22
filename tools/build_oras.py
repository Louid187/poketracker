#!/usr/bin/env python3
"""Rebuild shared/data/encounters/omegaRuby.json and alphaSapphire.json with Serebii's tables.

PokeAPI has only part of these games (146 species each, no DexNav Pokémon, most Mirage spots missing).
Wild tables (grass, water, rods, rocks, hordes, DexNav, soaring) come from Serebii's Pokéarth pages;
gifts and set encounters with their conditions stay as built by build_encounters.py, so run that first.

Usage (from the repo root):
    python3 -I tools/build_oras.py <dir with the saved pages of serebii.net/pokearth/hoenn/*.shtml as *.html>
Then: python3 -I tools/build_availability.py && python3 -I tools/build_versions.py
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "shared/data/encounters")
GAMES = {"Omega Ruby": "omegaRuby", "Alpha Sapphire": "alphaSapphire"}
# Serebii's anchor ending → our method.
METHODS = {"grass": "walk", "horde": "horde", "dexnav": "dexnav", "surf": "surf", "oldrod": "old-rod",
           "goodrod": "good-rod", "superrod": "super-rod", "rocksmash": "rock-smash"}
NEW_METHODS = {"dexnav": {"name": "DexNav, after the National Pokédex", "random": True},
               "soaring": {"name": "Flying Pokémon while soaring", "random": True}}
WILD = set(METHODS.values()) | {"seaweed"}
# Page → place name, where the page name isn't ours.
PLACES = {"evergrandecity": "Ever Grande City", "mt.pyre": "Mt. Pyre", "soaringinthesky": "Soaring in the sky",
          "aquahideout": "Team Magma/Aqua Hideout", "magmahideout": "Team Magma/Aqua Hideout"}
# Anchor area → our area name.
AREAS = {"1froom2": "1F Room 2", "b1froom2": "B1F Room 2", "sidepath": "Side Path", "hightideroom1": "High Tide Room 1",
         "hightideroom2": "High Tide Room 2", "lowtideroom1": "Low Tide Room 1", "lowtideroom2": "Low Tide Room 2",
         "lowtideb1f": "Low Tide B1F", "lowtideb2f": "Low Tide B2F", "lowtideb3f": "Low Tide B3F",
         "desertruins": "Desert Ruins", "underwater": "Underwater", "island": "", "northeast": "Northeast",
         "northwest": "Northwest", "southeast": "Southeast", "southwest": "Southwest"}


def text(html):
    return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", html)).strip()


def tables(html):
    """(anchor, heading, game, Pokémon) for every table of Omega Ruby or Alpha Sapphire."""
    anchor = heading = ""
    out = []
    for table in re.findall(r'<table class="extradextable"[^>]*>.*?</table>', html, re.S):
        game = row = None
        for tr in re.findall(r"<tr[^>]*>(.*?)</tr>", table, re.S):
            cells = re.findall(r"<td([^>]*)>(.*?)</td>", tr, re.S)
            if len(cells) == 1 and "colspan" in cells[0][0]:
                title = text(cells[0][1])
                game = next((g for n, g in GAMES.items() if n in title), None)
                row = None
                if not game:
                    m = re.search(r'name="([^"]*)"', cells[0][1])
                    anchor, heading = m.group(1) if m else "", title
                continue
            if not game:
                continue
            sprites = re.findall(r"/pokemon/(?:small/)?([0-9a-z-]+)\.(?:png|gif)", tr)
            if sprites:
                row = [{"id": s} for s in sprites]
                out.append((anchor, heading, game, row))
            elif row and cells:
                m = re.search(r'class="(\w+)"', cells[0][0])
                if m and m.group(1) in ("name", "rate", "level"):
                    for p, c in zip(row, cells):
                        p[m.group(1)] = text(c[1])
    return out


def area_name(raw, known):
    if raw in AREAS:
        return AREAS[raw]
    squash = lambda s: re.sub(r"[^a-z0-9]", "", s.lower())
    for k in known:
        if squash(k) == raw:
            return k.replace(" Of ", " of ")
    if re.fullmatch(r"b?\d+f", raw):
        return raw.upper()
    m = re.fullmatch(r"([a-z]+)(\d+)", raw)
    if m and "of" not in raw:
        return f"{m.group(1).capitalize()} {m.group(2)}"
    # "northofroute124" → "North of Route 124"
    s = re.sub(r"route(\d+)", r"Route \1", raw)
    s = re.sub(r"^(north|south|east|west)of", r"\1 of ", s)
    s = re.sub(r"(dewford)town", r"\1 Town", s)
    s = re.sub(r"shoalcave", "Shoal Cave", s)
    return " ".join(w if w == "of" else w[:1].upper() + w[1:] for w in s.split())


def main():
    folder = sys.argv[1]
    dex = {p["id"] for p in json.load(open(os.path.join(ROOT, "shared/data/pokedex.json")))}
    files = {g: json.load(open(os.path.join(OUT, g + ".json"))) for g in GAMES.values()}
    known = {l["name"]: [a["name"] for a in l["areas"]] for l in files["omegaRuby"]["locations"]}
    by_key = {re.sub(r"[^a-z0-9]", "", n.lower()): n for n in known}
    wild = {g: {} for g in files}
    for f in sorted(os.listdir(folder)):
        if f.startswith("_") or not f.endswith(".html"):
            continue
        page = f[:-5]
        html = open(os.path.join(folder, f), encoding="latin-1").read()
        title = re.search(r"<title>(.*?)</title>", html, re.S)
        place = PLACES.get(page) or by_key.get(re.sub(r"[^a-z0-9]", "", page))
        if not place:
            place = re.sub(r"route(\d+)", r"route \1", page)
            place = re.sub(r"([a-z])(city|town|cave|cavern|pillar|chamber|tunnel|slab|road)$", r"\1 \2", place).title()
        for anchor, heading, game, row in tables(html):
            raw, _, kind = anchor.rpartition("-")
            if kind == "interact":
                continue
            method = "soaring" if heading == "Shaking Areas" else METHODS[kind]
            if raw == "underwater":
                method = "seaweed"
            area = area_name(raw, known.get(place, []))
            if place.startswith("Mirage") and area in ("Northeast", "Southeast"):
                area = {"Northeast": "Northeast of Route 125", "Southeast": "Southeast of Route 129"}[area]
            if "Tall Grass" in heading:
                area = f"{area}, very tall grass" if area else "Very tall grass"
            out = []
            for slot, p in enumerate(row, 1):
                pid = int(p["id"].split("-")[0])
                assert pid in dex, (page, p)
                lo, hi = [int(x) for x in re.findall(r"\d+", p["level"])[:2]]
                e = {"p": pid, "min": lo, "max": hi, "s": slot}
                rate = re.match(r"(\d+)", p.get("rate", ""))
                if rate:
                    e["r"] = int(rate.group(1))
                out.append(e)
            total = sum(e.get("r", 0) for e in out)
            assert total in (0, 100), (page, anchor, total)
            key = (place, area, method)
            assert key not in wild[game], key
            wild[game][key] = out
    for game, data in files.items():
        places = {}
        for loc in data["locations"]:
            name = "Team Magma/Aqua Hideout" if loc["name"] in ("Team Magma Hideout", "Team Aqua Hideout") else loc["name"]
            for area in loc["areas"]:
                keep = [t for t in area["tables"] if t["method"] not in WILD | set(NEW_METHODS)]
                if keep:
                    places.setdefault(name, {}).setdefault(area["name"], []).extend(keep)
        for (place, area, method), entries in wild[game].items():
            places.setdefault(place, {}).setdefault(area, []).append({"method": method, "entries": entries})
        number = lambda s: [int(x) if x.isdigit() else x.lower() for x in re.split(r"(\d+)", s)]
        data["locations"] = [{"name": n, "areas": [{"name": a, "tables": t} for a, t in sorted(areas.items(), key=lambda x: number(x[0]))]}
                             for n, areas in sorted(places.items(), key=lambda x: number(x[0]))]
        used = {t["method"] for l in data["locations"] for a in l["areas"] for t in a["tables"]}
        names = {**data["methods"], **NEW_METHODS}
        if "rock-smash" not in names:
            names["rock-smash"] = {"name": "Smashing rocks", "random": True}
        data["methods"] = {m: names[m] for m in sorted(used)}
        data["source"] = "PokeAPI (gifts and set encounters), Serebii (wild Pokémon)"
        data["revision"] = 2
        with open(os.path.join(OUT, game + ".json"), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
            f.write("\n")
        species = {e["p"] for l in data["locations"] for a in l["areas"] for t in a["tables"] for e in t["entries"]}
        print(game, len(data["locations"]), "places,", len(species), "Pokémon")


if __name__ == "__main__":
    main()
