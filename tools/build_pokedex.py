#!/usr/bin/env python3
"""Build the app's bundled Pokédex (names + forms): shared/data/pokedex.json.

Usage:
    python3 -I tools/build_pokedex.py <pokeapi-csv-dir> <sprites-repo> <app-resources-dir>

<pokeapi-csv-dir>    folder with pokemon.csv, pokemon_species.csv, pokemon_species_names.csv,
                     pokemon_forms.csv, pokemon_form_names.csv, pokemon_types.csv, types.csv,
                     pokemon_egg_groups.csv
                     (from github.com/PokeAPI/pokeapi, data/v2/csv)
<sprites-repo>       a clone of github.com/PokeAPI/sprites (a blobless clone is enough: only the
                     file list is read, to keep Pokémon that have HOME and pixel sprites)
<out-dir>  shared/data

Sprites are not bundled: the app downloads them from the sprites repo (see SpriteStore.swift).
"""
import csv
import json
import os
import shutil
import subprocess
import sys

ENGLISH = "9"

# Alternate (non-default) Pokémon worth listing as their own dex entry.
# Forms for a while (Mega, Gigantamax, Primal, Zen mode, …) are in dex-forms.json (tools/build_dex_forms.py). Left out everywhere:
# totems and others that look exactly like the usual form.
SKIP_WORDS = ("-totem", "-gmax", "-mega", "-primal", "-starter", "-eternamax",
              "-busted", "-zen", "-school", "-crowned", "-complete", "-ash", "-battle-bond",
              "-power-construct", "-own-tempo", "-blade", "-pirouette", "-ultra",
              "-stellar", "-terastal", "-noice", "-hangry", "-gulping", "-gorging",
              "-meteor", "-low-key-gmax", "-amped-gmax", "-hero", "-mode", "-build", "-totem-")
# Only given away: they don't evolve, nothing evolves into them and no egg hatches them.
GIFTS = ("-cap", "floette-eternal")
FORM_LABELS = {"hoopa-unbound": "Unbound"}

# Every listed Pokémon must have normal and shiny sprites in each of these folders.
REQUIRED_SPRITE_DIRS = ("sprites/pokemon/other/home", "sprites/pokemon/other/home/shiny",
                        "sprites/pokemon", "sprites/pokemon/shiny")


def read(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def sprite_files(repo, folder):
    out = subprocess.run(["git", "-C", repo, "ls-tree", "--name-only", "HEAD", folder + "/"],
                         check=True, capture_output=True, text=True).stdout
    return {os.path.basename(line) for line in out.splitlines()}


def main(csv_dir, repo, out_dir):
    species = {r["id"]: r for r in read(os.path.join(csv_dir, "pokemon_species.csv"))}
    names = {r["pokemon_species_id"]: r["name"]
             for r in read(os.path.join(csv_dir, "pokemon_species_names.csv"))
             if r["local_language_id"] == ENGLISH}
    forms = read(os.path.join(csv_dir, "pokemon_forms.csv"))
    form_names = {r["pokemon_form_id"]: r for r in read(os.path.join(csv_dir, "pokemon_form_names.csv"))
                  if r["local_language_id"] == ENGLISH}
    default_form_of = {f["pokemon_id"]: f for f in forms if f["is_default"] == "1"}
    available = [sprite_files(repo, d) for d in REQUIRED_SPRITE_DIRS]
    type_names = {r["id"]: r["identifier"] for r in read(os.path.join(csv_dir, "types.csv"))}
    types_of = {}
    for r in sorted(read(os.path.join(csv_dir, "pokemon_types.csv")), key=lambda r: int(r["slot"])):
        types_of.setdefault(int(r["pokemon_id"]), []).append(type_names[r["type_id"]])

    entries = []
    for p in read(os.path.join(csv_dir, "pokemon.csv")):
        pid, sid = int(p["id"]), p["species_id"]
        ident = p["identifier"]
        sp = species[sid]
        if p["is_default"] != "1":
            form = default_form_of.get(p["id"])
            if form is None or form["is_battle_only"] == "1" or form["is_mega"] == "1":
                continue
            if any(w in ident for w in SKIP_WORDS):
                continue
        gift = any(w in ident for w in GIFTS)
        # Pikachu in a cap is never shiny, so HOME has no shiny picture of it (the apps show the pixel one).
        if not all(f"{pid}.png" in files for i, files in enumerate(available) if not (gift and i == 1)):
            continue
        form_label = None
        if p["is_default"] != "1":
            fn = form_names.get(default_form_of[p["id"]]["id"], {})
            form_label = FORM_LABELS.get(ident) or fn.get("form_name") or default_form_of[p["id"]]["form_identifier"].replace("-", " ").title()
        entries.append({
            "id": pid,
            "dex": int(sid),
            "name": names[sid],
            "form": form_label,
            "generation": int(sp["generation_id"]),
            "types": types_of.get(pid, []),
        })
        # Gender: absent = male or female; "m"/"f" = only that one; "n" = genderless.
        # Forms that are one gender (Indeedee, Meowstic, Basculegion, Oinkologne) carry it in the name.
        rate = int(sp["gender_rate"])
        gender = {-1: "n", 0: "m", 8: "f"}.get(rate)
        if ident.endswith("-female"):
            gender = "f"
        elif ident.endswith("-male"):
            gender = "m"
        if gender:
            entries[-1]["gender"] = gender
        if gift:
            entries[-1]["evolves"] = False
        elif sp["evolves_from_species_id"]:
            # Species it evolves from (national dex number), for the Evolved To picker.
            entries[-1]["from"] = int(sp["evolves_from_species_id"])

    # Frillish, Jellicent and Pyroar are listed as male, but their females have no entry: both genders.
    female = {e["dex"] for e in entries if e.get("gender") == "f"}
    for e in entries:
        if e.get("gender") == "m" and e["dex"] not in female and species[str(e["dex"])]["gender_rate"] != "0":
            del e["gender"]

    # Breeding: a family can be bred when any of its species is outside the "no-eggs" group (15),
    # so babies like Pichu count as breedable. Unbreedable families get "eggs": false.
    groups = {}
    for r in read(os.path.join(csv_dir, "pokemon_egg_groups.csv")):
        groups.setdefault(int(r["species_id"]), set()).add(r["egg_group_id"])
    parent = {int(k): int(v["evolves_from_species_id"]) for k, v in species.items() if v["evolves_from_species_id"]}

    def root(n):
        while n in parent:
            n = parent[n]
        return n
    breedable_roots = {root(n) for n, g in groups.items() if g - {"15"}}
    # Eggs never hatch these: Ditto (breeds others only) and Manaphy (its eggs hatch Phione).
    never_hatched = {132, 490}
    for e in entries:
        if root(e["dex"]) not in breedable_roots or e["dex"] in never_hatched or e.get("evolves") is False:
            e["eggs"] = False
        else:
            # Egg cycles of the species that hatches (the start of the line), for the egg helper.
            e["cycles"] = int(species[str(root(e["dex"]))]["hatch_counter"])

    entries.sort(key=lambda e: (e["dex"], e["id"]))
    if not entries:
        sys.exit("No entries found: check the CSV folder and the sprites repo path.")
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "pokedex.json"), "w", encoding="utf-8") as f:
        json.dump(entries, f, ensure_ascii=False, separators=(",", ":"))
    # Flutter can't bundle files outside its folder, so the Windows/Android app keeps an identical
    # copy (a test in flutter/test/ fails when they differ).
    flutter_copy = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "flutter", "assets", "pokedex.json")
    if os.path.isdir(os.path.dirname(flutter_copy)):
        shutil.copyfile(os.path.join(out_dir, "pokedex.json"), flutter_copy)
    print(f"{len(entries)} entries, {sum(1 for e in entries if e['form'])} alternate forms")


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
