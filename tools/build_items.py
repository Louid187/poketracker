#!/usr/bin/env python3
"""Build shared/data/items.json (names, kinds, what they do; bundled) and shared/data/items/<game>.json
(where to get each item and TM; downloaded by the apps).

Usage:
    python3 -I tools/build_items.py <pokeapi-csv-dir> <saved-serebii-item-pages-dir> <saved-serebii-tm-lists-dir>

Names and effects come from PokeAPI (missing ones: tools/item_texts.json, written by hand); the places are
facts read from Serebii's item pages; TM places of Scarlet/Violet and Legends: Z-A from its TM lists
(scarletviolet_tm.html, legendsz-a_tm.html), other gaps from the older games' lists (TM_TABLES) and
tools/tm_places.json (written by hand, wins over the rest). Colosseum and XD have no item pages there: their places are in
tools/orre_places.json (from Serebii's item lists of both games). Format: shared/formats/README.md → Items.
"""
import csv
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import item_places  # noqa: E402

DATA = os.path.join(ROOT, "shared", "data")
ENGLISH = "9"
# Our kinds, in the app's order, with the PokeAPI categories in them. Story items, mail, dolls… are left out.
KINDS = [
    ("balls", ["standard-balls", "special-balls", "apricorn-balls", "apricorn-box"]),
    ("evolution", ["evolution"]),
    ("held", ["held-items", "choice", "type-enhancement", "bad-held-items", "training", "effort-training",
              "species-specific", "plates", "memories", "jewels"]),
    ("berries", ["medicine", "picky-healing", "baking-only", "effort-drop", "type-protection", "in-a-pinch", "other",
                 "catching-bonus"]),
    ("medicine", ["healing", "status-cures", "revival", "pp-recovery"]),
    ("training", ["vitamins", "nature-mints", "tera-shard"]),
    ("battle", ["stat-boosts", "flutes"]),
    ("mega", ["mega-stones"]),
    ("z", ["z-crystals"]),
    ("other", ["spelunking", "dex-completion", "mulch", "collectibles", "loot"]),
]
# Legends: Arceus' versions of balls that are the same thing under one name, and placeholders.
SKIP = {"lapoke-ball", "lagreat-ball", "laultra-ball", "laheavy-ball", "strange-ball", "lastrange-ball"}
STAT = {"Health": "HP", "Mighty": "Attack", "Tough": "Defense", "Smart": "Special Attack",
        "Courage": "Special Defense", "Quick": "Speed"}
MINTS = {}
_S = ["Attack", "Defense", "Speed", "Special Attack", "Special Defense"]
for _i, _row in enumerate(["Hardy Lonely Brave Adamant Naughty", "Bold Docile Relaxed Impish Lax",
                           "Timid Hasty Serious Jolly Naive", "Modest Mild Quiet Bashful Rash",
                           "Calm Gentle Sassy Careful Quirky"]):
    for _n, _j in zip(_row.split(), [0, 1, 2, 3, 4]):
        MINTS[_n] = (_S[_i], _S[_j])
# Mega Stones PokeAPI has no text for.
MEGA = {
    "Clefablite": "Clefable", "Victreebelite": "Victreebel", "Starminite": "Starmie", "Dragoninite": "Dragonite",
    "Meganiumite": "Meganium", "Feraligite": "Feraligatr", "Skarmorite": "Skarmory", "Froslassite": "Froslass",
    "Heatranite": "Heatran", "Darkranite": "Darkrai", "Emboarite": "Emboar", "Excadrite": "Excadrill",
    "Scolipite": "Scolipede", "Scraftinite": "Scrafty", "Eelektrossite": "Eelektross", "Chandelurite": "Chandelure",
    "Chesnaughtite": "Chesnaught", "Delphoxite": "Delphox", "Greninjite": "Greninja", "Pyroarite": "Pyroar",
    "Floettite": "Eternal Flower Floette", "Malamarite": "Malamar", "Barbaracite": "Barbaracle", "Dragalgite": "Dragalge",
    "Hawluchanite": "Hawlucha", "Zygardite": "Zygarde", "Drampanite": "Drampa", "Zeraorite": "Zeraora",
    "Falinksite": "Falinks", "Raichunite X": "Raichu", "Raichunite Y": "Raichu", "Chimechite": "Chimecho",
    "Absolite Z": "Absol", "Staraptite": "Staraptor", "Garchompite Z": "Garchomp", "Lucarionite Z": "Lucario",
    "Golurkite": "Golurk", "Meowsticite": "Meowstic", "Crabominite": "Crabominable", "Golisopite": "Golisopod",
    "Magearnite": "Magearna", "Scovillainite": "Scovillain", "Baxcalibrite": "Baxcalibur",
    "Tatsugirinite": "Tatsugiri", "Glimmoranite": "Glimmora",
}


SPELLING = {r"\bWht\b": "White", r"\bGrn\b": "Green", r"\bPnk\b": "Pink", r"\bBlu\b": "Blue", r"\bYlw\b": "Yellow",
            "familes": "families", "four and four": "four of them and four", r"\bGen (II|III|IV|V)\b":
            lambda m: "Generation " + str({"II": 2, "III": 3, "IV": 4, "V": 5}[m[1]])}
TM_TABLES = {"heartGold": "heartgoldsoulsilver", "platinum": "platinum", "diamond": "diamondpearl",
             "fireRed": "fireredleafgreen", "black": "blackwhite", "black2": "black2white2", "x": "xy",
             "omegaRuby": "omegarubyalphasapphire"}


def template(name):
    if name in MEGA:
        return f"Held: Lets {MEGA[name]} Mega Evolve."
    m = re.fullmatch(r"(\w+) Mint", name)
    if m:
        up, down = MINTS[m[1]]
        return "Makes all stats grow equally." if up == down else f"Makes {up} grow more and {down} less, like the nature {m[1]}."
    m = re.fullmatch(r"(\w+) Tera Shard", name)
    if m:
        return f"50 of them change a Pokémon’s Tera type to {m[1]}."
    m = re.fullmatch(r"(\w+) Candy( L| XL)?", name)
    if m and m[1] in STAT:
        level = {None: "", " L": " Needs level 30.", " XL": " Needs level 60."}[m[2]]
        return f"Raises a Pokémon’s {STAT[m[1]]}." + level
    return None


def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower().replace("é", "e"))


def main(folder, pages, lists):
    def rows(name):
        with open(os.path.join(folder, name + ".csv"), encoding="utf-8") as f:
            yield from csv.DictReader(f)

    def write(path, data):
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
            f.write("\n")

    with open(os.path.join(ROOT, "tools", "item_texts.json"), encoding="utf-8") as f:
        own = json.load(f)
    with open(os.path.join(DATA, "odds.json"), encoding="utf-8") as f:
        games = [g["id"] for g in json.load(f)["games"]]
    names = {r["item_id"]: r["name"].strip() for r in rows("item_names") if r["local_language_id"] == ENGLISH}
    effect = {r["item_id"]: " ".join(r["short_effect"].split()) for r in rows("item_prose") if r["local_language_id"] == ENGLISH}
    category = {r["id"]: r["identifier"] for r in rows("item_categories")}
    kind = {c: k for k, cs in KINDS for c in cs}
    files = {norm(f[:-5]): f for f in os.listdir(pages) if f.endswith(".html")}

    parsed = {}

    def page(name):
        key = norm(name)
        if key not in files:
            return None
        if key not in parsed:
            with open(os.path.join(pages, files[key]), encoding="utf-8") as f:
                found, unknown = item_places.parse(f.read())
            if unknown:
                sys.exit(f"{name}: unknown game {unknown}")
            parsed[key] = found
        return parsed[key]

    items, places, seen, no_text, no_page = [], {g: {} for g in games}, set(), [], []
    for r in rows("items"):
        k, name = kind.get(category[r["category_id"]]), names.get(r["id"])
        if not k or not name or r["identifier"] in SKIP or name in seen:
            continue
        seen.add(name)
        text = own.get(name) or effect.get(r["id"]) or template(name)
        if not text:
            no_text.append(name)
        items.append({"id": int(r["id"]), "n": name, "k": k, "d": text})
        found = page(name)
        if found is None:
            no_page.append(name)
        for g, entry in (found or {}).items():
            places[g][r["id"]] = entry
    with open(os.path.join(ROOT, "tools", "orre_places.json"), encoding="utf-8") as f:
        orre = json.load(f)
    ids = {i["n"]: str(i["id"]) for i in items}
    for g, found in orre.items():
        places[g] = {ids[n]: {k: e[k] for k in "ls" if k in e} for n, e in found.items()}
    if no_text:
        sys.exit("No description, add to tools/item_texts.json: " + ", ".join(no_text))
    print(len(items), "items; without a page:", ", ".join(no_page) or "none")

    order = [k for k, _ in KINDS]
    items.sort(key=lambda i: (order.index(i["k"]), i["n"]))
    for i in items:
        i["d"] = i["d"].replace("the Holder", "the holder").replace(" rounds", " turns")
        for wrong, right in SPELLING.items():
            i["d"] = re.sub(wrong, right, i["d"])
        i["g"] = [n for n, g in enumerate(games) if str(i["id"]) in places[g]]
    write(os.path.join(DATA, "items.json"), {"games": games, "items": items})

    with open(os.path.join(DATA, "facts.json"), encoding="utf-8") as f:
        facts = json.load(f)
    groups = facts["groups"]
    with open(os.path.join(ROOT, "tools", "tm_places.json"), encoding="utf-8") as f:
        by_hand = json.load(f)
    tm_lists = {}
    for group, name in [("scarlet", "scarletviolet_tm.html"), ("legendsZA", "legendsz-a_tm.html")]:
        with open(os.path.join(lists, name), encoding="latin-1") as f:
            tm_lists[group] = item_places.tm_list(f.read())
    tables = {}
    for group, name in TM_TABLES.items():
        with open(os.path.join(lists, name + "_tmhm.html"), encoding="latin-1") as f:
            tables[group] = item_places.tm_table(f.read())

    def check(game, tm, listed, move):
        if listed and norm(listed[0]) != norm(facts["moves"][str(move)]["n"]):
            sys.exit(f"{game} {tm}: {listed[0]} in the list, {facts['moves'][str(move)]['n']} in PokeAPI")
    out = os.path.join(DATA, "items")
    os.makedirs(out, exist_ok=True)
    for group in groups:
        with open(os.path.join(DATA, "learnsets", group["id"] + ".json"), encoding="utf-8") as f:
            machines = json.load(f)["machines"]
        for g in group["games"]:
            tms = {}
            for t, move in machines.items():
                if t in by_hand.get(g, {}):
                    where = {"l": by_hand[g][t]}
                elif group["id"] in tm_lists:
                    listed = tm_lists[group["id"]].get(t)
                    check(g, t, listed, move)
                    where = {k: v for k, v in zip("ls", listed[1:] if listed else []) if v}
                else:
                    where = (page(t) or {}).get(g, {})
                    listed = tables.get(group["id"], {}).get(t)
                    check(g, t, listed, move)
                    if not where and listed:
                        where = {"l": listed[1]}
                tms[t] = {"m": move, **where}
            write(os.path.join(out, g + ".json"), {"game": g, "items": places[g], "machines": tms})
            print(g, len(places[g]), "items,", sum(len(v) > 1 for v in tms.values()), "of", len(tms), "machines with a place")


if __name__ == "__main__":
    main(*sys.argv[1:4])
