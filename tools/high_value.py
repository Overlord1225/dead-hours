"""High-value zones: existing blocks made dangerous and worth the visit. tools/high_value_zones.json says where each
is, and which kinds of building ("require") every zone must hold; this writes into the map what follows from that: map.json "high_value" (with where every fence panel, barrier,
tent and vehicle stands) and the spawn zone "highvalue" on its chunks. Where a zone lacks a kind it must hold, its
"convert" turns a house that stands there into one: the same walls, doors and container places under a template of the
other kind, so ids and saves are kept. Nothing is random, and running it again gives
the same files. A zone rect is whole chunks (multiples of 32 m).

Usage: python tools/high_value.py maps/suburb
tools/osm_convert.py runs it on every street map it writes. Then: godot --script res://tools/render_minimaps.gd."""
import hashlib
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import osm_convert as osm  # noqa: E402

CHUNK = 32
PANEL = 4  # m of perimeter fence
# What the panels of a broken fence are, in turn along a side.
FENCE = ("fence", "fence", "fence_down", "sandbags", "fence", "fence_lean", "none")
ROAD_ENTRANCE = 24  # m: a longer stretch of road on a side runs along it, and is no entrance
# Footprint (along, across) in metres.
SIZE = {"ambulance": (5, 3), "police": (5, 3), "tent": (4, 4), "water_tank": (4, 4)}


def _read(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def _cells(x, z, w, d):
    return {(a, b) for a in range(math.floor(x), math.ceil(x + w)) for b in range(math.floor(z), math.ceil(z + d))}


def _ground(chunks, large, templates):
    """(road cells, cells something stands on, building rects)"""
    road, used, buildings = set(), set(), []
    for chunk in chunks:
        for r in chunk.get("roads", []):
            road |= _cells(*r)
        for r in chunk.get("water", []):
            used |= _cells(*r)
        buildings += chunk.get("buildings", [])
        for x0, z0, x1, z1 in chunk.get("walls", []):
            used |= _cells(x0, z0, max(x1 - x0, 1), max(z1 - z0, 1))
        for x, z in chunk.get("trees", []) + chunk.get("posts", []):
            used |= _cells(x - 1, z - 1, 2, 2)
        for v in chunk.get("vehicles", []):
            used |= _cells(v["x"] - 3, v["z"] - 3, 6, 6)
    rects = []
    for b in buildings + large:
        w, d = templates[b["template"]]["size"]
        rects.append((b["x"], b["z"], w, d))
        used |= _cells(b["x"] - 2, b["z"] - 2, w + 4, d + 4)  # the walk round it and to its doors
    return road, used, sorted(set(rects))


def _perimeter(zone, road, used):
    x, z, w, d = zone["rect"]
    out = []
    # (start, unit along, facing into the zone: 0 +z, 1 +x, 2 -z, 3 -x)
    for sx, sz, ux, uz, face in ((x, z, 1, 0, 0), (x, z, 0, 1, 1), (x, z + d - 1, 1, 0, 2), (x + w - 1, z, 0, 1, 3)):
        long = w if ux else d
        on = [(sx + ux * t, sz + uz * t) in road for t in range(long)]
        t = 0
        while t < long:  # the entrances: where a road crosses the side
            if not on[t]:
                t += 1
                continue
            end = t
            while end < long and on[end]:
                end += 1
            if 5 <= end - t <= ROAD_ENTRANCE:  # barriers at the road's edges, the middle left open to walk and drive
                # On a narrow road only one, so that a vehicle still gets by.
                for at in ((t + 1.0, end - 1.0) if end - t >= 9 else (t + 1.0,)):
                    out.append({"k": "barrier", "x": sx + ux * at + 0.5 * uz, "z": sz + uz * at + 0.5 * ux, "d": face})
                for at, kind in ((t - 1.5, "sign"), (end + 1.5, "sandbags")):
                    px, pz = sx + ux * at + 0.5 * uz, sz + uz * at + 0.5 * ux
                    spot = _cells(px - 1, pz - 1, 2, 2)
                    if not spot & road and not spot & used:
                        out.append({"k": kind, "x": px, "z": pz, "d": face})
                        used |= spot
            t = end
        for i, t in enumerate(range(0, long - PANEL + 1, PANEL)):
            kind = FENCE[(i + face * 2) % len(FENCE)]
            foot = _cells(sx + ux * t, sz + uz * t, PANEL if ux else 1, PANEL if uz else 1)
            if kind == "none" or foot & road or foot & used:
                continue
            out.append({"k": kind, "x": sx + ux * (t + PANEL / 2) + 0.5 * uz,
                        "z": sz + uz * (t + PANEL / 2) + 0.5 * ux, "d": face})
            used |= foot
    return out


def _place(zone, kind, near, road, used):
    """The free spot nearest `near` for a thing of `kind`, lying along x (d 0) or along z (d 1)."""
    x, z, w, d = zone["rect"]
    spots = sorted(((cx, cz) for cx in range(x + 4, x + w - 4) for cz in range(z + 4, z + d - 4)),
                   key=lambda p: ((p[0] - near[0]) ** 2 + (p[1] - near[1]) ** 2, p))
    for cx, cz in spots:
        for turn in (0, 1):
            along, across = SIZE[kind]
            wx, wz = (along, across) if turn == 0 else (across, along)
            foot = _cells(cx - wx / 2, cz - wz / 2, wx, wz)
            if not foot & road and not _cells(cx - wx / 2 - 1, cz - wz / 2 - 1, wx + 2, wz + 2) & used:
                used |= foot
                return {"k": kind, "x": cx, "z": cz, "d": turn}
    return None


def _things(zone, road, used):
    x, z, w, d = zone["rect"]
    mid = (x + w // 2, z + d // 2)
    out = _perimeter(zone, road, used)
    want = zone["things"]
    gates = [t for t in out if t["k"] == "barrier"]
    # The tall one first: it has the middle. Then tents beside one another, ambulances by them, police at a way in.
    for kind in ("water_tank", "tent", "ambulance", "police"):
        near = mid
        for _ in range(want.get(kind, 0)):
            if kind == "police" and gates:
                near = (gates[0]["x"], gates[0]["z"])
            made = _place(zone, kind, near, road, used)
            if made:
                out.append(made)
                near = (made["x"], made["z"])
            else:
                print("%s: no room for a %s" % (zone["id"], kind))
    return out


# What a converted house becomes: its look, its tags, the room types and what its containers hold.
CONVERT = {"police": {"look": "police_station", "tags": ["police"], "tables": ["police"] * 2, "rest": "office",
                      "rooms": {"living": "office", "kitchen": "storage", "bedroom": "cell"}},
           "clinic": {"look": "health_station", "tags": ["medical"], "tables": ["pharmacy"] * 4, "rest": "office",
                      "rooms": {"living": "office", "kitchen": "store", "bedroom": "ward"}}}
STORAGE = ("cabinet", "cupboard", "wardrobe", "shelf", "box", "sack")
FURNITURE = {"wardrobe": "cabinet", "sofa": "bench", "tv": "desk"}


def _converted(template, kind):
    made = json.loads(json.dumps(template))
    how = CONVERT[kind]
    made.update(kind=kind, look=how["look"], tags=how["tags"])
    tables = list(how["tables"])
    for floor in [made] + made.get("floors", []):
        for room in floor.get("rooms", []):
            room["type"] = how["rooms"].get(room["type"], room["type"])
        for c in floor.get("containers", []):
            if c["kind"] in STORAGE:
                c["table"] = tables.pop(0) if tables else how["rest"]
            elif c.get("table") == "kitchen":
                c["table"] = ""
            c["kind"] = FURNITURE.get(c["kind"], c["kind"])
    return made


def _convert(zone, regions, templates):
    """Applies the zone's "convert": [[x, z, kind]] to the buildings there. True if buildings.json changed."""
    changed = False
    for x, z, kind in zone.get("convert", []):
        found = 0
        for data in regions.values():
            for b in [b for c in data.get("chunks", {}).values() for b in c.get("buildings", [])] \
                    + data.get("large", []):
                if b["x"] != x or b["z"] != z:
                    continue
                found += 1
                if templates[b["template"]]["kind"] == kind:
                    continue
                base, side = b["template"].split("@")
                name = "%s_%s@%s" % (base, kind, side)
                if name not in templates:
                    templates[name] = _converted(templates[b["template"]], kind)
                    changed = True
                b["template"] = name
        if not found:
            raise SystemExit("high-value zone %s: no building at %d, %d" % (zone["id"], x, z))
    return changed


def _require(zone, kinds, buildings, templates):
    """Stops unless the zone holds a building of every kind that every zone must have."""
    x, z, w, d = zone["rect"]
    inside = set()
    for b in buildings:
        bw, bd = templates[b["template"]]["size"]
        if x <= b["x"] + bw / 2 < x + w and z <= b["z"] + bd / 2 < z + d:
            inside.add(templates[b["template"]]["kind"])
    missing = [kind for kind in kinds if kind not in inside]
    if missing:
        raise SystemExit("high-value zone %s has no building of kind: %s" % (zone["id"], ", ".join(missing)))


def patch(folder, zones=None):
    name = os.path.basename(os.path.normpath(folder))
    data = _read(os.path.join(os.path.dirname(os.path.abspath(__file__)), "high_value_zones.json"))
    if zones is None:
        zones = data.get(name, [])
    meta = _read(os.path.join(folder, "map.json"))
    if not zones and "high_value" not in meta:
        return
    templates = _read(os.path.join(folder, "buildings.json"))
    names = sorted(n for n in os.listdir(os.path.join(folder, "regions")) if n.endswith(".json"))
    regions = {n: _read(os.path.join(folder, "regions", n)) for n in names}

    def region(cx, cz):
        return regions["%d_%d.json" % (cx // osm.REGION, cz // osm.REGION)]

    def mark(cx, cz, digit=None):
        data = region(cx, cz)
        rows, i = data["zones"], cx % osm.REGION
        k = cz % osm.REGION
        was = rows[k][i]
        if digit is not None:
            rows[k] = rows[k][:i] + digit + rows[k][i + 1:]
        return was

    for old in meta.pop("high_value", []):  # give the chunks of an earlier run back
        for cx, cz, was in old["was"]:
            mark(cx, cz, was)
    spawn = [s for s in meta["zones"] if not s["id"].startswith("highvalue")]
    made = []
    new_templates = False
    for zone in zones:
        new_templates |= _convert(zone, regions, templates)
        x, z, w, d = zone["rect"]
        assert x % CHUNK == 0 and z % CHUNK == 0 and w % CHUNK == 0 and d % CHUNK == 0, "rect must be whole chunks"
        ident = "highvalue_%g" % zone["density"]
        if all(s["id"] != ident for s in spawn):
            spawn.append({"id": ident, "density": zone["density"], "day": 0.8, "night": 1.4})
        digit = str([s["id"] for s in spawn].index(ident))
        was = [[cx, cz, mark(cx, cz, digit)] for cx in range(x // CHUNK, (x + w) // CHUNK)
               for cz in range(z // CHUNK, (z + d) // CHUNK)]
        # A chunk round it as well: fences and buildings there can reach in.
        chunks, large = [], {}
        for cx in range(x // CHUNK - 1, (x + w) // CHUNK + 1):
            for cz in range(z // CHUNK - 1, (z + d) // CHUNK + 1):
                chunks.append(region(cx, cz).get("chunks", {}).get("%d_%d" % (cx, cz), {}))
                for b in region(cx, cz).get("large", []):
                    large[b["id"]] = b
        road, used, _ = _ground(chunks, list(large.values()), templates)
        _require(zone, data["require"], [b for c in chunks for b in c.get("buildings", [])] + list(large.values()),
                 templates)
        made.append({"id": zone["id"], "rect": zone["rect"], "indoor": zone["indoor"],
                     "zombies": zone["zombies"],
                     "things": _things(zone, road, used), "was": was})
        print("%s: %d things" % (zone["id"], len(made[-1]["things"])))

    if new_templates:
        osm._write_json(os.path.join(folder, "buildings.json"), templates)
    meta["zones"] = spawn
    if made:
        meta["high_value"] = made
    for n, data in regions.items():
        osm._write_json(os.path.join(folder, "regions", n), data)
    meta.pop("hash", None)
    digest = hashlib.sha256()
    for n, path in [("buildings.json", os.path.join(folder, "buildings.json"))] \
            + [(n, os.path.join(folder, "regions", n)) for n in names]:
        with open(path, "rb") as f:
            digest.update(n.encode() + f.read())
    digest.update(osm._json_bytes(meta))
    osm._write_json(os.path.join(folder, "map.json"), dict(meta, hash=digest.hexdigest()))


if __name__ == "__main__":
    for folder in sys.argv[1:]:
        patch(folder)
