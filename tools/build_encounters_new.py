#!/usr/bin/env python3
"""Build shared/data/encounters/<game>.json for the games PokeAPI has no encounters for:
Brilliant Diamond/Shining Pearl, Legends: Arceus, Scarlet/Violet and Legends: Z-A.

Usage:
    python3 -I tools/build_encounters_new.py <source-dir>

<source-dir>/bdsp  every file of Main-Series/javascript/BDSP in github.com/altissimo1/altissimo1.github.io
                   (Brilliant Diamond/Shining Pearl grass, surfing and fishing tables with slot rates)
<source-dir>/pk    from github.com/kwsch/PKHeX (PKHeX.Core): Resources/legality/wild encounter_{la,bd,sp,
                   bd_underground,sp_underground,wild_paldea,fixed_paldea,gem_paldea,gem_kitakami,
                   gem_blueberry,za,hyperspace_za}.pkl, Legality/Encounters/Data Encounters{8a,8b,9,9a}.cs and
                   the English location names Resources/text/locations/*/text_*_{00000,30000}_en.txt
<source-dir>/massoutbreaks.html  https://www.serebii.net/scarletviolet/massoutbreaks.shtml (which Pokémon have
                   mass outbreaks in Paldea, Kitakami and the Terarium, and in which biomes; no levels)
Only facts are read (which Pokémon, where, levels, times); no code of either project is used.

Scarlet/Violet exclusives: https://www.serebii.net/scarletviolet/exclusives.shtml (read 2026-12-21),
checked here against the raid tables, which say per version what appears.
Rates: BDSP grass, water, fishing and honey trees, and Tera Raids. The open-world games' data has no rates.
Format: shared/formats/README.md → Encounters. Re-run tools/build_availability.py afterwards.
"""
import glob
import html
import json
import os
import re
import struct
import sys
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEX = json.load(open(os.path.join(ROOT, "shared/data/pokedex.json")))
IDS = {e["id"] for e in DEX}
BY_NAME = {}
FORMS = defaultdict(list)
for _e in DEX:
    BY_NAME.setdefault(_e["name"], _e["id"])
    FORMS[_e["dex"]].append((_e["id"], _e["form"] or ""))

METHODS = {  # id: (name, random pick from a table)
    "walk": ("Walking in tall grass or a cave", True), "surf": ("Surfing", True),
    "old-rod": ("Fishing with an Old Rod", True), "good-rod": ("Fishing with a Good Rod", True),
    "super-rod": ("Fishing with a Super Rod", True), "honey-tree": ("Honey Tree", True), "daily": ("Changes every day", True),
    "feebas-tile-fishing": ("Fishing in a Feebas Tile", True),
    "grand-underground": ("Grand Underground", True), "overworld": ("Overworld", True),
    "alpha": ("Alpha Pokémon", True), "distortion": ("Space-Time Distortion", True),
    "landmark": ("Shaking trees and ore deposits", True), "mass-outbreak": ("Mass Outbreak", False),
    "massive-mass-outbreak": ("Massive Mass Outbreak", False), "wild-tera": ("Fixed wild Tera Pokémon", False),
    "tera-raid": ("Tera Raid Battle", True), "hyperspace": ("Hyperspace Lumiose", True),
    "hyperspace-alpha": ("Hyperspace Lumiose, Alpha", True), "gift": ("Receive as a gift", False),
    "static": ("Static encounter", False), "roaming-grass": ("Roaming Sinnoh", False),
    "npc-trade": ("Trade with an NPC", False),
}
CONDITIONS = {
    "swarm-no": ("Not during a swarm", "Swarm", True), "swarm-yes": ("During a swarm", "Swarm", False),
    "time-dawn": ("At dawn", "Time", False), "time-morning": ("In the morning", "Time", False),
    "time-day": ("During the day", "Time", True), "time-dusk": ("At dusk", "Time", False),
    "time-night": ("At night", "Time", False),
    "radar-off": ("Not using PokéRadar", "Poké Radar", True), "radar-on": ("Using PokéRadar", "Poké Radar", False),
    "honey-tree-group-a": ("Common group (70 %, Munchlax trees 20 %)", "Honey Tree", True),
    "honey-tree-group-b": ("Uncommon group (20 %, Munchlax trees 70 %)", "Honey Tree", False),
    "honey-tree-group-c": ("Munchlax (1 %, only the 4 Munchlax trees)", "Honey Tree", False),
    "item-fossil": ("From a fossil", "Item", True),
    **{f"tera-{n}-star": (f"{n} ★", "Stars", n == 1) for n in range(1, 7)},
}

ALOLA = {19, 20, 26, 27, 28, 37, 38, 50, 51, 52, 53, 74, 75, 76, 88, 89, 103, 105}
GALAR = {77, 78, 79, 83, 110, 122, 144, 145, 146, 199, 222, 263, 264, 554, 555, 562, 618}
HISUI = {58, 59, 100, 101, 157, 211, 215, 503, 549, 570, 571, 628, 705, 706, 713, 724}
NAMED = {(52, 2): "Galarian", (80, 2): "Galarian", (194, 1): "Paldean", (128, 1): "Combat", (128, 2): "Blaze",
         (128, 3): "Aqua", (413, 1): "Sandy", (413, 2): "Trash", (479, 1): "Heat", (479, 2): "Wash",
         (479, 3): "Frost", (479, 4): "Fan", (479, 5): "Mow", (550, 1): "Blue", (550, 2): "White",
         (487, 1): "Origin", (670, 5): "Eternal", (678, 1): "Female", (710, 1): "Small", (710, 2): "Large",
         (710, 3): "Super", (711, 1): "Small", (711, 2): "Large", (711, 3): "Super", (718, 2): "10%",
         (741, 1): "Pom-Pom", (741, 2): "Pa", (741, 3): "Sensu", (745, 1): "Midnight", (745, 2): "Dusk",
         (774, 7): "Red", (774, 8): "Orange", (774, 9): "Yellow", (774, 10): "Green", (774, 11): "Blue",
         (774, 12): "Indigo", (774, 13): "Violet", (901, 1): "Bloodmoon", (849, 1): "Low Key", (876, 1): "Female", (902, 1): "Female", (916, 1): "Female", (931, 1): "Blue",
         (931, 2): "Yellow", (931, 3): "White", (978, 1): "Droopy", (978, 2): "Stretchy"}
unmapped = Counter()


def pid(species, form=0):
    """The Pokédex id of a species and the games' form number."""
    if species not in IDS:
        raise SystemExit(f"unknown species {species}")
    if form == 0 or len(FORMS[species]) == 1:
        return species
    key = NAMED.get((species, form)) or ("Alolan" if form == 1 and species in ALOLA else
                                         "Galarian" if form == 1 and species in GALAR else
                                         "Hisuian" if form == 1 and species in HISUI else None)
    for i, f in FORMS[species]:
        if key and key in f:
            return i
    unmapped[(species, form)] += 1
    return species


def natural(text):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", text)]


# Raise a game's number when its file changes, here and in EncounterStore.revisions: the apps then
# download it again.
REVISIONS = {"scarlet": 3, "violet": 3}


class Game:
    def __init__(self, game, source):
        self.game, self.source = game, source
        # location → area → method → {(pokemon, conditions, slot, rate): [min, max]}
        self.data = defaultdict(lambda: defaultdict(lambda: defaultdict(dict)))
        self.weather = defaultdict(set)  # location → weather it can have there

    def add(self, loc, area, method, pokemon, lo, hi, conds=(), slot=None, rate=None):
        table = self.data[loc][area][method]
        key = (pokemon, tuple(conds), slot, rate)
        if key in table:
            table[key][0], table[key][1] = min(table[key][0], lo), max(table[key][1], hi)
        else:
            table[key] = [lo, hi]

    def write(self):
        order = list(METHODS)
        used_m, used_c, locations = set(), set(), []
        for loc in sorted(self.data, key=natural):
            areas = []
            for area in sorted(self.data[loc], key=natural):
                tables = []
                for method in sorted(self.data[loc][area], key=order.index):
                    used_m.add(method)
                    entries = []
                    for (p, conds, slot, rate), (lo, hi) in self.data[loc][area][method].items():
                        e = {"p": p, "min": lo, "max": hi}
                        if slot is not None:
                            e["s"], e["r"] = slot, rate
                        if conds:
                            e["c"] = list(conds)
                            used_c.update(conds)
                        entries.append(e)
                    entries.sort(key=lambda x: (x.get("s", 0), x["p"], x.get("c", [])))
                    tables.append({"method": method, "entries": entries})
                areas.append({"name": area, "tables": tables})
            locations.append({"name": loc, "areas": areas})
            if self.weather.get(loc):
                locations[-1]["weather"] = [w for w in WEATHER.values() if w in self.weather[loc]]
        out = {"game": self.game, "source": self.source,
               **({"revision": REVISIONS[self.game]} if self.game in REVISIONS else {}),
               "methods": {m: {"name": METHODS[m][0], "random": METHODS[m][1]} for m in sorted(used_m)},
               "conditions": {c: {"name": v[0], "group": v[1], "default": v[2]}
                              for c, v in CONDITIONS.items() if c in used_c},
               "locations": locations}
        path = os.path.join(ROOT, "shared/data/encounters", f"{self.game}.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
            f.write("\n")
        species = {k[0] for l in self.data.values() for a in l.values() for t in a.values() for k in t}
        print(f"{self.game}: {len(locations)} locations, {len(species)} Pokémon, {os.path.getsize(path) // 1024} KB")


class Source:
    def __init__(self, d):
        self.d = d

    def text(self, name):
        with open(os.path.join(self.d, "pk", f"text_{name}_en.txt"), encoding="utf-8-sig") as f:
            return f.read().split("\n")

    def blob(self, name):
        with open(os.path.join(self.d, "pk", f"encounter_{name}.pkl"), "rb") as f:
            return f.read()

    def parts(self, name, wide=True):
        d = self.blob(name)
        n = struct.unpack_from("<H", d, 2)[0]
        size, fmt = (4, "<I") if wide else (2, "<H")
        at = [struct.unpack_from(fmt, d, 4 + size * i)[0] for i in range(n + 1)]
        return [d[at[i]:at[i + 1]] for i in range(n)]

    def code(self, name):
        with open(os.path.join(self.d, "pk", f"Encounters{name}.cs"), encoding="utf-8-sig") as f:
            return f.read()


def field(line, name, default=None):
    m = re.search(rf"\b{name} = 0*(\d+)", line)
    return int(m.group(1)) if m else default


# MARK: Brilliant Diamond / Shining Pearl

SPELLED = {"mt": "Mt.", "pokemon": "Pokémon", "with": "with", "toward": "toward", "towards": "towards", "and": "and",
           "from": "from"}
AREA_OF_FILE = {"bdsp-stark-mountain": ("Stark Mountain", "Exterior"),
                "bdsp-stark-mountain-2": ("Stark Mountain", "Interior 1"),
                "bdsp-stark-mountain-3": ("Stark Mountain", "Interior 2"),
                "sinnoh-pokemon-league": ("Pokémon League", ""),
                "maniac-tunnel_26-plus-different-unown-caught": ("Maniac Tunnel", ""),
                "ruin-maniac-cave_0-9-different-unown-caught": ("Ruin Maniac Cave", "0–9 different Unown caught"),
                "ruin-maniac-cave_10-25-different-unown-caught": ("Ruin Maniac Cave", "10–25 different Unown caught")}


def bdsp_place(stem):
    if stem in AREA_OF_FILE:
        return AREA_OF_FILE[stem]
    loc, _, area = stem.partition("_")
    loc = re.sub(r"^sinnoh-(sea-)?", "", loc)

    def words(s):
        return " ".join(SPELLED.get(w) or (w.upper() if re.fullmatch(r"b?\d+f", w) else w[:1].upper() + w[1:])
                        for w in s.split("-"))
    return words(loc), words(area)


def static8b(src, game, names):
    """Gifts, fossils and static encounters."""
    code = src.code("8b")
    version = {"brilliantDiamond": "BD", "shiningPearl": "SP"}[game.game]
    section = ""
    for line in code.split("\n"):
        if line.strip().startswith("// "):
            section = line.strip()[3:]
        m = re.search(r"new\(\s*(BDSP|BD|SP)\s*\) \{", line)
        if m and m.group(1) in ("BDSP", version):
            species, level, loc = field(line, "Species"), field(line, "Level"), field(line, "Location")
            # Skull Fossils are Brilliant Diamond only, Armor Fossils Shining Pearl only (Serebii).
            if species == {"BD": 410, "SP": 408}[version] and section == "Fossils":
                continue
            if field(line, "EggLocation"):
                place = "Hearthome City" if species == 440 else "Iron Island"
            else:
                place = names[loc]
            method = "gift" if section in ("Gifts", "Fossils", "Game-specific gifts") else "static"
            if "IsRoaming" in line:
                place, method = "Roaming Sinnoh", "roaming-grass"
            game.add(place, "", method, species, level, level, ("item-fossil",) if section == "Fossils" else ())
        m = re.search(r"new\(TradeNames, \d+, BDSP\) \{ Species = (\d+),.*?Level = (\d+)", line)
        if m:
            game.add("In-Game Trades", "", "npc-trade", int(m.group(1)), int(m.group(2)), int(m.group(2)))


def bdsp(src):
    names = src.text("bdsp_00000")
    games = {"Brilliant Diamond": Game("brilliantDiamond", ""), "Shining Pearl": Game("shiningPearl", "")}
    for g in games.values():
        g.source = "altissimo1.github.io (BDSP tables), PKHeX (Grand Underground, gifts, static)"
    conv = {"no-swarm": "swarm-no", "swarm": "swarm-yes", "no-pokeradar": "radar-off", "pokeradar": "radar-on",
            "morning": "time-morning", "day": "time-day", "night": "time-night"}
    for path in sorted(glob.glob(os.path.join(src.d, "bdsp", "*.js"))):
        stem = os.path.basename(path)[:-3]
        if stem == "honey":
            continue
        s = open(path, encoding="utf-8").read()
        data = json.loads(s[s.index("{"):].rstrip().rstrip(";"))["encounters"]
        loc, area = bdsp_place(stem)
        tables = [("walk", data.get("walking")), ("surf", data.get("surfing"))]
        tables += [(f"{rod}-rod", t) for rod, t in (data.get("fishing") or {}).items()]
        for method, slots in tables:
            for x in slots or []:
                for o in x["options"]:
                    levels = [int(v) for v in o["level"].split("-")]
                    for g in o["games"]:
                        games[g].add(loc, area, method, BY_NAME[o["name"]], levels[0], levels[-1],
                                     sorted(conv[c] for c in o["conditions"]), x["slot"] + 1, x["rate"])
    # Honey trees: the same groups at every tree; rates per group from honey.js.
    honey = open(os.path.join(src.d, "bdsp", "honey.js"), encoding="utf-8").read()
    rates = [int(v) for v in re.search(r"SLOT_RATES = \[([^\]]+)\]", honey).group(1).split(",")]
    for col, group in (("col1", "a"), ("col2", "b")):
        block = re.search(rf'"{col}": \[(.*?)\]', honey, re.S).group(1)
        rows = re.findall(r'"Brilliant Diamond": "([^"]+)",\s*"Shining Pearl": "([^"]+)"', block)
        assert len(rows) == len(rates) == 6
        for i, pair in enumerate(rows):
            for g, name in zip(games.values(), pair):
                g.add("Honey Trees", "", "honey-tree", BY_NAME[name], 5, 15, (f"honey-tree-group-{group}",), i + 1, rates[i])
    for g in games.values():
        g.add("Honey Trees", "", "honey-tree", BY_NAME["Munchlax"], 5, 15, ("honey-tree-group-c",), 1, 100)
    for short, g in (("bd", games["Brilliant Diamond"]), ("sp", games["Shining Pearl"])):
        for a in src.parts(f"{short}_underground"):
            cave = re.sub(r"^Grand Underground \((.*)\)$", r"\1", names[struct.unpack_from("<H", a)[0]])
            for i in range(4, len(a), 4):
                raw, lo, hi = struct.unpack_from("<HBB", a, i)
                g.add("Grand Underground", cave, "grand-underground", pid(raw & 0x3FF, raw >> 11), lo, hi)
        static8b(src, g, names)
        check_bdsp(src, short, g, names)
        g.write()


HONEY = 8  # PKHeX slot type
# In PKHeX but not in the tables: they need the day's pick or a special tile.
EXTRA = {"Great Marsh": "daily", "Trophy Garden": "daily", "Mt. Coronet": "feebas-tile-fishing"}


def check_bdsp(src, short, game, names):
    """Both sources must agree: same Pokémon in the same place. Adds the daily Pokémon and Feebas."""
    theirs = defaultdict(set)
    levels = {}
    for a in src.parts(short):
        if a[2] == HONEY:
            continue
        loc = names[struct.unpack_from("<H", a)[0]].replace("Mount Coronet", "Mt. Coronet")
        for i in range(4, len(a), 4):
            raw, lo, hi = struct.unpack_from("<HBB", a, i)
            theirs[loc].add(raw & 0x3FF)
            old = levels.get((loc, raw & 0x3FF), (lo, hi))
            levels[(loc, raw & 0x3FF)] = (min(old[0], lo), max(old[1], hi))
    ours = {loc: {k[0] for area in areas.values() for m, t in area.items()
                  if m in ("walk", "surf", "old-rod", "good-rod", "super-rod") for k in t}
            for loc, areas in game.data.items()}
    for loc in sorted(set(theirs) | {k for k, v in ours.items() if v}):
        base = ours.get(loc, set())
        if loc in EXTRA:
            for species in theirs[loc] - base:
                game.add(loc, "Daily Pokémon" if EXTRA[loc] == "daily" else "B1F", EXTRA[loc], species, *levels[(loc, species)])
            base = base | theirs[loc]
        if loc == "Route 209":  # PKHeX files Lost Tower under Route 209
            base = base | ours["Lost Tower"]
        elif loc == "Lost Tower":
            continue
        if base != theirs[loc]:
            print(f"  {short} {loc}: only PKHeX {sorted(theirs[loc] - base)}, only tables {sorted(base - theirs[loc])}")




# MARK: Legends: Arceus

def arceus(src):
    names = src.text("la_00000")
    g = Game("legendsArceus", "PKHeX (github.com/kwsch/PKHeX)")
    mains = range(7, 12)
    areas = src.parts("la")
    votes = defaultdict(Counter)
    parsed = []
    for a in areas:
        n = a[0]
        locs = list(a[1:1 + n])
        at = n + 1 + ((n + 1) & 1)
        parsed.append((locs, a[at], [struct.unpack_from("<HBBBBBB", a, at + 2 + 8 * i) for i in range(a[at + 1])]))
        main = [l for l in locs if l in mains]
        if len(main) == 1:
            for l in locs:
                votes[l][main[0]] += 1
    parent = {l: c.most_common(1)[0][0] for l, c in votes.items()}
    kinds = {0: "overworld", 1: "distortion", 2: "landmark", 3: "mass-outbreak", 4: "massive-mass-outbreak"}
    for locs, kind, slots in parsed:
        subs = [l for l in locs if l not in mains]
        main = [l for l in locs if l in mains]
        if kind == 4 or not subs:
            places = [(names[l], "") for l in main or [parent[l] for l in subs]]
        else:
            places = [(names[parent.get(l, l)], names[l] if l in parent else "") for l in subs]
        for species, form, alpha, lo, hi, _, _ in slots:
            method = kinds[kind]
            if alpha and method in ("overworld", "landmark"):
                method = "alpha"
            for loc, area in set(places):
                g.add(loc, area, method, pid(species, form), lo, hi)
    section = ""
    seen = set()
    for line in src.code("8a").split("\n"):
        if line.strip().startswith("// "):
            section = line.strip()[3:]
        m = re.search(r"new\((\d+),(\d+),(\d+).*?\) \{ (.*)\}", line)
        if not m:
            continue
        species, form, level = (int(v) for v in m.groups()[:3])
        loc = field(line, "Location")
        place = (names[parent[loc]], names[loc]) if loc in parent and loc not in mains else (names[loc], "")
        if "Future updates" in section or (species, form, loc) in seen:
            continue
        seen.add((species, form, loc))
        g.add(*place, "gift" if section == "Gifts" else "static", pid(species, form), level, field(line, "LevelMax", level))
    g.write()


# MARK: Scarlet / Violet

EXCLUSIVE = {
    "scarlet": {(37, 1), (38, 1), (128, 2), (207, 0), (246, 0), (247, 0), (248, 0), (408, 0), (409, 0), (425, 0), (426, 0),
                (434, 0), (435, 0), (472, 0), (633, 0), (634, 0), (635, 0), (690, 0), (691, 0), (765, 0), (845, 0),
                (874, 0), (936, 0), (984, 0), (985, 0), (986, 0), (987, 0), (988, 0), (989, 0), (1005, 0), (1007, 0),
                (1009, 0), (1020, 0), (1021, 0)},
    "violet": {(27, 1), (28, 1), (128, 3), (190, 0), (200, 0), (316, 0), (317, 0), (371, 0), (372, 0), (373, 0), (410, 0),
               (411, 0), (424, 0), (429, 0), (692, 0), (693, 0), (766, 0), (877, 0), (885, 0), (886, 0), (887, 0),
               (875, 0), (937, 0), (990, 0), (991, 0), (992, 0), (993, 0), (994, 0), (995, 0), (1006, 0), (1008, 0),
               (1010, 0), (1022, 0), (1023, 0)},
}
# Raid entries that are split by version although the species is in both games otherwise.
RAID_SPLIT = {422, 423, 849, 313, 314, 902, 678}


WEATHER = {1: "Clear", 2: "Cloudy", 4: "Rain", 8: "Thunderstorm", 16: "Mist", 32: "Snow", 64: "Snowstorm",
           128: "Sandstorm"}
# Serebii's icon suffix → the games' form number, where the Pokédex has the form.
SEREBII_FORMS = {"128-p": 1, "128-b": 2, "128-a": 3, "194-p": 1, "550-b": 1, "550-w": 2, "741-p": 1, "741-s": 3,
                 "745-m": 1, "745-d": 2, "876-f": 1, "916-f": 1, "931-b": 1, "931-y": 2, "931-w": 3, "978-d": 1,
                 "978-s": 2, "027-a": 1, "037-a": 1, "050-a": 1, "051-a": 1, "074-a": 1, "075-a": 1, "088-a": 1,
                 "089-a": 1, "103-a": 1, "079-g": 1, "211-h": 1}
SAME_FORM = {422, 423, 585, 586, 666, 669, 670, 671}  # colours and seasons the Pokédex doesn't list
BIOMES = {"Rocky": "Rocky Area", "Rock": "Rocky Area", "CaveWater": "Cave Water", "ForestTown": "Forest Town", "Olive": "Olive Orchard"}


def outbreaks(src):
    """(region, biome, species, form) of every regular mass outbreak in Scarlet/Violet."""
    with open(os.path.join(src.d, "massoutbreaks.html"), encoding="latin-1") as f:
        parts = re.split(r">(Paldea|Kitakami|Terarium)</td>", f.read())
    for region, text in zip(parts[1::2], parts[2::2]):
        rows = re.findall(r'/pokedex-sv/icon/(?:new/)?([^"/]+)\.png.*?<a href="/pokedex-sv/[^/"]+/">[^<]*.*?</td>'
                          r'.*?</td>\s*<td align="center" class="fooinfo">\s*(.*?)</td>', text, re.S)
        assert len(rows) > 100, region
        for icon, biomes in rows:
            species = int(icon.split("-")[0])
            if "-" in icon and icon not in SEREBII_FORMS and species not in SAME_FORM:
                raise SystemExit(f"unknown outbreak form {icon}")
            for b in biomes.split("<br />"):
                b = html.unescape(b).strip()
                if b:
                    yield region, BIOMES.get(b, b), species, SEREBII_FORMS.get(icon, 0)


def scarlet_violet(src):
    names, special = src.text("sv_00000"), src.text("sv_30000")
    place = lambda l: names[l] if l < 30000 else special[l - 30000]
    code = src.code("9")
    for game, short, other in (("scarlet", "SL", "violet"), ("violet", "VL", "scarlet")):
        g = Game(game, "PKHeX (github.com/kwsch/PKHeX); exclusives, mass outbreaks: Serebii")
        missing = EXCLUSIVE[other]
        # Pokémon that only wander in from a neighbouring area get their own area, "Near the Border".
        wild = src.parts("wild_paldea")
        native = defaultdict(set)
        for a in wild:
            if not a[2]:
                native[a[0]] |= {struct.unpack_from("<HB", a, i) for i in range(4, len(a), 8)}
        for region, biome, species, form in outbreaks(src):
            if (species, form) not in missing:
                g.add(f"Mass Outbreaks ({region})", biome, "mass-outbreak", pid(species, form), 0, 0)
        for a in wild:
            if not a[2]:
                bits = 0
                for i in range(4, len(a), 8):
                    bits |= a[i + 7]
                g.weather[names[a[0]]] |= {w for bit, w in WEATHER.items() if bits & bit}
            for i in range(4, len(a), 8):
                species, form, _, lo, hi, time, _ = struct.unpack_from("<HBBBBBB", a, i)
                if (species, form) in missing or (a[2] and (species, form) in native[a[0]]):
                    continue
                area = "Near the Border" if a[2] else ""
                # The bits say when it can't appear: day, night, dusk, dawn.
                times = [c for bit, c in ((8, "time-dawn"), (1, "time-day"), (4, "time-dusk"), (2, "time-night"))
                         if not time & bit]
                for t in ([()] if len(times) == 4 else [(t,) for t in times]):
                    g.add(names[a[0]], area, "overworld", pid(species, form), lo, hi, t)
        fixed = src.blob("fixed_paldea")
        for i in range(0, len(fixed), 0x14):
            species, form, level = struct.unpack_from("<HBB", fixed, i)
            if (species, form) not in missing:
                g.add(names[fixed[i + 0x10]], "", "wild-tera", pid(species, form), level, level)
        only = set()
        for region in ("paldea", "kitakami", "blueberry"):
            d = src.blob(f"gem_{region}")
            for n, i in enumerate(range(0, len(d), 24)):
                species, form = struct.unpack_from("<HB", d, i)
                level, stars, rate = d[i + 7], d[i + 0x12], d[i + 0x13]
                here = struct.unpack_from("<hh", d, i + 0x14)
                if here[game == "violet"] < 0:
                    only.add((species, form))
                    continue
                assert (species, form) not in missing, (game, species, form)
                g.add("Tera Raid Battles", region.capitalize(), "tera-raid", pid(species, form), level, level,
                      (f"tera-{stars}-star",), n + 1, rate)
        only = {x for x in only if x[0] not in RAID_SPLIT}
        assert only <= missing, (game, only - missing)
        section = ""
        for line in code.split("\n"):
            if line.strip().startswith("// "):
                section = line.strip()[3:]
            m = re.search(r"new\((SV|SL|VL)\) \{", line)
            if m and m.group(1) in ("SV", short):
                species, form = field(line, "Species"), field(line, "Form", 0)
                level, loc = field(line, "Level"), field(line, "Location")
                gift = section == "Starters" or species in (52, 58, 446) or "EggLocation" in line \
                    or "Ride Form" in section
                # The Sinnoh starter eggs hatch anywhere: they are a gift in Kitakami (see shiny-locks.json).
                g.add("Reveler’s Road" if "EggLocation" in line else place(loc), "", "gift" if gift else "static",
                      pid(species, form), level, level)
            m = re.search(r"new\(TradeNames, \d+, SV, 0*(\d+), 0*(\d+)\)", line)
            if m:
                g.add("In-Game Trades", "", "npc-trade", pid(int(m.group(1)), field(line, "Form", 0)), int(m.group(2)), int(m.group(2)))
        g.write()


# MARK: Legends: Z-A

def legends_za(src):
    names, special = src.text("za_00000"), src.text("za_30000")
    place = lambda l: names[l] if l < 30000 else special[l - 30000]
    g = Game("legendsZA", "PKHeX (github.com/kwsch/PKHeX)")
    for file, method, alpha_method in (("za", "overworld", "alpha"), ("hyperspace_za", "hyperspace", "hyperspace-alpha")):
        for a in src.parts(file, wide=False):
            for i in range(4, len(a), 8):
                species, form, _, lo, hi, alpha, _ = struct.unpack_from("<HBBBBBB", a, i)
                g.add(place(struct.unpack_from("<H", a)[0]), "", alpha_method if alpha == 1 else method, pid(species, form), lo, hi)
    kind, section = "gift", ""
    for line in src.code("9a").split("\n"):
        if "EncounterStatic9a[]" in line:
            kind = "static"
        if line.strip().startswith("// "):
            section = line.strip()[3:]
        m = re.search(r"new\(0*(\d+),(\d+),0*(\d+),\d+\) \{", line)
        if m:
            species, form, level = (int(v) for v in m.groups())
            loc = place(field(line, "Location"))
            loc = loc[4:] if loc.startswith("the ") else loc
            fossil = "Fossils" in section
            g.add(loc, "", kind, pid(species, form), level, level, ("item-fossil",) if fossil else ())
        m = re.search(r"new\(TradeNames,\d+,0*(\d+),(\d+),0*(\d+)\)", line)
        if m:
            g.add("In-Game Trades", "", "npc-trade", pid(int(m.group(1)), int(m.group(2))), int(m.group(3)), int(m.group(3)))
    g.write()


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    src = Source(sys.argv[1])
    bdsp(src)
    arceus(src)
    scarlet_violet(src)
    legends_za(src)
    if unmapped:
        print("forms without their own Pokédex entry (listed as the base form):", dict(unmapped))


if __name__ == "__main__":
    main()
