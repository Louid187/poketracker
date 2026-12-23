#!/usr/bin/env python3
"""Builds shared/data/events.json: Pokémon given away at events, Generation 2 to today.

Source: https://github.com/projectpokemon/EventsGallery (the gift files themselves). Only facts are kept: which Pokémon, for
which games, under which trainer name and ID, level and ball. Usage, with a checkout of that repository:
    python3 -I tools/build_events.py <checkout>
Generations 4 to 9 are read from the files. For Generation 2 and 3 there are only single Pokémon, so those come from the file names.
"""
import collections
import hashlib
import json
import os
import re
import struct
import subprocess
import sys
import unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAMES = {
    "GS": ["gold", "silver"], "GSC": ["gold", "silver", "crystal"], "C": ["crystal"],
    "R": ["ruby"], "S3": ["sapphire"], "RS": ["ruby", "sapphire"], "E": ["emerald"], "FL": ["fireRed", "leafGreen"],
    "FR": ["fireRed"], "LG": ["leafGreen"], "RSE": ["ruby", "sapphire", "emerald"],
    "RSEFL": ["ruby", "sapphire", "emerald", "fireRed", "leafGreen"], "RSFL": ["ruby", "sapphire", "fireRed", "leafGreen"],
    "EFL": ["emerald", "fireRed", "leafGreen"],
    "D": ["diamond"], "P": ["pearl"], "B": ["black"], "W": ["white"], "B2": ["black2"], "W2": ["white2"], "V": ["violet"],
    "DP": ["diamond", "pearl"], "Pt": ["platinum"], "HGSS": ["heartGold", "soulSilver"],
    "BW": ["black", "white"], "B2W2": ["black2", "white2"], "XY": ["x", "y"], "X": ["x"], "Y": ["y"],
    "ORAS": ["omegaRuby", "alphaSapphire"], "OR": ["omegaRuby"], "AS": ["alphaSapphire"],
    "SM": ["sun", "moon"], "USUM": ["ultraSun", "ultraMoon"], "US": ["ultraSun"], "UM": ["ultraMoon"], "S": ["sun"], "M": ["moon"],
    "LGPE": ["letsGoPikachu", "letsGoEevee"], "LGP": ["letsGoPikachu"], "LGE": ["letsGoEevee"],
    "SWSH": ["sword", "shield"], "SW": ["sword"], "SH": ["shield"], "BDSP": ["brilliantDiamond", "shiningPearl"], "BD": ["brilliantDiamond"],
    "SP": ["shiningPearl"], "PLA": ["legendsArceus"], "SV": ["scarlet", "violet"], "ZA": ["legendsZA"],
}
BALLS = {1: "master", 2: "ultra", 3: "great", 4: "poke", 5: "safari", 6: "net", 7: "dive", 8: "nest", 9: "repeat", 10: "timer", 11: "luxury",
         12: "premier", 13: "dusk", 14: "heal", 15: "quick", 16: "cherish", 17: "fast", 18: "level", 19: "lure", 20: "heavy", 21: "love",
         22: "friend", 23: "moon", 24: "sport", 25: "dream", 26: "beast", 27: "strange", 28: "hisuiPoke", 29: "hisuiGreat", 30: "hisuiUltra", 31: "feather", 32: "wing",
         33: "jet", 34: "heavyHisui", 35: "leaden", 36: "gigaton", 37: "origin"}
ALIAS = {"vaporean": "vaporeon", "wo chien": "wo-chien", "chien pao": "chien-pao", "ting lu": "ting-lu", "chi yu": "chi-yu"}
LANGS = {"JPN": "ja", "ENG": "en", "FRE": "fr", "ITA": "it", "GER": "de", "SPA": "es", "KOR": "ko", "CHS": "zh-Hans", "CHT": "zh-Hant"}
WC_LANGS = ["ja", "en", "fr", "it", "de", "es", "ko", "zh-Hans", "zh-Hant"]

u16 = lambda b, o: struct.unpack_from("<H", b, o)[0]
u32 = lambda b, o: struct.unpack_from("<I", b, o)[0]


def text(b, o, n):
    return b[o:o + n].decode("utf-16le", "replace").split("\0")[0].split("\uffff")[0]


def gen4_text(b, o, n=8):
    out = ""
    for i in range(n):
        c = u16(b, o + 2 * i)
        if c == 0xFFFF: break
        if 0x121 <= c <= 0x12A: out += chr(48 + c - 0x121)
        elif 0x12B <= c <= 0x144: out += chr(65 + c - 0x12B)
        elif 0x145 <= c <= 0x15E: out += chr(97 + c - 0x145)
        elif 0x02 <= c <= 0x51: out += KANA[c - 0x02]
        elif 0x52 <= c <= 0xA1: out += chr(ord(KANA[c - 0x52]) + 0x60)
        elif 0xA2 <= c <= 0xDF: out += "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"[c - 0xA2]
        elif c == 0xF1: out += "ー"
        elif c == 0x1DE: out += " "
        else: return None
    return out


# ぁ to ろ, then わ, を and ん.
KANA = [chr(c) for c in range(0x3041, 0x308E)] + ["わ", "を", "ん"]


def read(path):
    """species, form, trainer per language, ID, level, ball; None for items."""
    b, ext = open(path, "rb").read(), path.rsplit(".", 1)[1]
    if ext == "wc4":
        if b[0] not in (1, 2, 7): return None
        p = b[8:244]
        ot = gen4_text(p, 0x68)
        return dict(sp=u16(p, 8), form=p[0x40] >> 3, ot=ot, id="%05d" % u16(p, 12), lv=p[0x84] & 127, ball=BALLS.get(p[0x83]), egg=b[0] in (2, 7))
    if ext == "pgf":
        if b[0xB3] != 1: return None
        return dict(sp=u16(b, 0x1A), form=b[0x1C], ot=text(b, 0x4A, 16), id="%05d" % u16(b, 0), lv=b[0x5B], ball=BALLS.get(b[0x0E]), egg=b[0x5C] == 1)
    if ext in ("wc6", "wc6full", "wc7", "wc7full", "wb7full"):
        new = ext in ("wc7", "wc7full", "wb7full"); b = b[-264:]
        if b[0x51] != 0: return None
        tid = u16(b, 0x68); ident = "%06d" % (((u16(b, 0x6A) << 16) | tid) % 1000000) if new else "%05d" % tid
        return dict(sp=u16(b, 0x82), form=b[0x84], ot=text(b, 0xB6, 26), id=ident, lv=b[0xD0], ball=BALLS.get(b[0x76]), egg=b[0xD1] == 1)
    layout = {"wc8": (0x20, 0x12C, 0x1C, 0x22C, 0x240), "wb8": (0x20, 0x150, 0x20, 0x274, 0x288),
              "wa8": (0x18, 0x124, 0x1C, 0x224, 0x238), "wc9": (0x18, 0x124, 0x1C, 0x224, 0x238), "wa9": (0x18, 0x140, 0x1C, 0x25C, 0x270)}[ext]
    tid, ot, step, ball, sp = layout
    if b[0x11] not in (0, 1): return None
    names = {l: text(b, ot + i * step, 26) for i, l in enumerate(WC_LANGS)}
    return dict(sp=u16(b, sp), form=b[sp + 2], ots=names, ot=names["en"] or names["ja"], id="%06d" % (u32(b, tid) % 1000000),
                lv=b[sp + 4], ball=BALLS.get(b[ball]), egg=b[sp + 5] == 1)


def plain(s):
    s = unicodedata.normalize("NFD", s.replace("♀", "-f").replace("♂", "-m").replace("’", "'"))
    return unicodedata.normalize("NFC", "".join(c for c in s if not unicodedata.combining(c))).lower()


POKEDEX = json.load(open(ROOT + "/shared/data/pokedex.json"))
BY_NAME = {}
for e in POKEDEX:
    if e["form"] is None: BY_NAME.setdefault(plain(e["name"]), e)
for wrong, right in ALIAS.items():
    BY_NAME[wrong] = BY_NAME[right]
NAMES = sorted(BY_NAME, key=len, reverse=True)
FORMS = collections.defaultdict(list)
for e in POKEDEX: FORMS[e["dex"]].append(e)


# One pattern, longest names first, so "Mewtwo" isn't read as "Mew".
NAME = re.compile(r"(?<![a-z])(" + "|".join(map(re.escape, NAMES)) + r")(?![a-z\-])")


def species(title):
    """The last Pokémon name in the title: (where it starts, name)."""
    found = list(NAME.finditer(plain(title)))
    return (found[-1].start(), found[-1].group(1)) if found else None


def pokemon(dex, words, base):
    """The Pokédex entry of the form a title names."""
    w = " " + re.sub(r"[^a-z0-9%]+", " ", plain(words)) + " "
    best = None
    for e in FORMS[dex]:
        if e["form"] is None: continue
        keys = [k for k in re.sub(r"[^a-z0-9%]+", " ", plain(e["form"])).split() if k not in ("form", "forme", "pattern", "cap", "style", "color", "flower", "the", "size", "breed", "mode", "cloak")]
        if keys and all(f" {k} " in w or f" {k}n " in w or f" {k}ian " in w for k in keys):
            if best is None or len(keys) > best[0]: best = (len(keys), e)
    return best[1] if best else base


def games(prefix, generation):
    out, rest = [], prefix
    if generation == 3 and prefix == "S": return GAMES["S3"]
    if generation == 9 and prefix == "S": return ["scarlet"]
    if prefix in GAMES: return GAMES[prefix]
    while rest:
        k = next((k for k in sorted(GAMES, key=len, reverse=True) if k not in ("S3",) and rest.startswith(k)), None)
        if k is None: return None
        out += [g for g in GAMES[k] if g not in out]; rest = rest[len(k):]
    return out


def tidy(label):
    label = re.sub(r"\((?:[A-Z]{3}|\d+|Rev\. ?\d|Ver\.? ?\d[^)]*|[A-Z]{2}|P|M|F|No Nickname|Dynamic PID|Fixed PID)\)", "", label)
    return re.sub(r"\s+", " ", re.sub(r"\bPoké Ball$", "", label)).strip(" -")


def main(root):
    rel, events, bad = os.path.join(root, "Released"), {}, []
    paths = []
    for folder, _, files in os.walk(rel):
        for f in files:
            if f.rsplit(".", 1)[-1] in ("wc4", "pgf", "wc6", "wc6full", "wc7", "wc7full", "wb7full", "wc8", "wb8", "wa8", "wc9", "wa9") and "Simulated" not in folder + f:
                paths.append(os.path.join(folder, f))
    for path in sorted(paths):
        f = unicodedata.normalize("NFC", os.path.basename(path)); folder = os.path.relpath(path, rel)
        generation = int(folder[4])
        m = re.match(r"(\d{4}|\d{3}|-+)\s+(\w+)\s*(?:\[\w+\])?\s*- (.*)\.\w+$", f)
        if not m: bad.append(("name", folder)); continue
        card, prefix, title = m.groups()
        try: g = read(path)
        except Exception as e: bad.append((repr(e), folder)); continue
        if g is None or title.startswith("Item ") or not g["sp"]: continue
        found = species(re.sub(r"\([^)]*\)", lambda x: " " * len(x.group(0)), title))
        if not found: bad.append(("species", folder)); continue
        base = BY_NAME[found[1]]
        if generation < 9 and base["dex"] != g["sp"]: bad.append((f"species {g['sp']} != {base['name']}", folder)); continue
        gs = games(prefix, generation)
        if gs is None: bad.append(("games " + prefix, folder)); continue
        lang = next((LANGS[l] for l in re.findall(r"\(([A-Z]{3})\)", title) if l in LANGS), None)
        head = title[:found[0]]
        entry = pokemon(base["dex"], title, base)
        own = "(Trainer)" in title or not g["ot"]
        shiny = bool(re.search(r"\bShiny\b", title))
        name = tidy(re.sub(r"\b(Shiny|Alolan|Galarian|Hisuian|Paldean)\b", "", head).replace("(Trainer)", ""))
        # What tells cards of the same giveaway apart: "Ash Pikachu (Hoenn Cap)", "Pikachu (Flying Tera Type)".
        kind = re.search(r"\((\w+ (?:Cap|Tera Type))\)", title)
        if kind: name = f"{name} {kind.group(1)}".strip()
        region = {"ja": "ja", "ko": "ko", "zh-Hans": "zh", "zh-Hant": "zh"}.get(lang, "en" if lang else "all")
        if not card.isdigit(): card = hashlib.sha1(name.encode()).hexdigest()[:6]
        platform = "-" + prefix.lower() if prefix in ("LGPE", "LGP", "LGE", "BDSP", "BD", "SP", "PLA", "ZA") else ""
        key = f"{generation}{platform}-{region}-{card}-{entry['id']}{'s' if shiny else ''}"
        e = events.setdefault(key, new(key, entry["id"], shiny, g["egg"], generation))
        e["games"].update(gs); e["names"].setdefault(lang or "all", collections.Counter())[name] += 1
        if not own:
            e["ids"].add(g["id"])
            if g.get("ots"):
                for l, n in g["ots"].items():
                    if n: e["ots"][l] = n
            elif g["ot"]: e["ots"][lang or "all"] = g["ot"]
        e["levels"].add(g["lv"]); e["balls"].add(g["ball"]); e["langs"].add(lang or "all")
    older(root, events, bad)
    return events, bad


def new(key, pokemon, shiny, egg, generation):
    return dict(id=key, pokemon=pokemon, games=set(), names={}, ots={}, ids=set(), levels=set(), balls=set(), shiny=shiny, egg=egg, langs=set(),
                generation=generation)


def older(root, events, bad):
    """Generation 2 and 3: "RSEFL - 10 ANIV Celebi (47C6) (ENG).pk3"."""
    names = subprocess.run(["git", "-C", root, "-c", "core.quotePath=false", "ls-tree", "-r", "--name-only", "HEAD", "Released/Gen 2", "Released/Gen 3"],
                           capture_output=True, text=True, check=True).stdout.splitlines()
    for path in names:
        f = unicodedata.normalize("NFC", os.path.basename(path)); generation = int(path[13])
        m = re.match(r"(\w+) - (.*)\.(pk2|pk3)$", f)
        if not m or "Berry Glitch" in path or "Simulated" in path: continue
        prefix, title, _ = m.groups()
        if generation == 2 and prefix == "S": gs = ["silver"]
        else: gs = {"G": ["gold"]}.get(prefix) if generation == 2 and prefix == "G" else games(prefix, generation)
        found = species(re.sub(r"\([^)]*\)", lambda x: " " * len(x.group(0)), title))
        if not found or not gs: bad.append(("older", path)); continue
        base = BY_NAME[found[1]]
        lang = next((LANGS[l] for l in re.findall(r"\(([A-Z]{3})\)", title) if l in LANGS), None)
        shiny = bool(re.search(r"\bShiny\b", title))
        name = tidy(re.sub(r"\([^)]*\)", "", re.sub(r"\bShiny\b", "", title[:found[0]])))
        # The machines at the Pokémon Center New York numbered every Pokémon.
        name = re.sub(r"^(PCNY\w) \d+", r"\1", name)
        region = {"ja": "ja", "ko": "ko"}.get(lang, "en" if lang else "all")
        key = f"{generation}-{region}-{hashlib.sha1(name.encode()).hexdigest()[:6]}-{base['id']}{'s' if shiny else ''}"
        e = events.setdefault(key, new(key, base["id"], shiny, "Egg" in title, generation))
        e["games"].update(gs); e["names"].setdefault(lang or "all", collections.Counter())[name] += 1; e["langs"].add(lang or "all")


def write(events):
    order = [g["id"] for g in json.load(open(ROOT + "/shared/data/odds.json"))["games"]]
    dex = {e["id"]: e["dex"] for e in POKEDEX}
    out = []
    for e in events.values():
        names = next((e["names"][l] for l in ("en", "all", "fr", "de", "it", "es", "ja", "ko", "zh-Hans", "zh-Hant") if l in e["names"]))
        row = {"id": e["id"], "p": e["pokemon"], "g": sorted(order.index(g) for g in e["games"]), "n": " · ".join(n for n in names if n)}
        if e["shiny"]: row["s"] = 1
        if e["egg"]: row["e"] = 1
        trainers = e["ots"]
        if trainers: row["o"] = {"all": next(iter(trainers.values()))} if len(set(trainers.values())) == 1 else dict(sorted(trainers.items()))
        if e["ids"]: row["i"] = sorted(e["ids"])
        if e["levels"] - {0}: row["v"] = sorted(e["levels"] - {0})
        if len(e["balls"]) == 1 and None not in e["balls"]: row["b"] = next(iter(e["balls"]))
        if "all" not in e["langs"]: row["l"] = sorted(e["langs"])
        out.append((-e["generation"], dex[e["pokemon"]], e["pokemon"], e["id"], row))
    rows = [r[-1] for r in sorted(out, key=lambda r: r[:4])]
    with open(ROOT + "/shared/data/events.json", "w") as f:
        json.dump({"version": 1, "source": "https://github.com/projectpokemon/EventsGallery", "games": order, "events": rows}, f, ensure_ascii=False, separators=(",", ":"))
    return rows


if __name__ == "__main__":
    events, bad = main(sys.argv[1])
    print(len(events), "events,", len(bad), "skipped")
    for b in bad[:60]: print("  ", *b)
    rows = write(events)
    print(collections.Counter(e["generation"] for e in events.values()))
    if "-v" in sys.argv:
        for r in rows[::25]: print(r)
