"""Half again as many vehicles on a street map (suburb, city), and the list of its fuel stations in map.json.

A new vehicle queues in the same lane behind or ahead of one already parked there, so it stands where a car would be
left, never scattered. Existing vehicles keep their place and their id (new ones go after them in their chunk).
Running it again on a map adds no more vehicles.

Usage: python tools/more_vehicles.py maps/suburb maps/city
On a mountain map it only lists the fuel stations.
tools/osm_convert.py runs it on every street map it writes."""
import hashlib
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import osm_convert as osm  # noqa: E402

MORE = 0.5
GAPS = (6.5, -6.5, 7.5, -7.5, 9.0, -9.0, 12.0, -12.0)  # m along the lane from the parked vehicle
SIZE = {"jeepney": (6.5, 2.4), "van": (5.0, 2.2), "pickup": (5.0, 2.2), "sedan": (4.4, 2.0), "tricycle": (2.8, 1.8)}
CLEAR = 6.0  # m between the middles of two vehicles


def _cells(x, z, heading, length, width):
    """The 1 m cells under a vehicle."""
    fx, fz = math.sin(heading), math.cos(heading)
    out = set()
    for i in range(int(length * 2) + 1):
        for k in range(int(width * 2) + 1):
            a, s = i / 2 - length / 2, k / 2 - width / 2
            out.add((math.floor(x + fx * a + fz * s), math.floor(z + fz * a - fx * s)))
    return out


def _rect(r):
    return ((a, b) for a in range(r[0], r[0] + r[2]) for b in range(r[1], r[1] + r[3]))


def patch(folder):
    meta = _read(os.path.join(folder, "map.json"))
    templates = _read(os.path.join(folder, "buildings.json"))
    names = sorted(n for n in os.listdir(os.path.join(folder, "regions")) if n.endswith(".json"))
    regions = {n: _read(os.path.join(folder, "regions", n)) for n in names}

    chunks, large = {}, {}
    for data in regions.values():
        chunks.update(data.get("chunks", {}))
        for b in data.get("large", []):
            large[b["id"]] = b
    buildings = list(large.values()) + [b for c in chunks.values() for b in c.get("buildings", [])]
    meta["fuel"] = sorted([b["x"] + templates[b["template"]]["size"][0] // 2,
                           b["z"] + templates[b["template"]]["size"][1] // 2]
                          for b in buildings if templates[b["template"]]["kind"] == "gas")

    added = 0
    if "vehicles_more" not in meta and meta.get("theme") != "mountain":  # street maps only
        added = _add(meta, templates, chunks, buildings, regions)
        meta["vehicles_more"] = added

    meta.pop("hash", None)
    digest = hashlib.sha256()
    for name in ["buildings.json"] + names:
        path = os.path.join(folder, name) if name == "buildings.json" else os.path.join(folder, "regions", name)
        if name != "buildings.json":
            osm._write_json(path, regions[name])
        with open(path, "rb") as f:
            digest.update(name.encode() + f.read())
    digest.update(osm._json_bytes(meta))
    osm._write_json(os.path.join(folder, "map.json"), dict(meta, hash=digest.hexdigest()))
    total = sum(len(c.get("vehicles", [])) for r in regions.values() for c in r.get("chunks", {}).values())
    print("%s: %d vehicles added, %d in all, %d fuel stations" % (folder, added, total, len(meta["fuel"])))


def _add(meta, templates, chunks, buildings, regions):
    road, blocked = set(), set()
    for c in chunks.values():
        for r in c.get("roads", []):
            road.update(_rect(r))
        for r in c.get("water", []):
            blocked.update(_rect(r))
        for x, z in c.get("posts", []) + c.get("trees", []):
            blocked.update((math.floor(x) + i, math.floor(z) + k) for i in (-1, 0) for k in (-1, 0))
        for x0, z0, x1, z1 in c.get("walls", []):
            blocked.update((a, b) for a in range(min(x0, x1) - 1, max(x0, x1) + 1)
                           for b in range(min(z0, z1) - 1, max(z0, z1) + 1))
    for b in buildings:
        t = templates[b["template"]]
        w, d = t["size"]
        blocked.update(_rect([b["x"] - 1, b["z"] - 1, w + 2, d + 2]))
        for px, pz in t.get("pumps", []):
            blocked.update(_rect([math.floor(b["x"] + px) - 2, math.floor(b["z"] + pz) - 2, 5, 5]))

    weights, type_hp = osm._vehicle_table()
    parked = [v for key in sorted(chunks) for v in chunks[key].get("vehicles", [])]
    mix = [v["type"] for v in parked if v["type"] != "jeepney"]
    near = {}

    def bucket(x, z):
        return int(x // 16), int(z // 16)

    for v in parked:
        near.setdefault(bucket(v["x"], v["z"]), []).append((v["x"], v["z"]))

    rng = random.Random("more vehicles " + meta["name"])
    order = list(parked)
    rng.shuffle(order)
    wanted = round(len(parked) * MORE)
    added = []
    (lx, lz), (hx, hz) = meta["chunk_min"], meta["chunk_max"]
    for gap in GAPS:
        for source in order:
            if len(added) == wanted:
                break
            kind = rng.choice(mix)
            heading = source["rot"]
            x = round(source["x"] + math.sin(heading) * gap, 1)
            z = round(source["z"] + math.cos(heading) * gap, 1)
            if not (lx * 32 + 4 < x < hx * 32 + 28 and lz * 32 + 4 < z < hz * 32 + 28):
                continue
            under = _cells(x, z, heading, *SIZE.get(kind, SIZE["sedan"]))
            if not under <= road or under & blocked:
                continue
            bx, bz = bucket(x, z)
            if any(math.hypot(x - a, z - b) < CLEAR for i in (-1, 0, 1) for k in (-1, 0, 1)
                   for a, b in near.get((bx + i, bz + k), ())):
                continue
            if any(math.hypot(x - a, z - b) < 8 for a, b in meta["spawn_points"]):
                continue
            near.setdefault((bx, bz), []).append((x, z))
            roll = rng.random()
            fuel = rng.uniform(0, 1) if roll < 0.70 else rng.uniform(1, 3) if roll < 0.94 else rng.uniform(4, 9)
            added.append({"x": x, "z": z, "rot": heading, "type": kind, "fuel": round(fuel, 1),
                          "hp": round(type_hp[kind] * rng.uniform(0.6, 1.0), 1)})

    for v in added:
        cx, cz = math.floor(v["x"] / 32), math.floor(v["z"] / 32)
        name = "%d_%d.json" % (cx // meta["region"], cz // meta["region"])
        regions[name].setdefault("chunks", {}).setdefault("%d_%d" % (cx, cz), {}).setdefault("vehicles", []).append(v)
    return len(added)


def _read(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


if __name__ == "__main__":
    for folder in sys.argv[1:]:
        patch(folder)
