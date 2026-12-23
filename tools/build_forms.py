#!/usr/bin/env python3
"""Build shared/data/forms.json: forms that only look different, and Pokémon whose females look different.

Usage:
    python3 -I tools/build_forms.py <pokeapi-csv-dir> <sprites-repo>

<pokeapi-csv-dir>  folder with pokemon_forms.csv, pokemon_form_names.csv and version_groups.csv (github.com/PokeAPI/pokeapi, data/v2/csv)
<sprites-repo>     a clone of github.com/PokeAPI/sprites (blobless is enough: only the file list is read)

Forms with a Pokémon id of their own (Alolan, Rotom, ...) are in pokedex.json already.
    forms:   {pokemon id: [{id, name, gen?, home?, pixel?}]}, the default form first. `id` is what a catch stores and never changes.
             gen: the first generation that has it, where that is later than the Pokémon's own.
             home / pixel: the sprite's file name without .png; missing = the Pokémon's own sprite.
    genders: ids with a female sprite in the "female" folders; "pixelOnly" / "homeOnly" where just one style has it.
"""
import csv
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "shared/data/forms.json")
HOME, PIXEL = "sprites/pokemon/other/home", "sprites/pokemon"
# Left out: Spinda (user's rule), Mothim, Scatterbug and Spewpa (every form looks the same), and forms by gender (see genders).
SKIP = {327, 414, 664, 665, 592, 593, 668}
# Arceus' ??? type can't be kept.
SKIP_FORMS = {(493, "unknown")}


def read(folder, name):
    with open(os.path.join(folder, name), newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def main(csv_dir, repo):
    def files(folder):
        out = subprocess.run(["git", "-C", repo, "ls-tree", "--name-only", "HEAD", folder + "/"],
                             check=True, capture_output=True, text=True).stdout
        return {os.path.basename(x)[:-4] for x in out.splitlines() if x.endswith(".png")}
    both = {k: files(p) & files(p + "/shiny") for k, p in (("home", HOME), ("pixel", PIXEL))}
    female = {k: files(p + "/female") & files(p + "/shiny/female") for k, p in (("home", HOME), ("pixel", PIXEL))}
    dex = {e["id"]: e for e in json.load(open(os.path.join(ROOT, "shared/data/pokedex.json"), encoding="utf-8"))}
    names = {r["pokemon_form_id"]: r["form_name"] for r in read(csv_dir, "pokemon_form_names.csv") if r["local_language_id"] == "9"}

    gens = {r["id"]: int(r["generation_id"]) for r in read(csv_dir, "version_groups.csv")}

    forms = {}
    for r in read(csv_dir, "pokemon_forms.csv"):
        pid, ident = int(r["pokemon_id"]), r["form_identifier"]
        if pid not in dex or pid in SKIP or (pid, ident) in SKIP_FORMS or r["is_battle_only"] == "1":
            continue
        if not ident and pid != 649:
            continue
        default = r["is_default"] == "1"
        name = names.get(r["id"]) or ident.replace("-", " ").title() or "Normal"
        f = {"id": ident or "normal", "name": name, "order": (not default, int(r["form_order"]), int(r["id"]))}
        if gens[r["introduced_in_version_group_id"]] > dex[pid]["generation"]:
            f["gen"] = gens[r["introduced_in_version_group_id"]]
        if not default:
            for style in both:
                if f"{pid}-{ident}" in both[style]:
                    f[style] = f"{pid}-{ident}"
        forms.setdefault(pid, []).append(f)
    forms = {p: sorted(l, key=lambda f: f["order"]) for p, l in sorted(forms.items()) if len(l) > 1}
    for p, l in forms.items():
        assert len({f["id"] for f in l}) == len(l), p
        for f in l:
            del f["order"]

    # Where the female is an entry of its own (Meowstic, Indeedee, ...), there is nothing to add.
    own = {e["dex"] for e in dex.values() if e.get("form") and "Female" in e["form"]}
    usable = {int(x) for s in female.values() for x in s if x.isdigit() and int(x) in dex}
    genders = sorted(i for i in usable if dex[i]["dex"] not in own and "gender" not in dex[i])
    assert not set(genders) & set(forms), "a Pokémon with forms and gender differences needs a slot for each pair"
    out = {"version": 1, "forms": {str(p): l for p, l in forms.items()}, "genders": genders,
           "homeOnly": [i for i in genders if str(i) not in female["pixel"]],
           "pixelOnly": [i for i in genders if str(i) not in female["home"]]}
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print(len(forms), "Pokémon,", sum(len(l) - 1 for l in forms.values()), "extra forms,", len(genders), "genders;",
          "home only", out["homeOnly"], "pixel only", out["pixelOnly"])
    for p, l in forms.items():
        print(p, dex[p]["name"], len(l), [f["name"] for f in l][:5], "no home:", sum("home" not in f for f in l[1:]))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
