#!/usr/bin/env python3
"""Build shared/data/shiny-locks.json from the hand-kept list below (source: Serebii).

Usage:
    python3 -I tools/build_shiny_locks.py

Names are resolved to ids through shared/data/pokedex.json, so a typo fails loudly.
Format: shared/formats/README.md → Shiny locks. Edit the lists here, never the JSON.
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = "https://www.serebii.net/games/shiny.shtml"
CHECKED = "2026-12-20"

# Can never be shiny, in any game (Serebii: "Coded to not appear shiny" and "Event only").
ALWAYS = ["Cosmog", "Cosmoem", "Kubfu", "Urshifu", "Urshifu|Rapid Strike Style", "Glastrier", "Spectrier",
          "Calyrex", "Ursaluna|Bloodmoon", "Walking Wake", "Iron Leaves", "Okidogi", "Munkidori",
          "Fezandipiti", "Ogerpon", "Gouging Fire", "Raging Bolt", "Iron Boulder", "Iron Crown", "Terapagos",
          "Pecharunt", "Victini", "Hoopa", "Magearna", "Marshadow", "Zarude"]

# game id(s) → [(Pokémon, where)]. "Name|Form" picks a form.
GAMES = {
    ("black",): [("Victini", "Liberty Garden"), ("Reshiram", "N's Castle, Dragonspiral Tower")],
    ("white",): [("Victini", "Liberty Garden"), ("Zekrom", "N's Castle, Dragonspiral Tower")],
    ("black2",): [("Zekrom", "Dragonspiral Tower")],
    ("white2",): [("Reshiram", "Dragonspiral Tower")],
    ("x", "y"): [("Articuno", "Sea Spirit's Den"), ("Zapdos", "Sea Spirit's Den"), ("Moltres", "Sea Spirit's Den"),
                 ("Mewtwo", "Unknown Dungeon"), ("Zygarde", "Terminus Cave")],
    ("x",): [("Xerneas", "Team Flare HQ")],
    ("y",): [("Yveltal", "Team Flare HQ")],
    ("omegaRuby",): [("Groudon", "Cave of Origin")],
    ("alphaSapphire",): [("Kyogre", "Cave of Origin")],
    ("omegaRuby", "alphaSapphire"): [("Rayquaza", "Sky Pillar"), ("Deoxys", "Sky Pillar")],
    ("sun", "moon"): [("Tapu Koko", "Ruins of Conflict"), ("Tapu Lele", "Ruins of Life"),
                      ("Tapu Bulu", "Ruins of Abundance"), ("Tapu Fini", "Ruins of Hope"),
                      ("Nihilego", "Diglett's Tunnel, Wela Volcano Park"), ("Xurkitree", "Lush Jungle, Memorial Hill"),
                      ("Guzzlord", "Resolution Cave"), ("Necrozma", "Melemele Island")],
    ("sun",): [("Solgaleo", "Altar of the Sunne"), ("Buzzwole", "Melemele Meadow"), ("Kartana", "Malie Garden")],
    ("moon",): [("Lunala", "Altar of the Moone"), ("Pheromosa", "Verdant Cavern"), ("Celesteela", "Malie Garden")],
    ("ultraSun", "ultraMoon"): [("Zygarde", "Resolution Cave"), ("Tapu Koko", "Ruins of Conflict"),
                                ("Tapu Lele", "Ruins of Life"), ("Tapu Bulu", "Ruins of Abundance"),
                                ("Tapu Fini", "Ruins of Hope"), ("Necrozma", "Mount Lanakila")],
    ("ultraSun",): [("Solgaleo", "Mahalo Trail")],
    ("ultraMoon",): [("Lunala", "Mahalo Trail")],
    ("letsGoPikachu",): [("Pikachu", "Partner, Pallet Town")],
    ("letsGoEevee",): [("Eevee", "Partner, Pallet Town")],
    ("sword", "shield"): [
        ("Grookey", "Starter, Postwick"), ("Scorbunny", "Starter, Postwick"), ("Sobble", "Starter, Postwick"),
        ("Charmander", "Gift, Postwick"), ("Slowpoke|Galarian Form", "Wedgehurst"), ("Type: Null", "Battle Tower"),
        ("Toxel", "Gift, Route 5"), ("Eternatus", "Energy Plant"),
        ("Bulbasaur", "Gift, Master Dojo"), ("Squirtle", "Gift, Master Dojo"), ("Porygon", "Gift, Master Dojo"),
        ("Keldeo", "Ballimere Lake"), ("Poipole", "Gift, Max Lair"),
        ("Articuno|Galarian Form", "Crown Tundra"), ("Zapdos|Galarian Form", "Wild Area"),
        ("Moltres|Galarian Form", "Isle of Armor")],
    ("sword",): [("Zacian", "Energy Plant")],
    ("shield",): [("Zamazenta", "Energy Plant")],
    ("brilliantDiamond", "shiningPearl"): [("Mew", "Gift, Floaroma Town"), ("Jirachi", "Gift, Floaroma Town")],
    ("legendsArceus",): [
        ("Cyndaquil", "Gift, Jubilife Village"), ("Oshawott", "Gift, Jubilife Village"),
        ("Rowlet", "Gift, Jubilife Village"), ("Vulpix|Alolan Form", "Gift, Whiteout Valley"),
        ("Dialga", "Temple of Sinnoh"), ("Palkia", "Temple of Sinnoh"), ("Uxie", "Lake Acuity"),
        ("Mesprit", "Lake Verity"), ("Azelf", "Lake Valor"), ("Heatran", "Lava Dome Sanctum"),
        ("Regigigas", "Snowpoint Temple"), ("Giratina", "Turnback Cave"), ("Cresselia", "Moonbreak Arena"),
        ("Phione", "Seaside Hollow"), ("Manaphy", "Seaside Hollow"), ("Darkrai", "Clamberclaw Cliffs"),
        ("Shaymin", "Floaro Garden"), ("Arceus", "Temple of Sinnoh"), ("Tornadus", "Bonechill Wastes"),
        ("Thundurus", "Cobalt Coastlands"), ("Landorus", "Ramanas Island"), ("Enamorus", "Scarlet Bog")],
    ("scarlet", "violet"): [
        ("Sprigatito", "Starter, Cabo Poco"), ("Fuecoco", "Starter, Cabo Poco"), ("Quaxly", "Starter, Cabo Poco"),
        ("Sunflora", "Artazon"), ("Gimmighoul", "Paldea"), ("Klawf", "Titan, South Province Area Three"),
        ("Bombirdier", "Titan, West Province Area One"), ("Orthworm", "Titan, East Province Area Three"),
        ("Tatsugiri", "Titan, Casseroya Lake"), ("Ting-Lu", "Socarrat Trail"),
        ("Chien-Pao", "South Province Area One"), ("Wo-Chien", "West Province Area One"),
        ("Chi-Yu", "North Province Area Two"), ("Koraidon", "Gift & wild, Area Zero"),
        ("Miraidon", "Gift & wild, Area Zero"),
        ("Turtwig", "Gift, Reveler's Road"), ("Chimchar", "Gift, Reveler's Road"), ("Piplup", "Gift, Reveler's Road"),
        ("Growlithe|Hisuian Form", "Gift, Mossui Town"), ("Ursaluna|Bloodmoon", "Timeless Forest"),
        ("Meloetta", "Coastal Biome"),
        *[(n, "Paldea (Indigo Disk)") for n in [
            "Articuno", "Zapdos", "Moltres", "Raikou", "Entei", "Suicune", "Lugia", "Ho-Oh", "Latias", "Latios",
            "Kyogre", "Groudon", "Rayquaza", "Cobalion", "Terrakion", "Virizion", "Reshiram", "Zekrom", "Kyurem",
            "Solgaleo", "Lunala", "Necrozma"]]],
    ("scarlet",): [("Great Tusk", "Titan, Asado Desert")],
    ("violet",): [("Iron Treads", "Titan, Asado Desert")],
    ("legendsZA",): [
        *[(n, "Gift, Lumiose City") for n in ["Chikorita", "Tepig", "Totodile", "Charmander", "Squirtle",
                                              "Bulbasaur", "Stunfisk", "Lucario", "Gimmighoul"]],
        ("Absol", "Rogue Mega Evolution, Lumiose City"),
        *[(n, "Lumiose City") for n in ["Xerneas", "Yveltal", "Zygarde", "Floette", "Diancie", "Mewtwo",
                                        "Volcanion", "Meltan"]],
        *[(n, "Hyperspace Lumiose") for n in ["Heatran", "Darkrai", "Kyogre", "Groudon", "Rayquaza", "Keldeo",
                                              "Meloetta", "Genesect", "Magearna", "Marshadow", "Zeraora",
                                              "Hoopa", "Melmetal"]]],
}


def main():
    dex = json.load(open(os.path.join(ROOT, "shared/data/pokedex.json")))

    def resolve(key):
        name, _, form = key.partition("|")
        hits = [e for e in dex if e["name"] == name and (e.get("form") == form if form else not e.get("form"))]
        if len(hits) != 1:
            raise SystemExit(f"Not in pokedex.json: {key}")
        return hits[0]["id"]

    games = {}
    for ids, entries in GAMES.items():
        for g in ids:
            for key, where in entries:
                games.setdefault(g, []).append({"id": resolve(key), "where": where})
    for g in games:
        games[g].sort(key=lambda e: e["id"])
    out = {
        "about": "Shiny-locked encounters per game, and Pokémon that can never be shiny. "
                 "Built by tools/build_shiny_locks.py. Format: shared/formats/README.md#shiny-locks.",
        "source": SOURCE,
        "checked": CHECKED,
        "always": sorted(resolve(k) for k in ALWAYS),
        "games": dict(sorted(games.items())),
    }
    path = os.path.join(ROOT, "shared/data/shiny-locks.json")
    with open(path, "w") as f:
        json.dump(out, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print(f"{path}: {len(out['always'])} always, {sum(len(v) for v in games.values())} game entries")


if __name__ == "__main__":
    main()
