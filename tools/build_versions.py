#!/usr/bin/env python3
"""Build shared/data/versions.json: which version of every data file is current.

Run it after every change in shared/data and before pushing:
    python3 -I tools/build_versions.py
    python3 -I tools/build_versions.py --check     (only checks)

The apps read the file from the main branch once a day and download what changed. `revision` goes up with every
change. Raise FORMAT only when older apps can't read the files any more: they then keep what they have.
"""
import datetime
import hashlib
import json
import os
import sys

DATA = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "shared/data")
OUT = os.path.join(DATA, "versions.json")
FORMAT = 1
# Only for tests.
SKIP = {"versions.json", "odds-vectors.json"}


def main():
    files = {}
    for folder, _, names in os.walk(DATA):
        for name in names:
            path = os.path.relpath(os.path.join(folder, name), DATA).replace(os.sep, "/")
            if name.endswith(".json") and path not in SKIP:
                with open(os.path.join(folder, name), "rb") as f:
                    files[path] = hashlib.sha256(f.read()).hexdigest()
    old = json.load(open(OUT)) if os.path.exists(OUT) else {"revision": 0, "files": {}, "format": FORMAT}
    if old["files"] == files and old["format"] == FORMAT:
        print("versions.json is current: revision", old["revision"])
        return
    changed = sorted(p for p in files.keys() | old["files"].keys() if files.get(p) != old["files"].get(p))
    if "--check" in sys.argv:
        sys.exit("versions.json is out of date, run tools/build_versions.py: " + ", ".join(changed))
    new = {"format": FORMAT, "revision": old["revision"] + 1, "date": datetime.date.today().isoformat(),
           "files": dict(sorted(files.items()))}
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(new, f, indent=1)
        f.write("\n")
    print("revision", new["revision"], "·", len(files), "files,", len(changed), "changed")


if __name__ == "__main__":
    main()
