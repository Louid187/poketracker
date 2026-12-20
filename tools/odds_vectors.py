"""Reference evaluator for shared/data/odds.json.

    python3 -I tools/odds_vectors.py           check odds-vectors.json against odds.json
    python3 -I tools/odds_vectors.py --write   recompute p/approximate in odds-vectors.json from odds.json
                                               (only after an intended change to odds.json; then every
                                               app must pass the new vectors)
"""
import json, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shared", "data")
T = json.load(open(os.path.join(ROOT, "odds.json"), encoding="utf-8"))
GAMES = {g["id"]: g for g in T["games"]}


def odds(gid, mid, s, chain):
    g = GAMES[gid]
    e = next(x for x in g["methods"] if x["method"] == mid)
    r = e["rule"]
    charm = g["charmRolls"] if e["charm"] and s.get("shinyCharm") else 0
    c = max(chain, 0)
    approximate = r.get("approximate", False)
    extra = 0
    for b in e.get("bonuses", []):
        d = T["bonuses"][b]
        if "fixedOneIn" in d:
            if s.get(b):
                return 1 / d["fixedOneIn"], False
        elif d["kind"] == "toggle":
            extra += d["rolls"] if s.get(b) else 0
        elif d["kind"] == "level":
            extra += min(max(s.get(b, 0), 0), d["max"]) * d["rollsPerLevel"]
        elif d["kind"] == "choice":
            extra += next(o["rolls"] for o in d["options"] if o["id"] == s.get(b, "none"))
    t = r["type"]
    if t == "fixed":
        return 1 / (r.get("charmOneIn", r["oneIn"]) if charm > 0 else r["oneIn"]), approximate
    if t == "radar":
        curve = T["radarCurves"][r["curve"]]
        p = curve[min(c, len(curve) - 1)] / 65536 * r.get("multiplier", 1)
        if r.get("charmAddsRolls"):
            p += charm / 4096
        return min(p, 1), approximate
    if t == "chainLinear":
        extra += r["perChain"] * min(c, r["cap"])
    elif t == "chainSteps":
        extra += max([x for th, x in r["steps"] if c >= th] or [0])
    else:
        extra += r.get("extra", 0)
    return 1 - (1 - 1 / g["baseOdds"]) ** (1 + charm + extra), approximate


def main():
    path = os.path.join(ROOT, "odds-vectors.json")
    f = json.load(open(path, encoding="utf-8"))
    bad = 0
    for v in f["vectors"]:
        p, a = odds(v["game"], v["method"], v["settings"], v["chain"])
        if "--write" in sys.argv:
            v["p"], v["approximate"] = p, a
        elif abs(p - v["p"]) / v["p"] > 1e-12 or a != v["approximate"]:
            bad += 1
            if bad < 10:
                print("MISMATCH", v, p, a)
    if "--write" in sys.argv:
        body = ",\n".join(json.dumps(v, ensure_ascii=False, separators=(",", ":")) for v in f["vectors"])
        with open(path, "w", encoding="utf-8") as out:
            out.write('{\n"about": ' + json.dumps(f["about"], ensure_ascii=False) + ',\n"vectors": [\n' + body + "\n]}\n")
        print(f"wrote {len(f['vectors'])} vectors")
    else:
        print(f"{len(f['vectors'])} vectors, {bad} mismatches")
        sys.exit(1 if bad else 0)


main()
