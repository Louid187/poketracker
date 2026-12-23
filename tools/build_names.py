#!/usr/bin/env python3
"""Build the Pokémon names in other languages: shared/data/names.json.

Usage:
    python3 -I tools/build_names.py <pokeapi-csv-dir>

<pokeapi-csv-dir>  folder with pokemon_species_names.csv, pokemon_forms.csv, pokemon_form_names.csv
                   (from github.com/PokeAPI/pokeapi, data/v2/csv)
Run it after build_pokedex.py. English names stay in pokedex.json; a form without a translated name
falls back to the English one in the apps.
"""
import csv
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# code: (its own name, PokeAPI language ids in order of preference)
LANGUAGES = {"de": ("Deutsch", "6"), "fr": ("Français", "5"), "es": ("Español", "7"), "it": ("Italiano", "8"),
             "ja": ("日本語", "11", "1"), "ko": ("한국어", "3"), "zh-Hans": ("简体中文", "12"),
             "zh-Hant": ("繁體中文", "4")}


def read(folder, name):
    with open(os.path.join(folder, name), newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def main(folder):
    with open(os.path.join(ROOT, "shared/data/pokedex.json"), encoding="utf-8") as f:
        dex = json.load(f)
    with open(os.path.join(ROOT, "shared/data/dex-forms.json"), encoding="utf-8") as f:
        extra = json.load(f)["forms"]
    species = {(r["local_language_id"], int(r["pokemon_species_id"])): r["name"]
               for r in read(folder, "pokemon_species_names.csv")}
    genus = {(r["local_language_id"], int(r["pokemon_species_id"])): r["genus"]
             for r in read(folder, "pokemon_species_names.csv")}
    form_of = {int(r["pokemon_id"]): r["id"] for r in read(folder, "pokemon_forms.csv") if r["is_default"] == "1"}
    forms = {(r["local_language_id"], r["pokemon_form_id"]): r["form_name"]
             for r in read(folder, "pokemon_form_names.csv")}
    titles = {(r["local_language_id"], r["pokemon_form_id"]): r["pokemon_name"]
              for r in read(folder, "pokemon_form_names.csv")}
    ident = {r["identifier"]: r["id"] for r in read(folder, "pokemon_forms.csv")}
    out = []
    for code, (name, *ids) in LANGUAGES.items():
        pick = lambda table, key: next((table[(i, key)] for i in ids if table.get((i, key))), None)
        names = {str(d): pick(species, d) for d in sorted({e["dex"] for e in dex})}
        missing = [d for d, n in names.items() if not n]
        if missing:
            sys.exit(f"{code}: no name for {missing}")
        local = {str(e["id"]): pick(forms, form_of[e["id"]]) for e in dex if e["form"]}
        # Forms for a while: their full name.
        local.update({str(e["id"]): pick(titles, form_of.get(e["id"]) or ident[e["name"].lower() + "-" + e["form"].lower()]) for e in extra})
        gaps = [k for k, v in local.items() if not v]
        print(f"{code}: {len(names)} names, {len(local) - len(gaps)} of {len(local)} forms")
        out.append({"code": code, "name": name, "species": names, "forms": {k: v for k, v in local.items() if v},
                    "categories": {k: pick(genus, int(k)) for k in names}})
    path = os.path.join(ROOT, "shared/data/names.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"source": "PokeAPI", "languages": out}, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
