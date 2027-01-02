#!/usr/bin/env python3
"""Checks that a changed map keeps the ids a released one had, so that saves keep what they hold (save_system.gd).

Usage: python tools/check_map_ids.py <release tag>
Compares the ids of the maps of that tag with those of the working tree, worked out from the map files the way
scripts/map_data.gd does it. Fails if a map of the tag is gone or keeps fewer than 95% of its ids. Also lists ids
that two things of one map share. Wrecks and carts are made by the game itself and are not counted."""
import json
import subprocess
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KEEP = 95.0
OPEN_GROUND = {"bahay_kubo", "view_deck", "trail_shed", "carving_workshop", "sawmill_shed"}  # building_geometry.gd


def num(v):
    """As GDScript's roundi of ten times the value: halves away from zero."""
    v = float(v) * 10.0
    return int(v + 0.5) if v >= 0 else -int(-v + 0.5)


def container(x, z, floor):
    return ("container", "c_%d_%d_%d" % (num(x), num(z), floor))


def building_ids(tpl, x, z):
    door = "d_%d_%d" % (x, z)
    yield ("building", "b_%d_%d" % (x, z))
    if tpl.get("look", "") not in OPEN_GROUND:
        if int(tpl.get("door_x", -1)) >= 0:
            yield ("door", door)
        for e in tpl.get("doors", []):
            yield ("door", "%s_%s%d" % (door, e["side"], int(e["at"])))
    floors = tpl.get("floors", [])
    for f, source in enumerate([tpl] + floors):
        for d in source.get("room_doors", []):
            yield ("door", "%s_r%d_%d_%d" % (door, f, x + int(d["at"][0]), z + int(d["at"][1])))
    for ct in tpl.get("containers", []):
        yield container(x + ct["pos"][0], z + ct["pos"][1], 0)
    for p in tpl.get("pumps", []):
        yield container(x + p[0], z + p[1], 0)
    for f, source in enumerate(floors):
        for ct in source.get("containers", []):
            yield container(x + ct["pos"][0], z + ct["pos"][1], f + 1)


def map_ids(files):
    """The ids of one map, from {path inside its folder: parsed json}."""
    meta, templates = files["map.json"], files["buildings.json"]
    ids = []
    large = {}  # listed once in each region it reaches
    for e in meta.get("large", []):
        large[(e["template"], int(e["x"]), int(e["z"]))] = e
    chunks = []
    for path, data in files.items():
        if path.startswith("chunks/"):
            chunks.append(data)
        elif path.startswith("regions/"):
            chunks.extend(data.get("chunks", {}).values())
            for e in data.get("large", []):
                large[(e["template"], int(e["x"]), int(e["z"]))] = e
    for chunk in chunks:
        for b in chunk.get("buildings", []):
            if b.get("template") in templates:
                ids.extend(building_ids(templates[b["template"]], int(b["x"]), int(b["z"])))
        for v in chunk.get("vehicles", []):
            ids.append(("vehicle", "v_%d_%d" % (num(v["x"]), num(v["z"]))))
    for name, x, z in large:
        if name in templates:
            ids.extend(building_ids(templates[name], x, z))
    for zone in meta.get("high_value", []):  # the cot and medicine cabinet of each tent
        for t in zone.get("things", []):
            if t.get("k") != "tent":
                continue
            turned = int(t["d"]) == 1
            for along, across in ((-0.6, -0.95), (-1.15, 1.05)):
                dx, dz = (across, along) if turned else (along, across)
                ids.append(container(float(t["x"]) + dx, float(t["z"]) + dz, 0))
    return ids


def wanted(path):
    parts = path.split("/")
    return len(parts) >= 3 and parts[0] == "maps" and path.endswith(".json") \
        and (parts[2] in ("map.json", "buildings.json", "chunks", "regions"))


def maps_of(contents):
    """{map: {path inside it: parsed json}} from {repository path: bytes}."""
    out = {}
    for path, raw in contents.items():
        _, name, rest = path.split("/", 2)
        out.setdefault(name, {})[rest] = json.loads(raw.decode("utf-8-sig"))
    return {n: f for n, f in out.items() if "map.json" in f and "buildings.json" in f}


def git(*args, data=None):
    return subprocess.run(["git", "-C", str(ROOT), *args], input=data, capture_output=True, check=True).stdout


def tagged(tag):
    paths = [p for p in git("ls-tree", "-r", "--name-only", tag, "maps").decode().splitlines() if wanted(p)]
    raw = git("cat-file", "--batch", data="".join("%s:%s\n" % (tag, p) for p in paths).encode())
    out, at = {}, 0
    for p in paths:
        end = raw.index(b"\n", at)
        size = int(raw[at:end].split()[-1])
        out[p] = raw[end + 1:end + 1 + size]
        at = end + 2 + size
    return maps_of(out)


def current():
    paths = (p for p in (ROOT / "maps").rglob("*.json"))
    return maps_of({p.relative_to(ROOT).as_posix(): p.read_bytes() for p in paths
                    if wanted(p.relative_to(ROOT).as_posix())})


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    old, new = tagged(sys.argv[1]), current()
    if not old:
        sys.exit("no maps in %s" % sys.argv[1])
    failed = False
    for name in sorted(old):
        if name not in new:
            print("FAIL  %s: the map is gone" % name)
            failed = True
            continue
        before = set(map_ids(old[name]))
        listed = map_ids(new[name])
        now = set(listed)
        kept = 100.0 * len(before & now) / len(before) if before else 100.0
        kinds = []
        for kind in ("building", "door", "container", "vehicle"):
            of = {i for i in before if i[0] == kind}
            if of:
                kinds.append("%ss %d/%d" % (kind, len(of & now), len(of)))
        print("%s  %s: %.1f%% kept (%s)" % ("PASS" if kept >= KEEP else "FAIL", name, kept, ", ".join(kinds)))
        failed |= kept < KEEP
        shared = [i for (_, i), n in Counter(listed).items() if n > 1]
        if shared:
            print("      %d ids are shared by two things, e.g. %s" % (len(shared), ", ".join(shared[:5])))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
