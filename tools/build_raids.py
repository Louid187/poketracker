#!/usr/bin/env python3
"""Builds shared/data/herba.json: the Tera Raids of Scarlet/Violet that can give Herba Mystica.

Source: Serebii's raid pages, saved as <folder>/5star.html and <folder>/6star.html
    https://www.serebii.net/scarletviolet/teraraidbattles/5star.shtml and 6star.shtml
    python3 -I tools/build_raids.py <folder>
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KINDS = ["Sweet", "Salty", "Sour", "Bitter", "Spicy"]
AREAS = ["paldea", "kitakami", "terarium"]
FORMS = {"128-p": "Paldean Form (Combat Breed)", "128-b": "Paldean Form (Blaze Breed)", "128-a": "Paldean Form (Aqua Breed)"}
SUFFIX = {"a": "Alolan Form", "g": "Galarian Form", "h": "Hisuian Form", "p": "Paldean Form"}


def main(folder):
    dex = json.load(open(ROOT + "/shared/data/pokedex.json"))
    by_id = {e["id"]: e for e in dex}
    base = {e["dex"]: e for e in dex if e["form"] is None}
    out, other = [], set()
    for stars in (5, 6):
        s = open(f"{folder}/{stars}star.html", encoding="latin-1").read()
        areas = [(m.start(), m.group(1)) for m in re.finditer(r'<a name="(paldea|kitakami|terarium)">', s)]
        rows = list(re.finditer(r'<tr>\s*(?:<td class="pkmn"><a href="/pokedex-sv/[^"]+"><img [^>]+></a></td>)+', s))
        for i, r in enumerate(rows):
            images = re.findall(r'small/([^"]+)\.png', r.group(0))
            body = s[r.end():rows[i + 1].start() if i + 1 < len(rows) else len(s)]
            names = re.findall(r'<td class="pkmn"><a href="/pokedex-sv/[^"]+">([^<]+)</a>', body)[:len(images)]
            games = re.findall(r'Game\?</b><br\s*/>(\w+)', body)[:len(images)]
            cells = re.split(r'<b>Item Drops</b>', body)[1:]
            assert len(images) == len(names) == len(games) == len(cells), (stars, images, len(names), len(games), len(cells))
            area = [a for pos, a in areas if pos < r.start()][-1]
            for image, name, game, cell in zip(images, names, games, cells):
                number, _, form = image.partition("-")
                entry = base[int(number)]
                if form:
                    wanted = FORMS.get(image) or SUFFIX.get(form)
                    match = next((e for e in dex if e["dex"] == entry["dex"] and e["form"] == wanted), None)
                    if match:
                        entry = match
                    else:
                        other.add((image, name))
                drops = {KINDS.index(k) for k in re.findall(r'alt="(\w+) Herba Mystica"', cell)}
                if drops:
                    row = {"p": entry["id"], "s": stars, "a": area, "k": sorted(drops)}
                    if game != "Both":
                        row["g"] = game.lower()
                    if row not in out:
                        out.append(row)
    out.sort(key=lambda r: (-r["s"], AREAS.index(r["a"]), by_id[r["p"]]["dex"], r["p"]))
    # Serebii lists 2.36 to 2.4 % and 3.03 to 3.05 % per kind.
    data = {"version": 1, "source": "https://www.serebii.net/scarletviolet/teraraidbattles/", "kinds": KINDS,
            "chance": {"5": 2.4, "6": 3}, "raids": out}
    with open(ROOT + "/shared/data/herba.json", "w") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print(len(out), "raids;", {k: sum(i in r["k"] for r in out) for i, k in enumerate(KINDS)})
    print("all five:", sorted({(by_id[r["p"]]["name"], r["s"]) for r in out if len(r["k"]) == 5}))
    print("shown as the usual form:", sorted(other))


main(sys.argv[1])
