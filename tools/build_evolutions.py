#!/usr/bin/env python3
"""Build shared/data/evolutions.json: how each Pokémon evolves, per game.

Usage:
    python3 -I tools/build_evolutions.py <pokeapi-csv-dir> shared/data

<pokeapi-csv-dir> needs pokemon_evolution.csv, evolution_triggers.csv, items.csv, item_names.csv, move_names.csv,
type_names.csv, location_names.csv, pokemon_species.csv, pokemon_forms.csv and version_groups.csv
(github.com/PokeAPI/pokeapi, data/v2/csv). Format: shared/formats/README.md → Evolutions.
"""
import csv
import json
import os
import sys

ENGLISH = "9"

# Games in release order with the PokeAPI version groups whose special rules they follow.
FAMILIES = [
    (["gold", "silver", "crystal"], 2, ["gold-silver", "crystal"]),
    (["ruby", "sapphire", "emerald"], 3, ["ruby-sapphire", "emerald"]),
    (["fireRed", "leafGreen"], 3, ["firered-leafgreen"]),
    (["colosseum", "xd"], 3, ["colosseum", "xd"]),
    (["diamond", "pearl", "platinum"], 4, ["diamond-pearl", "platinum"]),
    (["heartGold", "soulSilver"], 4, ["heartgold-soulsilver"]),
    (["black", "white", "black2", "white2"], 5, ["black-white", "black-2-white-2"]),
    (["x", "y"], 6, ["x-y"]),
    (["omegaRuby", "alphaSapphire"], 6, ["omega-ruby-alpha-sapphire"]),
    (["sun", "moon", "ultraSun", "ultraMoon"], 7, ["sun-moon", "ultra-sun-ultra-moon"]),
    (["letsGoPikachu", "letsGoEevee"], 7, ["lets-go-pikachu-lets-go-eevee"]),
    (["sword", "shield"], 8, ["sword-shield", "the-isle-of-armor", "the-crown-tundra"]),
    (["brilliantDiamond", "shiningPearl"], 8, ["brilliant-diamond-shining-pearl"]),
    (["legendsArceus"], 8, ["legends-arceus"]),
    (["scarlet", "violet"], 9, ["scarlet-violet", "the-teal-mask", "the-indigo-disk"]),
    (["legendsZA"], 9, ["legends-za"]),
]
# Rows for one region only count in its games (PokeAPI region ids).
REGIONS = {"7": {"sun", "moon", "ultraSun", "ultraMoon"}, "8": {"sword", "shield"}, "9": {"legendsArceus"}}
# Special rows that also hold in later games without a row of their own, up to this generation: affection for Sylveon,
# Beauty for Milotic, Wurmple's two cocoons.
UNTIL = {("700", "x-y"): 7, ("350", "ruby-sapphire"): 4, ("266", "ruby-sapphire"): 9, ("268", "ruby-sapphire"): 9}
# Rows that are wrong (the item in BDSP is the Prism Scale, which has its own row).
SKIP = {("350", "brilliant-diamond-shining-pearl", "trade")}
# Rows that already hold in an earlier game.
EARLIER = {("476", "scarlet-violet", "legendsArceus")}
# Triggers with their own words.
SPECIAL = {
    "shed": "Level 20 on Nincada, with a free place in the party and a Poké Ball",
    "spin": "Spin while holding a Sweet",
    "tower-of-darkness": "Tower of Darkness", "tower-of-waters": "Tower of Waters",
    "three-critical-hits": "3 critical hits in one battle",
    "three-defeated-bisharp": "Defeat 3 Bisharp that hold a Leader's Crest",
    "gimmighoul-coins": "Level up with 999 Gimmighoul Coins",
    "meltan-candies": "400 Meltan Candy in Pokémon GO",
}


def read(d, name):
    with open(os.path.join(d, name), newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def names(d, name, key):
    return {r[key]: r["name"] for r in read(d, name) if r["local_language_id"] == ENGLISH}


def main(d, out_dir):
    trigger = {r["id"]: r["identifier"] for r in read(d, "evolution_triggers.csv")}
    items, moves = names(d, "item_names.csv", "item_id"), names(d, "move_names.csv", "move_id")
    types, places = names(d, "type_names.csv", "type_id"), names(d, "location_names.csv", "location_id")
    group = {r["id"]: r["identifier"] for r in read(d, "version_groups.csv")}
    species = {r["id"]: r for r in read(d, "pokemon_species.csv")}
    form = {r["id"]: r for r in read(d, "pokemon_forms.csv")}
    with open(os.path.join(out_dir, "pokedex.json"), encoding="utf-8") as f:
        dex = json.load(f)
    name, forms = {}, {}
    for e in dex:
        name.setdefault(str(e["dex"]), e["name"])
        forms.setdefault(str(e["dex"]), []).append(e["id"])
    order = {g: i for i, (_, _, gs) in enumerate(FAMILIES) for g in gs}
    order.update({"red-blue": -1, "yellow": -1})
    # PokeAPI lists BDSP before Legends: Arceus and both after Sword/Shield, like FAMILIES.
    rows = read(d, "pokemon_evolution.csv")
    unknown = {group[r["version_group_id"]] for r in rows} - set(order)
    if unknown:
        sys.exit(f"unknown version groups {unknown}")

    # Forms with an evolution of their own: the usual row doesn't mean them (Galarian Meowth never becomes Persian).
    def source(r):
        f = form.get(r["required_pokemon_form_id"])
        parent = species[r["evolved_species_id"]]["evolves_from_species_id"]
        pid = int(f["pokemon_id"]) if f else None
        return parent, pid if pid in forms.get(parent, []) else None
    own = {}
    for r in rows:
        parent, pid = source(r)
        if pid is not None and pid != forms[parent][0]:
            own.setdefault(parent, set()).add(pid)

    def how(r, game):
        t = trigger[r["evolution_trigger_id"]]
        if r["evolved_species_id"] == "867":
            return "Take 49 damage, then walk under the stone arch in the Dusty Bowl" if game in ("sword", "shield") \
                else "Take 49 damage without fainting"
        if t in SPECIAL:
            return SPECIAL[t]
        n = r["minimum_move_count"]
        if t in ("agile-style-move", "strong-style-move"):
            if game != "legendsArceus":
                return f"Use {moves[r['used_move_id']]} {n} times"
            return f"Use {moves[r['used_move_id']]} in {t.split('-')[0].title()} Style {n} times"
        if t == "use-move":
            return f"Use {moves[r['used_move_id']]} {n} times"
        if t == "recoil-damage":
            base = f"Take {r['minimum_damage_taken']} recoil damage without fainting"
        elif t == "use-item":
            base = f"Use {items[r['trigger_item_id']]}"
        elif t == "trade":
            base = f"Trade holding {items[r['held_item_id']]}" if r["held_item_id"] else "Trade"
            if r["trade_species_id"]:
                base = f"Trade for {name[r['trade_species_id']]}"
            if game == "legendsArceus" and base == "Trade":
                base = "Trade or use Linking Cord"
        elif t in ("level-up", "in-battle-level-up"):
            base = f"Level {r['minimum_level']}" if r["minimum_level"] else "Level up"
            if t == "in-battle-level-up":
                base += " in battle"
            if r["held_item_id"]:
                base += f" holding {items[r['held_item_id']]}"
        else:
            sys.exit(f"no words for {t}")
        if r["minimum_steps"] not in ("", "0"):
            base += f" after {int(r['minimum_steps']):,} steps outside its ball"
        if r["minimum_happiness"]:
            base += " with high friendship"
        if r["minimum_affection"]:
            base += " with high affection"
        if r["minimum_beauty"]:
            base += " with high Beauty"
        if r["known_move_id"]:
            base += f" knowing {moves[r['known_move_id']]}"
        if r["known_move_type_id"]:
            base += f" knowing a {types[r['known_move_type_id']]} move"
        if r["relative_physical_stats"]:
            base += {"1": " with Attack above Defense", "-1": " with Defense above Attack",
                     "0": " with Attack equal to Defense"}[r["relative_physical_stats"]]
        if r["party_species_id"]:
            base += f" with {name[r['party_species_id']]} in the party"
        if r["party_type_id"]:
            base += f" with a {types[r['party_type_id']]} Pokémon in the party"
        if r["near_special_rock"] == "1":
            base += {"470": " near a Moss Rock", "471": " near an Ice Rock"}[r["evolved_species_id"]]
        elif r["location_id"]:
            base += f" at {places[r['location_id']]}"
        if r["needs_overworld_rain"] == "1":
            base += " in rain"
        if r["turn_upside_down"] == "1":
            base += " with the console upside down"
        if r["needs_multiplayer"] == "1":
            base += " in Union Circle"
        base += {"day": " during the day", "night": " at night", "dusk": " at dusk",
                 "full-moon": " under a full moon", "": ""}[r["time_of_day"]]
        return base

    found = {}
    for i, (games, gen, groups) in enumerate(FAMILIES):
        for sid in species:
            all_rows = [r for r in rows if r["evolved_species_id"] == sid]
            for game in games:
                by_source = {}
                for r in all_rows:
                    vg, special = group[r["version_group_id"]], r["is_default"] == "0"
                    if (sid, vg, trigger[r["evolution_trigger_id"]]) in SKIP or \
                            order[vg] > i and (sid, vg, game) not in EARLIER:
                        continue
                    if special and vg not in groups and gen > UNTIL.get((sid, vg), 0):
                        continue
                    if r["region_id"] and game not in REGIONS[r["region_id"]]:
                        continue
                    by_source.setdefault(source(r), []).append(r)
                for (parent, pid), rs in by_source.items():
                    rs = [r for r in rs if r["region_id"]] or rs
                    # Legends: Arceus uses the item instead of trading it or holding it.
                    here = [r for r in rs if group[r["version_group_id"]] in groups]
                    if game == "legendsArceus" and here:
                        rs = here
                    ids = [pid] if pid is not None else [f for f in forms[parent] if f not in own.get(parent, ())]
                    for r in rs:
                        key = (int(sid), tuple(ids), how(r, game), {"1": "f", "2": "m"}.get(r["gender_id"], ""))
                        if game not in found.setdefault(key, []):
                            found[key].append(game)

    first_gen = {s: int(r["generation_id"]) for s, r in species.items()}
    out = []
    for (to, ids, text, gender), games in sorted(found.items(), key=lambda x: x[0]):
        e = {"to": to, "from": list(ids), "how": text}
        if gender:
            e["gender"] = gender
        possible = [g for gs, gen, _ in FAMILIES for g in gs if gen >= first_gen[str(to)]]
        games = [g for g in games if g in possible]
        if set(games) != set(possible):
            e["games"] = games
        out.append(e)
    with open(os.path.join(out_dir, "evolutions.json"), "w", encoding="utf-8") as f:
        json.dump({"version": 1, "evolutions": out}, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    missing = [r["identifier"] for s, r in species.items() if r["evolves_from_species_id"] and int(s) not in {e["to"] for e in out}]
    print(f"{len(out)} evolutions; without one: {missing}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
