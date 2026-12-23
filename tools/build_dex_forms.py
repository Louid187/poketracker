#!/usr/bin/env python3
"""Build shared/data/dex-forms.json: forms a Pokémon only takes for a while (Mega, Primal, Gigantamax, Zen Mode, ...), and Cosplay Pikachu.

Usage (after build_pokedex.py, before build_facts.py and build_names.py):
    python3 -I tools/build_dex_forms.py <pokeapi-csv-dir>

<pokeapi-csv-dir>  as for build_pokedex.py, with version_groups.csv

They are only shown on the page of their Pokémon: never a catch, a slot or part of a total. Fields as in pokedex.json, and
    title:  the full English name ("Mega Charizard X"); `form` is the short one for the strip.
    of:     the entry in pokedex.json it belongs to.
    kind:   mega, primal, gmax, battle or costume.
    gen:    the generation that brought it.
    sprite: the sprite file's name, where it isn't the id. These have made-up ids from 100000 on, and no entry in facts.json.
"""
import csv
import json
import os
import re
import sys

DATA = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "shared/data")
ENGLISH = "9"
KINDS = ["mega", "primal", "gmax", "battle", "costume"]
COSTUMES = {"pikachu-rock-star": "Rock Star", "pikachu-belle": "Belle", "pikachu-pop-star": "Pop Star", "pikachu-phd": "Ph. D.",
            "pikachu-libre": "Libre", "pikachu-cosplay": "Cosplay"}
BATTLE = ("castform-", "-zen", "-pirouette", "-blade", "-ash", "-complete", "-school", "-busted", "-ultra", "-gulping", "-gorging",
          "-noice", "-hangry", "-crowned", "-eternamax", "-hero", "-terastal", "-stellar")
# Look exactly like another one: totem Pokémon, and Toxtricity's second Gigantamax form.
SAME = ("totem", "toxtricity-low-key-gmax")
# Without an id of their own: form identifier → short name.
SHARED = {"cherrim-sunshine": "Sunshine", "xerneas-active": "Active"}
OF = {"darmanitan-galar-zen": "darmanitan-galar-standard", "floette-mega": "floette-eternal"}
TITLES = {"greninja-ash": "Ash-Greninja", "meowstic-female-mega": "Mega Meowstic (Female)", "meowstic-male-mega": "Mega Meowstic (Male)",
          "cherrim-sunshine": "Sunshine Cherrim", "xerneas-active": "Active Xerneas", "pikachu-cosplay": "Cosplay Pikachu"}


def read(folder, name):
    with open(os.path.join(folder, name + ".csv"), newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def kind(ident):
    if "-mega" in ident: return "mega"
    if ident.endswith("-primal"): return "primal"
    if ident.endswith("-gmax"): return "gmax"
    if ident in COSTUMES: return "costume"
    return "battle" if any(w in ident for w in BATTLE) or ident in SHARED else None


def short(ident, k, name):
    if ident in SHARED: return SHARED[ident]
    if k == "costume": return COSTUMES[ident]
    if k == "primal": return "Primal"
    if k == "gmax": return "Gigantamax"
    if k == "mega": return "Mega" + (" " + ident[-1].upper() if re.search(r"-mega-[xyz]$", ident) else "")
    return re.sub(r" (Form|Mode|Forme)$", "", {"greninja-ash": "Ash", "necrozma-ultra": "Ultra"}.get(ident, name))


def main(folder):
    with open(os.path.join(DATA, "pokedex.json"), encoding="utf-8") as f:
        dex = {e["id"]: e for e in json.load(f)}
    idents = {int(p["id"]): p["identifier"] for p in read(folder, "pokemon")}
    default = {int(p["species_id"]): int(p["id"]) for p in read(folder, "pokemon") if p["is_default"] == "1"}
    species = {int(p["id"]): int(p["species_id"]) for p in read(folder, "pokemon")}
    listed = {idents[i]: i for i in dex}
    names = {r["pokemon_form_id"]: r for r in read(folder, "pokemon_form_names") if r["local_language_id"] == ENGLISH}
    gens = {r["id"]: int(r["generation_id"]) for r in read(folder, "version_groups")}
    type_names = {r["id"]: r["identifier"] for r in read(folder, "types")}
    types = {}
    for r in sorted(read(folder, "pokemon_types"), key=lambda r: int(r["slot"])):
        types.setdefault(int(r["pokemon_id"]), []).append(type_names[r["type_id"]])
    out = []
    for f in read(folder, "pokemon_forms"):
        pid, ident = int(f["pokemon_id"]), f["identifier"]
        shared = ident in SHARED
        if (pid in dex and not shared) or (not shared and f["is_default"] != "1") or any(w in ident for w in SAME):
            continue
        k = kind(ident)
        if k is None:
            continue
        # The listed form its name starts with (magearna-original-mega), else the usual one.
        starts = [i for i in dex if dex[i]["dex"] == species[pid] and ident.startswith(idents[i] + "-")]
        own = pid if shared else listed[OF[ident]] if ident in OF else max(starts, key=lambda i: len(idents[i]), default=default[species[pid]])
        base = dex[own]
        e = {"id": 100000 + pid if shared else pid, "dex": base["dex"], "name": base["name"],
             "form": short(ident, k, names[f["id"]]["form_name"]), "title": TITLES.get(ident) or names[f["id"]]["pokemon_name"],
             "kind": k, "of": own, "generation": base["generation"], "gen": gens[f["introduced_in_version_group_id"]], "types": types[pid]}
        if shared: e["sprite"] = f"{pid}-{f['form_identifier']}"
        for key in ("gender", "eggs", "cycles"):
            if key in base: e[key] = base[key]
        if k == "costume": e["gender"] = "f"
        out.append(e)
    out.sort(key=lambda e: (e["dex"], KINDS.index(e["kind"]), e["id"]))
    with open(os.path.join(DATA, "dex-forms.json"), "w", encoding="utf-8") as f:
        json.dump({"version": 1, "forms": out}, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(len(out), "forms:", {k: sum(e["kind"] == k for e in out) for k in KINDS})
    for e in out:
        print(e["id"], e["title"], "|", e["form"], "|", idents[e["of"]], "/".join(e["types"]), e["gen"])


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
