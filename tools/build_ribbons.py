#!/usr/bin/env python3
"""Build shared/data/ribbons.json: marks with the games that give them, ribbons with the generation they came with.

    python3 -I tools/build_ribbons.py

Kept by hand from Serebii (games/ribbons, swordshield/marks, scarletviolet/marks, swordshield/ribbons, scarletviolet/ribbons).
Left out: six Generation 4 ribbons no Pokémon ever got (History, Red, Green, Blue, Festival, Carnival).
"""
import json
import os
import re

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "shared/data/ribbons.json")

SWSH, SV = ["sword", "shield"], ["scarlet", "violet"]
BOTH = """Lunchtime, Sleepy-Time, Dusk, Dawn, Cloudy, Rainy, Stormy, Snowy, Blizzard, Sandstorm, Misty, Uncommon, Rare, Rowdy,
Absent-Minded, Jittery, Excited, Charismatic, Calmness, Intense, Zoned-Out, Joyful, Angry, Smiley, Teary, Upbeat, Peeved, Intellectual,
Ferocious, Crafty, Scowling, Kindly, Flustered, Pumped-Up, Zero Energy, Prideful, Unsure, Humble, Thorny, Vigor, Slump"""
ONLY_SWSH = "Dry, Fishing, Curry"
ONLY_SV = "Destiny, Itemfinder, Gourmand, Jumbo, Mightiest, Mini, Partner, Titan, Alpha"

CONTESTS = ["Cool", "Beauty", "Cute", "Smart", "Tough"]
RIBBONS = {
    3: "Champion, Winning, Victory, Artist, Effort, Marine, Land, Sky, Country, National, Earth, World",
    4: """Sinnoh Champion, Ability, Great Ability, Double Ability, Multi Ability, Pair Ability, World Ability, Alert, Shock, Downcast,
Careless, Relax, Snooze, Smile, Gorgeous, Royal, Gorgeous Royal, Footprint, Record, Legend, Classic, Premier, Event, Birthday, Special,
Souvenir, Wishing, Battle Champion, Regional Champion, National Champion, World Champion""",
    6: """Kalos Champion, Hoenn Champion, Training, Skillful Battler, Expert Battler, Best Friends, Contest Memory, Battle Memory,
Contest Star, Coolness Master, Beauty Master, Cuteness Master, Cleverness Master, Toughness Master""",
    7: "Alola Champion, Battle Royal Master, Battle Tree Great, Battle Tree Master",
    8: "Galar Champion, Tower Master, Master Rank, Twinkling Star, Hisui",
    9: "Paldea Champion, Once-in-a-Lifetime, Partner",
}


def names(text):
    return [re.sub(r"\s+", " ", n).strip() for n in text.split(",")]


def slug(name):
    return re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")


def main():
    marks = [{"id": slug(n), "name": n + " Mark", "games": games}
             for text, games in ((BOTH, SWSH + SV), (ONLY_SWSH, SWSH), (ONLY_SV, SV)) for n in names(text)]
    ribbons = []
    for generation, text in RIBBONS.items():
        ribbons += [{"id": slug(n), "name": n + " Ribbon", "generation": generation} for n in names(text)]
        region, third = {3: ("Hoenn", "Hyper"), 4: ("Sinnoh", "Ultra")}.get(generation, (None, None))
        if region:
            ribbons += [{"id": slug(" ".join([region, c, rank])), "name": " ".join([c, "Ribbon", rank]).strip() + f" ({region})",
                         "generation": generation} for c in CONTESTS for rank in ("", "Super", third, "Master")]
    for rows in (marks, ribbons):
        assert len({r["id"] for r in rows}) == len(rows)
        rows.sort(key=lambda r: (r.get("generation", 0), r["name"]))
    about = ("Marks with the games that give them, ribbons with the generation they came with. "
             "Built by tools/build_ribbons.py. Source: Serebii.")
    with open(OUT, "w") as f:
        f.write('{\n  "about": ' + json.dumps(about))
        for key, rows in (("marks", marks), ("ribbons", ribbons)):
            f.write(f',\n  "{key}": [\n    ' + ",\n    ".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n  ]")
        f.write("\n}\n")
    print(len(marks), "marks,", len(ribbons), "ribbons")


main()
