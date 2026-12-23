#!/usr/bin/env python3
"""Build shared/data/facts.json (stats, abilities, type chart, moves; bundled) and
shared/data/learnsets/<group>.json (what each Pokémon learns; downloaded by the apps), from PokeAPI.

Usage:
    python3 -I tools/build_facts.py <pokeapi-csv-dir>

Formats: shared/formats/README.md → Facts, Learnsets. Moves that PokeAPI has no English effect for are
described in tools/move_texts.json (written by hand). Items held in the wild come from PokeAPI (Generation 3 to 7) and
tools/held_items.json (Generation 2, 8 and 9, from the Pokémon pages on Serebii).
"""
import csv
import json
import os
import sys
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "shared", "data")
ENGLISH = "9"
# Games that share learnsets and move values, oldest first: our group (= its first game), games, PokeAPI groups.
GROUPS = [
    ("gold", ["gold", "silver"], [3]), ("crystal", ["crystal"], [4]), ("ruby", ["ruby", "sapphire"], [5]),
    ("emerald", ["emerald"], [6]), ("colosseum", ["colosseum"], [12]), ("xd", ["xd"], [13]),
    ("fireRed", ["fireRed", "leafGreen"], [7]), ("diamond", ["diamond", "pearl"], [8]),
    ("platinum", ["platinum"], [9]), ("heartGold", ["heartGold", "soulSilver"], [10]),
    ("black", ["black", "white"], [11]), ("black2", ["black2", "white2"], [14]), ("x", ["x", "y"], [15]),
    ("omegaRuby", ["omegaRuby", "alphaSapphire"], [16]), ("sun", ["sun", "moon"], [17]),
    ("ultraSun", ["ultraSun", "ultraMoon"], [18]), ("letsGoPikachu", ["letsGoPikachu", "letsGoEevee"], [19]),
    ("sword", ["sword", "shield"], [20, 21, 22]), ("brilliantDiamond", ["brilliantDiamond", "shiningPearl"], [23]),
    ("legendsArceus", ["legendsArceus"], [24]), ("scarlet", ["scarlet", "violet"], [25, 26, 27]),
    ("legendsZA", ["legendsZA"], [30, 31]),
]
GENERATION = {"gold": 2, "crystal": 2, "ruby": 3, "emerald": 3, "colosseum": 3, "xd": 3, "fireRed": 3, "diamond": 4,
              "platinum": 4, "heartGold": 4, "black": 5, "black2": 5, "x": 6, "omegaRuby": 6, "sun": 7, "ultraSun": 7,
              "letsGoPikachu": 7, "sword": 8, "brilliantDiamond": 8, "legendsArceus": 8, "scarlet": 9, "legendsZA": 9}
# PokeAPI move method → key in the learnset files. Everything else (Colosseum, Stadium…) is left out.
METHODS = {"1": "l", "2": "e", "3": "t", "4": "m", "6": "e", "8": "s", "10": "f", "11": "t", "13": "r"}
CLASSES = {"1": "status", "2": "physical", "3": "special"}
STATS = ["1", "2", "3", "4", "5", "6"]  # HP, Attack, Defense, Sp. Atk, Sp. Def, Speed


# Games whose wild Pokémon hold the same items, by the key in tools/held_items.json.
HELD = {"gold": ["gold", "silver", "crystal"], "sword": ["sword", "shield"], "brilliantDiamond": ["brilliantDiamond", "shiningPearl"],
        "scarlet": ["scarlet", "violet"]}
# As the games' community names them (PokeAPI calls Medium Fast "medium").
GROWTH = {"1": "Slow", "2": "Medium Fast", "3": "Fast", "4": "Medium Slow", "5": "Erratic", "6": "Fluctuating"}
VERSIONS = {"firered": "fireRed", "leafgreen": "leafGreen", "heartgold": "heartGold", "soulsilver": "soulSilver", "black-2": "black2",
            "white-2": "white2", "omega-ruby": "omegaRuby", "alpha-sapphire": "alphaSapphire", "ultra-sun": "ultraSun", "ultra-moon": "ultraMoon"}


def main(folder):
    def rows(name):
        with open(os.path.join(folder, name + ".csv"), encoding="utf-8") as f:
            yield from csv.DictReader(f)

    def english(name, key, value):
        return {r[key]: r[value].strip() for r in rows(name) if r["local_language_id"] == ENGLISH}

    def write(path, data):
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"), sort_keys=False)
            f.write("\n")

    with open(os.path.join(DATA, "pokedex.json"), encoding="utf-8") as f:
        dex = {e["id"]: e["dex"] for e in json.load(f)}
    known = {str(i) for i in dex}
    # Mega and the like: stats and abilities, but the moves of their Pokémon.
    with open(os.path.join(DATA, "dex-forms.json"), encoding="utf-8") as f:
        dex.update({e["id"]: e["dex"] for e in json.load(f)["forms"] if "sprite" not in e})
    ids = list(dex)
    with open(os.path.join(ROOT, "tools", "move_texts.json"), encoding="utf-8") as f:
        own_texts = json.load(f)

    types = {r["id"]: r["identifier"] for r in rows("types")}
    real = [t for i, t in types.items() if int(i) <= 18]
    type_generation = {r["identifier"]: int(r["generation_id"]) for r in rows("types") if int(r["id"]) <= 18}
    chart = defaultdict(dict)
    for r in rows("type_efficacy"):
        a, b, f = types[r["damage_type_id"]], types[r["target_type_id"]], int(r["damage_factor"])
        if a in real and b in real and f != 100:
            chart[a][b] = f
    # Factors that were different up to a generation (the first generation isn't in the app).
    chart_past = [[types[r["damage_type_id"]], types[r["target_type_id"]], int(r["damage_factor"]), int(r["generation_id"])]
                  for r in rows("type_efficacy_past") if int(r["generation_id"]) > 1]

    stats, abilities = defaultdict(dict), defaultdict(list)
    for r in rows("pokemon_stats"):
        stats[r["pokemon_id"]][r["stat_id"]] = int(r["base_stat"])
    for r in rows("pokemon_abilities"):
        abilities[r["pokemon_id"]].append((int(r["slot"]), int(r["ability_id"])))
    past = defaultdict(lambda: defaultdict(dict))  # Pokémon → last generation → what was different
    for r in rows("pokemon_stats_past"):
        if int(r["generation_id"]) > 1 and r["stat_id"] in STATS:
            past[r["pokemon_id"]][int(r["generation_id"])].setdefault("s", {})[str(STATS.index(r["stat_id"]))] = int(r["base_stat"])
    for r in rows("pokemon_abilities_past"):
        # No ability = that slot was empty.
        past[r["pokemon_id"]][int(r["generation_id"])].setdefault("a", {})[r["slot"]] = int(r["ability_id"] or 0)
    for r in rows("pokemon_types_past"):
        if int(r["generation_id"]) > 1:
            past[r["pokemon_id"]][int(r["generation_id"])].setdefault("t", []).append(types[r["type_id"]])
    pokemon = {}
    for i in map(str, ids):
        p = {"s": [stats[i][s] for s in STATS], "a": {str(s): a for s, a in sorted(abilities[i])}}
        if past[i]:
            p["past"] = [dict(g=g, **v) for g, v in sorted(past[i].items())]
        pokemon[i] = p

    # Catching, breeding and training.
    species = {r["id"]: r for r in rows("pokemon_species")}
    size = {r["id"]: r for r in rows("pokemon")}
    category = {r["pokemon_species_id"]: r["genus"] for r in rows("pokemon_species_names") if r["local_language_id"] == ENGLISH}
    egg_groups, effort = defaultdict(list), defaultdict(dict)
    for r in rows("pokemon_egg_groups"):
        egg_groups[r["species_id"]].append(int(r["egg_group_id"]))
    for r in rows("pokemon_stats"):
        if r["stat_id"] in STATS and int(r["effort"]):
            effort[r["pokemon_id"]][str(STATS.index(r["stat_id"]))] = int(r["effort"])
    all_games = [g for _, games, _ in GROUPS for g in games]
    held = defaultdict(lambda: defaultdict(set))  # Pokémon → (item, percent) → games
    version = {r["id"]: VERSIONS.get(r["identifier"], r["identifier"]) for r in rows("versions")}
    for r in rows("pokemon_items"):
        held[r["pokemon_id"]][int(r["item_id"]), int(r["rarity"])].add(all_games.index(version[r["version_id"]]))
    with open(os.path.join(DATA, "items.json"), encoding="utf-8") as f:
        item_ids = {i["n"]: i["id"] for i in json.load(f)["items"]}
    with open(os.path.join(ROOT, "tools", "held_items.json"), encoding="utf-8") as f:
        for key, found in json.load(f).items():
            for i, list_ in found.items():
                for name, percent in list_:
                    held[i][item_ids[name], percent].update(all_games.index(g) for g in HELD[key])
    for i, p in pokemon.items():
        s = species[str(dex[int(i)])]
        p.update({"c": int(s["capture_rate"]), "f": int(s["gender_rate"]), "e": sorted(egg_groups[s["id"]]),
                  "h": int(size[i]["height"]), "w": int(size[i]["weight"]), "y": effort[i],
                  **({"x": int(size[i]["base_experience"])} if size[i]["base_experience"] else {}), "r": int(s["growth_rate_id"]), "k": category[s["id"]]})
        if held[i]:
            p["i"] = [[item, percent, sorted(games)] for (item, percent), games in sorted(held[i].items(), key=lambda x: (min(x[1]), -x[0][1]))]

    used = {a for p in pokemon.values() for a in list(p["a"].values()) + [x for q in p.get("past", []) for x in q.get("a", {}).values()]}
    names, texts = english("ability_names", "ability_id", "name"), english("ability_prose", "ability_id", "short_effect")
    ability = {r["id"]: {"n": names[r["id"]], "g": int(r["generation_id"]), "d": texts[r["id"]]}
               for r in rows("abilities") if int(r["id"]) in used}

    group_of = {v: i for i, g in enumerate(GROUPS) for v in g[2]}
    order = {int(r["id"]): int(r["order"]) for r in rows("version_groups")}
    first_order = [min(order[v] for v in g[2]) for g in GROUPS]
    learn = [defaultdict(lambda: defaultdict(set)) for _ in GROUPS]
    in_games = set()
    for r in rows("pokemon_moves"):
        g = group_of.get(int(r["version_group_id"]))
        key = METHODS.get(r["pokemon_move_method_id"])
        if g is None or key is None or r["pokemon_id"] not in known:
            continue
        move = int(r["move_id"])
        learn[g][r["pokemon_id"]][key].add((int(r["level"] or 0), move) if key == "l" else move)
        in_games.add(move)
    machine_names = english("item_names", "item_id", "name")
    machines = [dict() for _ in GROUPS]
    for r in rows("machines"):
        g = group_of.get(int(r["version_group_id"]))
        if g is not None:
            name = machine_names[r["item_id"]]
            if GROUPS[g][0] in ("scarlet", "legendsZA"):  # Written with three digits there.
                name = "TM" + name[2:].zfill(3)
            # Colosseum and XD have no HMs, and FireRed/LeafGreen no Dive.
            if (GROUPS[g][0] in ("colosseum", "xd") and name[:2] == "HM") or (GROUPS[g][0], name) == ("fireRed", "HM08"):
                continue
            machines[g].setdefault(name, int(r["move_id"]))
            in_games.add(int(r["move_id"]))

    names, effects = english("move_names", "move_id", "name"), english("move_effect_prose", "move_effect_id", "short_effect")
    changes = defaultdict(list)
    fields = [("type_id", "t"), ("power", "p"), ("pp", "pp"), ("accuracy", "a"), ("effect_chance", "e")]
    for r in rows("move_changelog"):
        # The values before this group of games: older groups in our list use them.
        until = sum(o < order[int(r["changed_in_version_group_id"])] for o in first_order)
        c = {k: (types[r[f]] if f == "type_id" else int(r[f])) for f, k in fields if r[f]}
        if until and c:
            changes[r["move_id"]].append(dict(u=until, **c))
    moves, missing = {}, []
    for r in rows("moves"):
        if int(r["id"]) not in in_games:
            continue
        text = effects.get(r["effect_id"]) or own_texts.get(names[r["id"]])
        if not text:
            missing.append(names[r["id"]])
        m = {"n": names[r["id"]], "t": types[r["type_id"]], "c": CLASSES[r["damage_class_id"]], "g": int(r["generation_id"])}
        for f, k in [("power", "p"), ("accuracy", "a"), ("pp", "pp"), ("priority", "o"), ("effect_chance", "e")]:
            if r[f] and int(r[f]) != 0:
                m[k] = int(r[f])
        m["d"] = " ".join((text or "").split())
        if changes[r["id"]]:
            m["past"] = sorted(changes[r["id"]], key=lambda c: c["u"])
        moves[r["id"]] = m
    if missing:
        sys.exit("No description, add to tools/move_texts.json: " + ", ".join(missing))

    # The groups of games with a learnset for the Pokémon, or with a Pokémon that learns the move.
    learned = [{str(m[1]) if k == "l" else str(m) for s in g.values() for k, v in s.items() for m in v} for g in learn]
    for i, p in pokemon.items():
        p["l"] = [n for n, g in enumerate(learn) if i in g]
    for i, m in moves.items():
        m["l"] = [n for n, ids in enumerate(learned) if i in ids]
    write(os.path.join(DATA, "facts.json"), {
        "groups": [{"id": g, "games": games, "generation": GENERATION[g]} for g, games, _ in GROUPS],
        "types": type_generation, "chart": chart, "chartPast": chart_past,
        "eggGroups": english("egg_group_prose", "egg_group_id", "name"), "games": all_games,
        "growthRates": GROWTH,
        "pokemon": pokemon, "abilities": ability, "moves": moves,
    })
    out = os.path.join(DATA, "learnsets")
    os.makedirs(out, exist_ok=True)
    for (g, _, _), sets, tms in zip(GROUPS, learn, machines):
        write(os.path.join(out, g + ".json"), {
            "group": g,
            "machines": dict(sorted(tms.items(), key=lambda t: (t[0][:2] == "HM", t[0][:2] == "TR", int(t[0][2:])))),
            "pokemon": {p: {k: ([list(x) for x in sorted(v)] if k == "l" else sorted(v)) for k, v in sorted(s.items())}
                        for p, s in sorted(sets.items(), key=lambda x: int(x[0]))},
        })
        print(g, len(sets), "Pokémon,", len(tms), "machines")
    print(len(moves), "moves,", len(ability), "abilities")


if __name__ == "__main__":
    main(sys.argv[1])
