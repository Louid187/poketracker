#!/usr/bin/env python3
"""Build the names of moves, abilities, items, places, games and more in other languages: shared/data/terms.json.

Usage:
    python3 -I tools/build_terms.py <pokeapi-csv-dir>

<pokeapi-csv-dir>  folder with the *_names.csv files, egg_group_prose.csv, characteristic_text.csv, characteristics.csv,
                   locations.csv, regions.csv, versions.csv and natures.csv (from github.com/PokeAPI/pokeapi, data/v2/csv)
Run it after build_facts.py, build_items.py and the encounter tools. English stays in their files; what has no
translated name is left out and stays English in the apps. Pokémon names: build_names.py.
"""
import csv
import glob
import json
import os
import re
import sys
import unicodedata
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from build_names import LANGUAGES  # noqa: E402

DATA = os.path.join(ROOT, "shared", "data")
ENGLISH = "9"
# HP, Attack, Defense, Sp. Atk, Sp. Def, Speed, as short as the games write them.
STATS = {
    "de": ["KP", "Angriff", "Vert.", "Sp.-Ang.", "Sp.-Vert.", "Initiative"],
    "fr": ["PV", "Attaque", "Défense", "Atq. Spé.", "Déf. Spé.", "Vitesse"],
    "es": ["PS", "Ataque", "Defensa", "At. Esp.", "Def. Esp.", "Velocidad"],
    "it": ["PS", "Attacco", "Difesa", "Att. Sp.", "Dif. Sp.", "Velocità"],
    "ja": ["HP", "こうげき", "ぼうぎょ", "とくこう", "とくぼう", "すばやさ"],
    "ko": ["HP", "공격", "방어", "특수공격", "특수방어", "스피드"],
    "zh-Hans": ["HP", "攻击", "防御", "特攻", "特防", "速度"],
    "zh-Hant": ["HP", "攻擊", "防禦", "特攻", "特防", "速度"],
}
# Our game id where it isn't PokeAPI's with capital letters.
GAMES = {"firered": "fireRed", "leafgreen": "leafGreen", "heartgold": "heartGold", "soulsilver": "soulSilver", "legends-za": "legendsZA"}


def main(folder):
    def rows(name):
        with open(os.path.join(folder, name + ".csv"), encoding="utf-8") as f:
            return list(csv.DictReader(f))

    def load(name):
        with open(os.path.join(DATA, name), encoding="utf-8") as f:
            return json.load(f)

    def names(file, key, value="name"):
        out = defaultdict(dict)
        for r in rows(file):
            if r[value].strip():
                out[r[key]][r["local_language_id"]] = r[value].strip()
        return out

    facts, items, balls = load("facts.json"), load("items.json")["items"], load("balls.json")["balls"]
    moves, abilities, item_names = names("move_names", "move_id"), names("ability_names", "ability_id"), names("item_names", "item_id")
    natures, types, eggs = names("nature_names", "nature_id"), names("type_names", "type_id"), names("egg_group_prose", "egg_group_id")
    versions, regions, places = names("version_names", "version_id"), names("region_names", "region_id"), names("location_names", "location_id")
    texts = names("characteristic_text", "characteristic_id", "message")
    nature_ids = {r["identifier"]: r["id"] for r in rows("natures")}
    type_ids = {r["identifier"]: r["id"] for r in rows("types")}
    region_ids = {r["identifier"]: r["id"] for r in rows("regions")}
    item_of = {i["n"]: str(i["id"]) for i in items}

    def camel(s):
        first, *rest = s.split("-")
        return GAMES.get(s) or first + "".join(w.capitalize() for w in rest)

    ours = {g["id"] for g in load("odds.json")["games"]}
    version_ids = {camel(r["identifier"]): r["id"] for r in rows("versions")}
    if ours - set(version_ids):
        sys.exit(f"No PokeAPI version for {sorted(ours - set(version_ids))}")

    # Every place the apps show: the encounter files and the item places (without what stands in brackets).
    wanted = set()
    for path in glob.glob(os.path.join(DATA, "encounters", "*.json")):
        with open(path, encoding="utf-8") as f:
            wanted |= {loc["name"] for loc in json.load(f)["locations"]}
    for path in glob.glob(os.path.join(DATA, "items", "*.json")):
        with open(path, encoding="utf-8") as f:
            file = json.load(f)
        for part in ("items", "machines"):
            for x in file.get(part, {}).values():
                for key in ("l", "s"):
                    wanted |= {p for p in x.get(key) or [] if isinstance(p, str)}
    wanted = {re.sub(r" \(.*", "", p).strip() for p in wanted}
    by_english = defaultdict(list)
    for i, n in places.items():
        if ENGLISH in n:
            by_english[n[ENGLISH].lower()].append(n)

    out = []
    for code, (own, *ids) in LANGUAGES.items():
        def pick(n):
            return next((n[i] for i in ids if i in n), None)

        def table(keys):
            return {k: v for k, v in ((k, pick(n)) for k, n in keys) if v}

        found = {}
        for p in sorted(wanted):
            name = next((v for v in map(pick, by_english.get(p.lower(), [])) if v), None)
            if name and name != p:
                found[p] = name
        # The routes PokeAPI has no name for follow the others' pattern ("Route #" where they are called the same).
        patterns = defaultdict(int)
        for p in wanted:
            m = re.fullmatch(r"Route (\d+)", p)
            name = m and next((v for v in map(pick, by_english.get(p.lower(), [])) if v), None)
            if name:
                patterns[unicodedata.normalize("NFKC", name).replace(m[1], "#")] += 1
        pattern = max(patterns, key=patterns.get) if patterns else "Route #"
        for p in wanted:
            m = re.fullmatch(r"Route (\d+)", p)
            if m and pattern != "Route #" and p not in found and p.lower() not in by_english:
                found[p] = pattern.replace("#", m[1])
        # Routes are easier to read and to find with normal digits.
        found = {p: unicodedata.normalize("NFKC", n) if p.startswith("Route ") else n for p, n in found.items()}
        characteristics = [[None] * 5 for _ in range(6)]
        for r in rows("characteristics"):
            # PokeAPI's stat ids: 1 HP, 2 Attack, 3 Defense, 4 Sp. Atk, 5 Sp. Def, 6 Speed.
            characteristics[int(r["stat_id"]) - 1][int(r["gene_mod_5"])] = pick(texts[r["id"]])
        out.append({
            "code": code, "name": own,
            "moves": table((m, moves[m]) for m in facts["moves"]),
            "abilities": table((a, abilities[a]) for a in facts["abilities"]),
            "items": table((str(i["id"]), item_names[str(i["id"])]) for i in items),
            "balls": table((b["id"], item_names[item_of[b["name"]]]) for b in balls if b["name"] in item_of),
            "natures": table((k, natures[i]) for k, i in nature_ids.items()),
            "types": table((t, types[type_ids[t]]) for t in facts["types"]),
            "eggGroups": table((e, eggs[e]) for e in facts["eggGroups"]),
            "games": table((g, versions[version_ids[g]]) for g in sorted(ours)),
            "regions": table((r, regions[i]) for r, i in region_ids.items()),
            "places": dict(sorted(found.items())),
            "stats": STATS[code],
            "characteristics": characteristics if all(all(c) for c in characteristics) else None,
        })
        print(code, {k: len(v) for k, v in out[-1].items() if isinstance(v, dict)}, "of", len(wanted), "places")
    path = os.path.join(DATA, "terms.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"source": "PokeAPI", "languages": out}, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
