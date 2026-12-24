#!/usr/bin/env python3
"""Adds wild rates to shared/data/encounters/scarlet.json and violet.json (0.9.2).

    python3 -I tools/build_sv_rates.py <dump-dir> [--check]

<dump-dir> holds files of the games' own data as JSON, from github.com/Xzonn/PokemonSV-pkNX (world/data/encount/):
    p.json            pokedata/pokedata/pokedata_array.json: who appears, with a weight per habitat
    pt_100000.json    point_data/point_data/encount_data_100000.json: every spawn point with its area, habitat and levels
    conv.cs           PKHeX's SpeciesConverter.cs (species numbers of the games → National Dex)

A spawn point picks one of the Pokémon that fit its area, habitat, levels and the time of day, by weight. The rate of a Pokémon
in a habitat is its chance at a point, averaged over all points of that habitat in the area. Which Pokémon an area has at all
stays as tools/build_encounters_new.py (PKHeX) and the corrections in the file say. Pokémon tied to one named spot, whose borders
aren't in the dump, go to the area "Some Spots" without a rate. No rates for Kitakami, the Terarium and Area Zero (most of their
Pokémon are tied to such spots) or for places inside another area (Poco Path, Inlet Grotto, Socarrat Trail…).
Can be run again on its own result.
"""
import json
import os
import re
import sys
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from build_encounters_new import pid  # noqa: E402

HABITATS = {1: ("prairie", "In the prairie"), 2: ("forest", "In the forest"), 3: ("town", "In towns"), 4: ("desert", "In the desert"),
            5: ("mountain", "In the mountains"), 6: ("snow", "In the snow"), 7: ("swamp", "In the swamp"), 8: ("lake", "In lakes"),
            9: ("river", "In rivers"), 10: ("ocean", "In the ocean"), 11: ("underground", "In the depths"), 12: ("rocky", "In rocky areas"),
            13: ("cave", "In caves"), 14: ("beach", "At the beach"), 15: ("flower", "In flower fields"), 16: ("bamboo", "In bamboo"),
            17: ("wasteland", "In the wasteland"), 18: ("volcano", "At the volcano"), 19: ("mine", "In the mine"),
            20: ("olive", "In olive groves"), 21: ("ruins", "In ruins"), 22: ("cave-water", "In cave water"), 23: ("chargestone", "In chargestone caves")}
TIMES = (("Morning", "time-dawn"), ("Noon", "time-day"), ("Evening", "time-dusk"), ("Night", "time-night"))
TIME_NAMES = {"time-dawn": "At dawn", "time-day": "During the day", "time-dusk": "At dusk", "time-night": "At night"}
SPOTS = "Some Spots"
# The areas' numbers in the games. Their names were found by level range and Pokémon: every Pokémon of an area is one PKHeX has there.
AREAS = {1: "South Province (Area One)", 3: "Pokémon League", 4: "South Province (Area Two)", 5: "South Province (Area Four)",
         6: "South Province (Area Six)", 7: "South Province (Area Five)", 8: "South Province (Area Three)", 9: "West Province (Area One)",
         10: "Asado Desert", 11: "West Province (Area Two)", 12: "West Province (Area Three)", 13: "Tagtree Thicket",
         14: "East Province (Area Three)", 15: "East Province (Area One)", 16: "East Province (Area Two)", 17: "Glaseado Mountain",
         18: "Casseroya Lake", 19: "Glaseado Mountain", 20: "North Province (Area Three)", 21: "North Province (Area One)",
         22: "North Province (Area Two)", 24: "South Paldean Sea", 25: "West Paldean Sea", 26: "East Paldean Sea", 27: "North Paldean Sea"}


def rows(folder, name):
    with open(os.path.join(folder, name + ".json"), encoding="utf-8") as f:
        d = json.load(f)
    return d if isinstance(d, list) else next(v for v in d.values() if isinstance(v, list))


def converter(folder):
    with open(os.path.join(folder, "conv.cs"), encoding="utf-8") as f:
        t = re.search(r"Table9InternalToNational =>\s*\[(.*?)\]", f.read(), re.S).group(1)
    shift = [int(x) for x in re.findall(r"-?\d+", re.sub(r"//.*", "", t))]
    return lambda n: n + shift[n - 917] if 0 <= n - 917 < len(shift) else n


def area_tables(folder, version):
    """place → {habitat: {time: {pokemon: (share, min, max)}}}"""
    national = converter(folder)
    # place → habitat → (area number, lowest and highest level) → points
    pool = defaultdict(lambda: defaultdict(Counter))
    for p in rows(folder, "pt_100000"):
        if p["Biome"] in HABITATS:
            pool[AREAS[p["AreaNo"]]][p["Biome"]][(p["AreaNo"], p["LevelRange"]["X"], p["LevelRange"]["Y"])] += 1
    everyone = []
    for e in rows(folder, "p"):
        if e["Version"][version] and not e["LocationName"]:
            # "4.5" is a typo in the games' own table: it counts as 4.
            areas = {int(float(x)) for x in e["Area"].split(",") if x} or set(AREAS)
            weights = {e[f"Biome{i}"]: e[f"LotValue{i}"] for i in range(1, 5) if e[f"Biome{i}"]}
            everyone.append((pid(national(e["DevId"]), e["Form"]), areas, weights, e["MinLevel"], e["MaxLevel"], e["Time"]))
    out = {}
    for place, habitats in pool.items():
        out[place] = {}
        for biome, points in habitats.items():
            times = {}
            for key, time in TIMES:
                share, span, used = Counter(), {}, 0
                for (no, lo, hi), n in points.items():
                    fits = [(p, w[biome], max(lo, a), min(hi, b)) for p, areas, w, a, b, t in everyone
                            if no in areas and w.get(biome) and t[key] and a <= hi and b >= lo]
                    total = sum(w for _, w, _, _ in fits)
                    used += n if total else 0
                    for p, w, a, b in fits:
                        share[p] += n * w / total
                        old = span.get(p, (a, b))
                        span[p] = (min(old[0], a), max(old[1], b))
                times[time] = {p: (s / used, *span[p]) for p, s in share.items()}
            if any(times.values()):
                out[place][biome] = times
    return out


def main():
    folder, check = sys.argv[1], "--check" in sys.argv
    for game, version in (("scarlet", "A"), ("violet", "B")):
        path = os.path.join(ROOT, "shared/data/encounters", game + ".json")
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        # What each place has today, rates or not.
        native = {}
        for loc in data["locations"]:
            had = [e for a in loc["areas"] if a["name"] in ("", SPOTS) for t in a["tables"] if t["method"] == "overworld" for e in t["entries"]]
            if had:
                native[loc["name"]] = had
        species = {n: {e["p"] for e in had} for n, had in native.items()}
        rated = {}
        for place, tables in area_tables(folder, version).items():
            rated[place] = {}
            for biome, times in tables.items():
                inside = {p for x in times.values() for p in x}
                strangers = inside - species[place]
                # Points just outside the place, such as river mouths of the South Paldean Sea.
                if len(strangers) > len(inside) * 0.2:
                    print(f"{game}: {place}, {HABITATS[biome][0]} left out: {len(strangers)} of {len(inside)} aren't listed there")
                    continue
                if strangers:
                    print(f"{game}: {place}, {HABITATS[biome][0]}: {sorted(strangers)} not listed there")
                rated[place][biome] = times
        if check:
            continue
        used = set()
        for loc in data["locations"]:
            if loc["name"] not in rated:
                continue
            entries, known = [], set()
            for biome, times in sorted(rated[loc["name"]].items()):
                same = all(times[t] == times["time-day"] for _, t in TIMES)
                # Nothing to choose where there is only one, such as in the seas.
                habitat = ["habitat-" + HABITATS[biome][0]] if len(rated[loc["name"]]) > 1 else []
                for time in ("time-day",) if same else [t for _, t in TIMES]:
                    for slot, (p, (share, lo, hi)) in enumerate(sorted(times[time].items(), key=lambda x: (-x[1][0], x[0])), 1):
                        if p not in species[loc["name"]]:
                            continue
                        entries.append({"p": p, "min": lo, "max": hi, "s": slot, "r": max(1, round(share * 1000)),
                                        "c": habitat + ([] if same else [time])})
                        known.add(p)
                        used |= set(entries[-1]["c"])
                        if not entries[-1]["c"]:
                            del entries[-1]["c"]
            rest = [{k: v for k, v in e.items() if k not in ("s", "r")} for e in native[loc["name"]] if e["p"] not in known]
            areas = {a["name"]: a for a in loc["areas"]}
            main_area = areas.setdefault("", {"name": "", "tables": []})
            main_area["tables"] = [{"method": "overworld", "entries": entries}] + [t for t in main_area["tables"] if t["method"] != "overworld"]
            areas.pop(SPOTS, None)
            if rest:
                areas[SPOTS] = {"name": SPOTS, "tables": [{"method": "overworld", "entries": rest}]}
            loc["areas"] = [areas[n] for n in sorted(areas, key=lambda n: (n != "", n != SPOTS, n))]
        names = {"habitat-" + k: v for k, v in HABITATS.values()}
        old = {k: v for k, v in data["conditions"].items() if not k.startswith("habitat-")}
        data["conditions"] = {**{k: {"name": names[k], "group": "Habitat", "default": False} for k in names if k in used},
                              **{t: {"name": n, "group": "Time", "default": t == "time-day"} for t, n in TIME_NAMES.items()}, **old}
        data["source"] = "PKHeX (github.com/kwsch/PKHeX); wild rates: the games' spawn tables; exclusives, mass outbreaks: Serebii"
        data["revision"] = 3
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
            f.write("\n")
        print(f"{game}: {len(rated)} places with rates, {os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    main()
