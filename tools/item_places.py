"""Reads the "Locations" and "Shopping Details" tables of saved Serebii item pages (used by build_items.py)."""
import html
import re

GAMES = {
    "Gold": ["gold"], "Silver": ["silver"], "Crystal": ["crystal"], "Ruby": ["ruby"], "Sapphire": ["sapphire"],
    "Emerald": ["emerald"], "FireRed": ["fireRed"], "LeafGreen": ["leafGreen"], "Colosseum": ["colosseum"], "XD": ["xd"],
    "Diamond": ["diamond"], "Pearl": ["pearl"], "Platinum": ["platinum"], "HeartGold": ["heartGold"],
    "SoulSilver": ["soulSilver"], "PokéWalker": ["heartGold", "soulSilver"], "Black": ["black"], "White": ["white"],
    "Black 2": ["black2"], "White 2": ["white2"], "X": ["x"], "Y": ["y"], "Omega Ruby": ["omegaRuby"],
    "Alpha Sapphire": ["alphaSapphire"], "Sun": ["sun"], "Moon": ["moon"], "Ultra Sun": ["ultraSun"],
    "Ultra Moon": ["ultraMoon"], "Let's Go, Pikachu!": ["letsGoPikachu"], "Let's Go, Pikachu": ["letsGoPikachu"],
    "Let's Go, Eevee!": ["letsGoEevee"], "Let's Go, Eevee": ["letsGoEevee"], "Sword": ["sword"], "Shield": ["shield"],
    "Isle of Armor": ["sword", "shield"], "The Isle of Armor": ["sword", "shield"], "The Crown Tundra": ["sword", "shield"],
    "Brilliant Diamond": ["brilliantDiamond"], "Shining Pearl": ["shiningPearl"], "Legends Arceus": ["legendsArceus"],
    "Legends: Arceus": ["legendsArceus"], "Scarlet": ["scarlet"], "Violet": ["violet"], "Legends: Z-A": ["legendsZA"],
}
IGNORED = {"Red", "Green", "Blue", "Yellow", "Battle Revolution", "Stadium", "Stadium 2"}
# Headings inside a cell whose lists aren't places.
SKIP = re.compile(r"raid", re.I)


# The pages spell some names in several ways.
SPELLING = [(r"PokéDex", "Pokédex"), (r"Pok[eé] ?Ball", "Poké Ball"), (r"PokéMart", "Poké Mart"),
            (r" PokéDollars", " ₽"), (r"Burnt Tower", "Burned Tower"), (r"^heahea city", "Heahea City"),
            (r"(Hyperspace Zone) Hyperspace Zone", r"\1"), (r"(\d) Star Hyper", r"\1-Star Hyper")]


def text(s):
    s = html.unescape(html.unescape(re.sub(r"<[^>]+>", "", s)))
    s = s.replace("\u00c3\u00a9", "é").replace("\x92", "'").replace("\x96", "–")
    for wrong, right in SPELLING:
        s = re.sub(wrong, right, s)
    return re.sub(r"\s+", " ", s).strip()


def split(s):
    """Splits at commas outside brackets."""
    out, depth, cur = [], 0, ""
    for ch in s:
        depth += (ch == "(") - (ch == ")")
        if ch == "," and depth <= 0:
            out.append(cur)
            cur, depth = "", 0
        else:
            cur += ch
    return out + [cur]


def places(cell, prefix=""):
    out, skipping, head = [], False, ""
    # Commas inside a link's text belong to one name.
    cell = re.sub(r"<a [^>]*>(.*?)</a>", lambda m: m.group(1).replace(",", "\x01"), cell, flags=re.S)
    for line in re.split(r"<br\s*/?>", cell):
        bold = re.match(r"\s*(?:<u>)?\s*<b>(.*?)</b>\s*:?", line, re.S)
        if bold:
            title = text(bold.group(1)).replace("\x01", ",").rstrip(":").strip()
            skipping = bool(SKIP.search(title))
            head = {"Carried by Pokémon": "Dropped by ", "Request Rewards": "Request: "}.get(title, "")
            line = line[bold.end():].lstrip(": ")
        if skipping:
            continue
        parts = [text(p).replace("\x01", ",").strip(" ,;") for p in split(line)]
        parts = [re.sub(r"\(\s*(.*?)\s*\)", r"(\1)", p) for p in parts if p]
        if head == "Dropped by ":
            out += [head + ", ".join(parts)] if parts else []
        else:
            out += [prefix + head + p for p in parts]
    seen = []
    for p in out:
        if p and p not in seen:
            seen.append(p)
    return seen


def tm_list(page):
    """{"TM001": (move name, [places], [crafting cost])} from a game's TM list (Scarlet/Violet, Legends: Z-A)."""
    found = {}
    for part in re.split(r"(?=<td[^>]*>\s*TM\d{3}\s*</td>)", page)[1:]:
        name = re.search(r"TM\d{3}", part)[0]
        move = text(re.search(r"/attackdex-sv/[^>]*>(.*?)</a>", part, re.S)[1])
        where = re.search(r"Location:(.*?)</td>", part, re.S)
        cost = [text(c) for c in re.findall(r"<td >(.*?)</td>", part, re.S)]
        cost = [re.sub(r" \* (\d+)$", r" ×\1", c) for c in cost if c]
        found.setdefault(name, (move, places(where[1]) if where else [], ["Craft: " + ", ".join(cost)] if cost else []))
    return found


def tm_table(page):
    """{"TM01": (move name, [place])} from an older game's TM list: number first, place in the last cell."""
    found = {}
    for row in re.split(r"<tr[^>]*>", page):
        cells = [text(c) for c in re.findall(r"<td[^>]*>(.*?)</td>", row, re.S)]
        if len(cells) > 2 and re.fullmatch(r"(TM|HM)\d+", cells[0]) and cells[-1]:
            where = re.sub(r"(\d{4,5})(P?)\)", lambda m: f"{int(m[1]):,}{' ₽' if m[2] else ''})", cells[-1])
            found.setdefault(cells[0], (cells[1], [where]))
    return found


def parse(page):
    """{game: {"l": [places], "s": [shops]}} and the names of games it didn't know."""
    found, unknown = {}, set()
    tables = page.split("<!--TABS-->", 1)[1].split('<table class="dextable"')[1:]
    for t in tables:
        head = re.search(r'fooevo">(.*?)</td>', t, re.S)
        key = {"Locations": "l", "Shopping Details": "s"}.get(text(head.group(1)) if head else "")
        if not key:
            continue
        for row in re.split(r"<tr[^>]*>", t)[2:]:
            cells = re.findall(r'<td class="([^"]*)"[^>]*>(.*?)</td>', row, re.S)
            if len(cells) < 2:
                continue
            for _, label in cells[:-1]:
                label = text(label).replace("’", "'")
                if label in IGNORED:
                    continue
                if label not in GAMES:
                    unknown.add(label)
                    continue
                for p in places(cells[-1][1], "Pokéwalker: " if label == "PokéWalker" else ""):
                    for g in GAMES[label]:
                        entry = found.setdefault(g, {}).setdefault(key, [])
                        if p not in entry:
                            entry.append(p)
    return found, unknown
