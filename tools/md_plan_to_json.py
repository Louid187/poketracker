"""Turn a living-Dex plan note (Obsidian Markdown with nested checkboxes) into a PokeTracker plan JSON.

usage: python3 tools/md_plan_to_json.py <plan.md> <game raw value> <out.json>
Pokémon names are matched against PokeTracker/Resources/pokedex.json.
"""
import json, re, sys, unicodedata

def key(s):
    s = unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]", "", s)

dex = json.load(open("PokeTracker/Resources/pokedex.json"))
ids = {}
for e in dex:
    if e.get("form"): continue
    ids.setdefault(key(e["name"]), e["id"])

def mons(text):
    out = []
    for part in re.split(r",|\band\b|\+|/|\(|\)", text):
        k = key(part)
        if k in ids: out.append(ids[k])
    return out

md, game, dest = sys.argv[1], sys.argv[2], sys.argv[3]
lines = open(md, encoding="utf-8").read().splitlines()
title = next((l[2:] for l in lines if l.startswith("# ")), "Plan")
skip = {"Checklist", "Sources", "Moving them to Pokémon Home", "Breeding & evolution queue"}
steps, step, stop = [], None, None
for line in lines:
    if line.startswith("## "):
        name = line[3:].strip()
        step = None if name in skip else {"title": name, "stops": []}
        if step: steps.append(step)
        stop = None
        continue
    if step is None: continue
    m = re.match(r"^- \[[ x]\] (.*)$", line)
    if m:
        body = m.group(1)
        t = re.match(r"\*\*(?:\d+\.\s*)?(.+?)\*\*\s*(?:[—·-]\s*)?(.*)$", body)
        stitle, rest = (t.group(1), t.group(2)) if t else (body, "")
        note, _, target = rest.rpartition("→")
        if not _: note, target = rest, ""
        stop = {"title": stitle, "note": note.strip(" —·") or None, "items": [], "tasks": []}
        names = mons(target.replace("*", "")) if target else []
        if not t:                       # plain checkbox line = a task
            stop = {"title": body, "items": [], "tasks": []}
            n = [ids["ditto"]] if "Ditto" in body else []
            if n:
                stop["items"].append({"pokemon": n[0], "action": "catch",
                                      **({"role": "helper"} if "Day Care" in body else {})})
            else:
                stop["tasks"].append(body); stop["title"] = "Prep"
        else:
            stop["pending"] = names or mons(stitle) or (mons(note) if not target else [])
        step["stops"].append(stop)
        continue
    m = re.match(r"^\s{2,}- \[[ x]\] (.*)$", line)
    if m and stop is not None:
        stop.setdefault("nested", []).extend(mons(m.group(1)))
for step in steps:
    for s in step["stops"]:
        chosen = s.pop("nested", None) or s.pop("pending", [])
        s.pop("pending", None)
        for i in chosen: s["items"].append({"pokemon": i})
        if s.get("note") is None: s.pop("note", None)
        if not s["tasks"]: s.pop("tasks")
    # merge consecutive "Prep" task stops
    merged = []
    for s in step["stops"]:
        if merged and s["title"] == "Prep" and merged[-1]["title"] == "Prep":
            merged[-1].setdefault("tasks", []).extend(s.get("tasks", [])); continue
        merged.append(s)
    step["stops"] = merged
plan = {"title": title, "game": game, "steps": steps}
json.dump(plan, open(dest, "w"), ensure_ascii=False, indent=2)
print(sum(len(s["items"]) for st in steps for s in st["stops"]), "items in", len(steps), "steps")
