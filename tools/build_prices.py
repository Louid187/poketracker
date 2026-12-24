#!/usr/bin/env python3
"""Build shared/data/prices.json: what the items and TMs cost in each game. Bundled with the apps.

Usage:
    python3 -I tools/build_prices.py <saved-serebii-location-pages-dir> <dir-with-the-pret-sources>

Generation 5 on, HeartGold and SoulSilver: the shop tables of Serebii's location pages, saved as <region>_<page>.shtml.html
(Kanto's older pages as kanto_<generation>_<page>). Generation 2 to 4 without them: the games' own item tables and shop lists
from github.com/pret (pokegold, pokecrystal, pokeruby, pokeemerald, pokefirered, pokediamond, pokeplatinum); pokeheartgold checks
the pages. Colosseum and XD have their prices in tools/orre_places.json. Format: shared/formats/README.md → Prices.
"""
import collections
import csv
import glob
import html
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "shared", "data")
# Pages without a game in their heading.
REGION = {"hoenn": ["omegaRuby"], "sinnoh": ["brilliantDiamond"], "johto": ["heartGold"], "kalos": ["x"], "galar": ["sword"],
          "hisui": ["legendsArceus"], "kitakami": ["scarlet"], "terarium": ["scarlet"], "paldea": ["scarlet"],
          "lumiosecity": ["legendsZA"], "unova": ["black", "black2"], "alola": ["sun", "ultraSun"], "kanto": ["letsGoPikachu"]}
TITLE = [("Ultra Sun", "ultraSun"), ("Sun & Moon", "sun"), ("Black 2", "black2"), ("Black & White", "black")]
CURRENCY = [(r"B\.?P", "BP"), (r"Watt", "Watts"), (r"MP\b", "MP"), (r"Mile", "PokéMiles"), (r"Mega Shard", "Mega Shards"),
            (r"Coin", "Coins"), (r"Dynite", "Dynite Ore"), (r"Point|\bpts?\b", "Points"), (r"LP\b", "LP"), (r"^P$", "Points"), (r"Units", "Berry Powder")]
# At the usual price from vending machines and people, which are in no shop list.
LOOSE = ["freshwater", "sodapop", "lemonade", "moomoomilk", "lavacookie", "honey", "growthmulch", "dampmulch", "stablemulch", "gooeymulch"]
# Other spellings in the sources.
SAME = {"parlyzheal": "paralyzeheal", "paralyzheal": "paralyzeheal", "thunderstone": "thunderstone", "xdefend": "xdefense", "xspecial": "xspatk",
        "elixer": "elixir", "maxelixer": "maxelixir", "energypowder": "energypowder", "brightpowder": "brightpowder",
        "twistedspoon": "twistedspoon", "guardspec": "guardspec", "upgrade": "upgrade", "silverpowder": "silverpowder"}


# The sources disagree (10 or 100, 20 or 200): better no price than a wrong one.
UNSURE = {("legendsZA", "pokeball"), ("legendsZA", "premierball")}


def norm(s):
    s = re.sub(r"[^a-z0-9]", "", s.lower().replace("é", "e"))
    return SAME.get(s, s)


def clean(s):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", s))).strip()


def read(*path):
    with open(os.path.join(*path), encoding="utf-8", errors="replace") as f:
        return f.read()


def loose(game):
    """Those of LOOSE that somebody sells in this game."""
    items = {str(i["id"]): norm(i["n"]) for i in json.loads(read(DATA, "items.json"))["items"]}
    return {items[k] for k, e in json.loads(read(DATA, "items", game + ".json"))["items"].items() if "s" in e} & set(LOOSE)


def pages(folder):
    """(game, item or TM, price, currency, where)"""
    for path in sorted(glob.glob(os.path.join(folder, "*.html"))):
        region, page = os.path.basename(path).split("_", 1)
        games = REGION.get(region)
        if (old := re.match(r"(\d)(?:st|nd|rd|th)_", page)) and region == "kanto":
            games = {"2": ["gold", "crystal"], "3": ["fireRed"], "4": ["heartGold"]}.get(old[1], [])
        if region == "hoenn" and page.startswith("battlefrontier"):
            games = ["emerald"]
        with open(path, encoding="latin-1") as f:
            text = f.read()
        heading = ""
        for m in re.finditer(r"<(h[1-4]|u)>((?:(?!<t[adr]).){0,200}?)</\1>|<table(?:(?!<table|</table).)*", text, re.S):
            if m[1]:
                if "Shops" in m[2]:
                    heading = clean(m[2])
                continue
            if not re.search(r">\s*Price\b", m[0]):
                continue
            here = next(([g] for t, g in TITLE if t in heading), games)
            shop = ""
            for row in re.split(r"<tr[^>]*>", m[0])[1:]:
                cells = [clean(c) for c in re.split(r"<td[^>]*>", row)[1:]]
                if len(cells) == 1:
                    shop = cells[0]
                # Older pages have no pictures.
                if len(cells) == 2:
                    cells.insert(0, "")
                if len(cells) != 3 or cells[1] in ("", "Item"):
                    continue
                # "1 - 10000 5 - 40000": the price of one.
                found = re.match(r"(?:1 - )?(\d[\d,]*)", cells[2])
                rest = cells[2][found.end():] if found else ""
                if not found:
                    continue
                currency = next((c for r, c in CURRENCY if re.search(r, rest, re.I)), "" if not rest.strip() or re.match(r"\s*(5 -|Chance|\()", rest) else None)
                if currency is None:
                    if "Sticker" not in cells[1]:
                        print("skipped", path.rsplit("/", 1)[-1], shop, cells[1:])
                    continue
                if shop == "School Store":
                    currency = "BP"
                for g in here:
                    yield g, cells[1], int(found[1].replace(",", "")), currency, page.split(".")[0]


def source(folder):
    """The same from the games' source code; only what a shop sells."""
    def table(text, pattern):
        return {norm(n): int(p) for n, p in re.findall(pattern, text)}

    for game, repo in [("gold", "pokegold"), ("crystal", "pokecrystal")]:
        price = table(read(folder, repo, "data/items/attributes.asm"), r"; ([A-Z_0-9]+)\n\titem_attribute (\d+),")
        sold = {norm(n) for n in re.findall(r"^\tdb ([A-Z][A-Z_0-9]+)", read(folder, repo, "data/items/marts.asm"), re.M)}
        for n in (sold | loose(game)) & price.keys():
            yield game, n, price[n], "", "shop"
        for name in ("GoldenrodGameCorner", "CeladonGameCornerPrizeRoom"):
            text = read(folder, repo, "maps", name + ".asm")
            coins = dict(re.findall(r"(?:DEF )?(\w+_COINS)\s+EQU (\d+)", text))
            for block in re.split(r"checkcoins ", text)[1:]:
                item = re.search(r"giveitem (\w+)", block)
                if item and (c := coins.get(block.split()[0])):
                    yield game, norm(re.sub(r"_M$", "", item[1])), int(c), "Coins", name
    for game, repo, file in [("ruby", "pokeruby", "src/data/items_en.h"), ("emerald", "pokeemerald", "src/data/items.h"),
                             ("fireRed", "pokefirered", "src/data/items.json")]:
        text = read(folder, repo, file)
        if file.endswith("json"):
            price = {norm(i["itemId"][5:]): i["price"] for i in json.loads(text)["items"]}
        else:
            price = table(text, r"\.itemId = ITEM_(\w+),\s*\.price = (\d+)")
            price.update(table(text, r"\[ITEM_(\w+)\] =\s*\{\s*\.name = [^\n]*\n\s*\.itemId = ITEM_\w+,\s*\.price = (\d+)"))
        sold = set()
        for path in glob.glob(os.path.join(folder, repo, "data", "maps", "*", "scripts.inc")):
            text, name = read(path), path.split("/")[-2]
            for label in re.findall(r"^\tpokemart (\w+)", text, re.M):
                m = re.search(rf"^{label}::?.*?(?:pokemartlistend|ITEM_NONE)", text, re.M | re.S)
                sold |= {norm(n) for n in re.findall(r"\.2byte ITEM_(\w+)", m[0])} if m else set()
            if name == "BattleFrontier_ExchangeServiceCorner":
                for c, n in re.findall(r"setvar VAR_0x8008, (\d+)\n\tsetvar VAR_0x8009, ITEM_(\w+)", text):
                    yield game, norm(n), int(c), "BP", name
            if name == "CeladonCity_GameCorner_PrizeRoom":
                for n, c in re.findall(r"setvar VAR_TEMP_1, ITEM_(\w+)\n\tsetvar VAR_TEMP_2, (\d+)", text):
                    yield game, norm(n), int(c), "Coins", name
            if name == "MauvilleCity_GameCorner":
                for n, c in re.findall(r"\.set (TM_\w+)_COINS, (\d+)", text):
                    yield game, norm(n), int(c), "Coins", name
        for n in sold | loose(game) & price.keys():
            if n not in price:
                print(game, "sold without a price:", n)
            else:
                yield game, n, price[n], "", "shop"
    price = {norm(i["name"][5:]): i["price"] for i in json.loads(read(folder, "pokediamond/files/itemtool/itemdata/item_data.json"))["item_data"]}
    for n in {norm(n) for n in re.findall(r"\bITEM_(\w+)", read(folder, "pokediamond/arm9/src/scrcmd_mart.c"))} | loose("diamond"):
        if n in price:
            yield "diamond", n, price[n], "", "shop"
    price = {norm(os.path.basename(p)[:-5]): json.loads(read(p)).get("price", 0) for p in glob.glob(os.path.join(folder, "pokeplatinum/res/items/data/*.json"))}
    for n, c in re.findall(r"\{ ITEM_(\w+), (\d+) \}", read(folder, "pokeplatinum/src/scrcmd_game_corner_prize.c")):
        yield "platinum", norm(n), int(c), "Coins", "game corner"
    for n, c in re.findall(r"\{ ITEM_(\w+), (\d+) \}", read(folder, "pokeplatinum/src/scrcmd_battle_tower.c")):
        yield "platinum", norm(n), int(c), "BP", "Battle Frontier"
    for n in loose("platinum") & price.keys():
        yield "platinum", n, price[n], "", "shop"
    text = read(folder, "pokeplatinum/include/data/mart_items.h")
    for block in re.split(r"\n(?=const )", text):
        if "Frontier" in block.split("{")[0]:
            continue
        for n in {norm(n) for n in re.findall(r"\bITEM_(\w+)", block)} & price.keys():
            yield "platinum", n, price[n], "", "shop"


def main(folder, pret):
    items = json.loads(read(DATA, "items.json"))["items"]
    ids = {norm(i["n"]): str(i["id"]) for i in items}
    facts = json.loads(read(DATA, "facts.json"))
    names = {i: n for n, i in ids.items()}
    out, unknown = {}, collections.Counter()
    found = collections.defaultdict(lambda: collections.defaultdict(collections.Counter))
    groups = {g["id"]: g for g in facts["groups"]}
    machines = {}
    for g in groups:
        listed = json.loads(read(DATA, "items", g + ".json"))["machines"]
        machines[g] = {re.sub(r"\D", "", t).lstrip("0") + t[:2]: t for t in listed}
        machines[g].update({"tm" + norm(facts["moves"][str(m["m"])]["n"]): t for t, m in listed.items() if t.startswith("TM")})
    for game, name, price, currency, where in [*pages(folder), *source(pret)]:
        if not price or (game, norm(name)) in UNSURE:
            continue
        key = ids.get(norm(name))
        if m := re.fullmatch(r"(tm|hm|tr)0*(\d+)[a-z]*", norm(name)):
            key = machines[game].get(m[2] + m[1].upper())
        key = key or machines[game].get(norm(name))
        if key:
            found[game][key][(price, currency)] += 1
        else:
            unknown[name] += 1
    print("not in our lists:", ", ".join(n for n, _ in unknown.most_common()))
    with open(os.path.join(pret, "pokeheartgold/files/itemtool/itemdata/item_data.csv"), encoding="utf-8") as f:
        own = {norm(r["item"][5:]): int(r["price"]) for r in csv.DictReader(f) if r["price"].isdigit()}
    for key, prices in found["heartGold"].items():
        name = names.get(key, norm(key))
        money = [p for p, c in prices if not c]
        if name in own and money and own[name] not in money:
            print("HeartGold:", name, money, "on the pages,", own[name], "in the game")
    total = 0
    for g in groups:
        if g not in found:
            continue
        shops = json.loads(read(DATA, "items", g + ".json"))
        sold = {k for k, e in [*shops["items"].items(), *shops["machines"].items()] if "s" in e}
        print(f"{g}: {len(found[g])} prices; sold without one:", ", ".join(sorted(names.get(k, k) for k in sold - found[g].keys())))
        entry = {}
        for key, prices in sorted(found[g].items(), key=lambda x: (not x[0].isdigit(), int(x[0]) if x[0].isdigit() else 0, x[0])):
            # The usual price; from the lowest to the highest where none is.
            most = max((n for (p, c), n in prices.items() if not c), default=0)
            money = sorted(p for (p, c), n in prices.items() if not c and n == most)
            if len(money) > 1:
                print("   from, to:", names.get(key, key), money)
                money = [f"{money[0]:,}–{money[-1]:,} ₽"]
            entry[key] = [*money, *sorted((f"{p:,} {c}" for p, c in prices if c), key=lambda s: (s.split()[-1], int(s.split()[0].replace(",", ""))))]
        out[g] = entry
        total += len(entry)
    with open(os.path.join(DATA, "prices.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(total, "prices,", os.path.getsize(os.path.join(DATA, "prices.json")) // 1024, "KB")


if __name__ == "__main__":
    main(*sys.argv[1:3])
